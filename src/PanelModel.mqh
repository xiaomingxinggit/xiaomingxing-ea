#ifndef XMT_PANEL_MODEL_MQH
#define XMT_PANEL_MODEL_MQH

// 所有布局使用同一个逻辑坐标系，只在最后绘制和命中测试时缩放。
const int UI_W=320;
const int UI_H=562;
const int UI_HEAD=38;
const int UI_FOOT=520;
const int UI_BE=450;

enum UiPage {PAGE_STATS,PAGE_TRADE,PAGE_INDICATORS,PAGE_EXIT};
enum UiPad {PAD_MARKET,PAD_LIMIT,PAD_PLAN,PAD_POSITIONS,PAD_PENDING};
enum UiOverlay {MENU_NONE,MENU_SETTINGS,MENU_PERIODS,MENU_INK,MENU_CONFIRM,MENU_SAMPLE};
enum UiJob {JOB_NONE,JOB_MARKET,JOB_LIMIT,JOB_PLAN,JOB_CLOSE,JOB_CANCEL,JOB_BE};

struct UiLevels
{
   double entry,sl,tp;
};

int UiClamp(const int x,const int length,const int chart)
{
   return (int)MathMax(0,MathMin(x,chart-length));
}

double UiDefaultLots(string symbol)
{
   StringToUpper(symbol);
   return symbol=="XAUUSDC" ? 1.0 : 0.10;
}

double UiPreset(const int i)
{
   const double lots[5]={0.25,0.5,1,3,5};
   return (i>=0 && i<5) ? lots[i] : 0.0;
}

// StringToDouble 会接受带尾缀的数字。所有表单都先验证整个字符串。
double UiNumber(const string value,const bool optional=false)
{
   int n=StringLen(value);
   if(n==0) return optional ? 0.0 : -1.0;
   if(n>20) return -1.0;
   bool dot=false,any=false;
   for(int i=0;i<n;i++)
   {
      int c=StringGetCharacter(value,i);
      if(c==46 && !dot) dot=true;
      else if(c>=48 && c<=57) any=true;
      else return -1.0;
   }
   if(!any) return -1.0;
   double out=StringToDouble(value);
   return MathIsValidNumber(out) ? out : -1.0;
}

int UiSide(const UiLevels &p)
{
   if(p.sl<=0 || p.tp<=0 || p.entry<=0) return 0;
   if(p.sl<p.entry && p.entry<p.tp) return 1;
   if(p.tp<p.entry && p.entry<p.sl) return -1;
   return 0;
}

// 0 入场、1 止损、2 止盈。使用按下时的副本，避免反复穿越造成累计误差。
void UiDragLevel(const UiLevels &start,const int line,const double price,
                 const double bid,const double ask,UiLevels &out)
{
   out=start;
   if(line==0)
   {
      int side=(price<bid ? 1 : price>ask ? -1 : start.entry>start.sl ? 1 : -1);
      out.entry=price;
      out.sl=price-side*MathAbs(start.sl-start.entry);
      out.tp=price+side*MathAbs(start.tp-start.entry);
   }
   else if(line==1)
   {
      out.sl=price;
      if((price-start.entry)*(start.tp-start.entry)>0) out.tp=2*start.entry-start.tp;
   }
   else
   {
      out.tp=price;
      if((price-start.entry)*(start.sl-start.entry)>0) out.sl=2*start.entry-start.sl;
   }
}

// 终端显示格式
string UiInt(const long n) { return IntegerToString(n); }
string UiTicket(const ulong id) { return StringFormat("%I64u",id); }

string UiNumberText(double value,const int digits=2,const bool sign=false)
{
   if(!MathIsValidNumber(value)) return "—";
   if(MathAbs(value)<0.5*MathPow(10,-digits)) value=0;
   string s=DoubleToString(MathAbs(value),digits);
   int dot=StringFind(s,".");
   if(dot<0) dot=StringLen(s);
   for(int i=dot-3;i>0;i-=3) s=StringSubstr(s,0,i)+","+StringSubstr(s,i);
   if(value<0) return "-"+s;
   if(sign && value>0) return "+"+s;
   return s;
}

string UiCash(const double value)
{
   if(value!=0 && MathAbs(value)<0.005) return value>0 ? "<+0.01" : ">-0.01";
   return UiNumberText(value,2,true);
}

string UiCompact(const double x,const int digits)
{
   string s=DoubleToString(x,digits);
   if(digits==0) return s;
   int end=StringLen(s);
   while(end>1 && StringGetCharacter(s,end-1)==48) end--;
   if(end>0 && StringGetCharacter(s,end-1)==46) end--;
   return StringSubstr(s,0,end);
}

string BeijingTimeText(const datetime utc)
{
   return utc>0 ? TimeToString(utc+28800,TIME_SECONDS) : "—";
}

string UiDate(const long msc,const bool show_date=true,const bool show_year=false)
{
   datetime b=(datetime)(msc/1000+28800);
   if(!show_date) return TimeToString(b,TIME_MINUTES);
   string d=TimeToString(b,TIME_DATE);
   return show_year ? StringSubstr(d,2) : StringSubstr(d,5);
}

ENUM_TIMEFRAMES UiPeriod(const int idx)
{
   const ENUM_TIMEFRAMES list[21]={
      PERIOD_M1,PERIOD_M2,PERIOD_M3,PERIOD_M4,PERIOD_M5,PERIOD_M6,PERIOD_M10,
      PERIOD_M12,PERIOD_M15,PERIOD_M20,PERIOD_M30,PERIOD_H1,PERIOD_H2,PERIOD_H3,
      PERIOD_H4,PERIOD_H6,PERIOD_H8,PERIOD_H12,PERIOD_D1,PERIOD_W1,PERIOD_MN1};
   return idx>=0 && idx<21 ? list[idx] : PERIOD_CURRENT;
}

string UiPeriodName(const ENUM_TIMEFRAMES value)
{
   return StringSubstr(EnumToString(value),7);
}

color UiHexColor(string s)
{
   StringToUpper(s);
   if(StringLen(s)!=6) return clrNONE;
   int value=0;
   for(int i=0;i<6;i++)
   {
      int n=StringFind("0123456789ABCDEF",StringSubstr(s,i,1));
      if(n<0) return clrNONE;
      value=(value<<4)|n;
   }
   return (color)(((value&255)<<16)|(value&0xFF00)|(value>>16));
}

string UiHexText(const color c)
{
   int n=(int)c;
   return StringFormat("%02X%02X%02X",n&255,(n>>8)&255,(n>>16)&255);
}
#endif
