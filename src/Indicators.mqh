#ifndef XMT_INDICATORS_MQH
#define XMT_INDICATORS_MQH

// 0..5 为 EMA，6..11 为 MA，12..14 为布林带上、中、下轨。
// 周期与开关联动所有主题，手选颜色仅覆盖相应主题。黑色 0 是有效颜色。
struct IndSettings
{
   bool enabled[12];
   int period[12];
   bool bb;
   color colors[3][15];
};

bool IndValidPeriod(const int value)
{
   return value>=1 && value<=500;
}

void IndReset(IndSettings &s,const int theme,const int kind)
{
   if(theme<0 || theme>2 || kind<0 || kind>2) return;
   const int lengths[12]={9,21,34,55,89,144,5,10,20,60,120,250};
   for(int i=kind*6;i<MathMin(kind*6+6,15);i++)
   {
      s.colors[theme][i]=clrNONE;
      if(i>=12) continue;
      s.enabled[i]=(i<2);
      s.period[i]=lengths[i];
   }
   if(kind==2) s.bb=false;
}

void IndDefaults(IndSettings &s)
{
   for(int kind=0;kind<3;kind++) IndReset(s,0,kind);
   for(int t=1;t<3;t++)
      for(int i=0;i<15;i++) s.colors[t][i]=clrNONE;
}

color IndDefaultColor(const int theme,const int line)
{
   static const color palette[3][15]=
   {
      {C'237,183,77',C'112,157,255',C'233,131,217',C'167,215,115',C'123,227,239',C'255,135,107',
       C'255,173,119',C'96,207,255',C'205,136,236',C'244,223,114',C'176,164,255',C'107,226,162',
       C'188,160,255',C'80,213,232',C'188,160,255'},
      {C'153,98,17',C'61,97,192',C'172,55,119',C'9,116,83',C'147,73,184',C'194,73,48',
       C'0,103,128',C'129,86,168',C'137,92,35',C'74,115,29',C'180,40,71',C'36,85,161',
       C'115,68,189',C'7,119,105',C'115,68,189'},
      {C'255,190,70',C'111,155,254',C'228,144,255',C'125,231,203',C'255,121,160',C'166,225,90',
       C'255,133,97',C'106,222,255',C'240,152,211',C'218,225,108',C'169,152,255',C'99,237,173',
       C'78,212,255',C'255,143,88',C'78,212,255'}
   };
   if(theme<0 || theme>2 || line<0 || line>=15) return clrNONE;
   return palette[theme][line];
}

color IndColor(const IndSettings &s,const int theme,const int line)
{
   if(theme<0 || theme>2 || line<0 || line>=15) return clrNONE;
   color c=s.colors[theme][line];
   // clrNONE 与失效偏好值都回退到主题配色，仅接受 24 位 RGB。
   return (uint)c>0x00FFFFFF ? IndDefaultColor(theme,line) : c;
}

color IndCandle(const int theme,const bool reverse,const bool up)
{
   if(reverse)
   {
      if(theme==1) return up ? C'196,42,67' : C'0,117,76';
      return up ? C'255,120,132' : C'76,211,152';
   }
   if(theme==1) return up ? C'4,141,129' : C'223,70,88';
   if(theme==2) return up ? C'0,222,55' : C'250,250,250';
   return up ? C'38,166,154' : C'239,83,80';
}

// CopyRates 的物理顺序由旧到新。与原型一致，EMA 用首个完整窗口的 SMA 起算。
bool IndAverage(const MqlRates &rates[],const int n,const bool ema,double &out[])
{
   int count=ArraySize(rates);
   if(!IndValidPeriod(n) || ArrayResize(out,count)!=count) return false;
   double sum=0.0,alpha=2.0/(n+1);
   for(int i=0;i<count;i++)
   {
      if(ema && i>=n)
      {
         out[i]=out[i-1]+alpha*(rates[i].close-out[i-1]);
         continue;
      }
      sum+=rates[i].close;
      if(i>=n) sum-=rates[i-n].close;
      out[i]=(i<n-1 ? EMPTY_VALUE : sum/n);
   }
   return true;
}

bool IndBands(const MqlRates &rates[],double &upper[],double &middle[],double &lower[])
{
   int count=ArraySize(rates);
   if(!IndAverage(rates,20,false,middle) || ArrayResize(upper,count)!=count ||
      ArrayResize(lower,count)!=count) return false;
   for(int i=0;i<count;i++)
   {
      if(i<19)
      {
         upper[i]=lower[i]=EMPTY_VALUE;
         continue;
      }
      double squared=0.0;
      for(int j=i-19;j<=i;j++)
      {
         double diff=rates[j].close-middle[i];
         squared+=diff*diff;
      }
      double delta=2.0*MathSqrt(squared/20.0);
      upper[i]=middle[i]+delta;
      lower[i]=middle[i]-delta;
   }
   return true;
}

bool IndSelfCheck()
{
   IndSettings s;
   IndDefaults(s);
   if(!s.enabled[0] || !s.enabled[1] || s.enabled[2] || s.bb ||
      s.period[0]!=9 || s.period[1]!=21 || s.period[11]!=250) return false;
   s.colors[0][8]=0;
   s.colors[1][8]=C'1,2,3';
   IndReset(s,1,1);
   if(IndColor(s,0,8)!=0 || IndColor(s,1,8)!=IndDefaultColor(1,8)) return false;
   MqlRates rates[];
   double upper[];
   double mean[];
   double lower[];
   if(ArrayResize(rates,20)!=20) return false;
   for(int i=0;i<20;i++) rates[i].close=i+1;
   if(!IndBands(rates,upper,mean,lower) || lower[18]!=EMPTY_VALUE ||
      MathAbs(mean[19]-10.5)>1e-9 || MathAbs(upper[19]-22.03256259467)>1e-9 ||
      MathAbs(lower[19]+1.03256259467)>1e-9) return false;
   rates[3].close=10;
   return IndAverage(rates,3,true,mean) && mean[2]==2.0 && mean[3]==6.0 &&
          IndAverage(rates,3,false,mean) && mean[3]==5.0;
}

// 仅管理当前图表的外观。快照全部读取成功后才能改动，反初始化时不覆盖用户后续改动。
const ENUM_CHART_PROPERTY_INTEGER IndProperties[16]=
{
   CHART_MODE,CHART_FOREGROUND,CHART_SHOW_GRID,CHART_SHOW_VOLUMES,
   CHART_COLOR_BACKGROUND,CHART_COLOR_FOREGROUND,CHART_COLOR_GRID,CHART_COLOR_VOLUME,
   CHART_COLOR_CHART_UP,CHART_COLOR_CHART_DOWN,CHART_COLOR_CHART_LINE,
   CHART_COLOR_CANDLE_BULL,CHART_COLOR_CANDLE_BEAR,
   CHART_COLOR_BID,CHART_COLOR_ASK,CHART_COLOR_LAST
};

struct IndViewport
{
   int width,height,start,left,right,top,bottom,tail;
   double high,low;
};

class IndEngine
{
private:
   string m_name;
   long m_saved[16],m_applied[16];
   string m_links[];
   int m_theme;
   IndSettings m_style;
   IndViewport m_view;
   MqlRates m_rates[];
   MqlRates m_previous[];
   uint m_pixels[];

   void Restore()
   {
      for(int i=0;i<ArraySize(IndProperties);i++)
      {
         if(m_applied[i]!=m_saved[i] && ChartGetInteger(0,IndProperties[i])==m_applied[i])
            ChartSetInteger(0,IndProperties[i],m_saved[i]);
         m_applied[i]=m_saved[i];
      }
   }

   string TileName(const int index)
   {
      if(index==0) return m_name;
      return m_name+"."+IntegerToString(index);
   }

   bool Linked(const int index)
   {
      return ObjectGetString(0,TileName(index),OBJPROP_BMPFILE,0)==m_links[index];
   }

   void RemoveTiles()
   {
      for(int i=ArraySize(m_links)-1;i>=0;i--)
      {
         string name=TileName(i);
         if(Linked(i)) ObjectDelete(0,name);
         ResourceFree("::"+name);
      }
      ArrayFree(m_links);
   }

   bool Clear()
   {
      bool changed=(ArraySize(m_links)>0);
      RemoveTiles();
      ArrayFree(m_previous);
      ArrayFree(m_rates);
      ArrayFree(m_pixels);
      return changed;
   }

   bool CreateTile(const string name,const int x,const int w,const int h)
   {
      string resource="::"+name;
      if(!ObjectCreate(0,name,OBJ_BITMAP_LABEL,0,0,0)) return false;
      bool ready=ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER) &&
             ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER) &&
             ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x) &&
             ObjectSetInteger(0,name,OBJPROP_YDISTANCE,0) &&
             ObjectSetInteger(0,name,OBJPROP_BACK,true) &&
             ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false) &&
             ObjectSetInteger(0,name,OBJPROP_SELECTED,false) &&
             ObjectSetInteger(0,name,OBJPROP_HIDDEN,true) &&
             ObjectSetInteger(0,name,OBJPROP_ZORDER,0) &&
             ObjectSetString(0,name,OBJPROP_TOOLTIP,"\n") &&
             ObjectSetString(0,name,OBJPROP_BMPFILE,0,resource) &&
             ObjectSetString(0,name,OBJPROP_BMPFILE,1,resource) &&
             ObjectSetInteger(0,name,OBJPROP_XSIZE,w) &&
             ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
      // 使用终端实际返回的资源路径，兼容自动补齐程序路径的版本。
      string link=ObjectGetString(0,name,OBJPROP_BMPFILE,0);
      int index=ArraySize(m_links);
      if(!ready || link=="" || ArrayResize(m_links,index+1)!=index+1)
      {
         ObjectDelete(0,name);
         return false;
      }
      m_links[index]=link;
      return true;
   }

   // 每块资源小于 16 MB。独立保留末柱所在的窄条，普通报价变化时只传这一块。
   bool Publish(const IndViewport &v,const int offset)
   {
      int step=MathMax(1,4000000/v.height);
      int x=0;
      for(int i=0;x<v.width;i++)
      {
         int width=MathMin(step,(x<v.tail ? v.tail : v.width)-x);
         if(x>=offset)
         {
            string name=TileName(i);
            bool create=(i>=ArraySize(m_links));
            if(create && ObjectFind(0,name)>=0) return false;
            if(!ResourceCreate("::"+name,m_pixels,width,v.height,x-offset,0,v.width-offset,
                               COLOR_FORMAT_ARGB_NORMALIZE)) return false;
            if(create && !CreateTile(name,x,width,v.height))
            {
               ResourceFree("::"+name);
               return false;
            }
         }
         x+=width;
      }
      return true;
   }

   // 以线段的主轴采样，次轴按覆盖量抗锯齿。仅处理视口内的像素，避免固定缩放时越界。
   void Segment(const IndViewport &v,const double x0,const double y0,const double x1,
                const double y1,const color ink,const double width,const int dash,double &phase)
   {
      double dx=x1-x0,dy=y1-y0;
      double length=MathSqrt(dx*dx+dy*dy);
      if(length<=0) return;
      bool steep=(MathAbs(dy)>MathAbs(dx));
      double a=steep ? y0 : x0,b=steep ? y1 : x1;
      int limit=steep ? v.height : v.width;
      int side=steep ? v.width : v.height;
      double start=MathMax(0.0,MathCeil(MathMin(a,b)));
      double stop=MathMin(limit-1,MathFloor(MathMax(a,b)));
      double extent=0.5+0.5*width*length/MathAbs(b-a);
      if(start<=stop && x1>=-2 && x0<=v.width+1)
      {
         for(int i=(int)start;i<=(int)stop;i++)
         {
            double fraction=(i-a)/(b-a);
            if(dash>0 && MathMod(phase+fraction*length,dash+3)>=dash) continue;
            double center=steep ? x0+fraction*dx : y0+fraction*dy;
            if(center<-2 || center>side+1) continue;
            int base=(int)MathFloor(center);
            for(int k=MathMax(0,base-1);k<=MathMin(side-1,base+2);k++)
            {
               double coverage=MathMin(1.0,extent-MathAbs(center-k));
               if(coverage<=0.0) continue;
               int pos=steep ? i*v.width+k : k*v.width+i;
               uchar alpha=(uchar)MathRound(coverage*255);
               if(alpha>=(m_pixels[pos]>>24)) m_pixels[pos]=ColorToARGB(ink,alpha);
            }
         }
      }
      if(dash>0) phase=MathMod(phase+length,dash+3);
   }

   void Plot(const IndViewport &v,const double &values[],const color ink,
             const double width,const int dash)
   {
      int last=ArraySize(values)-1;
      double dx=(double)(v.right-v.left)/(last-v.start);
      double scale=(v.bottom-v.top)/(v.high-v.low);
      double phase=0.0,x=0.0,y=0.0;
      bool previous=false;
      for(int i=v.start;i<=last;i++)
      {
         if(values[i]==EMPTY_VALUE || !MathIsValidNumber(values[i]))
         {
            previous=false;
            continue;
         }
         double nx=v.left+(i-v.start)*dx;
         double ny=v.top+(v.high-values[i])*scale;
         if(previous) Segment(v,x,y,nx,ny,ink,width,dash,phase);
         x=nx;
         y=ny;
         previous=true;
      }
   }

   bool Paint(const IndViewport &view,const IndSettings &s,const int theme,const bool tail_only)
   {
      int offset=tail_only ? view.tail : 0;
      IndViewport v=view;
      v.width-=offset;
      v.left-=offset;
      v.right-=offset;
      if((long)v.width*v.height>2147483647) return false;
      int count=v.width*v.height;
      if(ArrayResize(m_pixels,count)!=count) return false;
      ArrayInitialize(m_pixels,0);
      double values[];
      for(int i=0;i<12;i++)
      {
         if(!s.enabled[i] || !IndValidPeriod(s.period[i])) continue;
         if(!IndAverage(m_rates,s.period[i],i<6,values)) return false;
         Plot(v,values,IndColor(s,theme,i),1.55,i<6 ? 0 : 6);
      }
      if(s.bb)
      {
         double upper[];
         double lower[];
         if(!IndBands(m_rates,upper,values,lower)) return false;
         Plot(v,upper,IndColor(s,theme,12),1.35,0);
         Plot(v,values,IndColor(s,theme,13),1.75,2);
         Plot(v,lower,IndColor(s,theme,14),1.35,0);
      }
      return Publish(view,offset);
   }

   bool Changed(const IndViewport &v,const IndSettings &s,const int theme,bool &tail_only)
   {
      if(ArraySize(m_links)==0 || m_theme!=theme || m_style.bb!=s.bb || m_view.start!=v.start ||
         m_view.left!=v.left || m_view.right!=v.right || m_view.top!=v.top ||
         m_view.bottom!=v.bottom || m_view.high!=v.high || m_view.low!=v.low ||
         ArraySize(m_rates)!=ArraySize(m_previous)) return true;
      for(int i=0;i<12;i++)
         if(m_style.enabled[i]!=s.enabled[i] || m_style.period[i]!=s.period[i]) return true;
      for(int i=0;i<15;i++)
         if(m_style.colors[theme][i]!=s.colors[theme][i]) return true;
      int last=ArraySize(m_rates)-1;
      if(m_rates[last].time!=m_previous[last].time) return true;
      for(int i=last-1;i>=0;i--)
         if(m_rates[i].time!=m_previous[i].time || m_rates[i].close!=m_previous[i].close)
            return true;
      tail_only=(v.tail<v.width && m_rates[last].close!=m_previous[last].close);
      return tail_only;
   }

   bool ReadView(IndViewport &v,const int warmup)
   {
      int first=(int)ChartGetInteger(0,CHART_FIRST_VISIBLE_BAR);
      int visible=(int)ChartGetInteger(0,CHART_WIDTH_IN_BARS);
      v.width=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
      v.height=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
      v.high=ChartGetDouble(0,CHART_PRICE_MAX,0);
      v.low=ChartGetDouble(0,CHART_PRICE_MIN,0);
      if(first<0 || visible<1 || v.width<2 || v.height<2 || v.high<=v.low) return false;

      // 两端各多取一根，使曲线可以延伸至窗口边沿。只请求已建好的本图历史。
      int shift=MathMax(0,first-visible-1);
      int count=MathMin(Bars(_Symbol,_Period)-shift,first-shift+2+warmup);
      if(count<2 || CopyRates(_Symbol,_Period,shift,count,m_rates)!=count) return false;
      v.start=MathMax(0,count-2-(first-shift));
      // 以实际 K 线时间标定两端，其间按柱序线性分配，周末休市不会留出空档。
      if(!ChartTimePriceToXY(0,0,m_rates[v.start].time,v.high,v.left,v.top) ||
         !ChartTimePriceToXY(0,0,m_rates[count-1].time,v.low,v.right,v.bottom) ||
         v.right<=v.left || v.bottom<=v.top) return false;
      int gap=(int)MathCeil((double)(v.right-v.left)/(count-1-v.start));
      v.width=MathMin(v.width,v.right+3);
      v.tail=MathMax(0,MathMin(v.width,v.right-gap-2));
      return v.width>0;
   }

public:
   IndEngine()
   {
      m_name="";
      m_theme=-1;
   }

   bool Begin(const string prefix)
   {
      if(m_name!="" || prefix=="" || StringLen(prefix)>50) return false;
      for(int i=0;i<ArraySize(IndProperties);i++)
      {
         if(!ChartGetInteger(0,IndProperties[i],0,m_saved[i])) return false;
         m_applied[i]=m_saved[i];
      }
      m_name=prefix+"Ind";
      return true;
   }

   bool Apply(const int theme,const bool reverse,const bool grid,const bool volume)
   {
      if(m_name=="" || theme<0 || theme>2) return false;
      static const color background[3]={C'19,23,34',C'250,251,253',C'0,0,0'};
      static const color axis[3]={C'178,181,190',C'72,84,101',C'221,221,221'};
      static const color lines[3]={C'36,41,52',C'203,211,219',C'52,72,73'};
      static const color muted[3]={C'178,185,202',C'88,107,126',C'184,189,197'};
      color up=IndCandle(theme,reverse,true),down=IndCandle(theme,reverse,false);
      long desired[16]=
      {
         CHART_CANDLES,false,grid,volume ? CHART_VOLUME_TICK : CHART_VOLUME_HIDE,
         background[theme],axis[theme],lines[theme],up,
         up,down,axis[theme],theme==2 ? background[theme] : up,down,
         muted[theme],down,axis[theme]
      };
      for(int i=0;i<ArraySize(IndProperties);i++)
      {
         if(ChartGetInteger(0,IndProperties[i])!=desired[i] &&
            !ChartSetInteger(0,IndProperties[i],desired[i]))
         {
            Restore();
            return false;
         }
         m_applied[i]=desired[i];
      }
      return true;
   }

   bool Draw(const IndSettings &s,const int theme,const bool force=false)
   {
      if(m_name=="" || theme<0 || theme>2) return false;
      // EMA 额外预热 20 倍周期，初值的影响衰减至双精度误差范围。
      int warmup=s.bb ? 19 : -1;
      int shortest=s.bb ? 20 : 501;
      for(int i=0;i<12;i++)
      {
         if(!s.enabled[i] || !IndValidPeriod(s.period[i])) continue;
         warmup=MathMax(warmup,i<6 ? 20*s.period[i] : s.period[i]-1);
         shortest=MathMin(shortest,s.period[i]);
      }
      IndViewport v;
      // 至少要有两点才能成线。历史尚未就绪时不保留空位图。
      if(warmup<0 || !ReadView(v,warmup) || ArraySize(m_rates)<=shortest) return Clear();
      for(int i=0;i<ArraySize(m_links);i++)
      {
         if(m_view.width==v.width && m_view.height==v.height && m_view.tail==v.tail && Linked(i))
            continue;
         RemoveTiles();
         break;
      }
      bool tail_only=false;
      if(!force && !Changed(v,s,theme,tail_only)) return false;
      if(!Paint(v,s,theme,tail_only)) return Clear();
      ArraySwap(m_rates,m_previous);
      m_view=v;
      m_style=s;
      m_theme=theme;
      return true;
   }

   bool Owns(const string name)
   {
      for(int i=0;i<ArraySize(m_links);i++) if(name==TileName(i)) return Linked(i);
      return false;
   }

   void Stop()
   {
      if(m_name=="") return;
      Clear();
      Restore();
      m_name="";
      ChartRedraw(0);
   }
};

#endif
