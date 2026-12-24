#ifndef XMT_CHART_OBJECTS_MQH
#define XMT_CHART_OBJECTS_MQH

#include "PanelModel.mqh"

double ChartDpiScale()
{
   return MathMax(1.0,MathMin(3.0,TerminalInfoInteger(TERMINAL_SCREEN_DPI)/96.0));
}

struct UiPalette
{
   color bg,head,button,hover,border,line,text,muted,accent,up,down,field,danger;
};

void UiTheme(const int theme,const bool reverse,UiPalette &p)
{
   if(theme==1)
   {
      p.bg=clrWhite; p.head=C'231,239,246'; p.button=C'243,246,250'; p.hover=C'225,235,244';
      p.border=C'184,198,214'; p.line=C'220,228,239'; p.text=C'16,34,53'; p.muted=C'88,107,126';
      p.accent=C'0,126,135'; p.up=C'0,121,102'; p.down=C'196,44,71'; p.field=C'248,251,253';
   }
   else if(theme==2)
   {
      p.bg=C'25,27,30'; p.head=C'39,41,46'; p.button=C'42,45,50'; p.hover=C'59,61,67';
      p.border=C'82,86,96'; p.line=C'54,59,66'; p.text=C'245,246,248'; p.muted=C'184,189,197';
      p.accent=C'136,217,157'; p.up=C'110,222,158'; p.down=C'255,135,149'; p.field=C'10,12,14';
   }
   else
   {
      p.bg=C'30,34,45'; p.head=C'37,42,56'; p.button=C'44,51,68'; p.hover=C'54,63,84';
      p.border=C'67,77,100'; p.line=C'52,60,79'; p.text=C'240,243,250'; p.muted=C'178,185,202';
      p.accent=C'130,170,255'; p.up=C'66,204,186'; p.down=C'255,114,118'; p.field=C'19,23,34';
   }
   if(reverse)
   {
      p.up=theme==1 ? C'196,42,67' : C'255,120,132';
      p.down=theme==1 ? C'0,117,76' : C'76,211,152';
   }
   p.danger=C'195,54,76';
}

color UiMix(const color a,const color b,const double ratio)
{
   int x=(int)a,y=(int)b;
   int r=(int)MathRound((x&255)*(1-ratio)+(y&255)*ratio);
   int g=(int)MathRound(((x>>8)&255)*(1-ratio)+((y>>8)&255)*ratio);
   int z=(int)MathRound(((x>>16)&255)*(1-ratio)+((y>>16)&255)*ratio);
   return (color)(r|(g<<8)|(z<<16));
}

color UiContrast(const color c)
{
   int x=(int)c;
   return (x&255)*299+((x>>8)&255)*587+((x>>16)&255)*114>=150000 ? C'10,20,34' : clrWhite;
}

enum UiAlign {UI_LEFT,UI_CENTER,UI_RIGHT};

// 不同 Windows 字体的单元格高度和汉字方框宽度不同。测量一次再换算像素字号。
int UiFontPixels(const int pixels)
{
   static double factor=0;
   if(factor<=0)
   {
      uint w=0,h=0;
      if(TextSetFont("Microsoft YaHei UI",64,FW_NORMAL,0) && TextGetSize("交易助手",w,h) && w>0)
         factor=MathMax(0.85,MathMin(1.70,256.0/w));
      else factor=1.0;
   }
   return (int)MathMax(1,MathRound(pixels*factor));
}

// 每个表面只维护一个本实例的 OBJ_BITMAP_LABEL，避免报价刷新时重建数十个对象。
class UiBitmap
{
private:
   string m_name,m_resource,m_link;
   uint m_pixels[];
   int m_w,m_h,m_x,m_y,m_oldW,m_oldH;
   bool m_bound;
   double m_scale;

   void RectPx(int x,int y,int right,int bottom,const uint ink)
   {
      x=(int)MathMax(0,x); y=(int)MathMax(0,y);
      right=(int)MathMin(m_w,right); bottom=(int)MathMin(m_h,bottom);
      if(x>=right || y>=bottom) return;
      for(int i=y;i<bottom;i++) ArrayFill(m_pixels,i*m_w+x,right-x,ink);
   }
public:
   int Px(const int n) {return (int)MathRound(n*m_scale);}
   int Logical(const int n) {return (int)MathFloor(n/m_scale);}
   int Left() {return m_x;}
   int Top() {return m_y;}
   int Width() {return m_w;}
   int Height() {return m_h;}
   bool Inside(const int x,const int y)
   {
      return m_bound && x>=m_x && x<m_x+m_w && y>=m_y && y<m_y+m_h;
   }

   bool Start(const string name,const int w,const int h,const double scale,const color bg,
              const uchar opacity=255)
   {
      if(w<1 || h<1 || scale<=0) return false;
      m_name=name; m_resource="::"+name;
      m_scale=scale; m_w=Px(w); m_h=Px(h);
      if(m_w<=0 || m_h<=0 || (long)m_w*m_h>=4194304) return false;
      if(ArrayResize(m_pixels,m_w*m_h)!=m_w*m_h) return false;
      ArrayInitialize(m_pixels,ColorToARGB(bg,opacity));
      return true;
   }

   void Rect(int x,int y,int w,int h,const color c,const uchar opacity=255,const int radius=0)
   {
      if(w<=0 || h<=0) return;
      uint ink=ColorToARGB(c,opacity);
      int l=Px(x),r=Px(x+w),t=Px(y),b=Px(y+h);
      int rad=(int)MathMin(Px(radius),MathMin((r-l)/2,(b-t)/2));
      RectPx(l,t+rad,r,b-rad,ink);
      for(int i=0;i<rad;i++)
      {
         double dy=rad-i-0.5;
         int dx=(int)MathRound(rad-MathSqrt(rad*rad-dy*dy));
         RectPx(l+dx,t+i,r-dx,t+i+1,ink);
         RectPx(l+dx,b-i-1,r-dx,b-i,ink);
      }
   }

   void Box(const int x,const int y,const int w,const int h,const color bg,const color edge,
            const int radius=3)
   {
      Rect(x,y,w,h,edge,255,radius);
      Rect(x+1,y+1,w-2,h-2,bg,255,(int)MathMax(0,radius-1));
   }

   void Line(const int x1,const int y1,const int x2,const int y2,const color c,const int width=1)
   {
      int a=Px(x1),b=Px(y1),dx=Px(x2)-a,dy=Px(y2)-b;
      int n=(int)MathMax(1,MathMax(MathAbs(dx),MathAbs(dy)));
      int thick=(int)MathMax(1,Px(width)),half=thick/2;
      uint ink=ColorToARGB(c);
      for(int k=0;k<=n;k++)
      {
         int l=a+(int)MathRound((double)dx*k/n)-half;
         int t=b+(int)MathRound((double)dy*k/n)-half;
         RectPx(l,t,l+thick,t+thick,ink);
      }
   }

   // 盈亏曲线单独做像素覆盖率混合，保留每个像素对应的回撤极值。
   void Stroke(const int x1,const int y1,const int x2,const int y2,const color c)
   {
      int x=Px(x1),y=Px(y1),dx=Px(x2)-x,dy=Px(y2)-y;
      bool steep=MathAbs(dy)>MathAbs(dx);
      int n=(int)MathMax(1,MathMax(MathAbs(dx),MathAbs(dy)));
      double radius=0.83*m_scale+0.5;
      int reach=(int)MathCeil(radius);
      uint ink=ColorToARGB(c);
      for(int i=0;i<=n;i++)
      {
         int fixed=(steep ? y : x)+(int)MathRound((double)(steep ? dy : dx)*i/n);
         double moving=(steep ? x : y)+(double)(steep ? dx : dy)*i/n;
         int mid=(int)MathRound(moving);
         for(int j=mid-reach;j<=mid+reach;j++)
         {
            int l=steep ? j : fixed,t=steep ? fixed : j;
            if(l<0 || l>=m_w || t<0 || t>=m_h) continue;
            int a=(int)MathRound(255*MathMin(1.0,radius-MathAbs(j-moving)));
            if(a<=0) continue;
            int offset=t*m_w+l;
            uint bg=m_pixels[offset],result=0xFF000000;
            for(int b=0;b<24;b+=8)
            {
               int v=((int)((ink>>b)&255)*a+(int)((bg>>b)&255)*(255-a)+127)/255;
               result|=((uint)v)<<b;
            }
            m_pixels[offset]=result;
         }
      }
   }

   // 先按字段宽度缩字号，再省略超长文本，长品种名和金额不会盖住相邻操作。
   void Label(string text,int x,int y,int w,int h,color c,int size=13,
              UiAlign align=UI_LEFT,bool bold=false)
   {
      if(StringLen(text)==0 || w<=0 || h<=0) return;
      int maxW=Px(w),points=Px(size),low=(int)MathMax(Px(9),points-Px(4));
      uint flags=bold ? FW_BOLD : FW_NORMAL;
      uint tw=0,th=0;
      for(;;)
      {
         int actual=UiFontPixels(points);
         if(!TextSetFont("Microsoft YaHei UI",actual,flags,0))
            TextSetFont("Microsoft YaHei",actual,flags,0);
         if(!TextGetSize(text,tw,th)) return;
         if((int)tw<=maxW || points<=low) break;
         points--;
      }
      if((int)tw>maxW)
      {
         string src=text;
         int count=StringLen(src);
         while(count>0 && (int)tw>maxW)
         {
            count--;
            text=StringSubstr(src,0,count)+"…";
            if(!TextGetSize(text,tw,th)) return;
         }
      }
      int l=Px(x)+(align==UI_CENTER ? (maxW-(int)tw)/2 : align==UI_RIGHT ? maxW-(int)tw : 0);
      int t=Px(y)+(Px(h)-(int)th)/2;
      TextOut(text,l,t,TA_LEFT|TA_TOP,m_pixels,m_w,m_h,ColorToARGB(c),COLOR_FORMAT_ARGB_NORMALIZE);
   }

   bool Linked()
   {
      return m_bound && m_name!="" && ObjectFind(0,m_name)==0 && m_link!="" &&
             ObjectGetString(0,m_name,OBJPROP_BMPFILE,0)==m_link;
   }

   bool Visible()
   {
      return Linked() && ObjectGetInteger(0,m_name,OBJPROP_XDISTANCE)==m_x &&
             ObjectGetInteger(0,m_name,OBJPROP_YDISTANCE)==m_y &&
             ObjectGetInteger(0,m_name,OBJPROP_XSIZE)==m_w &&
             ObjectGetInteger(0,m_name,OBJPROP_YSIZE)==m_h &&
             ObjectGetInteger(0,m_name,OBJPROP_CORNER)==CORNER_LEFT_UPPER &&
             ObjectGetInteger(0,m_name,OBJPROP_ANCHOR)==ANCHOR_LEFT_UPPER &&
             ObjectGetInteger(0,m_name,OBJPROP_TIMEFRAMES)==OBJ_ALL_PERIODS;
   }

   bool Move(const int x,const int y)
   {
      if(!Linked()) return false;
      if(!ObjectSetInteger(0,m_name,OBJPROP_XDISTANCE,x) ||
         !ObjectSetInteger(0,m_name,OBJPROP_YDISTANCE,y)) return false;
      m_x=x; m_y=y;
      return true;
   }

   bool Show(const int x,const int y,const int priority=100)
   {
      if(!ResourceCreate(m_resource,m_pixels,m_w,m_h,0,0,0,COLOR_FORMAT_ARGB_NORMALIZE))
         return false;
      if(ObjectFind(0,m_name)<0)
      {
         m_bound=false;
         if(!ObjectCreate(0,m_name,OBJ_BITMAP_LABEL,0,0,0)) return false;
         bool ok=ObjectSetInteger(0,m_name,OBJPROP_CORNER,CORNER_LEFT_UPPER) &&
                 ObjectSetInteger(0,m_name,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER) &&
                 ObjectSetInteger(0,m_name,OBJPROP_BACK,false) &&
                 ObjectSetInteger(0,m_name,OBJPROP_ZORDER,priority) &&
                 ObjectSetInteger(0,m_name,OBJPROP_SELECTABLE,false) &&
                 ObjectSetInteger(0,m_name,OBJPROP_SELECTED,false) &&
                 ObjectSetInteger(0,m_name,OBJPROP_HIDDEN,true) &&
                 ObjectSetInteger(0,m_name,OBJPROP_TIMEFRAMES,OBJ_ALL_PERIODS) &&
                 ObjectSetString(0,m_name,OBJPROP_TOOLTIP,"\n");
         if(!ok) {ObjectDelete(0,m_name);return false;}
         m_oldW=0; m_oldH=0; m_x=-1; m_y=-1;
      }
      else if(!Linked()) return false;
      if(m_w!=m_oldW || m_h!=m_oldH)
      {
         if(!ObjectSetString(0,m_name,OBJPROP_BMPFILE,0,m_resource) ||
            !ObjectSetString(0,m_name,OBJPROP_BMPFILE,1,m_resource) ||
            !ObjectSetInteger(0,m_name,OBJPROP_XSIZE,m_w) ||
            !ObjectSetInteger(0,m_name,OBJPROP_YSIZE,m_h))
         {
            ObjectDelete(0,m_name); m_bound=false;
            return false;
         }
         m_link=ObjectGetString(0,m_name,OBJPROP_BMPFILE,0);
         if(m_link=="") {ObjectDelete(0,m_name);m_bound=false;return false;}
         m_bound=true; m_oldW=m_w; m_oldH=m_h;
      }
      return Move(x,y);
   }

   void Drop()
   {
      if(Linked()) ObjectDelete(0,m_name);
      if(m_resource!="") ResourceFree(m_resource);
      m_bound=false; m_name=""; m_resource=""; m_link="";
      m_w=0; m_h=0; m_x=0; m_y=0; m_oldW=0; m_oldH=0;
      ArrayFree(m_pixels);
   }
};
#endif
