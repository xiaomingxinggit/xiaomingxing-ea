#ifndef XMT_CLOCK_MQH
#define XMT_CLOCK_MQH

input group "K 线收盘时钟（北京时间）"
input bool  InpShowClock=true;               // 显示收盘时钟
input int   InpClockFontSize=12;             // 时钟字号（8～32）
input color InpClockColor=C'52,209,211';     // 时钟颜色

int XCSize(const int value)
{
   return (int)MathMax(8,MathMin(value,32));
}

// 月线不是固定 30 天。按服务器日历取下月 1 日零点。
datetime XCEnd(const datetime start,const ENUM_TIMEFRAMES period)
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

string XCBeijing(const datetime now)
{
   return now>0 ? TimeToString(now+8*3600,TIME_SECONDS) : "—";
}

// 经纪商服务器为 UTC+0。两行共用同一秒的 UTC，行情中断时北京时间继续更新。
void XCText(const bool connected,const datetime start,const ENUM_TIMEFRAMES period,
            const datetime now,string &beijing_now,string &remaining)
{
   beijing_now=XCBeijing(now);
   remaining=connected ? "暂无数据" : "未连接";
   if(!connected || start<=0 || now<start) return;
   datetime end_time=XCEnd(start,period);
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

// 固定 UTC 样本，不调用终端或图表接口。
bool XCChecks()
{
   if(XCSize(7)!=8 || XCSize(12)!=12 || XCSize(33)!=32) return false;
   if(XCBeijing(D'2026.12.21 16:00:00')!="00:00:00") return false;
   string beijing_now,remaining;
   datetime start=D'2026.12.21 14:05:00';
   XCText(true,start,PERIOD_M5,start+250,beijing_now,remaining);
   if(beijing_now!="22:09:10" || remaining!="00:00:50") return false;
   XCText(true,start,PERIOD_M5,start+251,beijing_now,remaining);
   if(beijing_now!="22:09:11" || remaining!="00:00:49") return false;
   start=D'2026.12.21 15:00:00';
   XCText(true,start,PERIOD_H1,start+3599,beijing_now,remaining);
   if(beijing_now!="23:59:59" || remaining!="00:00:01") return false;
   XCText(true,start,PERIOD_H1,start+3600,beijing_now,remaining);
   if(beijing_now!="00:00:00" || remaining!="等待新 K 线") return false;
   XCText(true,start,PERIOD_H1,start+3610,beijing_now,remaining);
   if(beijing_now!="00:00:10" || remaining!="等待新 K 线") return false;
   start=D'2024.02.01';
   XCText(true,start,PERIOD_MN1,start,beijing_now,remaining);
   if(beijing_now!="08:00:00" || remaining!="29 天 00:00:00") return false;
   start=D'2026.12.01';
   XCText(true,start,PERIOD_MN1,D'2026.12.31 16:00:01',beijing_now,remaining);
   if(beijing_now!="00:00:01" || remaining!="07:59:59") return false;
   XCText(true,0,PERIOD_M1,start+20,beijing_now,remaining);
   if(beijing_now!="08:00:20" || remaining!="暂无数据") return false;
   XCText(true,start,PERIOD_M1,start-1,beijing_now,remaining);
   if(beijing_now!="07:59:59" || remaining!="暂无数据") return false;
   XCText(false,start,PERIOD_M1,start+21,beijing_now,remaining);
   return beijing_now=="08:00:21" && remaining=="未连接";
}

// 同名对象复用，主程序在卸载或修改参数时清除整个时钟前缀。
bool XCPart(const string id,const ENUM_OBJECT kind,const int x,const int y)
{
   if(ObjectFind(0,id)<0)
   {
      if(!ObjectCreate(0,id,kind,0,0,0)) return false;
      ObjectSetInteger(0,id,OBJPROP_CORNER,CORNER_RIGHT_UPPER);
      ObjectSetInteger(0,id,OBJPROP_BACK,false);
      ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,id,OBJPROP_SELECTED,false);
      ObjectSetInteger(0,id,OBJPROP_HIDDEN,true);
      ObjectSetString(0,id,OBJPROP_TOOLTIP,"\n");
      if(kind==OBJ_LABEL)
      {
         ObjectSetInteger(0,id,OBJPROP_ANCHOR,ANCHOR_RIGHT_UPPER);
         ObjectSetString(0,id,OBJPROP_FONT,"Microsoft YaHei UI");
         ObjectSetInteger(0,id,OBJPROP_FONTSIZE,XCSize(InpClockFontSize));
         ObjectSetInteger(0,id,OBJPROP_COLOR,InpClockColor);
      }
      else
      {
         ObjectSetInteger(0,id,OBJPROP_BORDER_TYPE,BORDER_FLAT);
         ObjectSetInteger(0,id,OBJPROP_COLOR,C'39,59,80');
         ObjectSetInteger(0,id,OBJPROP_BGCOLOR,C'13,25,42');
      }
   }
   ObjectSetInteger(0,id,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,id,OBJPROP_YDISTANCE,y);
   return true;
}

void XCRefresh(const string prefix)
{
   if(!InpShowClock || prefix=="") return;
   bool connected=TerminalInfoInteger(TERMINAL_CONNECTED)!=0;
   datetime start=connected ? iTime(_Symbol,_Period,0) : 0;
   if(start>0 && !SeriesInfoInteger(_Symbol,_Period,SERIES_SYNCHRONIZED)) start=0;
   datetime now=TimeGMT();
   string beijing_now,remaining;
   XCText(connected,start,_Period,now,beijing_now,remaining);

   double dpi=MathMax(1.0,TerminalInfoInteger(TERMINAL_SCREEN_DPI)/96.0);
   double em=XCSize(InpClockFontSize)*dpi*96.0/72.0;
   int right=(int)MathRound(12*dpi), top=(int)MathRound(30*dpi);
   int pad=(int)MathRound(6*dpi), line=(int)MathCeil(1.55*em);
   bool wide=StringLen(remaining)>8;
   int width=(int)MathCeil((wide ? 13.0 : 10.0)*em)+3*pad;

   // 矩形的锚点固定在左上角。两个文本标签则直接对齐右上角。
   string box=prefix+"bg", clock=prefix+"time", timer=prefix+"left";
   if(XCPart(box,OBJ_RECTANGLE_LABEL,right+width,top))
   {
      ObjectSetInteger(0,box,OBJPROP_XSIZE,width);
      ObjectSetInteger(0,box,OBJPROP_YSIZE,2*(line+pad));
   }
   if(XCPart(clock,OBJ_LABEL,right+pad*2,top+pad))
      ObjectSetString(0,clock,OBJPROP_TEXT,"北京时间  "+beijing_now);
   if(XCPart(timer,OBJ_LABEL,right+pad*2,top+pad+line))
      ObjectSetString(0,timer,OBJPROP_TEXT,"收盘时间  "+remaining);
}
#endif
