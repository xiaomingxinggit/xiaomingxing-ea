#ifndef XMT_SELF_CHECKS_MQH
#define XMT_SELF_CHECKS_MQH

#include "Session.mqh"

bool UiCheckForms()
{
   if(UiDefaultLots("XAUUSDc")!=1 || UiDefaultLots("XAUUSD")!=0.1 ||
      UiDefaultLots("DE40.cash")!=0.1 || UiPreset(0)!=0.25 || UiPreset(4)!=5) return false;
   UiForms blank={};
   if(UiOptional(blank.v[F_MSL])!=0 || UiOptional(blank.v[F_LT])!=0) return false;
   if(UiNumber("0.25")!=0.25 || UiNumber("1.2.3")>=0 || UiOptional("0")>=0 ||
      UiOptional("")!=0 || UiNumber("a1")>=0) return false;
   if(UiHexColor("3b8CdF")!=C'59,140,223' || UiHexColor("zz")!=clrNONE) return false;
   if(UiClamp(-1,100,1200)!=0 || UiClamp(999,320,700)!=380 || UiClamp(10,600,300)!=0) return false;
   UiLevels a,b;
   a.entry=100; a.sl=98; a.tp=104;
   UiDragLevel(a,0,103,101,102,b);
   if(UiSide(b)!=-1 || b.sl!=105 || b.tp!=99) return false;
   UiDragLevel(a,1,101,101,102,b);
   if(UiSide(b)!=-1 || b.entry!=100 || b.tp!=96) return false;
   return UiPeriod(0)==PERIOD_M1 && UiPeriod(20)==PERIOD_MN1;
}

bool CheckClockSample(const bool connected,const datetime start,const ENUM_TIMEFRAMES period,
                      const datetime utc,const string beijing,const string countdown)
{
   return BeijingTimeText(utc)==beijing &&
          CountdownText(connected,start,period,utc)==countdown;
}

bool CheckClock()
{
   if(ClockFontSize(7)!=8 || ClockFontSize(12)!=12 || ClockFontSize(33)!=32) return false;
   if(BeijingTimeText(0)!="—") return false;
   datetime start=D'2026.12.21 14:05:00';
   if(!CheckClockSample(true,start,PERIOD_M5,start+250,"22:09:10","00:00:50")) return false;
   if(!CheckClockSample(true,start,PERIOD_M5,start+251,"22:09:11","00:00:49")) return false;
   start=D'2026.12.21 15:00:00';
   if(!CheckClockSample(true,start,PERIOD_H1,start+3599,"23:59:59","00:00:01")) return false;
   if(!CheckClockSample(true,start,PERIOD_H1,start+3600,"00:00:00","等待新 K 线")) return false;
   if(!CheckClockSample(true,start,PERIOD_H1,start+3610,"00:00:10","等待新 K 线")) return false;
   start=D'2024.02.01';
   if(!CheckClockSample(true,start,PERIOD_MN1,start,"08:00:00","29 天 00:00:00")) return false;
   start=D'2026.12.01';
   if(!CheckClockSample(true,start,PERIOD_MN1,D'2026.12.31 16:00:01',"00:00:01","07:59:59")) return false;
   if(!CheckClockSample(true,0,PERIOD_M1,start+20,"08:00:20","暂无数据")) return false;
   if(!CheckClockSample(true,start,PERIOD_M1,start-1,"07:59:59","暂无数据")) return false;
   return CheckClockSample(false,start,PERIOD_M1,start+21,"08:00:21","未连接");
}


bool AssistantChecks()
{
   if(!UiCheckForms()) {Print("面板固定样本自检失败");return false;}
   if(!CheckClock()) {Print("时钟固定样本自检失败");return false;}
   if(!StSelfCheck()) {Print("账户统计固定样本自检失败");return false;}
   if(!IndSelfCheck()) {Print("指标固定样本自检失败");return false;}
   if(!TxSelfCheck()) return false;
   return true;
}
#endif
