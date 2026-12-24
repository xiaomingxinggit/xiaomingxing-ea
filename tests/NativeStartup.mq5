#property strict

// 仅由隔离的便携终端运行。生命周期沿用正式入口，交易接口在编译时替换为拒绝并计数的桩。
int tradeCalls=0;
bool RejectCheck(const MqlTradeRequest &request,MqlTradeCheckResult &result) {tradeCalls++;return false;}
bool RejectSend(const MqlTradeRequest &request,MqlTradeResult &result) {tradeCalls++;return false;}
#define OrderCheck RejectCheck
#define OrderSend RejectSend
#define OnInit ProbeInit
#define OnDeinit ProbeDeinit
#define OnTimer ProbeTimer
#define OnTick ProbeTick
#define OnChartEvent ProbeEvent
#define OnTradeTransaction ProbeTransaction
#include "肖鸣兴-MT5.mq5"
#undef OnInit
#undef OnTimer
#undef OnDeinit

int report=INVALID_HANDLE;
int failures=0;

void Check(const string label,const bool ok)
{
   string line=(ok ? "PASS " : "FAIL ")+label;
   Print(line);
   FileWrite(report,line);
   FileFlush(report);
   if(!ok) failures++;
}

bool HasButton(const string id)
{
   for(int i=0;i<uiUsed;i++) if(uiHits[i].id==id) return true;
   return false;
}

bool Click(const string id)
{
   for(int i=uiUsed-1;i>=0;i--)
   {
      if(uiHits[i].id!=id) continue;
      int x=face.Left()+face.Px(uiHits[i].x+uiHits[i].w/2);
      int y=face.Top()+face.Px(uiHits[i].y+uiHits[i].h/2);
      if(UiTarget(x,y)!=id) return false;
      long px=x;
      double py=y;
      string down="1",up="0",owner=desk.prefix+"Panel";
      ProbeEvent(CHARTEVENT_MOUSE_MOVE,px,py,down);
      ProbeEvent(CHARTEVENT_MOUSE_MOVE,px,py,up);
      ProbeEvent(CHARTEVENT_OBJECT_CLICK,px,py,owner);
      return uiDisplayed && face.Visible();
   }
   return false;
}

void CheckPanel()
{
   ProbeTimer();
   Check("first frame",uiRunning && uiDisplayed && face.Visible() && desk.page==PAGE_STATS);
   Check("no account",!uiQuote.connected && StringLen(uiQuote.error)>0);
   if(!uiDisplayed) return;
   int height=face.Height();
   for(int i=1;i<=3;i++)
      Check("tab "+UiInt(i),Click("main."+UiInt(i)) && desk.page==i && face.Height()==height);
   Check("stats",Click("main.0") && desk.page==PAGE_STATS && face.Height()==height);

   practice.Reset(_Symbol,100,100.02,2,0.01,1,0,0,true);
   UiSwitchMode(true,false);
   UiCancel();
   Check("practice",UiRender() && uiQuote.simulation && uiQuote.connected && ArraySize(uiPos)==3);
   Check("market controls",Click("main.1") && HasButton("market.buy") && HasButton("market.sell"));
   Check("protection",UiEligible()==2 && HasButton("protect"));
   Check("confirmation",Click("market.buy") && desk.menu==MENU_CONFIRM && HasButton("execute"));
   UiCancel();
   UiRender();
   Check("limit",Click("pad.1") && desk.pad==PAD_LIMIT && HasButton("limit.send"));
   Check("plan",Click("pad.2") && desk.pad==PAD_PLAN && HasButton("plan.send"));
   Check("positions",Click("pad.3") && desk.pad==PAD_POSITIONS);
   Check("orders",Click("pad.4") && desk.pad==PAD_PENDING);
   UiSwitchMode(false,false);
   UiCancel();
   ProbeTimer();
   Check("disconnected",Click("pad.0") && !HasButton("market.buy") && !HasButton("protect"));
}

bool probeAllowed=false,ranTimer=false,oldMove=false,oldWheel=false;
int startup=INIT_FAILED;

int OnInit()
{
   // 测试仅可运行于仓库下专用的独立终端。
   string path=TerminalInfoString(TERMINAL_DATA_PATH);
   if(path!=TerminalInfoString(TERMINAL_PATH) || StringFind(path,"\\dist\\mt5-check-")<0 ||
      TerminalInfoInteger(TERMINAL_CONNECTED) || TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
      AccountInfoInteger(ACCOUNT_LOGIN)!=0) return INIT_FAILED;
   int marker=FileOpen("isolated.test",FILE_READ|FILE_TXT|FILE_UNICODE);
   if(marker==INVALID_HANDLE) return INIT_FAILED;
   string expected=FileReadString(marker);
   FileClose(marker);
   if(path!=expected) return INIT_FAILED;
   report=FileOpen("XmxProbe.log",FILE_WRITE|FILE_TXT|FILE_UNICODE);
   if(report==INVALID_HANDLE) return INIT_FAILED;
   probeAllowed=true;
   FileWrite(report,"MT5 "+IntegerToString(TerminalInfoInteger(TERMINAL_BUILD))+" "+_Symbol);
   Check("startup samples",AssistantChecks());
   TxQuote q={};
   ZeroMemory(q);
   Check("cleared quote rejected with reason",StringLen(TxQuoteError(q))>0);
   q.error="blocked";
   Check("retain rejection",TxQuoteError(q)=="blocked");
   TxQuote missing={};
   missing.connected=true; missing.login=1; missing.stamp=1;
   missing.symbol=_Symbol; missing.rawCurrency="USD";
   Check("missing server rejected",!TxFresh(missing,missing));
   missing.server="sample";
   Check("complete context",TxFresh(missing,missing));
   missing.rawCurrency=NULL;
   Check("missing currency rejected",!TxFresh(missing,missing));
   UiForms blank={};
   ZeroMemory(blank);
   Check("blank optional levels",UiOptional(blank.v[F_MSL])==0 && UiOptional(blank.v[F_LT])==0 &&
         UiOptional("0")<0 && UiOptional("bad")<0);
   oldMove=(bool)ChartGetInteger(0,CHART_EVENT_MOUSE_MOVE);
   oldWheel=(bool)ChartGetInteger(0,CHART_EVENT_MOUSE_WHEEL);
   ResetLastError();
   startup=ProbeInit();
   int err=GetLastError();
   Check("OnInit "+UiInt(startup)+" err "+UiInt(err),startup==INIT_SUCCEEDED);
   return startup;
}

void OnTimer()
{
   ranTimer=true;
   CheckPanel();
   ExpertRemove();
}

void OnDeinit(const int reason)
{
   if(!probeAllowed) return;
   string panelName=desk.prefix+"Panel";
   ProbeDeinit(reason);
   Check("timer",ranTimer);
   Check("teardown",!uiRunning && ObjectFind(0,panelName)<0 &&
         oldMove==(bool)ChartGetInteger(0,CHART_EVENT_MOUSE_MOVE) &&
         oldWheel==(bool)ChartGetInteger(0,CHART_EVENT_MOUSE_WHEEL));
   Check("no trade calls",tradeCalls==0);
   FileWrite(report,failures==0 ? "PASS ALL" : "FAILURES "+UiInt(failures));
   FileClose(report);
   TerminalClose(failures==0 ? 0 : 1);
}
