#ifndef XMT_PLANNER_MQH
#define XMT_PLANNER_MQH
#include "OrderPad.mqh"

struct UiOverlayMap
{
   bool active,allowed;
   int at[3],chip[3],width,height,tagX,topBound;
   double high,low;
};

UiBitmap guide;
UiOverlayMap map;
UiLevels uiDragStart;
int uiDragLine=-1,uiDragY=0;
double uiDragPrice=0,uiPricePerPx=0;

int UiMapY(const double value)
{
   double fraction=(map.high-value)/(map.high-map.low);
   return (int)MathRound(MathMax(-1.0,MathMin(2.0,fraction))*(map.height-1));
}

int UiMapClip(const int y)
{
   return (int)MathMax(0,MathMin(map.height-1,y));
}

void UiEndGuide()
{
   map.active=false;
   guide.Drop();
}

// 真实价格线始终落在对应刻度。三个文字手柄分开排列，用短线连到各自价位。
void UiArrangeChips()
{
   int order[3]={0,1,2};
   for(int i=0;i<2;i++) for(int j=i+1;j<3;j++)
   {
      if(map.at[order[i]]<=map.at[order[j]]) continue;
      int tmp=order[j]; order[j]=order[i]; order[i]=tmp;
   }
   int upper=desk.cw-guide.Px(map.width)<guide.Px(255) && cfg.clock ? 82 : 29;
   upper=(int)MathMin(MathMax(upper,map.topBound),map.height-125);
   for(int i=0;i<3;i++)
   {
      int k=order[i];
      map.chip[k]=(int)MathMax(upper,MathMin(map.height-21-(2-i)*31,map.at[k]));
      upper=map.chip[k]+31;
   }
}

void UiMarkedOrder(const int left,const int w,const double scale)
{
   if(ArraySize(uiOrders)==0) {UiEndGuide(); return;}
   TxOrder o=uiOrders[0];
   int y=UiMapY(o.entry);
   if(y<27 || y>=map.height-15) {UiEndGuide();return;}
   color c=o.side>0 ? pal.up : pal.down;
   if(!guide.Start(desk.prefix+"Plan",w,26,scale,pal.bg,0)) {UiEndGuide();return;}
   for(int i=0;i<w;i+=9) guide.Rect(i,12,5,1,c);
   int tag=(int)MathMin(w,243);
   guide.Box(w-tag,1,tag,24,pal.bg,c);
   guide.Label((cfg.practice ? "演练 · " : "")+_Symbol+"  "+o.label+"  "+UiPrice(o.entry),
               w-tag+4,1,tag-8,24,c,12,UI_CENTER,true);
   guide.Show(left,guide.Px(y-13),21);
}

void UiDrawGuide()
{
   map.active=false;
   bool drafting=UiPlanning();
   bool marker=!drafting && !desk.fold && desk.page==PAGE_TRADE && desk.menu==MENU_NONE &&
               uiQuote.connected && ArraySize(uiOrders)>0;
   if(!drafting && !marker) {UiEndGuide(); return;}
   map.high=ChartGetDouble(0,CHART_PRICE_MAX,0);
   map.low=ChartGetDouble(0,CHART_PRICE_MIN,0);
   double scale=MathMax(0.50,MathMin(2.0,desk.scale));
   map.height=(int)MathFloor(desk.ch/scale);
   int margin=(int)MathRound(scale*12),edge=(int)MathRound(scale*74);
   int freeLeft=desk.chartX-2*margin;
   int freeRight=desk.cw-desk.chartX-face.Width()-margin-edge;
   int space=(int)MathMax(freeLeft,freeRight);
   if(space<165*scale)
   {
      margin=(int)MathMax(2,MathRound(scale*3)); edge=margin;
      freeLeft=desk.chartX-2*margin;
      freeRight=desk.cw-desk.chartX-face.Width()-margin-edge;
      space=(int)MathMax(freeLeft,freeRight);
   }
   if(space<92*scale || map.height<175 || map.high<=map.low) {UiEndGuide();return;}
   int w=(int)MathMin(483,MathMin(space/scale,4100000.0/(desk.ch*scale)));
   int left=freeRight>=freeLeft ? desk.cw-edge-(int)MathRound(w*scale) :
             desk.chartX-margin-(int)MathRound(w*scale);
   if(w<92) {UiEndGuide();return;}
   map.topBound=(ChartGetInteger(0,CHART_SHOW_ONE_CLICK) && left<246*ChartDpiScale()) ?
                (int)MathCeil(108*ChartDpiScale()/scale)+18 : 0;
   if(marker) {UiMarkedOrder(left,w,scale);return;}
   UiLevels p=UiPlan();
   if(p.entry<=0 || p.sl<=0 || p.tp<=0 || MathMax(p.entry,MathMax(p.sl,p.tp))>uiQuote.bid*5)
   {
      UiEndGuide(); return;
   }
   if(!guide.Start(desk.prefix+"Plan",w,map.height,scale,pal.bg,0)) {UiEndGuide();return;}
   map.width=w;
   map.at[0]=UiMapY(p.entry); map.at[1]=UiMapY(p.sl); map.at[2]=UiMapY(p.tp);
   int entry=UiMapClip(map.at[0]);
   TxPreview v;
   map.allowed=UiLimitPreview(true,v);
   bool full=w>=280;
   int tagWidth=(int)MathMin(full ? 225 : 145,w-39);
   map.tagX=w-tagWidth-33;
   UiArrangeChips();
   for(int i=1;i<=2;i++)
   {
      int far=UiMapClip(map.at[i]);
      guide.Rect(1,(int)MathMin(far,entry),w-35,(int)MathAbs(far-entry),i==2 ? pal.up : pal.down,46);
   }
   for(int i=0;i<3;i++)
   {
      color ink=i==0 ? pal.accent : i==1 ? pal.down : pal.up;
      int cy=map.chip[i],actual=UiMapClip(map.at[i]);
      int end=(int)MathMax(4,map.tagX-20);
      if(map.at[i]>=0 && map.at[i]<map.height) guide.Rect(1,actual,w-35,i==0 ? 2 : 1,ink,224);
      guide.Line(end,actual,map.tagX,cy,ink,1);
      guide.Box(map.tagX,cy-13,tagWidth,26,pal.bg,ink,3);
      double price=i==0 ? p.entry : i==1 ? p.sl : p.tp;
      string name=i==0 ? "入场" : i==1 ? "止损" : "止盈";
      if(map.at[i]<0 || map.at[i]>=map.height) name=(map.at[i]<0 ? "↑ " : "↓ ")+name;
      string label=name+"  "+UiPrice(price);
      if(full && UiSide(p)!=0)
      {
         if(i==0) label=(UiSide(p)==1 ? "多 " : "空 ")+label+"   1 : "+DoubleToString(v.ratio,2);
         else if(v.estimated) label+="   "+UiCash(i==1 ? v.loss : v.gain)+" "+uiQuote.currency;
      }
      guide.Label(label,map.tagX+2,cy-13,tagWidth-4,26,ink,12,UI_CENTER,true);
   }
   color bg=map.allowed ? pal.accent : pal.button;
   int cx=w-15,cy=map.chip[0];
   guide.Rect(cx-14,cy-13,28,26,bg,255,4);
   color fg=map.allowed ? UiContrast(bg) : pal.muted;
   guide.Line(cx-7,cy,cx-2,cy+5,fg,2);
   guide.Line(cx-2,cy+5,cx+7,cy-5,fg,2);
   map.active=guide.Show(left,0,40);
}

string UiPlanHit(const int px,const int py)
{
   if(!map.active || !guide.Inside(px,py) || !UiPlanning()) return "";
   int x=guide.Logical(px-guide.Left()),y=guide.Logical(py-guide.Top());
   if(x>=map.width-30 && MathAbs(y-map.chip[0])<=13)
      return map.allowed ? "plan.send" : "";
   if(x>=map.tagX && x<map.width-32)
      for(int i=0;i<3;i++) if(MathAbs(y-map.chip[i])<=13) return "drag."+UiInt(i);
   if(x>=map.width-32) return "";
   int best=-1,gap=8;
   for(int i=0;i<3;i++)
   {
      int d=(int)MathAbs(y-map.at[i]);
      if(d<gap) {gap=d; best=i;}
   }
   return best>=0 ? "drag."+UiInt(best) : "";
}

void UiStartGuide(const int line,const int y)
{
   uiDragStart=UiPlan();
   uiDragLine=line; uiDragY=y;
   uiDragPrice=line==0 ? uiDragStart.entry : line==1 ? uiDragStart.sl : uiDragStart.tp;
   uiPricePerPx=(map.high-map.low)/MathMax(1,guide.Height()-1);
}

void UiMoveGuide(const int y)
{
   if(!map.active || !UiPlanning() || uiDragLine<0 || uiDragLine>2) return;
   double price=uiDragPrice-(y-uiDragY)*uiPricePerPx;
   price=TxPrice(uiQuote,MathMax(uiQuote.tickSize,MathMin(map.high,MathMax(map.low,price))));
   UiLevels value;
   UiDragLevel(uiDragStart,uiDragLine,price,uiQuote.bid,uiQuote.ask,value);
   if(value.entry<=0 || value.sl<=0 || value.tp<=0) return;
   UiSetPlan(value);
}
#endif
