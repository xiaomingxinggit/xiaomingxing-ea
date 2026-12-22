#ifndef XMT_CLOCK_MQH
#define XMT_CLOCK_MQH

#include "ChartObjects.mqh"

input group "K 线收盘时钟（北京时间）"
input bool  InpShowClock=true;               // 显示收盘时钟
input int   InpClockFontSize=12;             // 时钟字号（8～32）
input color InpClockColor=C'52,209,211';     // 时钟颜色

int ClockFontSize(const int value)
{
   return (int)MathMax(8,MathMin(value,32));
}

// 月线不是固定 30 天。按服务器日历取下月 1 日零点。
datetime BarEnd(const datetime start,const ENUM_TIMEFRAMES period)
{
   if(period!=PERIOD_MN1) return start+PeriodSeconds(period);
   MqlDateTime d={};
   if(!TimeToStruct(start,d)) return 0;
   if(++d.mon>12)
   {
      d.mon=1;
      d.year++;
   }
   d.day=1;
   d.hour=d.min=d.sec=0;
   return StructToTime(d);
}

string BeijingTimeText(const datetime now)
{
   return now>0 ? TimeToString(now+8*3600,TIME_SECONDS) : "—";
}

// 经纪商服务器为 UTC+0。两行共用同一秒的 UTC，行情中断时北京时间继续更新。
void FormatClock(const bool connected,const datetime start,const ENUM_TIMEFRAMES period,
                 const datetime now,string &beijing_now,string &remaining)
{
   beijing_now=BeijingTimeText(now);
   remaining=connected ? "暂无数据" : "未连接";
   if(!connected || start<=0 || now<start) return;
   datetime end_time=BarEnd(start,period);
   if(end_time<=start) return;
   if(end_time<=now)
   {
      remaining="等待新 K 线";
      return;
   }
   int left=(int)(end_time-now);
   remaining=StringFormat("%02d:%02d:%02d",(left/3600)%24,(left/60)%60,left%60);
   if(left>=86400) remaining=IntegerToString(left/86400)+" 天 "+remaining;
}

// 同名对象复用，主程序在卸载或修改参数时清除整个时钟前缀。
bool PrepareClockPart(const string id,const ENUM_OBJECT kind,const int x,const int y)
{
   if(ObjectFind(0,id)<0)
   {
      if(!CreateChartPart(id,kind,CORNER_RIGHT_UPPER)) return false;
      if(kind==OBJ_LABEL)
      {
         ObjectSetInteger(0,id,OBJPROP_ANCHOR,ANCHOR_RIGHT_UPPER);
         ObjectSetInteger(0,id,OBJPROP_FONTSIZE,ClockFontSize(InpClockFontSize));
         ObjectSetInteger(0,id,OBJPROP_COLOR,InpClockColor);
      }
      else
      {
         ObjectSetInteger(0,id,OBJPROP_COLOR,COLOR_EDGE);
         ObjectSetInteger(0,id,OBJPROP_BGCOLOR,COLOR_BACKGROUND);
      }
   }
   ObjectSetInteger(0,id,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,id,OBJPROP_YDISTANCE,y);
   return true;
}

void RefreshClock(const string prefix)
{
   if(!InpShowClock || prefix=="") return;
   bool connected=TerminalInfoInteger(TERMINAL_CONNECTED)!=0;
   datetime start=connected ? iTime(_Symbol,_Period,0) : 0;
   if(start>0 && !SeriesInfoInteger(_Symbol,_Period,SERIES_SYNCHRONIZED)) start=0;
   datetime now=TimeGMT();
   string beijing_now,remaining;
   FormatClock(connected,start,_Period,now,beijing_now,remaining);

   double dpi=ChartDpiScale();
   double em=ClockFontSize(InpClockFontSize)*dpi*96.0/72.0;
   int right=(int)MathRound(12*dpi), top=(int)MathRound(30*dpi);
   int pad=(int)MathRound(6*dpi), line=(int)MathCeil(1.55*em);
   bool wide=StringLen(remaining)>8;
   int width=(int)MathCeil((wide ? 13.0 : 10.0)*em)+3*pad;

   // 矩形的锚点固定在左上角。两个文本标签则直接对齐右上角。
   string box=prefix+"bg", clock=prefix+"time", timer=prefix+"left";
   if(PrepareClockPart(box,OBJ_RECTANGLE_LABEL,right+width,top))
   {
      ObjectSetInteger(0,box,OBJPROP_XSIZE,width);
      ObjectSetInteger(0,box,OBJPROP_YSIZE,2*(line+pad));
   }
   if(PrepareClockPart(clock,OBJ_LABEL,right+pad*2,top+pad))
      ObjectSetString(0,clock,OBJPROP_TEXT,"北京时间  "+beijing_now);
   if(PrepareClockPart(timer,OBJ_LABEL,right+pad*2,top+pad+line))
      ObjectSetString(0,timer,OBJPROP_TEXT,"收盘时间  "+remaining);
}
#endif
