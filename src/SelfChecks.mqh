#ifndef XMT_SELF_CHECKS_MQH
#define XMT_SELF_CHECKS_MQH

#include "PanelModel.mqh"
#include "Clock.mqh"

// 启动时仅用固定样本，不访问账户、成交历史或持仓。
bool CheckStats()
{
   string date;
   if(BeijingDayStart(D'2026.12.31 15:59:59',date)!=D'2026.12.30 16:00:00' || date!="2026.12.31") return false;
   if(BeijingDayStart(D'2026.12.31 16:00:00',date)!=D'2026.12.31 16:00:00' || date!="2027.01.01") return false;

   StatsSnapshot s={};
   double scale=BeginSnapshot(s,"USC",true);
   if(scale!=0.01 || s.currency!="USD") return false;
   FinishSnapshot(s,true,true,true);
   if(!s.day_ok || !s.float_ok || s.net!=0 || s.exits!=0 || s.floating!=0) return false;

   AccumulatePosition(s,850,-50,scale);
   AccumulatePosition(s,-60,10,scale);
   AccumulateDeal(s,DEAL_TYPE_BUY,DEAL_ENTRY_IN,0,-25,-5,0,scale);
   if(s.exits!=0 || MathAbs(s.net+0.30)>1e-8 || s.floating!=7.50) return false;

   // 两笔分批出场，反向成交扣费后亏损，对冲平仓净额为零。
   AccumulateDeal(s,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,500,-20,-5,-50,scale);
   AccumulateDeal(s,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,100,0,0,0,scale);
   AccumulateDeal(s,DEAL_TYPE_BUY,DEAL_ENTRY_INOUT,10,-25,0,0,scale);
   AccumulateDeal(s,DEAL_TYPE_SELL,DEAL_ENTRY_OUT_BY,25,-25,0,0,scale);
   AccumulateDeal(s,DEAL_TYPE_BALANCE,DEAL_ENTRY_IN,10000,0,0,0,scale);
   AccumulateDeal(s,DEAL_TYPE_CREDIT,DEAL_ENTRY_IN,5000,0,0,0,scale);
   if(s.exits!=4 || s.wins!=2 || s.losses!=1 || s.floating!=7.50 || MathAbs(s.net-4.80)>1e-8) return false;

   FinishSnapshot(s,false,true,true);
   if(s.day_ok || !s.float_ok || s.floating!=7.50) return false;
   scale=BeginSnapshot(s,"EUR",true);
   if(scale!=1 || s.currency!="EUR" || s.net!=0 || s.floating!=0 || s.exits!=0 || s.wins!=0 || s.losses!=0) return false;
   AccumulateDeal(s,DEAL_TYPE_BUY,DEAL_ENTRY_OUT,10,-1,-1,0,scale);
   FinishSnapshot(s,true,false,true);
   if(!s.day_ok || s.float_ok || s.net!=8) return false;
   FinishSnapshot(s,true,true,false);
   if(s.day_ok || s.float_ok) return false;
   if(BeginSnapshot(s,"USD",false)!=0 || BeginSnapshot(s,"",true)!=0) return false;
   return !s.day_ok && !s.float_ok;
}

// 固定像素样本，不读取图表，也不改变滚动设置。
bool CheckDragging()
{
   PanelBounds a={252,37,548,420,0,0};
   DragState d={12,108,0,0,false,false};

   // 在面板外、右边界或正文按下，再移入标题，都不应接管。
   TrackMouse(d,a,5,20,true);
   TrackMouse(d,a,100,118,true);
   if(d.active || d.x!=12 || d.y!=108) return false;
   TrackMouse(d,a,100,118,false);
   TrackMouse(d,a,264,120,true);
   if(d.active) return false;
   TrackMouse(d,a,264,120,false);
   TrackMouse(d,a,90,145,true);
   if(d.active) return false;
   TrackMouse(d,a,90,145,false);

   // 包括标题最右下角。保持抓取偏移，松开后跟随动作必须停止。
   TrackMouse(d,a,263,144,true);
   if(!d.active || d.x!=12 || d.y!=108) return false;
   TrackMouse(d,a,411,236,true);
   if(d.x!=160 || d.y!=200) return false;
   TrackMouse(d,a,411,236,false);
   TrackMouse(d,a,630,100,false);
   if(d.active || d.down || d.x!=160 || d.y!=200) return false;

   // 标题左上角也能抓取。主图四边、缩窗和左上交易区均有约束。
   TrackMouse(d,a,160,200,true);
   if(!d.active) return false;
   TrackMouse(d,a,-10,-20,true);
   if(d.x!=0 || d.y!=0) return false;
   TrackMouse(d,a,900,900,true);
   if(d.x!=548 || d.y!=420) return false;
   TrackMouse(d,a,900,900,false);
   a.max_x=300;
   a.max_y=200;
   ConstrainPanel(d,a,d.x,d.y);
   if(d.x!=300 || d.y!=200) return false;
   a.safe_x=240;
   a.safe_y=108;
   ConstrainPanel(d,a,12,30);
   if(d.x!=12 || d.y!=108) return false;
   ConstrainPanel(d,a,268,0);
   return d.x==268 && d.y==0;
}

// 固定 UTC 样本，不调用终端或图表接口。
bool CheckClock()
{
   if(ClockFontSize(7)!=8 || ClockFontSize(12)!=12 || ClockFontSize(33)!=32) return false;
   if(BeijingTimeText(D'2026.12.21 16:00:00')!="00:00:00") return false;
   string beijing_now,remaining;
   datetime start=D'2026.12.21 14:05:00';
   FormatClock(true,start,PERIOD_M5,start+250,beijing_now,remaining);
   if(beijing_now!="22:09:10" || remaining!="00:00:50") return false;
   FormatClock(true,start,PERIOD_M5,start+251,beijing_now,remaining);
   if(beijing_now!="22:09:11" || remaining!="00:00:49") return false;
   start=D'2026.12.21 15:00:00';
   FormatClock(true,start,PERIOD_H1,start+3599,beijing_now,remaining);
   if(beijing_now!="23:59:59" || remaining!="00:00:01") return false;
   FormatClock(true,start,PERIOD_H1,start+3600,beijing_now,remaining);
   if(beijing_now!="00:00:00" || remaining!="等待新 K 线") return false;
   FormatClock(true,start,PERIOD_H1,start+3610,beijing_now,remaining);
   if(beijing_now!="00:00:10" || remaining!="等待新 K 线") return false;
   start=D'2024.02.01';
   FormatClock(true,start,PERIOD_MN1,start,beijing_now,remaining);
   if(beijing_now!="08:00:00" || remaining!="29 天 00:00:00") return false;
   start=D'2026.12.01';
   FormatClock(true,start,PERIOD_MN1,D'2026.12.31 16:00:01',beijing_now,remaining);
   if(beijing_now!="00:00:01" || remaining!="07:59:59") return false;
   FormatClock(true,0,PERIOD_M1,start+20,beijing_now,remaining);
   if(beijing_now!="08:00:20" || remaining!="暂无数据") return false;
   FormatClock(true,start,PERIOD_M1,start-1,beijing_now,remaining);
   if(beijing_now!="07:59:59" || remaining!="暂无数据") return false;
   FormatClock(false,start,PERIOD_M1,start+21,beijing_now,remaining);
   return beijing_now=="08:00:21" && remaining=="未连接";
}

#endif
