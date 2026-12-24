#ifndef XMT_SESSION_MQH
#define XMT_SESSION_MQH

#include "Clock.mqh"
#include "Trading.mqh"
#include "Stats.mqh"
#include "Practice.mqh"
#include "Indicators.mqh"

input group "账户统计"
input int InpServerUTC=0;        // 交易服务器相对 UTC 的整小时偏移

enum UiField
{
   F_LOT,F_MSL,F_MTP,F_LE,F_LQ,F_LS,F_LT,F_PE,F_PQ,F_PS,F_PT,F_BE,
   F_PERIOD,F_HEX,F_BID,F_ASK,F_TICK,F_VAL,F_STOPS,F_FREEZE,F_COUNT
};

struct UiPreferences
{
   int schema,theme,x,y,days;
   bool large,grid,volume,reverse,details,clock,practice;
   IndSettings ind;
};

struct UiForms
{
   string v[F_COUNT];
   int side;
   bool ready,plan,manualEntry;
};

struct UiState
{
   string prefix,badge,note,hover,previous;
   ulong noteEnd,lastRequest;
   bool bad,fold,detail,showBook,askMarket,askClose,askLimit,offline,seed;
   int page,pad,kind,ink,offset,edit,cursor;
   int cw,ch,screenH,chartX,chartY,probe;
   bool selectAll;
   double scale;
   UiOverlay menu;
   datetime utc;
};

struct UiAction
{
   UiJob job;
   TxPreview preview;
   TxQuote quote;
   TxOrder order;
   TxScope scope;
   int ticketPage;
   double amount;
   ulong stamp;
   string title;
};

string uiAmountFile="";
UiPreferences cfg;
UiForms form;
UiState desk;
UiAction uiAct;
TxQuote uiQuote;
TxPosition uiPos[],selection[];
TxOrder uiOrders[];
StStats uiStats;
UiPractice practice;
UiPalette pal;
UiBitmap face;
IndEngine uiLines;

void UiDefaults()
{
   cfg.theme=0; cfg.reverse=false; cfg.large=false; cfg.volume=false;
   cfg.grid=true; cfg.details=true; cfg.clock=InpShowClock;
}

string UiConfigPath()
{
   return "XmxDesk\\chart-"+UiInt(ChartID())+".bin";
}

void UiLoad()
{
   ZeroMemory(cfg);
   cfg.schema=300; cfg.x=-1; cfg.y=-1; cfg.days=7;
   UiDefaults();
   IndDefaults(cfg.ind);
   string file=UiConfigPath();
   if(!FileIsExist(file)) return;
   int handle=FileOpen(file,FILE_READ|FILE_BIN);
   if(handle==INVALID_HANDLE) return;
   UiPreferences saved={};
   bool valid=FileSize(handle)==sizeof(saved) && FileReadStruct(handle,saved)==sizeof(saved);
   FileClose(handle);
   if(!valid || saved.schema!=cfg.schema || saved.theme<0 || saved.theme>2 ||
      (saved.days!=1 && saved.days!=7 && saved.days!=30 && saved.days!=0)) return;
   for(int i=0;i<12;i++) if(!IndValidPeriod(saved.ind.period[i])) return;
   cfg=saved;
   if(!InpShowClock) cfg.clock=false;
}

void UiSave()
{
   int h=FileOpen(UiConfigPath(),FILE_WRITE|FILE_BIN);
   if(h==INVALID_HANDLE)
   {
      Print("交易助手无法保存图表偏好，错误 ",GetLastError());
      return;
   }
   if(FileWriteStruct(h,cfg)!=sizeof(cfg)) Print("交易助手偏好写入不完整");
   FileClose(h);
}

void UiNote(const string label,const bool error=false)
{
   desk.note=label; desk.bad=error; desk.noteEnd=GetTickCount64()+(error ? 6500 : 4000);
}

void UiCancel()
{
   ZeroMemory(uiAct);
   ArrayFree(selection);
   desk.menu=MENU_NONE;
}

void UiResetForms()
{
   ZeroMemory(form);
   form.side=1;
   uiAmountFile="";
   form.v[F_BE]="1.00";
   desk.askMarket=true; desk.askLimit=true; desk.askClose=true;
   desk.edit=-1; desk.probe=-1; desk.offset=0; desk.detail=false; desk.showBook=false;
   UiCancel();
}

string UiPrice(const double price)
{
   return price>0 && MathIsValidNumber(price) ? DoubleToString(price,uiQuote.digits) : "—";
}

string UiLots(const double volume)
{
   return DoubleToString(volume,(int)MathMax(2,uiQuote.lotDigits));
}

double UiOptional(const string s)
{
   if(StringLen(s)==0) return 0;
   double d=UiNumber(s);
   return d>0 ? d : -1;
}

double UiAmount()
{
   string s=form.v[F_BE];
   int dot=StringFind(s,".");
   if(dot>=0 && StringLen(s)-dot>3) return -1;
   double d=UiNumber(s);
   return d>=0 && d<1.0e10 ? d : -1;
}

double UiDistance()
{
   double span=ChartGetDouble(0,CHART_PRICE_MAX,0)-ChartGetDouble(0,CHART_PRICE_MIN,0);
   double minGap=MathMax((uiQuote.stops+1)*uiQuote.point,3*uiQuote.tickSize);
   double normal=(span>0 && span<uiQuote.bid ? span/10 : uiQuote.bid*0.001);
   return TxPrice(uiQuote,MathMax(minGap,MathMin(normal,uiQuote.bid*0.1)))+uiQuote.tickSize;
}

void UiLimitSide(const int side,const bool keepPrice)
{
   form.side=side;
   if(!keepPrice)
   {
      form.v[F_LE]=UiPrice(TxPrice(uiQuote,(side>0 ? uiQuote.bid : uiQuote.ask)-side*UiDistance()));
      form.manualEntry=false;
   }
}

UiLevels UiPlan()
{
   UiLevels p;
   p.entry=UiNumber(form.v[F_PE]); p.sl=UiNumber(form.v[F_PS]); p.tp=UiNumber(form.v[F_PT]);
   return p;
}

void UiSetPlan(const UiLevels &p)
{
   form.v[F_PE]=UiPrice(TxPrice(uiQuote,p.entry));
   form.v[F_PS]=UiPrice(TxPrice(uiQuote,p.sl));
   form.v[F_PT]=UiPrice(TxPrice(uiQuote,p.tp));
   form.plan=true;
}

void UiNewPlan(const int side=1)
{
   if(!uiQuote.connected || uiQuote.tickSize<=0) return;
   double gap=UiDistance();
   UiLevels v;
   v.entry=(side>0 ? uiQuote.bid : uiQuote.ask)-side*gap;
   v.sl=v.entry-side*gap;
   v.tp=v.entry+side*gap*2;
   UiSetPlan(v);
}

void UiSeedForms()
{
   if(form.ready || !uiQuote.connected || uiQuote.tickSize<=0 || uiQuote.lotStep<=0) return;
   form.v[F_LOT]=UiLots(TxLots(uiQuote,UiDefaultLots(_Symbol)));
   form.v[F_LQ]=UiLots(TxLots(uiQuote,0.10)); form.v[F_PQ]=form.v[F_LQ];
   UiLimitSide(1,false);
   UiNewPlan();
   form.ready=true;
}

bool UiMarketPreview(const int side,TxPreview &v)
{
   return TxMarket(uiQuote,side,UiNumber(form.v[F_LOT]),UiOptional(form.v[F_MSL]),UiOptional(form.v[F_MTP]),v);
}

bool UiLimitPreview(const bool plan,TxPreview &v)
{
   if(!plan)
      return TxLimit(uiQuote,form.side,UiNumber(form.v[F_LQ]),UiNumber(form.v[F_LE]),
                     UiOptional(form.v[F_LS]),UiOptional(form.v[F_LT]),v);
   UiLevels p=UiPlan();
   if(!form.plan || UiSide(p)==0)
   {
      ZeroMemory(v);
      v.error="止盈和止损需位于入场价两侧";
      return false;
   }
   return TxLimit(uiQuote,UiSide(p),UiNumber(form.v[F_PQ]),p.entry,p.sl,p.tp,v);
}

int UiTotals(const TxScope scope,double &lots,double &profit)
{
   int count=0; lots=0; profit=0;
   for(int i=0;i<ArraySize(uiPos);i++)
   {
      if(uiPos[i].symbol!=_Symbol || !TxMatch(uiPos[i],scope)) continue;
      lots+=uiPos[i].lots; profit+=uiPos[i].profit; count++;
   }
   return count;
}

int UiEligible()
{
   int count=0;
   for(int i=0;i<ArraySize(uiPos);i++)
      if(uiPos[i].symbol==_Symbol && uiPos[i].be>0) count++;
   return count;
}

void UiRepriceBE()
{
   double amount=UiAmount();
   for(int i=0;i<ArraySize(uiPos);i++) TxProtect(uiQuote,uiPos[i],amount);
}

struct UiBeValue
{
   long cents;
};

// 键包括原始币种和完整品种，文件名不写入账户号、服务器名或品种中的路径字符。
string UiBePath()
{
   if(!uiQuote.connected || uiQuote.symbol!=_Symbol || cfg.practice!=uiQuote.simulation) return "";
   string scope=UiInt(uiQuote.login)+"|"+uiQuote.server+"|"+uiQuote.rawCurrency+"|"+uiQuote.symbol;
   if(cfg.practice) scope+="|演练|"+UiInt(AccountInfoInteger(ACCOUNT_LOGIN))+"|"+AccountInfoString(ACCOUNT_SERVER);
   ulong id=5381;
   for(int i=0;i<StringLen(scope);i++) id=id*131+(ulong)StringGetCharacter(scope,i);
   return "XmxDesk\\be-"+UiTicket(id)+".bin";
}

void UiLoadAmount()
{
   string file=UiBePath();
   if(file=="" || file==uiAmountFile) return;
   uiAmountFile=file;
   UiBeValue v;
   v.cents=100;
   if(FileIsExist(file))
   {
      int h=FileOpen(file,FILE_READ|FILE_BIN);
      if(h!=INVALID_HANDLE)
      {
         if(FileSize(h)!=sizeof(v) || FileReadStruct(h,v)!=sizeof(v) ||
            v.cents<0 || v.cents>=1000000000000) v.cents=100;
         FileClose(h);
      }
   }
   form.v[F_BE]=DoubleToString(v.cents/100.0,2);
   UiRepriceBE();
}

void UiKeepAmount()
{
   double d=UiAmount();
   if(d<0 || uiAmountFile=="" || UiBePath()!=uiAmountFile) return;
   if(!cfg.practice && !TxIdentity(uiQuote)) return;
   UiBeValue value;
   value.cents=(long)MathRound(d*100);
   form.v[F_BE]=DoubleToString(d,2);
   int h=FileOpen(uiAmountFile,FILE_BIN|FILE_WRITE);
   if(h==INVALID_HANDLE) {UiNote("保本金额仅在本次生效",true);return;}
   if(FileWriteStruct(h,value)!=sizeof(value)) UiNote("保本金额仅在本次生效",true);
   FileClose(h);
}

void UiRefresh(const datetime utc,const bool withStats=true)
{
   desk.utc=utc;
   long prior=uiQuote.login;
   string server=uiQuote.server;
   if(cfg.practice)
   {
      practice.Read(uiQuote,uiPos,uiOrders,UiAmount(),desk.offline);
      desk.badge=desk.offline ? "断线" : "演练";
      if(withStats && !desk.offline)
      {
         double lots=0,total=0;
         UiTotals(TX_ALL,lots,total);
         if(!practice.Refresh(uiStats,utc,cfg.days,total)) UiNote("演练记录暂不可用",true);
      }
   }
   else
   {
      TxRead(uiQuote,uiPos,uiOrders,UiAmount());
      if(prior!=0 && (prior!=uiQuote.login || server!=uiQuote.server))
      {
         UiResetForms();
         uiStats.Close();
         UiNote("账户已切换，已取消待确认的操作",true);
      }
      desk.badge=(!uiQuote.connected ? "断线" :
         AccountInfoInteger(ACCOUNT_TRADE_MODE)==ACCOUNT_TRADE_MODE_REAL ? "实盘" : "模拟");
      if(withStats) uiStats.Refresh(utc,cfg.days,InpServerUTC);
   }
   if(desk.menu==MENU_CONFIRM && (!uiQuote.connected || GetTickCount64()-uiAct.stamp>=30000 ||
      uiAct.quote.symbol!=_Symbol || uiAct.quote.simulation!=cfg.practice))
   {
      UiCancel(); UiNote("确认已失效，请重新核对",true);
   }
   UiLoadAmount();
   UiSeedForms();
}

void UiAppearance()
{
   UiTheme(cfg.theme,cfg.reverse,pal);
   if(!uiLines.Apply(cfg.theme,cfg.reverse,cfg.grid,cfg.volume))
      UiNote("本图表外观未全部应用",true);
   uiLines.Draw(cfg.ind,cfg.theme,true);
}

bool UiPlanning()
{
   return desk.page==PAGE_TRADE && desk.pad==PAD_PLAN && form.plan && !desk.showBook && !desk.fold &&
          desk.menu==MENU_NONE && uiQuote.connected;
}

#endif
