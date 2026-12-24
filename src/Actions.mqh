#ifndef XMT_ACTIONS_MQH
#define XMT_ACTIONS_MQH
#include "OrderPad.mqh"

// 确认后只执行点击当时的快照，行情刷新不扩大选择范围。
bool UiFreeze(const TxScope scope,const string ticketKey,const bool protect)
{
   ArrayFree(selection);
   int n=ArraySize(uiPos);
   if(ArrayResize(selection,n)!=n) return false;
   int count=0;
   for(int i=0;i<n;i++)
   {
      if(uiPos[i].symbol!=_Symbol || uiPos[i].ticket==0) continue;
      if(scope==TX_SINGLE && ticketKey!="close."+UiTicket(uiPos[i].ticket)) continue;
      if(!TxMatch(uiPos[i],scope,uiPos[i].ticket)) continue;
      selection[count++]=uiPos[i];
   }
   if(ArrayResize(selection,count)!=count || count==0) return false;
   if(protect && UiEligible()==0) return false;
   return scope!=TX_SINGLE || count==1;
}

void UiActionDetail()
{
   UiText("确认"+uiAct.title,14,48,292,36,pal.text,18,UI_LEFT,true);
   UiRule(91);
   UiPair("当前品种",uiAct.quote.symbol,101,pal.accent);
   string scope=desk.badge;
   if(!cfg.practice) scope+=" · "+UiInt(uiAct.quote.login);
   UiPair("账户",scope,139,desk.badge=="实盘" ? pal.down : pal.text);
   string warning="";
   if(uiAct.job==JOB_MARKET || uiAct.job==JOB_LIMIT || uiAct.job==JOB_PLAN)
   {
      TxPreview p=uiAct.preview;
      UiPair("方向",UiDirection(p.side,p.limit),177,p.side>0 ? pal.up : pal.down);
      UiPair(p.limit ? "挂单价" : "参考报价",UiPrice(p.entry),215);
      UiPair("交易手数",UiLots(p.lots),253);
      UiPair("止损价",p.sl>0 ? UiPrice(p.sl) : "未设置",291);
      UiPair("止盈价",p.tp>0 ? UiPrice(p.tp) : "未设置",329);
      if(!p.limit)
         UiPair("预计初始浮亏",p.estimated ? UiCash(p.initial)+" "+uiAct.quote.currency : "—",367,pal.down);
      else if(p.sl>0 && p.tp>0)
         UiPair("风险 / 回报","1 : "+DoubleToString(p.ratio,2),367,pal.accent);
      warning=p.warning;
      if(StringLen(warning)==0 && !p.limit && !cfg.practice) warning="市价成交价格由经纪商确定";
   }
   else if(uiAct.job==JOB_CANCEL)
   {
      TxOrder o=uiAct.order;
      UiPair("挂单编号","#"+UiTicket(o.ticket),185);
      UiPair("委托类型",o.label,225);
      UiPair("挂单价",UiPrice(o.entry),265);
      UiPair("交易手数",UiLots(o.lots),305);
      UiPair("止损价",UiPrice(o.sl),345);
      UiPair("止盈价",UiPrice(o.tp),385);
   }
   else
   {
      int n=ArraySize(selection),buys=0;
      double lots=0,profit=0;
      for(int i=0;i<n;i++)
      {
         lots+=selection[i].lots; profit+=selection[i].profit;
         if(selection[i].side>0) buys++;
      }
      UiPair("平仓范围",UiScopeName(uiAct.scope),175);
      UiPair("方向","多 "+UiInt(buys)+" 笔 · 空 "+UiInt(n-buys)+" 笔",209);
      UiPair("持仓笔数",UiInt(n)+" 笔",243);
      UiPair("总手数",UiLots(lots),277);
      UiPair("当前浮盈亏",UiCash(profit)+" "+uiAct.quote.currency,311,UiTone(profit));
      UiRule(349);
      if(n==1) UiPair("持仓编号","#"+UiTicket(selection[0].ticket),366);
      else
      {
         int pages=(n+3)/4,start=uiAct.ticketPage*4;
         string heading="持仓编号";
         if(pages>1)
         {
            heading+="   "+UiInt(uiAct.ticketPage+1)+" / "+UiInt(pages);
            UiButton("tickets.prev","上一页",178,352,61,22,start==0 ? BTN_OFF : BTN_NORMAL,11);
            UiButton("tickets.next","下一页",245,352,61,22,start+4>=n ? BTN_OFF : BTN_NORMAL,11);
         }
         UiText(heading,14,350,158,25,pal.muted,12);
         for(int i=0;i<4 && i+start<n;i++)
            UiText("#"+UiTicket(selection[start+i].ticket),14+148*(i%2),376+20*(i/2),142,20,pal.text,12);
         warning="按票号逐笔执行，成交结果可能不同";
      }
   }
   if(uiQuote.blocked!="") warning=uiQuote.blocked;
   UiText(warning,14,420,292,28,pal.muted,12,UI_CENTER);
   int seconds=(int)MathMax(0,30-(int)((GetTickCount64()-uiAct.stamp)/1000));
   UiText(UiInt(seconds)+" 秒后失效",12,453,296,28,pal.muted,12,UI_CENTER);
   UiButton("back","取消",12,494,123,43);
   bool danger=uiAct.job==JOB_CLOSE || uiAct.job==JOB_CANCEL;
   UiButton("execute",cfg.practice ? "确认演练" : "确认"+uiAct.title,144,494,164,43,
            uiQuote.blocked!="" ? BTN_OFF : danger ? BTN_DANGER : BTN_MAIN,14);
}

void ExecuteAction()
{
   UiJob job=uiAct.job;
   if(job==JOB_NONE) return;
   ulong now=GetTickCount64();
   if(!uiQuote.connected || !uiAct.quote.connected || uiAct.quote.symbol!=_Symbol ||
      uiQuote.symbol!=_Symbol || cfg.practice!=uiAct.quote.simulation || cfg.practice!=uiQuote.simulation ||
      uiAct.quote.login!=uiQuote.login || uiAct.quote.server!=uiQuote.server ||
      now-uiAct.stamp>=30000 || now-uiAct.quote.stamp>=30000 || desk.offline || uiQuote.blocked!="")
   {
      UiCancel();
      UiNote(uiQuote.blocked!="" ? uiQuote.blocked : "交易上下文已变化，请重新核对",true);
      return;
   }
   if(desk.lastRequest>0 && now-desk.lastRequest<850)
   {
      UiCancel(); UiNote("请核对上一笔结果后再操作",true); return;
   }
   uiAct.job=JOB_NONE;
   string msg="未执行";
   bool ok=false;
   if(cfg.practice)
      ok=practice.Execute(job,uiAct.preview,selection,uiAct.order,uiStats,desk.utc,msg);
   else if(job==JOB_MARKET || job==JOB_LIMIT || job==JOB_PLAN)
      ok=TxSend(uiAct.preview,msg);
   else if(job==JOB_CANCEL)
      ok=TxCancel(uiAct.quote,uiAct.order,msg);
   else if(job==JOB_CLOSE)
      ok=TxClose(uiAct.quote,selection,uiAct.scope,msg);
   else if(job==JOB_BE)
      ok=TxBreakEven(uiAct.quote,selection,uiAct.amount,msg);
   // 实际新增的成交由 OnTradeTransaction 通知，挂单或改止损不会虚增成交计数。
   if(!cfg.practice) Print("交易助手 · ",_Symbol," · ",uiAct.title," · ",msg);
   if(ok && job==JOB_PLAN) form.plan=false;
   if(ok && (job==JOB_PLAN || job==JOB_LIMIT)) desk.offset=0;
   desk.lastRequest=GetTickCount64();
   UiCancel();
   UiRefresh(desk.utc);
   UiNote(msg,!ok);
}

void UiRequest(const string key)
{
   if(key=="execute")
   {
      if(desk.menu==MENU_CONFIRM && GetTickCount64()-uiAct.stamp>=350) ExecuteAction();
      return;
   }
   if(desk.menu!=MENU_NONE || desk.fold || !uiQuote.connected || uiQuote.symbol!=_Symbol ||
      uiQuote.simulation!=cfg.practice || desk.offline) return;
   UiCancel();
   uiAct.quote=uiQuote;
   uiAct.stamp=GetTickCount64();
   bool ask=true;
   if((key=="market.buy" || key=="market.sell") && desk.page==PAGE_TRADE && desk.pad==PAD_MARKET)
   {
      int side=key=="market.buy" ? 1 : -1;
      if(!UiMarketPreview(side,uiAct.preview)) {UiNote(uiAct.preview.error,true);return;}
      uiAct.job=JOB_MARKET; uiAct.title=UiDirection(side,false); ask=desk.askMarket;
   }
   else if(desk.page==PAGE_TRADE && ((key=="limit.send" && desk.pad==PAD_LIMIT) ||
           (key=="plan.send" && desk.pad==PAD_PLAN && form.plan)))
   {
      bool plan=key=="plan.send";
      if(!UiLimitPreview(plan,uiAct.preview)) {UiNote(uiAct.preview.error,true);return;}
      uiAct.job=plan ? JOB_PLAN : JOB_LIMIT;
      uiAct.title=UiDirection(uiAct.preview.side,true); ask=desk.askLimit;
   }
   else if(key=="protect" && desk.page==PAGE_TRADE)
   {
      uiAct.amount=UiAmount();
      if(uiAct.amount<0 || !UiFreeze(TX_ALL,"",true))
      {
         UiCancel(); UiNote("暂无可推保本的持仓",true); return;
      }
      uiAct.job=JOB_BE; uiAct.title="推保本"; ask=false;
   }
   else if(UiStarts(key,"cancel.") && desk.page==PAGE_TRADE && (desk.pad==PAD_PENDING || desk.showBook))
   {
      for(int i=0;i<ArraySize(uiOrders);i++)
      {
         if(uiOrders[i].symbol!=_Symbol || key!="cancel."+UiTicket(uiOrders[i].ticket)) continue;
         uiAct.order=uiOrders[i];
         uiAct.job=JOB_CANCEL; uiAct.title="撤单"; break;
      }
   }
   else if((UiStarts(key,"batch.") && desk.page==PAGE_EXIT) ||
           (UiStarts(key,"close.") && desk.page==PAGE_TRADE && desk.pad==PAD_POSITIONS))
   {
      int scope=UiStarts(key,"close.") ? (int)TX_SINGLE : UiArg(key);
      if(scope<TX_ALL || scope>TX_SINGLE || !UiFreeze((TxScope)scope,key,false))
      {
         UiCancel(); UiNote("持仓已变化，请重新选择",true); return;
      }
      uiAct.job=JOB_CLOSE; uiAct.scope=(TxScope)scope;
      uiAct.title="平仓"; ask=desk.askClose;
   }
   if(uiAct.job==JOB_NONE) {UiCancel(); return;}
   if(ask) desk.menu=MENU_CONFIRM;
   else ExecuteAction();
}
#endif
