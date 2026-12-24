#ifndef XMT_PRACTICE_MQH
#define XMT_PRACTICE_MQH

#include "PanelModel.mqh"
#include "Trading.mqh"
#include "Stats.mqh"

// 演练使用独立的静态报价和内存订单簿。与经纪商的交易入口不存在调用关系。
class UiPractice
{
private:
   TxQuote m_quote;
   TxPosition m_positions[];
   TxOrder m_orders[];
   ulong m_next;
   datetime m_origin;
   bool m_attached;
   StRow m_exits[];

   bool Add(const int side,const double lots,const double price,const double sl,const double tp)
   {
      int n=ArraySize(m_positions);
      if(ArrayResize(m_positions,n+1)!=n+1) return false;
      TxPosition row={};
      row.ticket=++m_next; row.identifier=row.ticket; row.symbol=m_quote.symbol;
      row.side=side; row.lots=lots; row.open=price; row.sl=sl; row.tp=tp;
      double exit_price=side>0 ? m_quote.bid : m_quote.ask;
      double gross=TxGross(m_quote,side,lots,price,exit_price);
      if(gross==EMPTY_VALUE || !MathIsValidNumber(gross)) {ArrayResize(m_positions,n);return false;}
      row.profit=MathRound(gross*100.0)/100.0;
      m_positions[n]=row;
      return true;
   }

public:
   void Clear()
   {
      ZeroMemory(m_quote);
      m_origin=0; m_attached=false;
      ArrayFree(m_exits);
      ArrayFree(m_positions); ArrayFree(m_orders);
   }

   // 切回终端时不保留真实账户数据。重返演练只从本地演练成交重放账本。
   void Detach() {m_attached=false;}

   bool Refresh(StStats &book,const datetime utc,const int days,const double floating)
   {
      if(!m_attached)
      {
         if(m_origin==0) m_origin=utc;
         book.Close();
         if(!book.Demo(m_origin,days,floating)) return false;
         for(int i=0;i<ArraySize(m_exits);i++)
         {
            StRow r=m_exits[i];
            if(!book.DemoClose((datetime)(r.time_msc/1000),r.symbol,r.side,r.lots,r.open,r.close,r.net))
            {
               book.Close();
               return false;
            }
         }
         m_attached=true;
      }
      if(book.Demo(utc,days,floating)) return true;
      m_attached=false;
      return false;
   }

   bool Ready(const string symbol) {return m_quote.symbol==symbol && m_quote.simulation;}

   void Reset(const string symbol,const double bid,const double ask,const int digits,
              const double step,const double value,const int stops,const int freeze,const bool seed)
   {
      Clear();
      m_next=800000;
      m_quote.simulation=true;
      // 演练不经过终端权限查询。显式标记为可用，真实报价仍须通过权限检查。
      m_quote.blocked="";
      m_quote.connected=true;
      m_quote.hedging=true;
      m_quote.symbol=symbol;
      m_quote.server="Practice";
      m_quote.currency="USD"; m_quote.rawCurrency="USD"; m_quote.scale=1;
      m_quote.point=MathPow(10,-digits); m_quote.digits=digits;
      m_quote.tickSize=step; m_quote.tickValue=value;
      m_quote.minLot=0.01; m_quote.maxLot=100; m_quote.lotStep=0.01; m_quote.lotDigits=2;
      m_quote.stops=stops; m_quote.freeze=freeze;
      m_quote.bid=bid; m_quote.ask=ask;
      if(!seed || TxQuoteError(m_quote)!="") return;
      double gap=MathMax(step*100,MathMax(stops,freeze)*m_quote.point*2+(ask-bid));
      gap=TxPrice(m_quote,MathMin(gap,bid*0.10));
      if(gap<=0) return;
      Add(1,0.50,TxPrice(m_quote,bid-gap),0,0);
      Add(-1,0.25,TxPrice(m_quote,ask-gap),0,0);
      Add(-1,0.20,TxPrice(m_quote,ask+gap),0,0);
   }

   void FromChart()
   {
      MqlTick tick={};
      bool ok=SymbolInfoTick(_Symbol,tick) && tick.ask>=tick.bid && tick.bid>0;
      double step=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
      if(step<=0) step=_Point;
      double value=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
      string currency=AccountInfoString(ACCOUNT_CURRENCY);
      if(currency=="USC") value*=0.01;
      if((currency!="USC" && currency!="USD") || value<=0 || !MathIsValidNumber(value)) value=1;
      if(!ok || _Digits>8 || step<=0) Reset(_Symbol,100,100.02,2,0.01,1,0,0,true);
      else Reset(_Symbol,tick.bid,tick.ask,_Digits,step,value,
                 (int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),
                 (int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL),true);
   }

   void Read(TxQuote &q,TxPosition &positions[],TxOrder &orders[],const double amount,const bool offline)
   {
      if(!Ready(_Symbol)) FromChart();
      q=m_quote;
      q.stamp=GetTickCount64();
      q.connected=!offline;
      if(offline) q.error="模拟断线";
      int n=offline ? 0 : ArraySize(m_positions),m=offline ? 0 : ArraySize(m_orders);
      if(ArrayResize(positions,n)!=n || ArrayResize(orders,m)!=m)
      {
         ArrayFree(positions); ArrayFree(orders); q.error="内存不足"; q.connected=false;
         return;
      }
      for(int i=0;i<n;i++)
      {
         positions[i]=m_positions[i];
         TxProtect(q,positions[i],amount);
      }
      for(int i=0;i<m;i++) orders[i]=m_orders[i];
   }

   bool Execute(const UiJob job,const TxPreview &p,const TxPosition &frozen[],
                const TxOrder &order,StStats &stats,const datetime utc,string &msg)
   {
      msg="演练数据已变化";
      if(!Ready(_Symbol)) return false;
      if(job==JOB_MARKET || job==JOB_LIMIT || job==JOB_PLAN)
      {
         if(!p.quote.simulation || p.quote.symbol!=_Symbol || !p.valid) return false;
         if(job==JOB_MARKET)
         {
            if(!Add(p.side,p.lots,p.entry,p.sl,p.tp)) return false;
            msg="演练市价单已成交";
         }
         else
         {
            int n=ArraySize(m_orders);
            if(ArrayResize(m_orders,n+1)!=n+1) return false;
            TxOrder row={};
            row.ticket=++m_next; row.symbol=_Symbol; row.side=p.side;
            row.label=p.side>0 ? "买限价" : "卖限价";
            row.type=p.side>0 ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT;
            row.lots=p.lots; row.entry=p.entry; row.sl=p.sl; row.tp=p.tp;
            m_orders[n]=row;
            msg="演练限价单已建立";
         }
         return true;
      }
      if(job==JOB_CANCEL)
      {
         for(int i=0;i<ArraySize(m_orders);i++)
            if(order.symbol==_Symbol && order.ticket==m_orders[i].ticket)
            {
               if(!ArrayRemove(m_orders,i,1)) return false;
               msg="演练挂单已撤销";
               return true;
            }
         return false;
      }
      if(job!=JOB_CLOSE && job!=JOB_BE) return false;
      int count=0;
      for(int i=ArraySize(m_positions)-1;i>=0;i--)
      {
         TxPosition row=m_positions[i];
         for(int k=0;k<ArraySize(frozen);k++)
         {
            if(frozen[k].ticket!=row.ticket || frozen[k].symbol!=_Symbol) continue;
            if(job==JOB_CLOSE)
            {
               double price=row.side>0 ? m_quote.bid : m_quote.ask;
               int index=ArraySize(m_exits);
               if(ArrayResize(m_exits,index+1,32)!=index+1) break;
               if(!stats.DemoClose(utc,_Symbol,row.side,row.lots,row.open,price,row.profit))
               {
                  ArrayResize(m_exits,index);
                  break;
               }
               m_exits[index].time_msc=(long)utc*1000; m_exits[index].symbol=_Symbol;
               m_exits[index].side=row.side; m_exits[index].lots=row.lots;
               m_exits[index].open=row.open; m_exits[index].close=price; m_exits[index].net=row.profit;
               if(!ArrayRemove(m_positions,i,1)) break;
               count++;
            }
            else if(frozen[k].be>0)
            {
               m_positions[i].sl=frozen[k].be;
               count++;
            }
            break;
         }
      }
      msg=(job==JOB_CLOSE ? "演练已平仓 " : "演练已推保本 ")+UiInt(count)+" 笔";
      return count>0;
   }
};
#endif
