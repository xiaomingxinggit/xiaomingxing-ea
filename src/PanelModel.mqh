#ifndef XMT_PANEL_MODEL_MQH
#define XMT_PANEL_MODEL_MQH

#include "Stats.mqh"
#include "ChartObjects.mqh"

const string UNAVAILABLE = "—";

struct PanelView
{
   string context;
   string net;
   string exits;
   string score;
   string floating;
   color net_color;
   color float_color;
};

string FormatAmount(const bool ok,const double value,color &ink)
{
   ink=COLOR_MUTED;
   if(!ok || !MathIsValidNumber(value)) return UNAVAILABLE;
   if(value==0)
   {
      ink=COLOR_TEXT;
      return "0.00";
   }
   ink=value>0 ? COLOR_GAIN : COLOR_LOSS;
   string amount=DoubleToString(MathAbs(value),2);
   if(amount=="0.00") return value>0 ? "<+0.01" : ">-0.01";
   return (value>0 ? "+" : "-")+amount;
}

// 只消费本次快照，任一路读取失败都不会保留上次结果。
void FormatStats(const StatsSnapshot &s,PanelView &v)
{
   string date=StringLen(s.date)==10 ? StringSubstr(s.date,5,5) : UNAVAILABLE;
   string unit=StringLen(s.currency)>0 ? s.currency : UNAVAILABLE;
   v.context="北京 "+date+" · "+unit;
   v.net=FormatAmount(s.day_ok,s.net,v.net_color);
   v.exits=s.day_ok ? IntegerToString(s.exits) : UNAVAILABLE;
   v.score=s.day_ok ? StringFormat("%d / %d",s.wins,s.losses) : UNAVAILABLE;
   v.floating=FormatAmount(s.float_ok,s.floating,v.float_color);
}

const int PANEL_WIDTH=252, PANEL_HEIGHT=180;
struct PanelBounds
{
   int width, header, max_x, max_y, safe_x, safe_y;
};

struct DragState
{
   int x, y, dx, dy;
   bool down, active;
};

void ConstrainPanel(DragState &d,const PanelBounds &a,const int x,const int y)
{
   d.x=(int)MathMax(0,MathMin(x,a.max_x));
   d.y=(int)MathMax(0,MathMin(y,a.max_y));
   if(d.x<a.safe_x && d.y<a.safe_y)
   {
      if(a.safe_x<=a.max_x && a.safe_x-d.x<a.safe_y-d.y) d.x=a.safe_x;
      else d.y=a.safe_y;
   }
}

void TrackMouse(DragState &d,const PanelBounds &a,const int x,const int y,const bool down)
{
   if(!down) d.active=false;
   else if(!d.down)
   {
      d.dx=x-d.x;
      d.dy=y-d.y;
      d.active=d.dx>=0 && d.dx<a.width && d.dy>=0 && d.dy<a.header;
   }
   else if(d.active) ConstrainPanel(d,a,x-d.dx,y-d.dy);
   d.down=down;
}

#endif
