#ifndef XMT_PANEL_MQH
#define XMT_PANEL_MQH

#include "Actions.mqh"
#include "Preferences.mqh"
#include "Overview.mqh"
#include "Planner.mqh"

bool uiEvents=false,uiOldMove=false,uiOldWheel=false;
bool uiScroll=true,uiScrollHeld=false;
bool uiNav=true,uiNavHeld=false;
bool uiDown=false,uiMoved=false,uiRunning=false,uiRefreshPending=false;
int uiDownX=0,uiDownY=0,uiOriginX=0,uiOriginY=0;
string uiPressed="";
ulong uiPressedAt=0,uiLastHeader=0,uiFrame=0;
bool uiResume=false;
string uiResumeSymbol="",uiResumeServer="";
long uiResumeAccount=0;
int uiResumePage=0,uiResumePad=0,uiResumeKind=0;

bool uiDisplayed=false,uiIgnoreHeld=false,uiResumeOffline=false,uiResumePractice=false;
string uiClickKey="",uiClickOwner="",uiPressOwner="";
int uiClickX=0,uiClickY=0,uiSafeX=0,uiSafeY=0;
ulong uiReleasedAt=0;

void UiRestrict(int &x,int &y,const int w,const int h)
{
   x=UiClamp(x,w,desk.cw);
   y=UiClamp(y,h,desk.screenH);
   if(x<uiSafeX && y<uiSafeY)
   {
      bool beside=uiSafeX+w<=desk.cw;
      if(beside && (uiSafeY+h>desk.screenH || uiSafeX-x<uiSafeY-y)) x=uiSafeX;
      else y=uiSafeY;
   }
}

void UiLayout()
{
   desk.cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
   desk.ch=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
   desk.screenH=desk.ch;
   int windows=(int)ChartGetInteger(0,CHART_WINDOWS_TOTAL);
   for(int i=1;i<windows;i++) desk.screenH+=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,i);
   double dpi=ChartDpiScale();
   bool nativeBox=ChartGetInteger(0,CHART_SHOW_ONE_CLICK)!=0;
   uiSafeX=nativeBox ? (int)MathCeil(246*dpi) : 0;
   uiSafeY=nativeBox ? (int)MathCeil(108*dpi) : 0;
   double below=MathMin((desk.cw-6.0)/UI_W,(desk.screenH-uiSafeY-6.0)/UI_H);
   double beside=MathMin((desk.cw-uiSafeX-6.0)/UI_W,(desk.screenH-6.0)/UI_H);
   // 四页使用相同的比例。窄窗留出可抓取的价格手柄和图上确认区。
   desk.scale=MathMin(dpi*(cfg.large ? 1.14 : 1.0),MathMax(below,beside));
   desk.scale=MathMin(desk.scale,(desk.cw-10.0)/448);
   if(desk.scale<0.43) {desk.scale=0;return;}
   int x=cfg.x,y=cfg.y;
   int w=(int)MathRound(UI_W*desk.scale),fullHeight=(int)MathRound(UI_H*desk.scale);
   int h=desk.fold ? (int)MathRound(UI_HEAD*desk.scale) : fullHeight;
   if(x<0 || y<0)
   {
      x=(int)MathRound(12*desk.scale);
      y=(int)MathMax(uiSafeY,MathRound(33*desk.scale));
      // 首次放置时为 MT5 左下角标志留出空间，避免遮住 M1。拖动后沿用保存的位置。
      int corner=(int)MathCeil(44*dpi);
      if(y+fullHeight>desk.screenH-corner && corner+w<=desk.cw) x=corner;
   }
   UiRestrict(x,y,w,h);
   if(UiPlanning() && MathMax(x,desk.cw-x-w)<(int)MathRound(115*desk.scale))
   {
      x=x<(desk.cw-w)/2 ? 0 : desk.cw-w;
      UiRestrict(x,y,w,h);
   }
   desk.chartX=x; desk.chartY=y;
}

void UiTool(const string key,const int x,const int style)
{
   int y=19;
   color ink=desk.hover==key ? pal.text : pal.muted;
   if(desk.hover==key) face.Rect(x-13,5,26,28,pal.hover,255,4);
   if(style==0)
   {
      face.Rect(x-8,y-7,10,10,pal.accent,255,5);
      face.Rect(x-2,y-2,10,10,pal.up,255,5);
      face.Rect(x-9,y+2,7,7,pal.down,255,4);
   }
   else if(style==1)
   {
      for(int i=0;i<3;i++)
      {
         int row=y-6+i*6,knob=i==1 ? x+3 : x-4;
         face.Line(x-8,row,x+8,row,ink,1);
         face.Rect(knob-2,row-2,5,5,ink,255,3);
      }
   }
   else
   {
      face.Line(x-7,y,x+7,y,ink,2);
      if(desk.fold) face.Line(x,y-7,x,y+7,ink,2);
   }
   UiRegister(key,x-13,4,26,30);
}

void UiHeader()
{
   face.Rect(1,1,UI_W-2,UI_HEAD-1,pal.head);
   UiRegister("grip",1,1,UI_W-2,UI_HEAD-1);
   UiText("肖鸣兴 · 交易助手",12,2,127,34,pal.text,14,UI_LEFT,true);
   color tint=desk.badge=="实盘" ? (cfg.theme==1 ? C'188,65,18' : C'255,187,92') :
              desk.badge=="断线" ? pal.muted : pal.accent;
   face.Rect(143,9,39,20,UiMix(pal.head,tint,0.16),255,4);
   UiText(desk.badge,144,9,37,20,tint,11,UI_CENTER,true);
   if(desk.fold)
   {
      double lots=0,value=0;
      bool valid=false;
      if(desk.page==PAGE_STATS)
      {
         value=uiStats.view.floating; valid=uiStats.view.float_ok && !desk.offline;
      }
      else {UiTotals(TX_ALL,lots,value);valid=uiQuote.connected;}
      UiText(valid ? UiCash(value) : "—",186,1,94,36,valid ? UiTone(value) : pal.muted,13,UI_RIGHT,true);
   }
   else if(desk.menu==MENU_NONE)
   {
      UiTool("cycle",234,0);
      UiTool("settings",266,1);
   }
   UiTool("fold",298,2);
}

void UiMainTabs()
{
   const string titles[4]={"统计","交易","指标","快捷平仓"};
   const int edges[5]={8,76,144,212,312};
   UiRule(74,1,318);
   for(int i=0;i<4;i++)
   {
      int x=edges[i],w=edges[i+1]-x;
      bool active=i==desk.page;
      string id="main."+UiInt(i);
      if(desk.hover==id && !active) face.Rect(x,42,w,29,pal.head,255,3);
      if(active) face.Rect(x+8,73,w-16,2,pal.accent);
      UiText(titles[i],x,38,w,36,active ? pal.accent : pal.muted,14,UI_CENTER,active);
      UiRegister(id,x,38,w,37);
   }
}

void UiFooter()
{
   const int common[7]={0,4,8,10,11,14,18};
   UiRule(UI_FOOT,1,318);
   bool other=true;
   for(int i=0;i<7;i++)
   {
      ENUM_TIMEFRAMES tf=UiPeriod(common[i]);
      if(tf==_Period) other=false;
      UiButton("tf."+UiInt(common[i]),UiPeriodName(tf),7+i*38,527,37,28,
               _Period==tf ? BTN_ON : BTN_PLAIN,12);
   }
   UiButton("periods",other ? UiPeriodName(_Period) : "···",274,527,39,28,other ? BTN_ON : BTN_NORMAL,12);
}

void UiPeriodsPage()
{
   UiScreenTitle("图表周期","返回");
   UiText(_Symbol,14,93,207,33,pal.text,15,UI_LEFT,true);
   UiText(UiPeriodName(_Period),223,93,82,33,pal.accent,15,UI_RIGHT,true);
   for(int i=0;i<21;i++)
   {
      int x=12+(i%3)*101,y=141+(i/3)*57;
      ENUM_TIMEFRAMES tf=UiPeriod(i);
      UiButton("tf."+UiInt(i),UiPeriodName(tf),x,y,94,44,tf==_Period ? BTN_ON : BTN_NORMAL,15);
   }
}

// 只在指针位于助手上方或拖动时接管鼠标滚动，离开即恢复进入前的值。
void UiCapture(const bool above)
{
   if(above && !uiScrollHeld)
   {
      uiScroll=(bool)ChartGetInteger(0,CHART_MOUSE_SCROLL);
      uiScrollHeld=!uiScroll || ChartSetInteger(0,CHART_MOUSE_SCROLL,false);
   }
   if(!above && uiScrollHeld)
   {
      if(uiScroll && !ChartGetInteger(0,CHART_MOUSE_SCROLL))
         ChartSetInteger(0,CHART_MOUSE_SCROLL,uiScroll);
      uiScrollHeld=false;
   }
   bool needNav=above || desk.edit>=0;
   if(needNav && !uiNavHeld)
   {
      uiNav=(bool)ChartGetInteger(0,CHART_QUICK_NAVIGATION);
      uiNavHeld=!uiNav || ChartSetInteger(0,CHART_QUICK_NAVIGATION,false);
   }
   if(!needNav && uiNavHeld)
   {
      if(uiNav && !ChartGetInteger(0,CHART_QUICK_NAVIGATION))
         ChartSetInteger(0,CHART_QUICK_NAVIGATION,uiNav);
      uiNavHeld=false;
   }
}

bool UiNoDisplay(const bool small=false)
{
   uiUsed=0; uiDisplayed=false; map.active=false;
   uiClickKey=""; uiPressed="";
   if(uiDown) uiIgnoreHeld=true;
   uiDown=false; uiDragLine=-1;
   UiFinishEdit(true);
   UiCapture(false);
   UiCancel();
   if(small) {face.Drop(); UiEndGuide();}
   return small;
}

bool UiRender()
{
   uiDisplayed=false;
   if(!uiRunning) return false;
   UiLayout();
   if(desk.cw<1 || desk.screenH<1 || desk.scale<=0) return UiNoDisplay(true);
   int height=desk.fold ? UI_HEAD : UI_H;
   if(!face.Start(desk.prefix+"Panel",UI_W,height,desk.scale,pal.bg)) return UiNoDisplay();
   uiUsed=0;
   face.Box(0,0,UI_W,height,pal.bg,pal.border,2);
   UiHeader();
   if(!desk.fold)
   {
      if(desk.menu==MENU_SETTINGS) UiPreferencesPage();
      else if(desk.menu==MENU_SAMPLE) UiSamplePage();
      else if(desk.menu==MENU_INK) UiInkPage();
      else if(desk.menu==MENU_PERIODS) UiPeriodsPage();
      else if(desk.menu==MENU_CONFIRM) UiActionDetail();
      else
      {
         UiMainTabs();
         if(desk.page==PAGE_STATS) UiOverview();
         if(desk.page==PAGE_TRADE) UiTradePage();
         if(desk.page==PAGE_INDICATORS) UiIndicatorPage();
         if(desk.page==PAGE_EXIT) UiQuickPage();
         UiFooter();
      }
      UiMessage();
   }
   UiDrawGuide();
   if(!face.Show(desk.chartX,desk.chartY)) return UiNoDisplay();
   uiDisplayed=true;
   uiFrame=GetTickCount64();
   ChartRedraw(0);
   return true;
}

void UiClockUpdate()
{
   datetime now=TimeTradeServer();
   if(now<=0) now=desk.utc+InpServerUTC*3600;
   RefreshClock(desk.prefix,cfg.clock,desk.offline,now,pal,desk.cw,desk.ch);
}

void UiChangePeriod(const int index)
{
   ENUM_TIMEFRAMES tf=UiPeriod(index);
   UiCancel();
   if(tf==PERIOD_CURRENT || tf==_Period) return;
   if(!ChartSetSymbolPeriod(0,_Symbol,tf)) UiNote("图表周期切换失败",true);
}

void UiScrollList(const int direction)
{
   if(desk.menu!=MENU_NONE || desk.fold) return;
   if(desk.page==PAGE_STATS && desk.detail && uiDeal<0)
   {
      desk.offset+=direction*UI_ROWS;
      UiPageStart(ArraySize(uiStats.rows),UI_ROWS);
   }
   if(desk.page==PAGE_TRADE && (desk.pad==PAD_POSITIONS || desk.pad==PAD_PENDING || desk.showBook))
   {
      desk.offset+=direction*UI_TICKETS;
      UiPageStart(desk.pad==PAD_POSITIONS ? ArraySize(uiPos) : ArraySize(uiOrders),UI_TICKETS);
   }
}

void UiStatsClick(const string key)
{
   if(UiStarts(key,"range."))
   {
      cfg.days=UiArg(key);
      desk.probe=-1; desk.offset=0; uiDeal=-1;
      UiRefresh(desk.utc);
      UiSave();
   }
   else if(key=="deals" || key=="summary")
   {
      desk.detail=key=="deals"; desk.probe=-1; desk.offset=0; uiDeal=-1;
   }
   else if(key=="dealBack") uiDeal=-1;
   else if(UiStarts(key,"deal."))
   {
      int n=ArraySize(uiStats.rows);
      for(int i=desk.offset;i<desk.offset+UI_ROWS && i<n;i++)
      {
         int j=n-1-i;
         if("deal."+UiTicket(uiStats.rows[j].ticket)==key) {uiDeal=j;break;}
      }
   }
}

void UiPadClick(const string key)
{
   if(key=="inlinePending" || key=="inlineBack")
   {
      desk.showBook=key=="inlinePending"; desk.offset=0;return;
   }
   if(UiStarts(key,"pad.") || key=="showBE")
   {
      desk.showBook=false;
      desk.pad=key=="showBE" ? (int)PAD_POSITIONS : UiArg(key);
      desk.offset=0;
      return;
   }
   if(key=="ask.market") desk.askMarket=!desk.askMarket;
   else if(key=="ask.limit") desk.askLimit=!desk.askLimit;
   else if(key=="ask.close") desk.askClose=!desk.askClose;
   else if(key=="more" || key=="less")
   {
      double value=UiNumber(form.v[F_LOT]);
      if(value<0) value=uiQuote.minLot;
      form.v[F_LOT]=UiLots(TxLots(uiQuote,value+(key=="more" ? 1 : -1)*uiQuote.lotStep));
   }
   else if(UiStarts(key,"lot.")) form.v[F_LOT]=UiLots(UiPreset(UiArg(key)));
   else if(key=="side.buy" || key=="side.sell")
      UiLimitSide(key=="side.buy" ? 1 : -1,form.manualEntry);
   else if(key=="plan.new") UiNewPlan();
   else if(key=="flip" && uiQuote.connected)
   {
      UiLevels p=UiPlan();
      double sum=uiQuote.ask+uiQuote.bid;
      p.entry=sum-p.entry; p.sl=sum-p.sl; p.tp=sum-p.tp;
      if(MathMin(p.entry,MathMin(p.sl,p.tp))>0) UiSetPlan(p);
      else UiNote("反向后的价位无效，请重画",true);
   }
   else if(key=="onChart")
   {
      TxPreview p;
      if(!UiLimitPreview(false,p) || p.sl<=0 || p.tp<=0) {UiNote("请先填写有效止损止盈",true);return;}
      UiLevels value;
      value.entry=p.entry; value.sl=p.sl; value.tp=p.tp;
      UiSetPlan(value);
      form.v[F_PQ]=form.v[F_LQ]; desk.pad=PAD_PLAN;
   }
   else UiRequest(key);
}

void DeskClick(const string key)
{
   desk.note="";
   if(key=="" || key=="dismiss") return;
   if(key=="fold" || key=="grip")
   {
      if(key=="grip" && (uiLastHeader==0 || GetTickCount64()-uiLastHeader>390))
      {
         uiLastHeader=GetTickCount64();return;
      }
      uiLastHeader=0;
      UiCancel();
      desk.fold=!desk.fold;
      return;
   }
   if(desk.fold) return;
   if(key=="back")
   {
      if(desk.menu==MENU_SAMPLE) desk.menu=MENU_SETTINGS;
      else UiCancel();
      return;
   }
   if(desk.menu==MENU_CONFIRM)
   {
      if(key=="execute") UiRequest(key);
      else if(key=="tickets.prev" && uiAct.ticketPage>0) uiAct.ticketPage--;
      else if(key=="tickets.next" && (uiAct.ticketPage+1)*4<ArraySize(selection)) uiAct.ticketPage++;
      return;
   }
   if(UiStarts(key,"edit.")) {UiStartEdit(UiArg(key));return;}
   if(desk.menu==MENU_SETTINGS) {UiSettingsClick(key);UiClockUpdate();return;}
   if(desk.menu==MENU_INK) {UiInkClick(key);return;}
   if(desk.menu==MENU_SAMPLE)
   {
      if(key=="seed") desk.seed=!desk.seed;
      if(key=="sampleApply" && UiApplySample()) {UiSwitchMode(true,false);UiClockUpdate();}
      return;
   }
   if(UiStarts(key,"tf.")) {UiChangePeriod(UiArg(key));return;}
   if(desk.menu!=MENU_NONE) return;
   if(key=="cycle") {cfg.theme=(cfg.theme+1)%3;UiAppearance();UiSave();UiClockUpdate();return;}
   if(key=="settings") {desk.menu=MENU_SETTINGS;return;}
   if(key=="periods") {desk.menu=MENU_PERIODS;return;}
   if(key=="prev" || key=="next") {UiScrollList(key=="prev" ? -1 : 1);return;}
   if(UiStarts(key,"main."))
   {
      desk.showBook=false;
      desk.page=UiArg(key); desk.offset=0; desk.probe=-1; uiDeal=-1; desk.detail=false;
      return;
   }
   if(desk.page==PAGE_STATS) UiStatsClick(key);
   else if(desk.page==PAGE_INDICATORS) UiIndicatorsClick(key);
   else UiPadClick(key);
}

void UiEndDrag()
{
   if(uiMoved && uiPressed=="grip") UiSave();
   uiDown=false; uiPressed=""; uiMoved=false; uiDragLine=-1;
}

string UiTarget(const int x,const int y)
{
   if(!uiDisplayed || (x<uiSafeX && y<uiSafeY)) return "";
   if(face.Inside(x,y))
      return UiHitTest(face.Logical(x-face.Left()),face.Logical(y-face.Top()));
   return UiPlanHit(x,y);
}

void UiAbortGesture()
{
   if(uiDown) uiIgnoreHeld=true;
   uiClickKey=""; uiPressOwner="";
   UiEndDrag();
   UiCapture(false);
}

bool UiNeedsOwner(const string key)
{
   return key=="execute" || key=="protect" || key=="limit.send" || key=="plan.send" ||
          key=="market.buy" || key=="market.sell" || UiStarts(key,"batch.") ||
          UiStarts(key,"close.") || UiStarts(key,"cancel.") || UiStarts(key,"ask.") ||
          key=="set.practice";
}

bool UiHitVisible(const string owner)
{
   if(!uiDisplayed || !face.Visible()) return false;
   if(owner==desk.prefix+"Panel") return true;
   return owner==desk.prefix+"Plan" && map.active && guide.Visible();
}

void UiAcceptClick(const int x,const int y,const string owner)
{
   string key=uiClickKey;
   uiClickKey="";
   if(key=="" || owner!=uiClickOwner || !UiHitVisible(owner) ||
      GetTickCount64()-uiReleasedAt>700 || MathAbs(uiClickX-x)>3 || MathAbs(uiClickY-y)>3 ||
      UiTarget(x,y)!=key) return;
   DeskClick(key);
   UiRender();
}

void UiMouse(const int x,const int y,const bool down)
{
   if(uiIgnoreHeld)
   {
      if(!down) uiIgnoreHeld=false;
      return;
   }
   if(uiClickKey!="")
   {
      if(!down && GetTickCount64()-uiReleasedAt<700) return;
      uiClickKey="";
   }
   string key=UiTarget(x,y);
   bool inside=uiDisplayed && (face.Inside(x,y) || key!="");
   UiCapture(inside || (uiDown && uiPressed!=""));
   if(down && !uiDown)
   {
      uiDown=true; uiMoved=false; uiDownX=x; uiDownY=y;
      uiPressOwner=desk.prefix+(face.Inside(x,y) ? "Panel" : "Plan");
      if(key!="" && !UiHitVisible(uiPressOwner)) {UiAbortGesture();return;}
      uiPressedAt=GetTickCount64(); uiPressed=key;
      uiOriginX=desk.chartX; uiOriginY=desk.chartY;
      if(desk.edit>=0) {UiFinishEdit();UiRender();}
      if(UiStarts(key,"drag.")) UiStartGuide(UiArg(key),y);
      return;
   }
   if(uiDown)
   {
      if(MathAbs(x-uiDownX)>3 || MathAbs(y-uiDownY)>3) uiMoved=true;
      if(uiMoved && uiPressed=="grip")
      {
         cfg.x=uiOriginX+x-uiDownX;
         cfg.y=uiOriginY+y-uiDownY;
         UiRestrict(cfg.x,cfg.y,face.Width(),face.Height());
         desk.chartX=cfg.x; desk.chartY=cfg.y;
         if(!face.Move(cfg.x,cfg.y)) {UiNoDisplay();UiCapture(false);return;}
         if(map.active) UiDrawGuide();
         ChartRedraw(0);
      }
      else if(uiDragLine>=0 && (uiMoved || y!=uiDownY))
      {
         UiMoveGuide(y);
         UiRender();
      }
   }
   if(!down && uiDown)
   {
      bool click=!uiMoved && uiDragLine<0 && uiPressed!="" && uiPressed==key &&
                 GetTickCount64()-uiPressedAt<3500 && UiHitVisible(uiPressOwner);
      UiEndDrag();
      UiCapture(inside);
      desk.hover="";
      if(click && UiNeedsOwner(key))
      {
         uiClickKey=key; uiClickX=x; uiClickY=y; uiClickOwner=uiPressOwner;
         uiReleasedAt=GetTickCount64();
         return;
      }
      if(click) DeskClick(key);
      if(inside || click) UiRender();
      return;
   }
   if(down) return;
   int probe=(key=="curve" ? UiNearest(face.Logical(x-face.Left())) : -1);
   if(key==desk.hover && probe==desk.probe) return;
   desk.hover=key; desk.probe=probe;
   UiRender();
}

void UiKeyboard(const int key)
{
   if(uiDown || uiClickKey!="") UiAbortGesture();
   if(UiEditKey(key)) {UiRender();return;}
   if(key==27)
   {
      UiEndDrag();
      desk.note=""; desk.probe=-1;
      if(desk.menu!=MENU_NONE) UiCancel();
      else if(desk.showBook) {desk.showBook=false;desk.offset=0;}
      else if(uiDeal>=0) uiDeal=-1;
      else desk.detail=false;
      UiCapture(false); UiRender();
      return;
   }
   if(desk.hover=="curve" && desk.menu==MENU_NONE && !desk.fold && desk.page==PAGE_STATS)
   {
      int last=ArraySize(uiStats.points)-1;
      if(key==36) desk.probe=0;
      else if(key==35) desk.probe=last;
      else if(key==37) desk.probe=(int)MathMax(0,desk.probe-1);
      else if(key==39) desk.probe=(int)MathMin(last,desk.probe+1);
      else return;
      UiRender();
   }
   else if(UiStarts(desk.hover,"drag.") && UiPlanning() && (key==38 || key==40))
   {
      int line=UiArg(desk.hover);
      UiLevels p=UiPlan(),moved;
      double price=(line==0 ? p.entry : line==1 ? p.sl : p.tp)+(key==38 ? 1 : -1)*uiQuote.tickSize*
                   (TerminalInfoInteger(TERMINAL_KEYSTATE_SHIFT)<0 ? 10 : 1);
      UiDragLevel(p,line,price,uiQuote.bid,uiQuote.ask,moved);
      if(MathMin(moved.entry,MathMin(moved.sl,moved.tp))>0) UiSetPlan(moved);
      UiRender();
   }
}

void UiEvent(const int id,const long lparam,const double dparam,const string sparam)
{
   if(!uiRunning) return;
   if(id==CHARTEVENT_MOUSE_MOVE)
      UiMouse((int)lparam,(int)dparam,(StringToInteger(sparam)&1)!=0);
   else if(id==CHARTEVENT_KEYDOWN) UiKeyboard((int)lparam);
   else if(id==CHARTEVENT_MOUSE_WHEEL)
   {
      int x=(short)(lparam&0xFFFF),y=(short)((lparam>>16)&0xFFFF);
      if(face.Inside(x,y) && !uiDown && dparam!=0)
      {
         UiScrollList(dparam<0 ? 1 : -1);
         UiRender();
      }
   }
   else if(id==CHARTEVENT_CHART_CHANGE)
   {
      UiLayout();
      uiLines.Draw(cfg.ind,cfg.theme);
      UiClockUpdate();
      UiRender();
   }
   // MOVE 和 OBJECT_CLICK 的到达顺序因终端而异。交易按钮必须同时通过两种事件。
   else if(id==CHARTEVENT_OBJECT_CLICK)
   {
      if(uiDown)
      {
         if(sparam!=uiPressOwner) {UiAbortGesture();return;}
         UiMouse((int)lparam,(int)dparam,false);
      }
      UiAcceptClick((int)lparam,(int)dparam,sparam);
   }
   else if(id==CHARTEVENT_CLICK && uiDown && !UiNeedsOwner(uiPressed))
      UiMouse((int)lparam,(int)dparam,false);
}

void UiHeartbeat(const datetime utc)
{
   if(!uiRunning) return;
   if(uiDown && GetTickCount64()-uiPressedAt>15000) UiAbortGesture();
   if((uiDown && uiPressed!="") || uiClickKey!="")
   {
      if(!cfg.practice && !TxIdentity(uiQuote)) UiAbortGesture();
      else if(uiClickKey!="" && GetTickCount64()-uiReleasedAt>700) uiClickKey="";
      else return;
   }
   UiRefresh(utc);
   if(desk.edit<0) UiReleaseKeys();
   uiRefreshPending=false;
   uiLines.Draw(cfg.ind,cfg.theme);
   UiLayout();
   UiClockUpdate();
   UiRender();
}

void UiTick()
{
   if(!uiRunning || uiDown || uiClickKey!="" || GetTickCount64()-uiFrame<180) return;
   bool changed=uiLines.Draw(cfg.ind,cfg.theme);
   if(!cfg.practice && (uiRefreshPending || desk.page==PAGE_TRADE || desk.page==PAGE_EXIT))
   {
      UiRefresh(desk.utc,false);
      UiRender();
   }
   else if(changed) {uiFrame=GetTickCount64();ChartRedraw(0);}
}

bool UiOpen(const datetime utc)
{
   ZeroMemory(desk);
   desk.edit=-1; desk.probe=-1;
   uiDeal=-1; uiPlotCount=-1;
   uiClickKey=""; uiPressed=""; uiPressOwner=""; uiDisplayed=false; uiIgnoreHeld=false;
   uiDown=false; uiMoved=false; uiRunning=false; uiOldMove=false; uiOldWheel=false;
   uiRefreshPending=false; uiLastHeader=0;
   desk.prefix="XM3."+UiInt(ChartID())+"."+UiInt((long)(GetMicrosecondCount()%1000000))+".";
   if(!uiResume) UiLoad();
   else cfg.practice=uiResumePractice;
   bool same=uiResume && uiResumeSymbol==_Symbol && uiResumeAccount==AccountInfoInteger(ACCOUNT_LOGIN) &&
             uiResumeServer==AccountInfoString(ACCOUNT_SERVER);
   if(!same) {UiResetForms();practice.Clear();uiStats.Close();}
   else
   {
      desk.offline=cfg.practice && uiResumeOffline;
      desk.page=uiResumePage; desk.pad=uiResumePad; desk.kind=uiResumeKind;
      desk.askMarket=true; desk.askLimit=true; desk.askClose=true;
      UiCancel();
   }
   uiResume=false;
   ZeroMemory(uiQuote);
   if(!uiLines.Begin(desk.prefix)) return false;
   uiOldMove=(bool)ChartGetInteger(0,CHART_EVENT_MOUSE_MOVE);
   uiOldWheel=(bool)ChartGetInteger(0,CHART_EVENT_MOUSE_WHEEL);
   uiEvents=true;
   if(!uiOldMove && !ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,true)) return false;
   if(!uiOldWheel && !ChartSetInteger(0,CHART_EVENT_MOUSE_WHEEL,true)) return false;
   uiRunning=true;
   UiLayout();
   UiAppearance();
   UiRefresh(utc);
   UiClockUpdate();
   return UiRender();
}

void UiClose(const int reason)
{
   uiResume=reason==REASON_CHARTCHANGE && uiRunning;
   if(uiResume)
   {
      uiResumePractice=cfg.practice; uiResumeOffline=desk.offline;
      uiResumeSymbol=uiQuote.symbol; uiResumeAccount=AccountInfoInteger(ACCOUNT_LOGIN);
      uiResumeServer=AccountInfoString(ACCOUNT_SERVER);
      uiResumePage=desk.page; uiResumePad=desk.pad; uiResumeKind=desk.kind;
   }
   uiRunning=false; uiDisplayed=false; uiClickKey="";
   UiEndDrag(); UiFinishEdit(true); UiCapture(false);
   UiCancel();
   if(uiEvents)
   {
      if(!uiOldMove) ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,false);
      if(!uiOldWheel) ChartSetInteger(0,CHART_EVENT_MOUSE_WHEEL,false);
      uiEvents=false;
   }
   UiEndGuide(); face.Drop(); uiClock.Drop();
   uiLines.Stop();
   if(!uiResume || !cfg.practice) uiStats.Close();
   if(!uiResume) practice.Clear();
   ArrayFree(uiPos); ArrayFree(uiOrders);
   ChartRedraw(0);
}
#endif
