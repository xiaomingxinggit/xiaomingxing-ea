#ifndef XMT_OVERVIEW_MQH
#define XMT_OVERVIEW_MQH
#include "Controls.mqh"

const int UI_PLOT_X=54;
const int UI_PLOT_W=244;
const int UI_PLOT_TOP=204;
const int UI_PLOT_H=124;
const int UI_ROWS=7;
int uiDeal=-1;

// 每个横向像素保留首尾和极值，密集成交不会抹掉回撤尖峰。
struct UiColumn
{
   bool used;
   double first,last,low,high;
};
UiColumn uiPlot[245];
long uiPlotStart=0,uiPlotEnd=0;
int uiPlotCount=-1;
ulong uiPlotRevision=0;
double uiPlotMin=0,uiPlotMax=0,uiPlotLast=0;

int UiPlotX(const long time)
{
   double part=(double)(time-uiPlotStart)/MathMax(1.0,(double)(uiPlotEnd-uiPlotStart));
   return (int)MathRound(MathMax(0.0,MathMin(1.0,part))*UI_PLOT_W);
}

int UiPlotY(const double amount)
{
   return UI_PLOT_TOP+(int)MathRound((uiPlotMax-amount)/(uiPlotMax-uiPlotMin)*UI_PLOT_H);
}

void UiPlotBuild()
{
   int n=ArraySize(uiStats.points);
   long start=uiStats.view.start_msc,end=uiStats.view.end_msc;
   if(uiPlotRevision==uiStats.revision && n==uiPlotCount && start==uiPlotStart && uiPlotLast==uiStats.view.net &&
      end>=uiPlotEnd && (end-uiPlotEnd)*UI_PLOT_W*2<end-start) return;
   uiPlotRevision=uiStats.revision;
   uiPlotStart=start; uiPlotEnd=end; uiPlotCount=n; uiPlotLast=uiStats.view.net;
   for(int i=0;i<=UI_PLOT_W;i++) uiPlot[i].used=false;
   double low=0,high=0;
   for(int i=0;i<n;i++)
   {
      double value=uiStats.points[i].value;
      int x=UiPlotX(uiStats.points[i].time_msc);
      if(!uiPlot[x].used)
      {
         uiPlot[x].first=value; uiPlot[x].low=value; uiPlot[x].high=value; uiPlot[x].used=true;
      }
      uiPlot[x].last=value;
      uiPlot[x].low=MathMin(uiPlot[x].low,value); uiPlot[x].high=MathMax(uiPlot[x].high,value);
      high=MathMax(high,value); low=MathMin(low,value);
   }
   double margin=MathMax(0.01,(high-low)*0.10);
   if(high==low) margin=1.0;
   uiPlotMin=low-margin; uiPlotMax=high+margin;
}

int UiNearest(const int x)
{
   int n=ArraySize(uiStats.points);
   if(n<2 || uiPlotEnd<=uiPlotStart) return -1;
   long stamp=uiPlotStart+(long)((double)(uiPlotEnd-uiPlotStart)*(x-UI_PLOT_X)/UI_PLOT_W);
   int lo=0,hi=n-1;
   while(lo<hi)
   {
      int i=lo+(hi-lo)/2;
      if(stamp>=(uiStats.points[i].time_msc+uiStats.points[i+1].time_msc)/2) lo=i+1;
      else hi=i;
   }
   return lo;
}

string UiAxis(const double value)
{
   if(MathAbs(value)>=1000000) return UiCompact(value/1000000,1)+"M";
   if(MathAbs(value)>=10000) return UiCompact(value/1000,1)+"k";
   return UiCompact(value,MathAbs(value)<5 ? 2 : 0);
}

void UiProfitPlot()
{
   UiPlotBuild();
   color c=uiStats.view.net>=0 ? pal.up : pal.down;
   int base=UiPlotY(0);
   for(int j=0;j<=3;j++)
   {
      double value=uiPlotMax-(uiPlotMax-uiPlotMin)*j/3.0;
      int y=UiPlotY(value);
      if(MathAbs(y-base)<12) continue;
      face.Rect(UI_PLOT_X,y,UI_PLOT_W+1,1,pal.line);
      UiText(UiAxis(value),6,y-9,42,18,pal.muted,10,UI_RIGHT);
   }
   UiText("0",6,base-9,42,18,pal.muted,10,UI_RIGHT);
   int prior=-1,priorY=0;
   color fill=UiMix(pal.bg,c,0.12);
   for(int k=0;k<=UI_PLOT_W;k++)
   {
      if(!uiPlot[k].used) continue;
      int x=UI_PLOT_X+k,from=UiPlotY(uiPlot[k].first),to=UiPlotY(uiPlot[k].last);
      face.Rect(x,(int)MathMin(base,to),1,(int)MathAbs(base-to),fill);
      if(prior>=0)
      {
         for(int t=prior+1;t<x;t++)
         {
            int y=priorY+(int)MathRound((double)(from-priorY)*(t-prior)/(x-prior));
            face.Rect(t,(int)MathMin(base,y),1,(int)MathAbs(base-y),fill);
         }
         face.Stroke(prior,priorY,x,from,c);
      }
      if(uiPlot[k].high!=uiPlot[k].low) face.Stroke(x,UiPlotY(uiPlot[k].high),x,UiPlotY(uiPlot[k].low),c);
      prior=x; priorY=to;
   }
   for(int i=UI_PLOT_X;i<UI_PLOT_X+UI_PLOT_W;i+=6) face.Rect(i,base,3,1,pal.border);
   for(int i=0;i<4;i++)
   {
      long time=uiPlotStart+(uiPlotEnd-uiPlotStart)*i/3;
      long span=uiPlotEnd-uiPlotStart;
      string label=UiDate(time,span>=86400000,span>31536000000);
      if(span<240000) label=BeijingTimeText((datetime)(time/1000));
      int x=UI_PLOT_X+UI_PLOT_W*i/3;
      int l=(i==0 ? x : (i==3 ? x-57 : x-29));
      UiText(label,l,335,58,19,pal.muted,11,i==0 ? UI_LEFT : i==3 ? UI_RIGHT : UI_CENTER);
   }
   int n=ArraySize(uiStats.points);
   int probe=desk.probe;
   if(n>0)
   {
      int idx=probe>=0 && probe<n ? probe : n-1;
      int x=UI_PLOT_X+UiPlotX(uiStats.points[idx].time_msc),y=UiPlotY(uiStats.points[idx].value);
      if(probe==idx)
      {
         face.Rect(x,UI_PLOT_TOP,1,UI_PLOT_H,pal.muted);
         int l=x<173 ? 109 : 13;
         face.Box(l,197,198,28,pal.head,pal.border);
         string title=UiDate(uiStats.points[idx].time_msc)+" "+UiDate(uiStats.points[idx].time_msc,false);
         UiText(title+"   "+UiCash(uiStats.points[idx].value)+" "+uiStats.view.currency,l+5,197,188,28,pal.text,11,UI_CENTER,true);
      }
      face.Rect(x-4,y-4,9,9,pal.bg,255,5); face.Rect(x-3,y-3,7,7,c,255,4);
   }
   UiRegister("curve",10,191,300,166);
}

void UiStatsNow()
{
   int y=cfg.details ? 416 : 424;
   UiRule(y);
   if(cfg.details)
   {
      UiPair("余额",uiStats.view.account_ok ? UiNumberText(uiStats.view.balance) : "—",y+4,pal.text,31);
      UiPair("净值",uiStats.view.account_ok ? UiNumberText(uiStats.view.equity) : "—",y+35,pal.text,31);
   }
   int top=cfg.details ? y+66 : y+12;
   UiText("浮盈亏",14,top,96,32,pal.muted);
   UiText(uiStats.view.float_ok ? UiCash(uiStats.view.floating) : "—",103,top,203,32,
          uiStats.view.float_ok ? UiTone(uiStats.view.floating) : pal.text,16,UI_RIGHT,true);
}

void UiStatsSummary()
{
   UiText(UiCash(uiStats.view.net),13,144,151,44,UiTone(uiStats.view.net),25,UI_LEFT,true);
   UiText(uiStats.view.currency,166,151,41,32,pal.muted,12);
   UiButton("deals","平仓 "+UiInt(uiStats.view.exits)+" 笔  ›",205,149,103,33,BTN_NORMAL,12);
   UiProfitPlot();
   UiRule(362);
   UiText("盈利  "+UiInt(uiStats.view.wins),14,365,92,32,pal.up,13,UI_LEFT,true);
   UiText("亏损  "+UiInt(uiStats.view.losses),108,365,104,32,pal.down,13,UI_CENTER,true);
   UiText("保本  "+UiInt(uiStats.view.evens),214,365,92,32,pal.muted,13,UI_RIGHT,true);
   int total=uiStats.view.exits;
   face.Rect(14,398,292,5,total>0 ? pal.muted : pal.line,255,2);
   if(total>0)
   {
      int first=(int)MathRound(292.0*uiStats.view.wins/total);
      int last=(int)MathRound(292.0*(uiStats.view.wins+uiStats.view.losses)/total);
      face.Rect(14,398,first,5,pal.up); face.Rect(14+first,398,last-first,5,pal.down);
   }
   UiStatsNow();
}

void UiDeals()
{
   int n=ArraySize(uiStats.rows);
   UiPageStart(n,UI_ROWS);
   UiButton("summary","‹  概览",12,148,68,30);
   UiText("平仓 "+UiInt(n)+" 笔",85,148,90,30,pal.text,12);
   UiText(UiCash(uiStats.view.closed_net)+" "+uiStats.view.currency,174,148,132,30,UiTone(uiStats.view.closed_net),13,UI_RIGHT,true);
   if(uiDeal>=0 && uiDeal<n)
   {
      StRow r=uiStats.rows[uiDeal];
      UiPair("成交号","#"+UiTicket(r.ticket),197);
      UiPair("品种",r.symbol,233);
      UiPair("平仓时间",TimeToString((datetime)(r.time_msc/1000+28800),TIME_DATE|TIME_SECONDS),269);
      UiPair("原持仓",r.side>0 ? "多" : "空",305);
      UiPair("平仓手数",r.lots>0 ? UiCompact(r.lots,8) : "—",341);
      UiPair("开仓均价",r.open>0 ? UiCompact(r.open,8) : "—",377);
      UiPair("平仓价",r.close>0 ? UiCompact(r.close,8) : "—",413);
      UiPair("净盈亏",UiCash(r.net)+" "+uiStats.view.currency,449,UiTone(r.net));
      UiButton("dealBack","返回平仓明细",12,486,296,27);
      return;
   }
   UiText("平仓时间",12,185,56,24,pal.muted,11);
   UiText("品种",72,185,68,24,pal.muted,11);
   UiText("方向",141,185,32,24,pal.muted,11,UI_CENTER);
   UiText("手数",175,185,44,24,pal.muted,11,UI_RIGHT);
   UiText("盈亏",222,185,84,24,pal.muted,11,UI_RIGHT);
   if(n==0) UiText("本期暂无记录",14,264,292,38,pal.muted,14,UI_CENTER);
   for(int i=0;i<UI_ROWS && i+desk.offset<n;i++)
   {
      int index=n-1-i-desk.offset;
      StRow r=uiStats.rows[index];
      int y=210+i*38;
      string key="deal."+UiTicket(r.ticket);
      if(desk.hover==key) face.Rect(10,y,300,38,pal.head);
      UiRule(y);
      UiText(UiDate(r.time_msc),12,y+1,56,18,pal.text,11);
      UiText(UiDate(r.time_msc,false),12,y+18,56,17,pal.muted,11);
      UiText(r.symbol,71,y,69,38,pal.text,12);
      UiText(r.side>0 ? "多" : "空",141,y,32,38,r.side>0 ? pal.up : pal.down,12,UI_CENTER);
      UiText(r.lots>0 ? UiCompact(r.lots,8) : "—",175,y,44,38,pal.text,12,UI_RIGHT);
      UiText(UiCash(r.net),222,y,84,38,UiTone(r.net),12,UI_RIGHT,true);
      UiRegister(key,11,y,298,38);
   }
   UiPager(n,UI_ROWS,485);
}

void UiOverview()
{
   const string label[4]={"今日","近 7 天","近 30 天","全部"};
   const int days[4]={1,7,30,0};
   face.Rect(12,84,296,30,pal.head,255,3);
   for(int i=0;i<4;i++)
      UiButton("range."+UiInt(days[i]),label[i],12+i*74,84,74,30,cfg.days==days[i] ? BTN_ON : BTN_PLAIN,12);
   UiText(desk.detail ? "全账户平仓明细" : "全账户累计盈亏",13,118,139,27,pal.muted,13);
   UiText("北京时间  "+BeijingTimeText(desk.utc),150,118,157,27,pal.accent,12,UI_RIGHT,true);
   if(desk.offline || !uiStats.view.connected)
   {
      UiText(desk.offline ? "模拟断线" : "未连接",12,251,296,49,pal.muted,15,UI_CENTER);
      return;
   }
   if(!uiStats.view.history_ok)
   {
      UiText("正在等待账户历史数据",12,250,296,40,pal.muted,14,UI_CENTER);
      UiStatsNow(); return;
   }
   if(desk.detail) UiDeals();
   else UiStatsSummary();
}
#endif
