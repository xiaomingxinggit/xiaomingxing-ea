#ifndef XMT_ORDER_PAD_MQH
#define XMT_ORDER_PAD_MQH
#include "Controls.mqh"

const int UI_TICKETS=3;

string UiDirection(const int side,const bool limit)
{
   if(side==0) return "等待有效价位";
   if(limit) return side==1 ? "限价买入" : "限价卖出";
   return side==1 ? "市价买入" : "市价卖出";
}

string UiScopeName(const TxScope scope)
{
   if(scope==TX_LONG) return "平多单";
   if(scope==TX_SHORT) return "平空单";
   if(scope==TX_WIN) return "平盈利单";
   if(scope==TX_LOSS) return "平亏损单";
   if(scope==TX_SINGLE) return "单笔平仓";
   return "平本品种全部";
}

void UiChartRow(const bool indicators=false)
{
   string label=_Symbol+"   "+UiPeriodName(_Period);
   string price=uiQuote.connected ? UiNumberText(uiQuote.bid,uiQuote.digits) : "未连接";
   if(indicators)
   {
      UiText("收盘价",12,76,68,30,pal.muted);
      UiText(label,82,76,225,30,pal.text,13,UI_RIGHT,true);
   }
   else
   {
      UiText(label,13,76,169,30,pal.text,13,UI_LEFT,true);
      UiText(price,181,76,126,30,pal.text,14,UI_RIGHT,true);
   }
}

void UiSideButton(const string id,const int side,const int y,const int h,
                  const bool enabled,const bool limit,const bool active)
{
   int x=side==1 ? 164 : 12;
   color tint=side>0 ? pal.up : pal.down;
   color ink=enabled ? tint : pal.muted;
   bool hover=enabled && desk.hover==id;
   color bg=UiMix(pal.bg,ink,hover ? 0.29 : active ? 0.16 : 0.045);
   color edge=enabled && active ? UiMix(pal.bg,ink,0.75) : pal.border;
   face.Box(x,y,144,h,bg,edge,4);
   UiText(UiDirection(side,limit)+(side>0 ? " · Ask" : " · Bid"),x+4,y+2,136,20,ink,12,UI_CENTER,true);
   double price=side>0 ? uiQuote.ask : uiQuote.bid;
   UiText(uiQuote.connected ? UiNumberText(price,uiQuote.digits) : "—",
          x+4,y+20,136,h-22,ink,limit ? 16 : 18,UI_CENTER,true);
   if(enabled) UiRegister(id,x,y,144,h);
}

void UiBEControls()
{
   UiRule(UI_BE,1,318);
   UiText("每笔",13,457,36,32,pal.muted,13);
   UiInput(F_BE,49,457,77,32,"金额");
   UiText(uiQuote.currency,130,457,43,32,pal.muted,12,UI_CENTER);
   int count=UiEligible(),total=ArraySize(uiPos);
   bool valid=UiAmount()>=0 && uiQuote.connected;
   UiButton("protect","一键推保本",178,457,130,32,
            valid && count>0 && uiQuote.blocked=="" ? BTN_ON : BTN_OFF);
   string summary="可推 "+UiInt(count)+" 笔 · 跳过 "+UiInt(total-count)+" 笔";
   if(total==0) summary="当前品种无持仓";
   if(count==0 && total>0 && uiPos[0].reason!="") summary+=" · "+uiPos[0].reason;
   if(!valid) summary="请输入非负金额，最多两位小数";
   if(uiQuote.blocked!="") summary=uiQuote.blocked;
   if(!uiQuote.connected) summary=uiQuote.error=="" ? "未连接" : uiQuote.error;
   UiText(summary,13,490,294,26,!valid || uiQuote.blocked!="" ? pal.muted : pal.accent,12);
   UiRegister("showBE",12,490,296,26);
}

void UiMarketPad()
{
   TxPreview sell,buy;
   bool allowSell=UiMarketPreview(-1,sell),allowBuy=UiMarketPreview(1,buy);
   UiText("交易手数",13,141,128,27,pal.text);
   string spread=uiQuote.connected && uiQuote.point>0 ?
      "点差 "+UiInt((long)MathRound((uiQuote.ask-uiQuote.bid)/uiQuote.point))+" 点" : "—";
   UiText(spread,142,141,165,27,pal.muted,13,UI_RIGHT);
   UiButton("less","−",12,169,38,37,BTN_NORMAL,19);
   UiInput(F_LOT,56,169,208,37,"手数",17);
   UiButton("more","＋",270,169,38,37,BTN_NORMAL,16);
   double value=UiNumber(form.v[F_LOT]);
   for(int i=0;i<5;i++)
   {
      double lots=UiPreset(i);
      bool allowed=TxVolumeError(uiQuote,lots)=="";
      UiButton("lot."+UiInt(i),UiCompact(lots,2),12+i*60,211,56,26,
               !allowed ? BTN_OFF : MathAbs(lots-value)<0.0000001 ? BTN_ON : BTN_NORMAL,13);
   }
   UiText("止损（点）",13,240,144,24,pal.muted,12);
   UiText("止盈（点）",165,240,144,24,pal.muted,12);
   UiInput(F_MSL,12,264,144,32,"不设置");
   UiInput(F_MTP,164,264,144,32,"不设置");
   string why=!allowSell ? sell.error : !allowBuy ? buy.error : "";
   if(why=="" && !uiQuote.hedging && !uiQuote.simulation) why=buy.warning;
   if(why!="") UiText(why,13,296,294,22,pal.muted,11);
   UiSideButton("market.sell",-1,319,57,allowSell,false,true);
   UiSideButton("market.buy",1,319,57,allowBuy,false,true);
   UiToggle("ask.market","市价下单前确认",desk.askMarket,13,380,294,28,true);
   double lots=0,profit=0;
   int count=UiTotals(TX_ALL,lots,profit);
   UiRule(412);
   UiText(uiQuote.connected ? "本品种 "+UiInt(count)+" 笔 · "+UiLots(lots)+" 手" : "未连接",
          13,414,161,32,pal.muted,12);
   UiText(uiQuote.connected ? UiCash(profit)+" "+uiQuote.currency : "—",175,414,132,32,UiTone(profit),13,UI_RIGHT,true);
}

void UiOrderFields(const int y,const bool plan)
{
   int base=plan ? F_PE : F_LE;
   UiText(plan ? "入场价" : "挂单价",13,y,144,22,pal.muted,12);
   UiText("手数",165,y,144,22,pal.muted,12);
   UiInput(base,12,y+22,144,32,"价格");
   UiInput(base+1,164,y+22,144,32,"手数");
   UiText("止损价",13,y+56,144,22,pal.muted,12);
   UiText("止盈价",165,y+56,144,22,pal.muted,12);
   UiInput(base+2,12,y+78,144,32,plan ? "必填" : "不设置");
   UiInput(base+3,164,y+78,144,32,plan ? "必填" : "不设置");
}

void UiRelatedOrders(const int y)
{
   if(ArraySize(uiOrders)==0) return;
   UiButton("inlinePending","挂单 "+UiInt(ArraySize(uiOrders))+"  ›",207,y,101,27,BTN_NORMAL,12);
}

void UiLimitPad()
{
   UiSideButton("side.sell",-1,149,49,true,true,form.side<0);
   UiSideButton("side.buy",1,149,49,true,true,form.side>0);
   UiOrderFields(205,false);
   TxPreview v;
   bool valid=UiLimitPreview(false,v);
   string hint=!valid ? v.error : v.sl>0 && v.tp>0 ?
      "风险 / 回报    1 : "+DoubleToString(v.ratio,2) : "最小跳动  "+UiPrice(uiQuote.tickSize);
   UiText(hint,13,321,294,26,valid ? pal.muted : pal.down,12);
   UiToggle("ask.limit","限价下单前确认",desk.askLimit,13,350,188,31,true);
   UiRelatedOrders(352);
   UiButton("onChart","图上调整",12,391,108,42,valid && v.sl>0 && v.tp>0 ? BTN_NORMAL : BTN_OFF);
   UiButton("limit.send",UiDirection(form.side,true),128,391,180,42,
            !valid ? BTN_OFF : form.side>0 ? BTN_UP : BTN_DOWN,15);
}

void UiPlanPad()
{
   if(!form.plan)
   {
      UiButton("plan.new","＋ 新建盈亏比计划",12,241,296,42,uiQuote.connected ? BTN_MAIN : BTN_OFF);
      if(ArraySize(uiOrders)>0)
         UiButton("inlinePending","查看本品种 "+UiInt(ArraySize(uiOrders))+" 笔挂单",12,295,296,36);
      return;
   }
   UiLevels plan=UiPlan();
   int side=UiSide(plan);
   UiText(UiDirection(side,true)+(side>0 ? " · Buy Limit" : side<0 ? " · Sell Limit" : ""),
          13,145,177,32,side==0 ? pal.muted : side>0 ? pal.up : pal.down,13,UI_LEFT,true);
   UiButton("flip","反向",192,147,55,27);
   UiButton("plan.new","重画",253,147,55,27);
   UiOrderFields(179,true);
   TxPreview v;
   bool valid=UiLimitPreview(true,v);
   double rr=side==0 ? 0 : MathAbs((plan.tp-plan.entry)/(plan.sl-plan.entry));
   UiText("风险 / 回报",13,296,122,24,pal.text,13);
   UiText(rr>0 ? "1 : "+DoubleToString(rr,2) : "—",137,296,170,24,pal.text,15,UI_RIGHT,true);
   face.Rect(13,323,294,5,rr>0 ? pal.up : pal.line,255,2);
   if(rr>0) face.Rect(13,323,(int)MathRound(294/(1+rr)),5,pal.down,255,2);
   string loss=v.estimated ? UiNumberText(MathAbs(v.loss)) : "—";
   string gain=v.estimated ? UiNumberText(MathAbs(v.gain)) : "—";
   UiText("亏损 "+uiQuote.currency+"  "+loss,13,332,144,23,pal.down,12);
   UiText("盈利 "+uiQuote.currency+"  "+gain,164,332,143,23,pal.up,12,UI_RIGHT);
   if(!valid) UiText(v.error,13,359,ArraySize(uiOrders)>0 ? 188 : 294,30,pal.down,12);
   else UiToggle("ask.limit","限价下单前确认",desk.askLimit,13,359,188,30,true);
   UiRelatedOrders(360);
   UiButton("plan.send",UiDirection(side,true),12,396,296,39,
            !valid ? BTN_OFF : side>0 ? BTN_UP : BTN_DOWN,15);
}

void UiBookPad(const bool orders)
{
   int total=orders ? ArraySize(uiOrders) : ArraySize(uiPos);
   UiPageStart(total,UI_TICKETS);
   if(desk.showBook) UiButton("inlineBack",desk.pad==PAD_PLAN ? "‹ 返回盈亏比" : "‹ 返回限价单",12,144,124,25,BTN_ON,12);
   else UiText(orders ? "本品种挂单" : "本品种持仓",13,141,124,30,pal.text,13,UI_LEFT,true);
   double lots=0,profit=0;
   UiTotals(TX_ALL,lots,profit);
   string right=orders ? UiInt(total)+" 笔" : UiCash(profit)+" "+uiQuote.currency;
   UiText(uiQuote.connected ? right : "—",137,141,170,30,orders ? pal.muted : UiTone(profit),13,UI_RIGHT,true);
   if(total==0)
   {
      string msg=uiQuote.connected ? _Symbol+(orders ? " 暂无挂单" : " 暂无持仓") : "未连接";
      UiText(msg,12,258,296,39,pal.muted,14,UI_CENTER);
      return;
   }
   for(int i=0;i<UI_TICKETS && desk.offset+i<total;i++)
   {
      int y=173+i*80,index=desk.offset+i;
      face.Box(12,y,296,75,pal.head,pal.line);
      if(orders)
      {
         TxOrder o=uiOrders[index];
         UiText(o.label+"  "+UiLots(o.lots)+" 手",19,y+1,114,24,o.side>0 ? pal.up : pal.down,12,UI_LEFT,true);
         UiText("#"+UiTicket(o.ticket),134,y+1,105,24,pal.muted,11,UI_RIGHT);
         UiText("挂单价  "+UiPrice(o.entry)+(o.stopLimit>0 ? "   限价 "+UiPrice(o.stopLimit) : ""),19,y+24,218,23,pal.text,12);
         UiText("SL  "+UiPrice(o.sl)+"    TP  "+UiPrice(o.tp),19,y+46,218,23,pal.muted,12);
         UiButton("cancel."+UiTicket(o.ticket),"撤单",244,y+21,56,32);
      }
      else
      {
         TxPosition r=uiPos[index];
         UiText((r.side==1 ? "多  " : "空  ")+UiLots(r.lots)+" 手",19,y+1,99,24,r.side>0 ? pal.up : pal.down,13,UI_LEFT,true);
         UiText(UiCash(r.profit),119,y+1,118,24,UiTone(r.profit),13,UI_RIGHT,true);
         UiText("#"+UiTicket(r.ticket)+"  @ "+UiPrice(r.open),19,y+24,218,20,pal.muted,11);
         UiText("SL "+UiPrice(r.sl)+"   TP "+UiPrice(r.tp),19,y+43,218,16,pal.muted,11);
         UiText(r.be>0 ? "保本 → "+UiPrice(r.be) : r.reason,19,y+58,278,16,r.be>0 ? pal.accent : pal.muted,10);
         UiButton("close."+UiTicket(r.ticket),"平仓",244,y+18,56,32);
      }
   }
   if(total>UI_TICKETS) UiPager(total,UI_TICKETS,418);
}

void UiTradePage()
{
   UiChartRow();
   string labels[5]={"市价单","限价单","盈亏比","持仓","挂单"};
   labels[3]+=" "+(uiQuote.connected ? UiInt(ArraySize(uiPos)) : "—");
   labels[4]+=" "+(uiQuote.connected ? UiInt(ArraySize(uiOrders)) : "—");
   face.Rect(10,107,300,31,pal.head,255,3);
   for(int i=0;i<5;i++) UiButton("pad."+UiInt(i),labels[i],10+60*i,107,60,31,desk.pad==i ? BTN_ON : BTN_PLAIN,12);
   if(desk.showBook) UiBookPad(true);
   else if(desk.pad==PAD_MARKET) UiMarketPad();
   else if(desk.pad==PAD_LIMIT) UiLimitPad();
   else if(desk.pad==PAD_PLAN) UiPlanPad();
   else UiBookPad(desk.pad==PAD_PENDING);
   UiBEControls();
}

void UiQuickPage()
{
   UiChartRow();
   double lots=0,profit=0;
   int n=UiTotals(TX_ALL,lots,profit);
   UiRule(109);
   UiText("仅 "+_Symbol,13,117,156,30,pal.text,14,UI_LEFT,true);
   UiText(uiQuote.connected ? UiInt(n)+" 笔 · "+UiLots(lots)+" 手" : "未连接",166,117,141,30,pal.muted,13,UI_RIGHT);
   UiText("浮动盈亏 · "+uiQuote.currency,13,150,132,37,pal.muted,13);
   UiText(uiQuote.connected ? UiCash(profit) : "—",143,150,164,37,UiTone(profit),21,UI_RIGHT,true);
   const TxScope scopes[4]={TX_LONG,TX_SHORT,TX_WIN,TX_LOSS};
   for(int i=0;i<4;i++)
   {
      TxScope scope=scopes[i];
      int k=UiTotals(scope,lots,profit);
      int x=12+(i%2)*152,y=204+i/2*86;
      string key="batch."+UiInt((int)scope);
      face.Box(x,y,144,78,desk.hover==key && k>0 ? pal.hover : k==0 ? pal.head : pal.button,k==0 ? pal.line : pal.border,4);
      UiText(UiScopeName(scope),x+4,y+7,136,30,k>0 ? pal.text : pal.muted,15,UI_CENTER,true);
      UiText(uiQuote.connected ? UiInt(k)+" 笔    "+UiCash(profit) : "—",
             x+5,y+37,134,30,k>0 ? UiTone(profit) : pal.muted,13,UI_CENTER);
      if(k>0) UiRegister(key,x,y,144,78);
   }
   UiButton("batch.0",n>0 ? "平掉 "+_Symbol+" 全部 "+UiInt(n)+" 笔" : "暂无 "+_Symbol+" 持仓",
            12,384,296,47,n>0 ? BTN_DANGER : BTN_OFF,15);
   UiToggle("ask.close","平仓前确认",desk.askClose,13,439,294,32,true);
   UiText(uiQuote.blocked,13,479,294,26,pal.muted,12);
}
#endif
