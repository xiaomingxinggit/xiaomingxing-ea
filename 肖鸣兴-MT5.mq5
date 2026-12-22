#property strict
#property version "2.11"
#property description "肖鸣兴 · 统计 | 全账户只读统计，按北京时间计日。"

#include "Stats.mqh"
#include "tests\stats_checks.mqh"
#include "Clock.mqh"

const color XU_BG     = C'13,25,42';
const color XU_EDGE   = C'39,59,80';
const color XU_TEXT   = C'236,243,251';
const color XU_DIM    = C'163,182,204';
const color XU_UP     = C'52,209,211';
const color XU_DOWN   = C'235,102,163';
const string XU_BLANK = "—";

struct XUView
{
   string context;
   string net;
   string exits;
   string score;
   string floating;
   color net_color;
   color float_color;
};

string XUAmount(const bool ok,const double value,color &ink)
{
   ink=XU_DIM;
   if(!ok || !MathIsValidNumber(value)) return XU_BLANK;
   if(value==0)
   {
      ink=XU_TEXT;
      return "0.00";
   }
   ink=value>0 ? XU_UP : XU_DOWN;
   string amount=DoubleToString(MathAbs(value),2);
   if(amount=="0.00") return value>0 ? "<+0.01" : ">-0.01";
   return (value>0 ? "+" : "-")+amount;
}

// 只消费本次快照，任一路读取失败都不会保留上次结果。
void XUFormat(const XSState &s,XUView &v)
{
   string date=StringLen(s.date)==10 ? StringSubstr(s.date,5,5) : XU_BLANK;
   string unit=StringLen(s.currency)>0 ? s.currency : XU_BLANK;
   v.context="北京 "+date+" · "+unit;
   v.net=XUAmount(s.day_ok,s.net,v.net_color);
   v.exits=s.day_ok ? IntegerToString(s.exits) : XU_BLANK;
   v.score=s.day_ok ? StringFormat("%d / %d",s.wins,s.losses) : XU_BLANK;
   v.floating=XUAmount(s.float_ok,s.floating,v.float_color);
}

const int XU_WIDTH=252, XU_HEIGHT=180;
struct XUArea
{
   int width, header, max_x, max_y, safe_x, safe_y;
};

struct XUDrag
{
   int x, y, dx, dy;
   bool down, active;
};

void XUBound(XUDrag &d,const XUArea &a,const int x,const int y)
{
   d.x=(int)MathMax(0,MathMin(x,a.max_x));
   d.y=(int)MathMax(0,MathMin(y,a.max_y));
   if(d.x<a.safe_x && d.y<a.safe_y)
   {
      if(a.safe_x<=a.max_x && a.safe_x-d.x<a.safe_y-d.y) d.x=a.safe_x;
      else d.y=a.safe_y;
   }
}

void XUTrack(XUDrag &d,const XUArea &a,const int x,const int y,const bool down)
{
   if(!down) d.active=false;
   else if(!d.down)
   {
      d.dx=x-d.x;
      d.dy=y-d.y;
      d.active=d.dx>=0 && d.dx<a.width && d.dy>=0 && d.dy<a.header;
   }
   else if(d.active) XUBound(d,a,x-d.dx,y-d.dy);
   d.down=down;
}

// 固定像素样本，不读取图表，也不改变滚动设置。
bool XUDragChecks()
{
   XUArea a={252,37,548,420,0,0};
   XUDrag d={12,108,0,0,false,false};

   // 在面板外、右边界或正文按下，再移入标题，都不应接管。
   XUTrack(d,a,5,20,true);
   XUTrack(d,a,100,118,true);
   if(d.active || d.x!=12 || d.y!=108) return false;
   XUTrack(d,a,100,118,false);
   XUTrack(d,a,264,120,true);
   if(d.active) return false;
   XUTrack(d,a,264,120,false);
   XUTrack(d,a,90,145,true);
   if(d.active) return false;
   XUTrack(d,a,90,145,false);

   // 包括标题最右下角。保持抓取偏移，松开后跟随动作必须停止。
   XUTrack(d,a,263,144,true);
   if(!d.active || d.x!=12 || d.y!=108) return false;
   XUTrack(d,a,411,236,true);
   if(d.x!=160 || d.y!=200) return false;
   XUTrack(d,a,411,236,false);
   XUTrack(d,a,630,100,false);
   if(d.active || d.down || d.x!=160 || d.y!=200) return false;

   // 标题左上角也能抓取。主图四边、缩窗和左上交易区均有约束。
   XUTrack(d,a,160,200,true);
   if(!d.active) return false;
   XUTrack(d,a,-10,-20,true);
   if(d.x!=0 || d.y!=0) return false;
   XUTrack(d,a,900,900,true);
   if(d.x!=548 || d.y!=420) return false;
   XUTrack(d,a,900,900,false);
   a.max_x=300;
   a.max_y=200;
   XUBound(d,a,d.x,d.y);
   if(d.x!=300 || d.y!=200) return false;
   a.safe_x=240;
   a.safe_y=108;
   XUBound(d,a,12,30);
   if(d.x!=12 || d.y!=108) return false;
   XUBound(d,a,268,0);
   return d.x==268 && d.y==0;
}

struct XUPart
{
   string id;
   int x, y;
};

string xu_prefix="", xu_clock="";
double xu_scale=0, xu_dpi=1;
bool xu_built=false, xu_placed=false;
XUArea xu_area={};
XUDrag xu_drag={};
XUPart xu_parts[14];
int xu_count=0;
bool xu_restore_move=false, xu_restore_scroll=false;
ulong xu_last_move=0;

int XUPx(const int units)
{
   return (int)MathRound(units*xu_scale);
}

// 只恢复本次拖动临时关闭的滚动。若图表本来不滚动，无需改设置。
void XUStop()
{
   xu_drag.active=false;
   if(xu_restore_scroll && ChartSetInteger(0,CHART_MOUSE_SCROLL,true))
      xu_restore_scroll=false;
}

void XUMove()
{
   for(int i=0;i<xu_count;i++)
   {
      ObjectSetInteger(0,xu_parts[i].id,OBJPROP_XDISTANCE,xu_drag.x+xu_parts[i].x);
      ObjectSetInteger(0,xu_parts[i].id,OBJPROP_YDISTANCE,xu_drag.y+xu_parts[i].y);
   }
}

void XUClear()
{
   XUStop();
   if(StringLen(xu_prefix)>0) ObjectsDeleteAll(0,xu_prefix,0);
   xu_count=0;
   xu_built=false;
}

// 在左上角保留原生交易区。过小的主图暂时隐藏整块，放大后恢复。
bool XULayout()
{
   int w=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS,0);
   int h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
   double dpi=MathMax(1.0,TerminalInfoInteger(TERMINAL_SCREEN_DPI)/96.0);
   int x=(int)MathRound(12*dpi);
   int y=(int)MathRound(108*dpi);
   double scale=MathMin(dpi,MathMin((w-2.0*x)/XU_WIDTH,(h-y-x)*1.0/XU_HEIGHT));
   if(xu_built && (scale!=xu_scale || dpi!=xu_dpi)) XUClear();
   if(scale<0.76*dpi) return false;
   xu_scale=scale;
   xu_dpi=dpi;
   int max_x=w-XUPx(XU_WIDTH);
   int max_y=h-XUPx(XU_HEIGHT);
   int safe_x=ChartGetInteger(0,CHART_SHOW_ONE_CLICK) ? (int)MathRound(246*dpi) : 0;
   if(xu_drag.active && (max_x!=xu_area.max_x || max_y!=xu_area.max_y || safe_x!=xu_area.safe_x))
      XUStop();
   xu_area.width=XUPx(XU_WIDTH);
   xu_area.header=XUPx(37);
   xu_area.max_x=max_x;
   xu_area.max_y=max_y;
   xu_area.safe_x=safe_x;
   xu_area.safe_y=y;
   int old_x=xu_drag.x, old_y=xu_drag.y;
   XUBound(xu_drag,xu_area,xu_placed ? old_x : x,xu_placed ? old_y : y);
   if(xu_built && (old_x!=xu_drag.x || old_y!=xu_drag.y)) XUMove();
   return true;
}

bool XUCreate(const string id,const ENUM_OBJECT kind,const int x,const int y)
{
   if(xu_count>=ArraySize(xu_parts) || !ObjectCreate(0,id,kind,0,0,0)) return false;
   xu_parts[xu_count].id=id;
   xu_parts[xu_count].x=XUPx(x);
   xu_parts[xu_count].y=XUPx(y);
   xu_count++;
   ObjectSetInteger(0,id,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,id,OBJPROP_XDISTANCE,xu_drag.x+XUPx(x));
   ObjectSetInteger(0,id,OBJPROP_YDISTANCE,xu_drag.y+XUPx(y));
   ObjectSetInteger(0,id,OBJPROP_BACK,false);
   ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,id,OBJPROP_SELECTED,false);
   ObjectSetInteger(0,id,OBJPROP_HIDDEN,true);
   ObjectSetString(0,id,OBJPROP_TOOLTIP,"\n");
   return true;
}

bool XUBox(const string key,const int x,const int y,const int w,const int h,
           const color fill,const color edge)
{
   string id=xu_prefix+key;
   if(!XUCreate(id,OBJ_RECTANGLE_LABEL,x,y)) return false;
   ObjectSetInteger(0,id,OBJPROP_XSIZE,XUPx(w));
   ObjectSetInteger(0,id,OBJPROP_YSIZE,XUPx(h));
   ObjectSetInteger(0,id,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,id,OBJPROP_COLOR,edge);
   ObjectSetInteger(0,id,OBJPROP_BGCOLOR,fill);
   return true;
}

bool XULabel(const string key,const int y,const bool right,
             const string text,const int size,const color ink)
{
   string id=xu_prefix+key;
   if(!xu_built)
   {
      if(!XUCreate(id,OBJ_LABEL,right ? XU_WIDTH-15 : 15,y)) return false;
      ObjectSetInteger(0,id,OBJPROP_ANCHOR,right ? ANCHOR_RIGHT : ANCHOR_LEFT);
      ObjectSetString(0,id,OBJPROP_FONT,"Microsoft YaHei UI");
   }
   int points=(int)MathMax(6,MathRound(size*xu_scale/xu_dpi));
   ObjectSetInteger(0,id,OBJPROP_FONTSIZE,points);
   ObjectSetInteger(0,id,OBJPROP_COLOR,ink);
   ObjectSetString(0,id,OBJPROP_TEXT,text);
   return true;
}

bool XUFrame()
{
   return XUBox("body",0,0,XU_WIDTH,XU_HEIGHT,XU_BG,XU_EDGE)
       && XUBox("accent",0,11,3,16,XU_UP,XU_UP)
       && XUBox("rule1",15,37,222,1,XU_EDGE,XU_EDGE)
       && XUBox("rule2",15,140,222,1,XU_EDGE,XU_EDGE)
       && XULabel("title",19,false,"肖鸣兴 · 统计",10,XU_TEXT)
       && XULabel("netL",62,false,"今日盈亏",10,XU_TEXT)
       && XULabel("exitsL",96,false,"平仓笔数",9,XU_DIM)
       && XULabel("scoreL",123,false,"盈利 / 亏损",9,XU_DIM)
       && XULabel("floatL",159,false,"当前浮盈亏",9,XU_DIM);
}

bool XUDraw(const XUView &v)
{
   if(!xu_built && !XUFrame()) return false;
   int main_size=StringLen(v.net)>11 ? 12 : 15;
   return XULabel("context",19,true,v.context,9,XU_DIM)
       && XULabel("net",62,true,v.net,main_size,v.net_color)
       && XULabel("exits",96,true,v.exits,10,XU_TEXT)
       && XULabel("score",123,true,v.score,10,XU_TEXT)
       && XULabel("float",159,true,v.floating,11,v.float_color);
}

void XURefresh()
{
   if(XULayout())
   {
      XSState s={};
      XSRead(s);
      XUView v={};
      XUFormat(s,v);
      if(XUDraw(v)) xu_built=true;
      else XUClear();
   }
   XCRefresh(xu_clock);
   ChartRedraw(0);
}

int OnInit()
{
   xu_prefix="";
   xu_clock="";
   xu_built=false;
   xu_count=0;
   xu_drag.down=false;
   xu_drag.active=false;
   if(!XSChecks() || !XUDragChecks() || !XCChecks())
   {
      Print("肖鸣兴 · 统计自检失败，已停止加载。");
      return INIT_FAILED;
   }
   xu_prefix="XMS2."+IntegerToString((long)GetTickCount64())+"."+
             IntegerToString((long)GetMicrosecondCount())+".";
   xu_clock="XMC."+xu_prefix;
   long previous=0;
   if(!ChartGetInteger(0,CHART_EVENT_MOUSE_MOVE,0,previous)) return INIT_FAILED;
   if(previous==0)
   {
      if(!ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,true)) return INIT_FAILED;
      xu_restore_move=true;
   }
   if(!EventSetTimer(1)) return INIT_FAILED;
   XURefresh();
   return INIT_SUCCEEDED;
}

// 只有在标题栏按下的那一刻才读滚动设置。移动期间只平移已登记的对象。
void XUMouse(const int x,const int y,const bool down)
{
   if(!xu_built)
   {
      xu_drag.down=down;
      return;
   }
   int old_x=xu_drag.x, old_y=xu_drag.y;
   bool was_active=xu_drag.active;
   XUTrack(xu_drag,xu_area,x,y,down);
   if(!xu_drag.active)
   {
      if(was_active) XUStop();
      return;
   }
   if(!was_active)
   {
      long scroll=0;
      if(!ChartGetInteger(0,CHART_MOUSE_SCROLL,0,scroll) ||
         (scroll!=0 && !ChartSetInteger(0,CHART_MOUSE_SCROLL,false)))
      {
         XUStop();
         return;
      }
      if(scroll!=0) xu_restore_scroll=true;
   }
   xu_last_move=GetTickCount64();
   if(old_x==xu_drag.x && old_y==xu_drag.y) return;
   xu_placed=true;
   XUMove();
   ChartRedraw(0);
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id==CHARTEVENT_MOUSE_MOVE)
      XUMouse((int)lparam,(int)dparam,(StringToInteger(sparam)&1)!=0);
   else if(id==CHARTEVENT_KEYDOWN && lparam==27)
      XUStop();
   else if(id==CHARTEVENT_CLICK || id==CHARTEVENT_OBJECT_CLICK)
   {
      XUStop();
      xu_drag.down=false;
   }
}

void OnTimer()
{
   // 鼠标在图外松开或失焦时可能收不到抬起事件，避免一直锁住图表。
   if(xu_drag.active && GetTickCount64()-xu_last_move>=4000) XUStop();
   if(!xu_drag.active && xu_restore_scroll) XUStop();
   XURefresh();
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   XUClear();
   if(StringLen(xu_clock)>0) ObjectsDeleteAll(0,xu_clock,0);
   if(xu_restore_move && ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,false))
      xu_restore_move=false;
   if(reason!=REASON_PARAMETERS && reason!=REASON_CHARTCHANGE) xu_placed=false;
   ChartRedraw(0);
}

