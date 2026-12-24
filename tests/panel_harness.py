"""面板跨模块离线夹具。只展开仓库内的 MQL 源文件，所有终端接口都由内存样本提供。

用 compile_cpp(panel_source() + case, exe) 编译含 main() 的样本。SimChart 设置窗口，
SimMarket 切换合约，SimAdvance 推进时间。成交、仓位、挂单与请求分别位于 fills、
positions、pending、sent。位图 Show 后通过 images.at("::"+name) 取得 ARGB 像素，
通过 simLabels.at(name) 取得本次文字。可设置 simMeasure、simPaint 接管字体。
"""

import re
from pathlib import Path

from mql_cpp import MQL_BASE, mql_to_cpp
from test_indicators import CHART
from test_stats import TERMINAL as STATS
from test_trading import TERMINAL as TRADING

SRC = Path(__file__).resolve().parents[1] / "src"


def _expand(name, seen):
    if Path(name).name != name or not name.endswith((".mqh", ".mq5")):
        raise ValueError(f"不支持的 MQL 文件名 {name}")
    if name in seen:
        return ""
    seen.add(name)
    source = (SRC / name).read_text(encoding="utf-8-sig")
    source = re.sub(r"^[ \t]*(?:#property|input\s+group)\b.*$", "", source, flags=re.M)
    source = re.sub(r"^[ \t]*input\s+", "", source, flags=re.M)
    source = mql_to_cpp(source, strings=True)
    return re.sub(r'^[ \t]*#include\s+"([^"]+)"[ \t]*$',
                  lambda m: _expand(m[1], seen), source, flags=re.M) + "\n"


def _platform():
    # 用交易夹具统一模拟账户和持仓。统计只提供成交历史，图表只提供坐标、对象与位图。
    trade = re.sub(r"\bchart\b", "simChartSymbol", TRADING)
    trade = re.sub(r"^(?:string (?:DoubleToString|StringFormat)|struct MqlDateTime|"
                   r"datetime TimeTradeServer|bool TimeToStruct)\b.*$", "", trade, flags=re.M)
    trade = trade.replace("lots*500", "lots*props[SYMBOL_TRADE_TICK_VALUE_PROFIT]/"
                          "props[SYMBOL_TRADE_TICK_SIZE]")
    history = ("enum { ACCOUNT_BALANCE=2000, ACCOUNT_EQUITY, " +
               STATS[STATS.index("DEAL_TYPE,"):STATS.index("bool connected=")] +
               "bool history=true; int selects=0,broken=0; datetime since=0,until=0;\n" +
               STATS[STATS.index("bool HistorySelect"):])
    chart = (CHART[CHART.index("double MathSqrt"):CHART.index("double ChartGetDouble")] +
             CHART[CHART.index("struct MqlRates"):CHART.index("bool ChartTimePriceToXY")] +
             CHART[CHART.index("std::map<string,std::map"):CHART.index("uint pixel(")])
    chart = chart.replace("enum ENUM_CHART_PROPERTY_INTEGER {",
                          "using ENUM_CHART_PROPERTY_INTEGER=int;\nenum {")
    chart = chart.replace("bool ResourceCreate(", "bool SimResourceCreate(")
    chart = chart.replace("bool ResourceFree(", "bool SimResourceFree(")
    return trade + history + COMMON + chart + DISPLAY


def panel_source(entry="Overview.mqh"):
    """传头文件名以验证局部入口，传肖鸣兴-MT5.mq5 以验证主入口和事件。"""
    code = _expand(entry, set())
    events = EVENTS if re.search(r"\bvoid\s+OnChartEvent\s*\(", code) else ""
    return MQL_BASE + _platform() + code + events


COMMON = r"""
#include <cstring>
#include <ctime>
#include <sstream>
#include <type_traits>
using std::vector;
const int clrNONE=-1,clrWhite=0xFFFFFF,clrBlack=0;
enum {
    ACCOUNT_TRADE_MODE=3000,ACCOUNT_TRADE_MODE_DEMO,ACCOUNT_TRADE_MODE_REAL,
    TERMINAL_SCREEN_DPI,TERMINAL_KEYSTATE_CONTROL,TERMINAL_KEYSTATE_SHIFT,TERMINAL_KEYSTATE_ALT,
    CHART_EVENT_MOUSE_MOVE,CHART_EVENT_MOUSE_WHEEL,CHART_KEYBOARD_CONTROL,CHART_MOUSE_SCROLL,
    CHART_SHOW_ONE_CLICK,CHART_SHIFT,CHART_SCALE,CHART_AUTOSCROLL,CHART_SHOW_TRADE_LEVELS,
    CHART_QUICK_NAVIGATION,CHART_WINDOWS_TOTAL,
    CHARTEVENT_CLICK,CHARTEVENT_OBJECT_CLICK,CHARTEVENT_MOUSE_MOVE,CHARTEVENT_KEYDOWN,
    CHARTEVENT_KEYUP,CHARTEVENT_CHART_CHANGE,CHARTEVENT_MOUSE_WHEEL,CHARTEVENT_OBJECT_DRAG,
    SERIES_SYNCHRONIZED,REASON_PROGRAM,REASON_REMOVE,REASON_RECOMPILE,REASON_CHARTCHANGE,
    REASON_CHARTCLOSE,REASON_PARAMETERS,REASON_ACCOUNT,REASON_TEMPLATE,REASON_INITFAILED,
    REASON_CLOSE,TRADE_TRANSACTION_ORDER_ADD,TRADE_TRANSACTION_ORDER_UPDATE,TRADE_TRANSACTION_ORDER_DELETE,
    TRADE_TRANSACTION_DEAL_ADD,TRADE_TRANSACTION_DEAL_UPDATE,TRADE_TRANSACTION_DEAL_DELETE,
    TRADE_TRANSACTION_HISTORY_ADD,TRADE_TRANSACTION_HISTORY_UPDATE,TRADE_TRANSACTION_HISTORY_DELETE,
    TRADE_TRANSACTION_POSITION,TRADE_TRANSACTION_REQUEST
};
constexpr int SYMBOL_TRADE_TICK_VALUE=SYMBOL_TRADE_TICK_VALUE_PROFIT;
constexpr int INIT_SUCCEEDED=0,INIT_FAILED=1,INIT_PARAMETERS_INCORRECT=2;
using ENUM_TRADE_TRANSACTION_TYPE=int;
struct MqlTradeTransaction {
    ulong deal,order;
    string symbol;
    ENUM_TRADE_TRANSACTION_TYPE type;
    int order_type,order_state,deal_type,time_type;
    datetime time_expiration;
    double price,price_trigger,price_sl,price_tp,volume;
    ulong position,position_by;
};
int simTimer=0;
bool simFailTimer=false;
bool EventSetTimer(int seconds){
    if(simFailTimer){_LastError=4014;return false;}
    simTimer=1000*seconds;return simTimer>0;
}
bool EventSetMillisecondTimer(int ms){simTimer=ms;return ms>0;}
void EventKillTimer(){simTimer=0;}
ulong GetMicrosecondCount(){return stamp*1000;}
vector<string> simLog;
template<class... T> void Print(T... args){
    std::ostringstream stream; (stream<<...<<args); simLog.push_back(stream.str());
}
bool PositionGetDouble(int prop,double &out){out=PositionGetDouble(prop);return true;}
double AccountInfoDouble(int p){++reads;return props[p];}
template<class T,class V> void ArrayFill(vector<T>& data,int start,int n,V value){
    assert(start>=0 && n>=0 && start+n<=int(data.size()));
    std::fill_n(data.begin()+start,n,value);
}
template<class T> bool ArrayRemove(vector<T>& data,int start,int n){
    if(start<0||n<0||start+n>int(data.size()))return false;
    data.erase(data.begin()+start,data.begin()+start+n);return true;
}

int StringGetCharacter(const string &s,int at){
    auto u=simCodec.from_bytes(s);return at<0||at>=int(u.size())?0:u[at];
}
string StringSubstr(const string &s,int at,int length=-1){
    auto u=simCodec.from_bytes(s);
    if(at<0 || at>=int(u.size()) || length==0)return "";
    return simCodec.to_bytes(u.substr(at,length<0?u.npos:length));
}
int StringFind(const string &s,const string &part,int at=0){
    auto u=simCodec.from_bytes(s);
    auto pos=u.find(simCodec.from_bytes(part),at);
    return pos==u.npos?-1:int(pos);
}
bool StringToUpper(string &s){
    for(auto &ch:s) if(ch>='a' && ch<='z')ch-=32;
    return true;
}
double StringToDouble(string s){return std::strtod(s.c_str(),nullptr);}
int64_t StringToInteger(string s){return std::strtoll(s.c_str(),nullptr,10);}
template<class T> auto SimFormatArg(const T &v){
    if constexpr(std::is_same_v<T,string>)return v.c_str();
    else return v;
}
template<class... T> string StringFormat(string fmt,const T&... args){
    for(auto p=fmt.find("I64");p!=string::npos;p=fmt.find("I64"))fmt.replace(p,3,"ll");
    int n=std::snprintf(nullptr,0,fmt.c_str(),SimFormatArg(args)...);
    if(n<=0)return "";
    string s(n,'\0'); std::snprintf(s.data(),n+1,fmt.c_str(),SimFormatArg(args)...);
    return s;
}
string DoubleToString(double n,int digits=8){return StringFormat("%.*f",digits,n);}

using ENUM_TIMEFRAMES=int;
enum {
    PERIOD_CURRENT=0,PERIOD_M1=1,PERIOD_M2=2,PERIOD_M3=3,PERIOD_M4=4,PERIOD_M5=5,
    PERIOD_M6=6,PERIOD_M10=10,PERIOD_M12=12,PERIOD_M15=15,PERIOD_M20=20,PERIOD_M30=30,
    PERIOD_H1=16385,PERIOD_H2=16386,PERIOD_H3=16387,PERIOD_H4=16388,PERIOD_H6=16390,
    PERIOD_H8=16392,PERIOD_H12=16396,PERIOD_D1=16408,PERIOD_W1=32769,PERIOD_MN1=49153
};
ENUM_TIMEFRAMES _Period=PERIOD_M15;
int PeriodSeconds(int p=0){
    if(!p)p=_Period;
    if(p==PERIOD_MN1)return 2592000;
    if(p==PERIOD_W1)return 604800;
    return p>=PERIOD_H1?(p-16384)*3600:p*60;
}
string EnumToString(int p){
    if(p==PERIOD_CURRENT)return "PERIOD_CURRENT";
    if(p==PERIOD_MN1)return "PERIOD_MN1";
    if(p==PERIOD_W1)return "PERIOD_W1";
    if(p==PERIOD_D1)return "PERIOD_D1";
    return p>=PERIOD_H1?"PERIOD_H"+std::to_string(p-16384):"PERIOD_M"+std::to_string(p);
}
const int TIME_DATE=1,TIME_MINUTES=2,TIME_SECONDS=4;
datetime simTime=1798110000;
int simServerOffset=0;
datetime TimeGMT(){return simTime;}
datetime TimeTradeServer(){return simTime+simServerOffset;}
datetime TimeCurrent(){return TimeTradeServer();}
void SimAdvance(ulong ms){simTime+=(stamp%1000+ms)/1000;stamp+=ms;}
struct MqlDateTime {int year,mon,day,hour,min,sec,day_of_week,day_of_year;};
bool TimeToStruct(datetime t,MqlDateTime &d){
    std::time_t value=t;
    auto x=std::gmtime(&value);
    if(!x)return false;
    d={x->tm_year+1900,x->tm_mon+1,x->tm_mday,x->tm_hour,x->tm_min,x->tm_sec,x->tm_wday,x->tm_yday};
    return true;
}
datetime StructToTime(MqlDateTime d){
    std::tm t={}; t.tm_year=d.year-1900;t.tm_mon=d.mon-1;t.tm_mday=d.day;
    t.tm_hour=d.hour;t.tm_min=d.min;t.tm_sec=d.sec;
#ifdef _WIN32
    return _mkgmtime64(&t);
#else
    return timegm(&t);
#endif
}
string TimeToString(datetime t,int flags=TIME_DATE|TIME_MINUTES){
    MqlDateTime d={}; if(!TimeToStruct(t,d))return "";
    string result;
    if(flags&TIME_DATE)result=StringFormat("%04d.%02d.%02d",d.year,d.mon,d.day);
    if(flags&(TIME_MINUTES|TIME_SECONDS)){
        if(!result.empty())result+=" ";
        result+=StringFormat("%02d:%02d",d.hour,d.min);
        if(flags&TIME_SECONDS)result+=StringFormat(":%02d",d.sec);
    }
    return result;
}

const int FILE_READ=1,FILE_WRITE=2,FILE_BIN=4,INVALID_HANDLE=-1;
int64_t simChartId=7001;
int64_t ChartID(){return simChartId;}
std::map<string,vector<uchar>> simFiles;
std::map<int,string> simHandles;
int simNextFile=1;
bool FileIsExist(string name){return simFiles.count(name);}
int FileOpen(string name,int mode){
    if(mode&FILE_WRITE)simFiles[name].clear();
    if(!FileIsExist(name))return INVALID_HANDLE;
    simHandles[simNextFile]=name;return simNextFile++;
}
void FileClose(int h){simHandles.erase(h);}
size_t FileSize(int h){return simFiles.at(simHandles.at(h)).size();}
template<class T> size_t FileReadStruct(int h,T& value){
    static_assert(std::is_trivially_copyable_v<T>);
    const auto &data=simFiles.at(simHandles.at(h));if(data.size()!=sizeof(T))return 0;
    std::memcpy(&value,data.data(),sizeof(T));return sizeof(T);
}
template<class T> size_t FileWriteStruct(int h,const T& value){
    static_assert(std::is_trivially_copyable_v<T>);
    auto &data=simFiles.at(simHandles.at(h));data.resize(sizeof(T));
    std::memcpy(data.data(),&value,sizeof(T));return sizeof(T);
}
"""

DISPLAY = r"""
const int OBJPROP_TIMEFRAMES=6000, OBJ_ALL_PERIODS=0x1fffff;
int64_t ObjectGetInteger(int,string name,int prop,int=0){
    if(!objects.count(name))return -1;
    return objects.at(name)[prop];
}
bool simFailDisplay=false;
double simMin=90,simMax=110;
double ChartGetDouble(int,int property,int=0){return property==CHART_PRICE_MAX?simMax:simMin;}
bool SeriesInfoInteger(string symbol,int period,int){return Bars(symbol,period)>0;}
datetime iTime(string symbol,int period,int shift){
    if(shift<0||shift>=Bars(symbol,period))return 0;
    return bars[bars.size()-shift-1].time;
}
bool ChartTimePriceToXY(int,int,datetime t,double p,int &x,int &y){
    if(bars.empty()||simMax<=simMin||chart[CHART_WIDTH_IN_BARS]<=0)return false;
    const double step=double(chart[CHART_WIDTH_IN_PIXELS])/chart[CHART_WIDTH_IN_BARS];
    auto it=std::lower_bound(bars.begin(),bars.end(),t,[](const auto &bar,datetime time){return bar.time<time;});
    int shift=(it!=bars.end()&&it->time==t)?int(bars.end()-it-1):int((bars.back().time-t)/PeriodSeconds());
    x=std::lround((chart[CHART_FIRST_VISIBLE_BAR]-shift+.5)*step);
    y=std::lround((simMax-p)*chart[CHART_HEIGHT_IN_PIXELS]/(simMax-simMin));
    return true;
}
bool ChartXYToTimePrice(int,int x,int y,int &window,datetime &t,double &p){
    if(bars.empty()||chart[CHART_WIDTH_IN_PIXELS]<=0||chart[CHART_HEIGHT_IN_PIXELS]<=0)return false;
    window=0;
    int shift=chart[CHART_FIRST_VISIBLE_BAR]-x*chart[CHART_WIDTH_IN_BARS]/chart[CHART_WIDTH_IN_PIXELS];
    t=(shift>=0 && shift<ArraySize(bars))?iTime(_Symbol,_Period,shift):bars.back().time-shift*PeriodSeconds();
    p=simMax-(simMax-simMin)*y/chart[CHART_HEIGHT_IN_PIXELS];
    return true;
}
string simRequestedSymbol;
int simRequestedPeriod=PERIOD_CURRENT;
bool ChartSetSymbolPeriod(int,string s,int tf){
    simRequestedSymbol=s;simRequestedPeriod=tf;return true;
}
void SimChart(int width=1280,int height=800,int dpi=96){
    props[TERMINAL_SCREEN_DPI]=dpi;
    chart[CHART_WIDTH_IN_PIXELS]=width;chart[CHART_HEIGHT_IN_PIXELS]=height;
    chart[CHART_WIDTH_IN_BARS]=std::max(1,width/8);
    chart[CHART_FIRST_VISIBLE_BAR]=chart[CHART_WIDTH_IN_BARS]-1;
    chart.try_emplace(CHART_MOUSE_SCROLL,true);
    chart.try_emplace(CHART_KEYBOARD_CONTROL,true);
    chart.try_emplace(CHART_QUICK_NAVIGATION,true);
    chart.try_emplace(CHART_WINDOWS_TOTAL,1);
    chart.try_emplace(CHART_SHOW_ONE_CLICK,false);
}
datetime SimBar(datetime now,int period,int shift){
    if(period==PERIOD_MN1){
        MqlDateTime d={};TimeToStruct(now,d);
        int month=d.year*12+d.mon-1-shift;
        return StructToTime({month/12,month%12+1,1});
    }
    int sec=PeriodSeconds(period);
    datetime offset=(period==PERIOD_W1?4*86400:0);
    return now-(now+offset)%sec-shift*int64_t(sec);
}
void SimMarket(string symbol="XAUUSDc",double bid=100,double ask=100.25,int digits=2,
               double tick_size=.25,double raw_tick_value=125,int period=PERIOD_M15){
    _Symbol=simChartSymbol=symbol;_Period=period;_Digits=digits;_Point=std::pow(10.,-digits);
    props[SYMBOL_DIGITS]=digits;props[SYMBOL_POINT]=_Point;
    props[SYMBOL_TRADE_TICK_SIZE]=tick_size;props[SYMBOL_TRADE_TICK_VALUE]=raw_tick_value;
    tick={bid,ask,TimeTradeServer()};
    double span=std::min(bid*.5,std::max(40*tick_size,400*_Point));
    simMin=bid-span;simMax=bid+span;
    bars.clear();
    for(int i=799;i>=0;i--)
        bars.push_back({SimBar(tick.time,_Period,i),bid+span*(.32*std::sin(.04*i)+.08*std::sin(.57*i))});
}
const bool simInitial=[](){
    SimChart();SimMarket();
    props[ACCOUNT_BALANCE]=1210900;props[ACCOUNT_EQUITY]=1210580;
    props[ACCOUNT_TRADE_MODE]=ACCOUNT_TRADE_MODE_DEMO;
    return true;
}();

const uint FW_NORMAL=400,FW_BOLD=700,TA_LEFT=0,TA_TOP=0;
struct SimFont {string name;int size;uint flags;int angle;};
struct SimText {string text;int x,y;uint ink;SimFont font;};
SimFont simFont;
std::function<bool(const SimFont&,const string&,uint&,uint&)> simMeasure;
std::function<bool(const SimText&,vector<uint>&,int,int)> simPaint;
std::map<const vector<uint>*,vector<SimText>> simPendingLabels;
std::map<string,vector<SimText>> simLabels;
bool TextSetFont(string name,int size,uint flags=FW_NORMAL,int angle=0){
    simFont={name,size,flags,angle};return true;
}
bool TextGetSize(string s,uint &w,uint &h){
    if(simMeasure)return simMeasure(simFont,s,w,h);
    double units=0;
    for(char16_t c:simCodec.from_bytes(s))units+=c>255?1.0:c==' '?0.3:0.56;
    w=std::lround(units*simFont.size);h=simFont.size;return true;
}
bool TextOut(string s,int x,int y,int,vector<uint>& data,int w,int h,uint ink,int){
    SimText text={s,x,y,ink,simFont};
    simPendingLabels[&data].push_back(text);
    return !simPaint || simPaint(text,data,w,h);
}
bool ResourceCreate(string id,const vector<uint> &data,int w,int h,int x,int y,int stride,int fmt){
    if(simFailDisplay)return false;
    if(!SimResourceCreate(id,data,w,h,x,y,stride?stride:w,fmt))return false;
    string name=(id.rfind("::",0)==0?id.substr(2):id);
    simLabels[name]=std::move(simPendingLabels[&data]);
    simPendingLabels.erase(&data);
    return true;
}
bool ResourceFree(string id){
    simLabels.erase(id.rfind("::",0)==0?id.substr(2):id);
    return SimResourceFree(id);
}
"""

EVENTS = r"""
void SimMouse(int x,int y,int flags=0){OnChartEvent(CHARTEVENT_MOUSE_MOVE,x,y,IntegerToString(flags));}
void SimWheel(int x,int y,int delta,int flags=0){
    int64_t packed=(int64_t(flags)<<32)|(int64_t(ushort(y))<<16)|ushort(x);
    OnChartEvent(CHARTEVENT_MOUSE_WHEEL,packed,delta,"");
}
void SimKey(int key,bool ctrl=false){
    props[TERMINAL_KEYSTATE_CONTROL]=ctrl?-1:0;
    OnChartEvent(CHARTEVENT_KEYDOWN,key,1,"0");
    props[TERMINAL_KEYSTATE_CONTROL]=0;
}
void SimClick(int x,int y,string object=""){
    if(object.empty()){
        int64_t highest=-1;
        for(auto &[name,p]:objects){
            int dx=x-p[OBJPROP_XDISTANCE],dy=y-p[OBJPROP_YDISTANCE];
            if(dx>=0 && dy>=0 && dx<p[OBJPROP_XSIZE] && dy<p[OBJPROP_YSIZE] && p[OBJPROP_ZORDER]>highest){
                highest=p[OBJPROP_ZORDER];object=name;
            }
        }
    }
    SimMouse(x,y,1);SimMouse(x,y,0);
    OnChartEvent(object.empty()?CHARTEVENT_CLICK:CHARTEVENT_OBJECT_CLICK,x,y,object);
}
"""
