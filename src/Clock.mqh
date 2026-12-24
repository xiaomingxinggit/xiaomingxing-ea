#ifndef XMT_CLOCK_MQH
#define XMT_CLOCK_MQH

#include "ChartObjects.mqh"

input group "K 线收盘倒计时"
input bool  InpShowClock=true;               // 显示右上角收盘倒计时
input int   InpClockFontSize=12;             // 时钟字号（8～32）
input color InpClockColor=clrNONE;           // 默认跟随主题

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

// 开盘时间和当前时间都使用同一个服务器时区。
string CountdownText(const bool connected,const datetime start,const ENUM_TIMEFRAMES period,
                     const datetime now)
{
   if(!connected) return "未连接";
   if(start<=0 || now<start) return "暂无数据";
   datetime end_time=BarEnd(start,period);
   if(end_time<=start) return "暂无数据";
   if(end_time<=now) return "等待新 K 线";
   int left=(int)(end_time-now);
   string remaining=StringFormat("%02d:%02d:%02d",(left/3600)%24,(left/60)%60,left%60);
   if(left>=86400) remaining=IntegerToString(left/86400)+" 天 "+remaining;
   return remaining;
}

UiBitmap uiClock;

void RefreshClock(const string prefix,const bool on,const bool offline,const datetime now,
                  const UiPalette &theme,const int chartWidth,const int chartHeight)
{
   if(!on || prefix=="" || chartWidth<150 || chartHeight<90)
   {
      uiClock.Drop();
      return;
   }
   bool live=!offline && TerminalInfoInteger(TERMINAL_CONNECTED)!=0;
   datetime start=live ? iTime(_Symbol,_Period,0) : 0;
   if(start>0 && !SeriesInfoInteger(_Symbol,_Period,SERIES_SYNCHRONIZED)) start=0;
   string label="收盘时间  "+CountdownText(live,start,_Period,now);
   int font=ClockFontSize(InpClockFontSize)+2;
   int w=(int)MathMin(chartWidth/ChartDpiScale()-12,(StringLen(label)>15 ? 13 : 11)*font+18);
   int h=font+16;
   color ink=InpClockColor==clrNONE ? theme.accent : InpClockColor;
   if(!uiClock.Start(prefix+"Clock",w,h,ChartDpiScale(),theme.bg)) return;
   uiClock.Box(0,0,w,h,theme.bg,theme.border,1);
   uiClock.Label(label,6,0,w-12,h,ink,font,UI_CENTER,true);
   uiClock.Show((int)MathMax(0,chartWidth-uiClock.Width()-uiClock.Px(12)),uiClock.Px(28),20);
}
#endif
