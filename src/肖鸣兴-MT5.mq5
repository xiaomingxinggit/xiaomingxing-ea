#property strict
#property version "2.11"
#property description "肖鸣兴 · 统计 | 全账户只读统计，按北京时间计日。"

#include "Panel.mqh"
#include "Clock.mqh"
#include "SelfChecks.mqh"

CStatsPanel panel;
string clock_prefix="";

void RefreshChart()
{
   panel.Refresh();
   RefreshClock(clock_prefix);
   ChartRedraw(0);
}

int OnInit()
{
   if(!CheckStats() || !CheckDragging() || !CheckClock())
   {
      Print("肖鸣兴 · 统计自检失败，已停止加载。");
      return INIT_FAILED;
   }

   string prefix="XMS2."+IntegerToString((long)GetTickCount64())+"."+
                 IntegerToString((long)GetMicrosecondCount())+".";
   clock_prefix="XMC."+prefix;
   if(!panel.Init(prefix) || !EventSetTimer(1)) return INIT_FAILED;
   RefreshChart();
   return INIT_SUCCEEDED;
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id==CHARTEVENT_MOUSE_MOVE)
      panel.MouseMove((int)lparam,(int)dparam,(StringToInteger(sparam)&1)!=0);
   else if(id==CHARTEVENT_KEYDOWN && lparam==27)
      panel.StopDragging();
   else if(id==CHARTEVENT_CLICK || id==CHARTEVENT_OBJECT_CLICK)
      panel.StopDragging(true);
}

void OnTimer()
{
   RefreshChart();
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   panel.Shutdown(reason);
   if(clock_prefix!="") ObjectsDeleteAll(0,clock_prefix,0);
   clock_prefix="";
   ChartRedraw(0);
}
