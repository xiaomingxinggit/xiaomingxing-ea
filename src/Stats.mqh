#ifndef XMT_STATS_MQH
#define XMT_STATS_MQH

// 对外时间均为 UTC 毫秒，金额均为显示币种主单位。界面只负责文本和图形。
struct StSnapshot
{
   bool connected,history_ok,float_ok,account_ok;
   string currency;
   int days;
   long start_msc,end_msc;
   double net,closed_net;
   int exits,wins,losses,evens;
   double balance,equity,floating;
};

struct StRow
{
   long time_msc;
   ulong ticket;
   string symbol;
   int side;
   double lots,open,close,net;
};

struct StPoint
{
   long time_msc;
   double value;
};

// 服务器时差仅在历史读取处使用。北京零点对应前一 UTC 日 16:00。
long StMidnight(const long utc_msc)
{
   return utc_msc-(utc_msc+8*3600000)%86400000;
}

bool StRange(const int days)
{
   return days==0 || days==1 || days==7 || days==30;
}

struct StFill
{
   ulong ticket;
   long time_msc,id,type,entry;
   string symbol;
   double lots,price,profit,commission,fee,swap;
};

struct StHolding
{
   long id;
   double lots,open;
};

// 只追踪尚未结清的仓位。按 DEAL_POSITION_ID 配对，净持仓反转沿用原标识。
class StLedger
{
private:
   StHolding m_active[];

   bool Match(const StFill &f,StRow &row)
   {
      bool entering=f.entry==DEAL_ENTRY_IN;
      bool reversing=f.entry==DEAL_ENTRY_INOUT;
      row.side=entering ? 0 : (f.type==DEAL_TYPE_SELL ? 1 : -1);
      row.lots=entering ? 0 : f.lots;
      int n=ArraySize(m_active),i=n-1;
      while(i>=0 && m_active[i].id!=f.id) --i;
      if(i<0)
      {
         // 经纪商可截断旧历史。不能从反转总量推出实际平掉的手数。
         if(reversing) row.lots=0;
         if(!entering || f.id<=0) return true;
         if(ArrayResize(m_active,n+1,32)!=n+1) return false;
         m_active[n].id=f.id;
         m_active[n].open=f.price;
         m_active[n].lots=f.lots;
         return true;
      }

      double previous=m_active[i].lots;
      if(entering)
      {
         m_active[i].open=(previous*m_active[i].open+f.lots*f.price)/(previous+f.lots);
         m_active[i].lots=previous+f.lots;
         return MathIsValidNumber(m_active[i].open);
      }

      row.open=m_active[i].open;
      if(reversing)
      {
         row.lots=MathMin(f.lots,previous);
         m_active[i].open=f.price;
         m_active[i].lots=f.lots-previous;
      }
      else m_active[i].lots=previous-f.lots;
      if(m_active[i].lots<=1e-10)
      {
         if(i!=n-1) m_active[i]=m_active[n-1];
         if(ArrayResize(m_active,n-1)!=n-1) return false;
      }
      return true;
   }

public:
   // 仅保存出场及有费用的入场。side 为 0 的结算只影响概览和曲线。
   StRow entries[];

   void Clear()
   {
      ArrayFree(m_active);
      ArrayFree(entries);
   }

   bool Append(const StRow &row)
   {
      int n=ArraySize(entries);
      if(n>0 && row.time_msc<entries[n-1].time_msc) return false;
      if(ArrayResize(entries,n+1,MathMax(256,n/2))!=n+1) return false;
      entries[n]=row;
      return true;
   }

   bool Settle(const StFill &f,const double scale)
   {
      if(f.type!=DEAL_TYPE_BUY && f.type!=DEAL_TYPE_SELL) return true;
      if(f.entry!=DEAL_ENTRY_IN && f.entry!=DEAL_ENTRY_OUT &&
         f.entry!=DEAL_ENTRY_INOUT && f.entry!=DEAL_ENTRY_OUT_BY) return false;
      if(f.time_msc<=0 || StringLen(f.symbol)==0 || f.lots<=0 ||
         !MathIsValidNumber(f.lots) || !MathIsValidNumber(f.price)) return false;
      StRow row={};
      row.time_msc=f.time_msc;
      row.ticket=f.ticket;
      row.symbol=f.symbol;
      row.close=f.price;
      row.net=(f.profit+f.commission+f.fee+f.swap)*scale;
      if(!MathIsValidNumber(row.net) || !Match(f,row)) return false;
      if(row.side==0 && row.net==0) return true;
      return Append(row);
   }

   int First(const long start_msc) const
   {
      int left=0,right=ArraySize(entries);
      while(left<right)
      {
         int mid=left+(right-left)/2;
         if(entries[mid].time_msc<start_msc) left=mid+1;
         else right=mid;
      }
      return left;
   }
};

struct StRef
{
   long stamp;
   ulong ticket;
};

bool StEarlier(const StRef &a,const StRef &b)
{
   return a.stamp<b.stamp || (a.stamp==b.stamp && a.ticket<b.ticket);
}

// 服务器通常按时间返回；遇到乱序时只排序轻量索引，固定同毫秒的处理顺序。
void StSort(StRef &refs[],StRef &work[],const int begin,const int end)
{
   if(end-begin<2) return;
   int mid=begin+(end-begin)/2;
   StSort(refs,work,begin,mid);
   StSort(refs,work,mid,end);
   if(!StEarlier(refs[mid],refs[mid-1])) return;
   int left=begin,right=mid;
   for(int i=begin;i<end;i++)
   {
      if(right>=end || (left<mid && StEarlier(refs[left],refs[right]))) work[i]=refs[left++];
      else work[i]=refs[right++];
   }
   for(int i=begin;i<end;i++) refs[i]=work[i];
}

bool StIndexHistory(StRef &refs[])
{
   int count=HistoryDealsTotal();
   if(count<0 || ArrayResize(refs,count)!=count) return false;
   bool sorted=true;
   for(int i=0;i<count;i++)
   {
      ulong ticket=HistoryDealGetTicket(i);
      refs[i].ticket=ticket;
      if(ticket==0 || !HistoryDealGetInteger(ticket,DEAL_TIME_MSC,refs[i].stamp)) return false;
      if(i>0 && StEarlier(refs[i],refs[i-1])) sorted=false;
   }
   if(!sorted)
   {
      StRef work[];
      if(ArrayResize(work,count)!=count) return false;
      StSort(refs,work,0,count);
   }
   return true;
}

bool StReadFill(const StRef &ref,const int offset,StFill &f)
{
   ulong ticket=ref.ticket;
   f.ticket=ticket;
   f.time_msc=ref.stamp-offset*1000;
   if(!HistoryDealGetInteger(ticket,DEAL_TYPE,f.type)) return false;
   if(f.type!=DEAL_TYPE_BUY && f.type!=DEAL_TYPE_SELL) return true;
   return HistoryDealGetInteger(ticket,DEAL_POSITION_ID,f.id) &&
          HistoryDealGetInteger(ticket,DEAL_ENTRY,f.entry) &&
          HistoryDealGetString(ticket,DEAL_SYMBOL,f.symbol) &&
          HistoryDealGetDouble(ticket,DEAL_VOLUME,f.lots) &&
          HistoryDealGetDouble(ticket,DEAL_PRICE,f.price) &&
          HistoryDealGetDouble(ticket,DEAL_PROFIT,f.profit) &&
          HistoryDealGetDouble(ticket,DEAL_COMMISSION,f.commission) &&
          HistoryDealGetDouble(ticket,DEAL_FEE,f.fee) &&
          HistoryDealGetDouble(ticket,DEAL_SWAP,f.swap);
}

bool StFloating(const double scale,double &floating)
{
   int count=PositionsTotal();
   if(count<0) return false;
   double total=0;
   for(int i=0;i<count;i++)
   {
      double profit,swap;
      if(PositionGetTicket(i)==0 || !PositionGetDouble(POSITION_PROFIT,profit) ||
         !PositionGetDouble(POSITION_SWAP,swap)) return false;
      total+=profit+swap;
   }
   if(count!=PositionsTotal() || !MathIsValidNumber(total)) return false;
   floating=total*scale;
   return true;
}

bool StAccount(const double scale,double &balance,double &equity)
{
   ResetLastError();
   double b=AccountInfoDouble(ACCOUNT_BALANCE),e=AccountInfoDouble(ACCOUNT_EQUITY);
   if(GetLastError()!=0 || !MathIsValidNumber(b) || !MathIsValidNumber(e)) return false;
   balance=b*scale;
   equity=e*scale;
   return true;
}

class StStats
{
private:
   StLedger m_ledger;
   bool m_demo,m_dirty,m_rebuild;
   double m_demo_balance;
   long m_login;
   string m_server,m_currency;
   int m_offset;
   datetime m_checked,m_next_check,m_from;
   int m_tail_count,m_total,m_announced,m_pending;
   ulong m_tail_ticket;
   int m_applied,m_nodes;

   // HistorySelect 闭区间精度为秒。保留上一批末秒的笔数和末票，
   // 使同一秒内继续到达的成交既不会漏掉，也不会重复入账。
   bool Load(const datetime utc,const double scale)
   {
      if(!m_dirty && utc<m_next_check) return true;
      StRef refs[];
      datetime end=utc+m_offset;
      if(!HistorySelect(m_from,end) || !StIndexHistory(refs)) return false;
      int n=ArraySize(refs);
      int previous=m_total;
      bool changed=n<m_tail_count || (m_tail_count>0 && refs[m_tail_count-1].ticket!=m_tail_ticket);
      bool missing=n-m_tail_count<m_announced;
      bool verify=m_pending>0 && utc>=m_next_check;
      if(changed || missing || verify)
      {
         // 成交事件可能乱序。新增笔数少于通知时，先核对总数，避免重复通知触发整表重读。
         if(!HistorySelect(0,end)) return false;
         int total=HistoryDealsTotal();
         if(total<0) return false;
         if(changed || total!=m_total+n-m_tail_count)
         {
            m_ledger.Clear();
            view.history_ok=false;
            m_total=m_tail_count=0;
            m_from=0;
            if(!StIndexHistory(refs)) return false;
            n=ArraySize(refs);
         }
      }
      for(int i=m_tail_count;i<n;i++)
      {
         StFill f={};
         if(!StReadFill(refs[i],m_offset,f) || !m_ledger.Settle(f,scale)) return false;
      }
      m_total+=n-m_tail_count;
      if(n>0)
      {
         m_from=(datetime)(refs[n-1].stamp/1000);
         m_tail_ticket=refs[n-1].ticket;
         m_tail_count=1;
         while(m_tail_count<n && refs[n-m_tail_count-1].stamp/1000==m_from) m_tail_count++;
      }
      m_checked=utc;
      // 通知先于同步时保留未匹配笔数。下一秒先复核一次，随后按常规周期
      // 额外核对总数。中间到达的其他成交不能推迟或抵消原来的核对。
      int arrived=MathMax(0,m_total-previous);
      m_pending=MathMax(0,m_pending+m_announced-arrived);
      if(m_announced>arrived) m_next_check=utc+1;
      else if(m_pending==0 || verify) m_next_check=utc+30;
      m_announced=0;
      m_dirty=false;
      return true;
   }

   bool AddResult(const StRow &row)
   {
      view.net+=row.net;
      if(row.side!=0)
      {
         int n=view.exits;
         if(ArrayResize(rows,n+1,MathMax(256,n/2))!=n+1) return false;
         rows[n]=row;
         view.exits++;
         view.closed_net+=row.net;
         if(row.net>1e-9) view.wins++;
         else if(row.net< -1e-9) view.losses++;
         else view.evens++;
      }
      if(m_nodes==1 || points[m_nodes-1].time_msc!=row.time_msc)
      {
         if(ArrayResize(points,m_nodes+1,MathMax(256,m_nodes/2))!=m_nodes+1) return false;
         points[m_nodes].time_msc=row.time_msc;
         m_nodes++;
      }
      points[m_nodes-1].value=view.net;
      return true;
   }

   // 切换时段或跨北京零点才重建区间。平时只追加新结算点、延伸终点。
   bool Build(const datetime utc,const int days)
   {
      int n=ArraySize(m_ledger.entries);
      long now=(long)utc*1000;
      // 回拨本机时钟后，演练历史可能暂时包含未来成交。
      long stop=now+(m_demo ? 1 : 1000);
      if(n>0 && m_ledger.entries[n-1].time_msc>=stop) n=m_ledger.First(stop);
      long start=StMidnight(now);
      if(days!=0) start-=(long)(days-1)*86400000;
      else if(n>0) start=StMidnight(m_ledger.entries[0].time_msc);
      bool reset=!view.history_ok || view.days!=days || view.start_msc!=start || m_applied>n;
      if(reset || m_applied<n) revision++;
      if(reset)
      {
         ZeroMemory(view);
         view.days=days;
         view.start_msc=start;
         m_applied=m_ledger.First(start);
         m_nodes=1;
         if(ArrayResize(rows,0)!=0 || ArrayResize(points,1,512)!=1) return false;
         points[0].time_msc=start;
         points[0].value=0;
      }
      for(;m_applied<n;m_applied++)
         if(!AddResult(m_ledger.entries[m_applied])) return false;
      if(!MathIsValidNumber(view.net) || !MathIsValidNumber(view.closed_net)) return false;
      // utc 只有秒精度，当前秒内已结算的成交保留自身毫秒时间。
      long last=points[m_nodes-1].time_msc;
      view.end_msc=now>last ? now : last;
      if(now>last || m_nodes==1)
      {
         if(ArrayResize(points,m_nodes+1,MathMax(256,m_nodes/2))!=m_nodes+1) return false;
         points[m_nodes].time_msc=now;
         points[m_nodes].value=view.net;
      }
      view.history_ok=true;
      return true;
   }

   // 显式模拟入口才生成此样本。金额、区间、品种与 prototype/stats.js 一致。
   bool Seed(const datetime utc)
   {
      const int ages[]={78,73,69,64,58,53,48,44,40,37,33,31,29,27,25,24,23,21,19,17,15,14,12,10,9,7};
      const int cents[]={
         8400,4230,-3360,7600,-6810,3200,6040,-2520,7310,-4020,4620,1730,
         5560,-2800,-3260,5380,3770,-5640,4170,1680,4490,-2150,-1140,3960,-3320,3960,
         6120,-2600,8200,4120,-5300,-2100,1300,3210,2310,-820,1000,4560,
         3820,-2150,6490,2860,-5870,9200,4520,0,-2900,4160,7500,5010
      };
      const string symbols[]={"XAUUSD","EURUSD","BTCUSD","XAUUSD"};
      const double volumes[]={0.1,0.2,0.02,0.05};
      const double prices[]={2648.50,1.08662,95910.20,2648.50};
      const double units[]={1,0.00021,95,1};
      const double per_usd[]={0.01,0.00001,1.0,0.01};
      long now=(long)utc*1000,today=StMidnight(now);
      m_demo_balance=12109.0-350.0+400.0-250.0; // 三笔独立资金流水只参与余额。
      for(int i=0;i<ArraySize(cents);i++)
      {
         int k=i%4;
         StRow row={};
         if(i<ArraySize(ages))
            row.time_msc=today-(long)ages[i]*86400000+(i%2==0 ? 10 : 16)*3600000;
         else if(i<38)
            row.time_msc=today-(6-(i-26)/2)*86400000+(i%2==0 ? 9 : 17)*3600000;
         else row.time_msc=today+(now-today)*(i-37)/13;
         row.ticket=(ulong)(500+i);
         row.symbol=symbols[k];
         row.side=i%2==0 ? 1 : -1;
         row.lots=volumes[k];
         row.close=prices[k]+(i%15-7)*units[k];
         row.net=cents[i]*0.01;
         row.open=row.close-row.side*row.net*per_usd[k]/row.lots;
         if(!m_ledger.Append(row)) return false;
         m_demo_balance+=row.net;
      }
      return true;
   }

public:
   StSnapshot view;
   ulong revision;     // 区间或结算内容变化时递增，单纯延伸曲线终点时不变。
   StRow rows[];       // 仅出场，按时间升序。最新一笔下标为 view.exits-1。
   StPoint points[];   // 从区间零点到当前时刻，按结算时间升序。

   StStats() { revision=0; Close(); }

   void Close()
   {
      m_ledger.Clear();
      ArrayFree(rows);
      ArrayFree(points);
      ZeroMemory(view);
      m_demo=false;
      m_demo_balance=0;
      m_login=0;
      m_server=m_currency="";
      m_offset=0;
      m_checked=m_next_check=m_from=0;
      m_total=m_announced=m_pending=m_tail_count=0;
      m_tail_ticket=0;
      m_applied=m_nodes=0;
      m_dirty=true;
      m_rebuild=false;
   }

   // 新增成交传 false，更正、删除或未知变动使用默认值。事件回调中只做标记。
   void Invalidate(const bool rebuild=true)
   {
      m_dirty=true;
      if(rebuild) m_rebuild=true;
      else m_announced++;
   }

   bool Refresh(const datetime utc,const int days,const int server_utc_hours=0)
   {
      if(!TerminalInfoInteger(TERMINAL_CONNECTED) || utc<=0 || !StRange(days) ||
         server_utc_hours< -14 || server_utc_hours>14)
      {
         Close();
         return false;
      }
      long login=AccountInfoInteger(ACCOUNT_LOGIN);
      string server=AccountInfoString(ACCOUNT_SERVER),currency=AccountInfoString(ACCOUNT_CURRENCY);
      if(login<=0 || StringLen(server)==0 || StringLen(currency)==0)
      {
         Close();
         return false;
      }
      int offset=server_utc_hours*3600;
      if(m_demo || m_rebuild || m_login!=login || m_server!=server || m_currency!=currency ||
         offset!=m_offset || utc<m_checked) Close();
      m_login=login;
      m_server=server;
      m_currency=currency;
      m_offset=offset;
      double scale=currency=="USC" ? 0.01 : 1.0;
      if(!Load(utc,scale) || !Build(utc,days)) Close();

      // 三项独立读取。失败时清空对应结果，断线或账户变化则全部清空。
      view.connected=true;
      view.currency=currency=="USC" ? "USD" : currency;
      view.floating=view.balance=view.equity=0;
      view.float_ok=StFloating(scale,view.floating);
      view.account_ok=StAccount(scale,view.balance,view.equity);
      if(!TerminalInfoInteger(TERMINAL_CONNECTED) || login!=AccountInfoInteger(ACCOUNT_LOGIN) ||
         server!=AccountInfoString(ACCOUNT_SERVER) || currency!=AccountInfoString(ACCOUNT_CURRENCY))
      {
         Close();
         return false;
      }
      return view.history_ok && view.float_ok && view.account_ok;
   }

   bool Demo(const datetime utc,const int days,const double floating=45.10)
   {
      if(!m_demo) Close();
      if(utc<=0 || !StRange(days) || !MathIsValidNumber(floating) ||
         (!m_demo && !Seed(utc)) || !Build(utc,days))
      {
         Close();
         return false;
      }
      m_demo=true;
      view.connected=view.float_ok=view.account_ok=true;
      view.currency="USD";
      view.floating=floating;
      view.balance=m_demo_balance;
      for(int i=m_applied;i<ArraySize(m_ledger.entries);i++) view.balance-=m_ledger.entries[i].net;
      view.equity=view.balance+floating;
      return true;
   }

   bool DemoClose(const datetime utc,const string symbol,const int side,const double lots,
                  const double open,const double close,const double net)
   {
      if(!m_demo || utc<=0 || StringLen(symbol)==0 || (side!=1 && side!=-1) || lots<=0 ||
         !MathIsValidNumber(lots) || !MathIsValidNumber(open) || !MathIsValidNumber(close) ||
         !MathIsValidNumber(net) || !MathIsValidNumber(m_demo_balance+net)) return false;
      StRow row={};
      row.time_msc=(long)utc*1000;
      row.ticket=(ulong)(500+ArraySize(m_ledger.entries));
      row.symbol=symbol;
      row.side=side;
      row.lots=lots;
      row.open=open;
      row.close=close;
      row.net=net;
      if(!m_ledger.Append(row)) return false;
      m_demo_balance+=net;
      return true;
   }
};

// 启动自检只用固定数据，不接触终端、账户、品种或当前时间。
bool StSelfCheck()
{
   const datetime day=D'2026.12.31 16:00:00';
   long midnight=(long)day*1000;
   if(StMidnight(midnight)!=midnight || StMidnight(midnight-1)!=midnight-86400000) return false;
   StLedger ledger;
   StFill f={};
   f.time_msc=midnight;
   f.id=1;
   f.symbol="XAUUSDc";
   f.type=DEAL_TYPE_BALANCE;
   f.profit=50000;
   if(!ledger.Settle(f,0.01) || ArraySize(ledger.entries)!=0) return false;

   f.type=DEAL_TYPE_BUY;
   f.entry=DEAL_ENTRY_IN;
   f.lots=2;
   f.price=100;
   f.profit=0;
   f.commission=-25;
   f.fee=-5;
   if(!ledger.Settle(f,0.01) || ArraySize(ledger.entries)!=1 ||
      ledger.entries[0].side!=0 || MathAbs(ledger.entries[0].net+0.30)>1e-8) return false;
   f.lots=1;
   f.price=130;
   f.commission=f.fee=0;
   if(!ledger.Settle(f,0.01)) return false;
   f.type=DEAL_TYPE_SELL;
   f.entry=DEAL_ENTRY_OUT;
   f.price=122;
   f.profit=500;
   f.swap=-50;
   if(!ledger.Settle(f,0.01) || ArraySize(ledger.entries)!=2 ||
      ledger.entries[1].open!=110 || ledger.entries[1].net!=4.5) return false;
   f.entry=DEAL_ENTRY_INOUT;
   f.lots=3;
   f.price=108;
   f.profit=f.swap=0;
   if(!ledger.Settle(f,0.01) || ArraySize(ledger.entries)!=3 || ledger.entries[2].lots!=2) return false;
   f.entry=DEAL_ENTRY_OUT_BY;
   f.type=DEAL_TYPE_BUY;
   f.lots=1;
   if(!ledger.Settle(f,0.01) || ArraySize(ledger.entries)!=4 ||
      ledger.entries[3].open!=108 || ledger.entries[3].side!=-1) return false;

   StStats sample;
   const int ranges[]={1,7,30,0};
   const double totals[]={326.40,526.40,673.00,937.20};
   for(int i=0;i<ArraySize(ranges);i++)
   {
      if(!sample.Demo(day+3600,ranges[i]) || MathAbs(sample.view.net-totals[i])>1e-8 ||
         sample.view.exits!=sample.view.wins+sample.view.losses+sample.view.evens ||
         sample.view.exits!=ArraySize(sample.rows) || sample.view.evens!=1 ||
         MathAbs(sample.view.equity-12891.30)>1e-8) return false;
      int n=ArraySize(sample.points);
      if(n<2 || sample.points[0].value!=0 || MathAbs(sample.points[n-1].value-totals[i])>1e-8) return false;
   }
   return sample.Demo(day+86400,1) && sample.view.exits==0 && sample.view.net==0;
}

#endif
