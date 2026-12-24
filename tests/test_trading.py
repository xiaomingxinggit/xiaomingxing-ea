"""用固定合约和票号离线运行 Trading.mqh。所有平台调用均由内存夹具接管。"""

import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from mql_cpp import MQL_BASE, compile_cpp, mql_to_cpp


ROOT = Path(__file__).resolve().parents[1]
HEADER = ROOT / "src" / "Trading.mqh"


TERMINAL = r"""
#include <cfloat>
#include <functional>
#include <map>
#define EMPTY_VALUE DBL_MAX
#define NormalizeDouble(v,n) (std::round((v)*std::pow(10.,(n)))/std::pow(10.,(n)))
string IntegerToString(int64_t n) { return std::to_string(n); }
string DoubleToString(double n,int digits) { return std::to_string(n); }
string StringFormat(string fmt,ulong n){return "#"+std::to_string(n);}
using ENUM_ORDER_TYPE=int;
using ENUM_ORDER_TYPE_FILLING=int;
using ENUM_DAY_OF_WEEK=int;
enum {
   ACCOUNT_LOGIN,ACCOUNT_SERVER,ACCOUNT_CURRENCY,ACCOUNT_TRADE_ALLOWED,ACCOUNT_TRADE_EXPERT,
   ACCOUNT_MARGIN_MODE,ACCOUNT_MARGIN_MODE_RETAIL_HEDGING,ACCOUNT_MARGIN_MODE_RETAIL_NETTING,
   ACCOUNT_FIFO_CLOSE,ACCOUNT_HEDGE_ALLOWED,TERMINAL_CONNECTED,TERMINAL_TRADE_ALLOWED,MQL_TRADE_ALLOWED,
   SYMBOL_TRADE_MODE,SYMBOL_TRADE_MODE_DISABLED,SYMBOL_TRADE_MODE_FULL,SYMBOL_TRADE_MODE_CLOSEONLY,
   SYMBOL_TRADE_MODE_LONGONLY,SYMBOL_TRADE_MODE_SHORTONLY,SYMBOL_TRADE_EXEMODE,
   SYMBOL_TRADE_EXECUTION_MARKET,SYMBOL_TRADE_EXECUTION_EXCHANGE,SYMBOL_TRADE_EXECUTION_INSTANT,
   SYMBOL_TRADE_EXECUTION_REQUEST,SYMBOL_EXPIRATION_MODE,SYMBOL_ORDER_MODE,SYMBOL_FILLING_MODE,
   SYMBOL_TRADE_STOPS_LEVEL,SYMBOL_TRADE_FREEZE_LEVEL,SYMBOL_START_TIME,SYMBOL_EXPIRATION_TIME,
   SYMBOL_TRADE_TICK_SIZE,SYMBOL_TRADE_TICK_VALUE_PROFIT,SYMBOL_VOLUME_MIN,SYMBOL_VOLUME_MAX,
   SYMBOL_VOLUME_STEP,SYMBOL_VOLUME_LIMIT,SYMBOL_SESSION_PRICE_LIMIT_MIN,SYMBOL_SESSION_PRICE_LIMIT_MAX,
   SYMBOL_SUBSCRIPTION_DELAY,SYMBOL_DIGITS,SYMBOL_POINT,SYMBOL_TRADE_CONTRACT_SIZE,
   POSITION_SYMBOL,POSITION_IDENTIFIER,POSITION_TICKET,POSITION_TYPE,POSITION_TYPE_BUY,POSITION_TYPE_SELL,
   POSITION_TIME_MSC,POSITION_VOLUME,POSITION_PRICE_OPEN,POSITION_SL,POSITION_TP,POSITION_PROFIT,POSITION_SWAP,
   ORDER_SYMBOL,ORDER_TICKET,ORDER_TYPE,ORDER_STATE,ORDER_STATE_PLACED,ORDER_STATE_PARTIAL,
   ORDER_TYPE_BUY,ORDER_TYPE_SELL,ORDER_TYPE_BUY_LIMIT,ORDER_TYPE_SELL_LIMIT,
   ORDER_TYPE_BUY_STOP,ORDER_TYPE_SELL_STOP,ORDER_TYPE_BUY_STOP_LIMIT,ORDER_TYPE_SELL_STOP_LIMIT,
   ORDER_VOLUME_CURRENT,ORDER_PRICE_OPEN,ORDER_PRICE_STOPLIMIT,ORDER_SL,ORDER_TP,
   ORDER_FILLING_FOK,ORDER_FILLING_IOC,ORDER_FILLING_RETURN,ORDER_TIME_GTC,ORDER_TIME_DAY,
   TRADE_ACTION_DEAL,TRADE_ACTION_SLTP,TRADE_ACTION_PENDING,TRADE_ACTION_REMOVE,
   TRADE_RETCODE_DONE,TRADE_RETCODE_DONE_PARTIAL,TRADE_RETCODE_PLACED,TRADE_RETCODE_NO_MONEY,
   TRADE_RETCODE_TRADE_DISABLED,TRADE_RETCODE_MARKET_CLOSED,TRADE_RETCODE_INVALID_VOLUME,
   TRADE_RETCODE_INVALID_STOPS,TRADE_RETCODE_INVALID_PRICE,TRADE_RETCODE_INVALID_FILL,
   TRADE_RETCODE_FROZEN,TRADE_RETCODE_PRICE_CHANGED,TRADE_RETCODE_PRICE_OFF,TRADE_RETCODE_REQUOTE,
   TRADE_RETCODE_TIMEOUT,TRADE_RETCODE_CONNECTION,TRADE_RETCODE_POSITION_CLOSED,
   TRADE_RETCODE_LIMIT_VOLUME,TRADE_RETCODE_FIFO_CLOSE,TRADE_RETCODE_TOO_MANY_REQUESTS,
   TRADE_RETCODE_CLOSE_ORDER_EXIST,TRADE_RETCODE_REJECT,TRADE_RETCODE_SERVER_DISABLES_AT,
   TRADE_RETCODE_CLIENT_DISABLES_AT
};
const int SYMBOL_ORDER_MARKET=1,SYMBOL_ORDER_LIMIT=2,SYMBOL_ORDER_SL=16,SYMBOL_ORDER_TP=32;
const int SYMBOL_EXPIRATION_GTC=1,SYMBOL_EXPIRATION_DAY=2,SYMBOL_FILLING_FOK=1,SYMBOL_FILLING_IOC=2;
struct MqlTick { double bid,ask; datetime time; };
struct MqlDateTime {int day_of_week;};
struct MqlTradeRequest {
   int action,type,type_time,type_filling;
   string symbol,comment;
   ulong position,order,deviation,magic;
   double sl,tp,volume,price;
};
struct MqlTradeResult {uint retcode; string comment; ulong deal,order; double volume,price;};
struct MqlTradeCheckResult {uint retcode; string comment;};
struct Item {
   string symbol;
   ulong id;
   int type;
   double lots,entry,sl,tp,profit,swap;
};
string _Symbol="XAUUSDc",chart="XAUUSDc",server="Test",currency="USC";
int _Digits=2;
double _Point=.01;
ulong stamp=500;
MqlTick tick={100,100.25,86400};
std::map<int,double> props={
   {ACCOUNT_LOGIN,42},{ACCOUNT_TRADE_ALLOWED,1},{ACCOUNT_TRADE_EXPERT,1},{ACCOUNT_HEDGE_ALLOWED,1},
   {ACCOUNT_MARGIN_MODE,ACCOUNT_MARGIN_MODE_RETAIL_HEDGING},{TERMINAL_CONNECTED,1},
   {TERMINAL_TRADE_ALLOWED,1},{MQL_TRADE_ALLOWED,1},{SYMBOL_TRADE_MODE,SYMBOL_TRADE_MODE_FULL},
   {SYMBOL_TRADE_EXEMODE,SYMBOL_TRADE_EXECUTION_MARKET},{SYMBOL_FILLING_MODE,SYMBOL_FILLING_IOC},
   {SYMBOL_ORDER_MODE,51},{SYMBOL_EXPIRATION_MODE,SYMBOL_EXPIRATION_GTC},{SYMBOL_TRADE_STOPS_LEVEL,25},
   {SYMBOL_TRADE_TICK_SIZE,.25},{SYMBOL_TRADE_TICK_VALUE_PROFIT,125},{SYMBOL_VOLUME_MIN,.05},
   {SYMBOL_VOLUME_MAX,10},{SYMBOL_VOLUME_STEP,.05},{SYMBOL_DIGITS,2},{SYMBOL_POINT,.01},
   {SYMBOL_TRADE_CONTRACT_SIZE,100}};
std::vector<Item> positions={
   {"XAUUSD",15,POSITION_TYPE_BUY,.1,90},
   {"XAUUSDc",505,POSITION_TYPE_BUY,.1,97.125,91,110,125,-25},
   {"XAUUSDc",506,POSITION_TYPE_SELL,.1,99,103,96,-400,-20}};
std::vector<Item> pending={
   {"XAUUSD",21,ORDER_TYPE_BUY_LIMIT,.1,90},
   {"XAUUSDc",22,ORDER_TYPE_SELL_LIMIT,.2,103,104,101},
   {"XAUUSDc",23,ORDER_TYPE_BUY_STOP_LIMIT,.3,104}};
Item position={},order={};
std::vector<MqlTradeRequest> sent;
int reads=0,checks=0;
bool session=true,checkOK=true,calcOK=true,stopping=false,sendOK=true;
uint checked=0,retcode=TRADE_RETCODE_DONE;
std::function<void()> afterCheck=[](){};
std::function<void()> afterSend=[](){};
ulong GetTickCount64(){return stamp;}
bool IsStopped(){return stopping;}
string ChartSymbol(int id){return chart;}
datetime TimeTradeServer(){return 86400;}
bool TimeToStruct(datetime now,MqlDateTime& d){d.day_of_week=2;return true;}
bool SymbolInfoSessionTrade(string s,int day,uint index,datetime &start,datetime &end){
   start=0;end=86400;return session && index==0;
}
int64_t AccountInfoInteger(int k){reads++;return props[k];}
int64_t TerminalInfoInteger(int k){reads++;return props[k];}
int64_t MQLInfoInteger(int k){reads++;return props[k];}
string AccountInfoString(int k){reads++;return k==ACCOUNT_SERVER?server:currency;}
int64_t SymbolInfoInteger(string s,int k){reads++;return props[k];}
double SymbolInfoDouble(string s,int k){reads++;return props[k];}
bool SymbolInfoTick(string s,MqlTick &v){reads++;v=tick;return true;}
int PositionsTotal(){reads++;return positions.size();}
ulong PositionGetTicket(int i){position=positions.at(i);return position.id;}
bool PositionSelectByTicket(ulong id){for(auto p:positions)if(p.id==id){position=p;return true;}return false;}
string PositionGetString(int k){return position.symbol;}
int64_t PositionGetInteger(int k){
   return k==POSITION_TYPE?position.type:k==POSITION_IDENTIFIER?position.id+100:position.id;
}
double PositionGetDouble(int k){
   return k==POSITION_VOLUME?position.lots:k==POSITION_SL?position.sl:k==POSITION_TP?position.tp:
      k==POSITION_PROFIT?position.profit:k==POSITION_SWAP?position.swap:position.entry;
}
int OrdersTotal(){reads++;return pending.size();}
ulong OrderGetTicket(int i){order=pending.at(i);return order.id;}
bool OrderSelect(ulong id){for(auto p:pending)if(p.id==id){order=p;return true;}return false;}
string OrderGetString(int k){return order.symbol;}
int64_t OrderGetInteger(int k){return k==ORDER_TYPE?order.type:k==ORDER_STATE?ORDER_STATE_PLACED:order.id;}
double OrderGetDouble(int k){
   return k==ORDER_VOLUME_CURRENT?order.lots:k==ORDER_SL?order.sl:k==ORDER_TP?order.tp:
      k==ORDER_PRICE_STOPLIMIT?0:order.entry;
}
bool OrderCalcProfit(int side,string s,double lots,double open,double close,double &gross){
   reads++;gross=(side==ORDER_TYPE_BUY?1:-1)*(close-open)*lots*500;return calcOK;
}
bool OrderCheck(MqlTradeRequest &req,MqlTradeCheckResult &res){
   checks++;res.retcode=checked;afterCheck();return checkOK;
}
bool OrderSend(MqlTradeRequest &req,MqlTradeResult &res){
   sent.push_back(req);res.retcode=retcode;res.volume=req.volume;res.order=123;res.deal=124;
   afterSend();return sendOK;
}
"""

CASES = r"""
void near(double a,double b){assert(std::abs(a-b)<1e-9);}
int main(int argc,char** argv){
   string name=argv[1],msg;
   TxQuote q={}; TxPreview p={}; TxPosition row={};
   std::vector<TxPosition> rows;
   std::vector<TxOrder> orders;
   if(name=="startup"){
      assert(TxSelfCheck()); assert(!reads && !checks && sent.empty()); return 0;
   }
   assert(TxRead(q,rows,orders)); assert(!checks && sent.empty());
   assert(rows.size()==2 && orders.size()==2);
   if(name=="snapshot"){
      assert(q.currency=="USD"); near(q.scale,.01); near(q.tickValue,1.25);
      near(rows[0].profit,1); near(rows[1].profit,-4.2);
      assert(rows[0].ticket==505 && rows[1].ticket==506);
      assert(orders[0].ticket==22 && orders[1].ticket==23 && orders[1].side==1);
      near(rows[0].be,99.25); assert(rows[1].be==0 && !rows[1].reason.empty());
      assert(TxLimit(q,1,.1,99,98,101,p)); near(p.loss,-.5); near(p.gain,1); near(p.ratio,2);
      currency="EUR"; assert(TxRead(q,rows,orders)); assert(q.currency=="EUR");
      near(rows[0].profit,100); near(q.scale,1);
      props[TERMINAL_CONNECTED]=0;
      assert(!TxRead(q,rows,orders)); assert(!q.connected && rows.empty() && orders.empty());
   } else if(name=="validation"){
      assert(TxLotDigits(.125)==3);
      near(TxLots(q,0),.05); near(TxLots(q,100),10); near(TxLots(q,.1499),.15);
      near(TxPrice(q,99.12),99); near(TxPrice(q,99.13),99.25);
      for(double v:{0.,.04,.06,10.05,double(NAN),double(INFINITY)}) assert(!TxMarket(q,1,v,0,0,p));
      for(double v:{-1.,25.,35.,50.5,double(NAN),double(INFINITY)}) assert(!TxMarket(q,1,.1,v,0,p));
      assert(TxMarket(q,1,.1,50,100,p)); near(p.entry,100.25); near(p.sl,99.75); near(p.tp,101.25);
      near(p.initial,-.125); assert(p.estimated);
      assert(TxMarket(q,-1,.1,50,100,p)); near(p.entry,100); near(p.sl,100.50); near(p.tp,99);
      assert(TxMarket(q,1,.1,0,0,p)); near(p.sl,0); near(p.tp,0);
      assert(!TxMarket(q,-1,.1,0,10000,p));
      assert(TxLimit(q,-1,.1,101,102,98,p)); near(p.loss,-.5); near(p.gain,1.5); near(p.ratio,3);
      assert(TxLimit(q,1,.1,100,0,0,p)); near(p.sl,0); near(p.tp,0);
      double invalid[][4]={{1,100.25,0,0},{-1,100,0,0},{1,99.01,0,0},{1,99,99,0},
         {-1,101,102,101},{1,99,98,98},{1,99,-1,0},{0,99,0,0},{1,NAN,0,0}};
      for(auto &v:invalid) {
         assert(!TxLimit(q,v[0],.1,v[1],v[2],v[3],p)); assert(!p.error.empty() && !p.valid);
      }
      // 拖动入场线穿过报价时，价位仍有盈亏比，但挂单按钮必须不可用。
      assert(!TxLimit(q,1,.1,101,100,103,p));assert(p.estimated && !p.valid);
      near(p.loss,-.5);near(p.gain,1);near(p.ratio,2);
      assert(!TxLimit(q,-1,.1,99,98,102,p));assert(!p.estimated);
      q.stops=50;
      assert(!TxLimit(q,1,.1,100,0,0,p)); assert(!TxLimit(q,-1,.1,101,101.25,0,p));
      assert(TxLimit(q,-1,.1,101,101.50,100.50,p));
      q.connected=false;assert(!TxMarket(q,1,.1,0,0,p));
      q.connected=true;q.bid=0;assert(!TxMarket(q,1,.1,0,0,p));
      q.bid=100;q.tickSize=0;assert(!TxMarket(q,1,.1,0,0,p));
   } else if(name=="protection"){
      row=rows[0];
      assert(TxProtect(q,row,1)); near(row.be,99.25); near(row.tp,110);
      assert(TxProtect(q,row,0)); near(row.be,97.25);
      assert(!TxProtect(q,row,-1)); assert(!TxProtect(q,row,.001));
      q.freeze=75;assert(!TxProtect(q,row,1));q.freeze=74;assert(TxProtect(q,row,1));
      q.freeze=25;row.tp=100.25;assert(!TxProtect(q,row,1));row.tp=110;
      q.stops=76;assert(!TxProtect(q,row,1));q.stops=75;assert(TxProtect(q,row,1));
      row.side=-1;row.open=103.125;row.tp=90;row.sl=0;
      assert(TxProtect(q,row,1));near(row.be,101);near(row.tp,90);
      assert(TxProtect(q,row,0));near(row.be,103);
      row.symbol="XAUUSD";assert(!TxProtect(q,row,1));near(row.be,0);
      row=rows[0];calcOK=false;assert(!TxProtect(q,row,1));
   } else if(name=="precision"){
      q.simulation=true;q.stops=0;row.symbol=q.symbol;
      int cases[][3]={{2,1,1000000},{2,25,1250000},{5,1,1000000},{3,5,130000},{1,5,5000000},
                      {2,1,10000},{8,1,100000000},{2,1,50000000},{2,5,312500},{5,10,5500}};
      for(auto &c:cases){
         int tickPoints=c[1];int64_t micros=c[2];q.digits=c[0];
         double factor=std::pow(10,q.digits),base=2000000;
         q.point=1/factor;q.tickSize=tickPoints/factor;q.tickValue=micros/1e6;
         for(int side:{1,-1})for(int v:{1,2,3,7,10,11,17,25,29,33,50,51,75,100,105,399,1000,10000})
         for(int cents:{0,1,2,3,4,6,10,25,30,50,55,90,99,100,101,105,212,233,250,310,990,1250,2501,10000})
         for(int half:{0,1}){
            int64_t a=2000000LL*cents+side*half*v*micros,b=2*v*micros;
            double grid=base+side*(a/b+(a%b>0));
            row.side=side;row.open=(base+.5*half)*tickPoints/factor;row.lots=v/100.;
            q.bid=(grid+10*side)*tickPoints/factor;q.ask=(grid+10*side+2)*tickPoints/factor;
            assert(TxProtect(q,row,cents/100.));assert(row.be==grid*tickPoints/factor);
         }
      }
      q.digits=8;q.point=q.tickSize=1e-8;q.tickValue=100;q.bid=99999;q.ask=100001;
      row.open=99998;row.side=1;row.lots=100;
      assert(TxProtect(q,row,1));assert(row.be==99998.00000001);
      assert(TxProtect(q,row,0));assert(row.be==99998);
   } else if(name=="guards"){
      assert(TxPriceWithin(q,100,100.25,25)); assert(!TxPriceWithin(q,100,99.75,24));
      assert(TxPriceWithin(q,100,100,0)); assert(!TxPriceWithin(q,100,0,100000));
      assert(TxInSession(86399,0,86400)); assert(!TxInSession(86400,0,86400));
      assert(TxInSession(90000,75600,115200)); assert(!TxInSession(115200,75600,115200));
      assert(TxInSession(90000,75600,28800)); assert(!TxInSession(3600,75600,28800));
      assert(TxMarket(q,1,.1,50,100,p));
      stamp+=30000;assert(!TxSend(p,msg));stamp-=30000;
      server="other";assert(!TxSend(p,msg));server="Test";
      _Symbol="XAUUSD";assert(!TxSend(p,msg));_Symbol="XAUUSDc";
      currency="USD";assert(!TxSend(p,msg));currency="USC";
      for(int k:{TERMINAL_CONNECTED,TERMINAL_TRADE_ALLOWED,MQL_TRADE_ALLOWED,ACCOUNT_TRADE_ALLOWED,ACCOUNT_TRADE_EXPERT}){
         props[k]=0;assert(!TxSend(p,msg));props[k]=1;
      }
      session=false;assert(!TxSend(p,msg));session=true;
      stopping=true;assert(!TxSend(p,msg));stopping=false;
      chart="XAUUSD";assert(!TxSend(p,msg));chart=_Symbol;
      p.quote.simulation=true;assert(!TxSend(p,msg));assert(sent.empty());
      q.simulation=true;assert(!TxClose(q,rows,TX_ALL,msg));assert(!TxCancel(q,orders[0],msg));
      assert(!TxBreakEven(q,rows,1,msg));assert(sent.empty());
   } else if(name=="entry"){
      assert(TxMarket(q,1,.1,50,100,p));
      tick.ask+=.25;assert(!TxSend(p,msg));tick.ask-=.25;
      props[SYMBOL_TRADE_MODE]=SYMBOL_TRADE_MODE_SHORTONLY;assert(!TxSend(p,msg));
      props[SYMBOL_TRADE_MODE]=SYMBOL_TRADE_MODE_FULL;
      props[SYMBOL_FILLING_MODE]=0;assert(!TxSend(p,msg));props[SYMBOL_FILLING_MODE]=SYMBOL_FILLING_IOC;
      props[SYMBOL_VOLUME_LIMIT]=.49;assert(!TxSend(p,msg));props[SYMBOL_VOLUME_LIMIT]=0;
      assert(TxSend(p,msg));assert(sent.size()==1);
      auto req=sent.back();assert(req.symbol==_Symbol && req.action==TRADE_ACTION_DEAL && req.type==ORDER_TYPE_BUY);
      assert(req.type_filling==ORDER_FILLING_IOC && req.deviation==20 && req.position==0);
      near(req.volume,.1);near(req.sl,99.75);near(req.tp,101.25);
      assert(TxLimit(q,-1,.1,101,102,98,p));retcode=TRADE_RETCODE_PLACED;
      assert(TxSend(p,msg));req=sent.back();
      assert(req.action==TRADE_ACTION_PENDING && req.type==ORDER_TYPE_SELL_LIMIT);
      assert(req.type_filling==ORDER_FILLING_RETURN && req.type_time==ORDER_TIME_GTC);
      near(req.price,101);near(req.sl,102);near(req.tp,98);
      assert(sent.size()==2);
   } else if(name=="recheck"){
      assert(TxMarket(q,1,.1,50,100,p));
      checked=TRADE_RETCODE_NO_MONEY;assert(!TxSend(p,msg));checked=0;
      checkOK=false;assert(!TxSend(p,msg));checkOK=true;
      afterCheck=[](){props[ACCOUNT_LOGIN]++;};assert(!TxSend(p,msg));props[ACCOUNT_LOGIN]--;
      afterCheck=[](){tick.ask+=.25;};assert(!TxSend(p,msg));tick.ask-=.25;
      afterCheck=[](){positions.at(1).lots=.2;};assert(!TxClose(q,rows,TX_ALL,msg));positions.at(1).lots=.1;
      afterCheck=[](){pending.at(1).entry=104;};assert(!TxCancel(q,orders[0],msg));pending.at(1).entry=103;
      afterCheck=[](){positions.at(1).sl=99.50;};assert(!TxBreakEven(q,rows,1,msg));
      assert(sent.empty() && checks>=7);
   } else if(name=="close"){
      assert(TxMatch(rows[0],TX_LONG) && TxMatch(rows[0],TX_WIN) && !TxMatch(rows[0],TX_LOSS));
      assert(TxMatch(rows[1],TX_SHORT) && TxMatch(rows[1],TX_LOSS) && !TxMatch(rows[1],TX_WIN));
      assert(TxMatch(rows[0],TX_SINGLE,505) && !TxMatch(rows[0],TX_SINGLE,506));
      assert(!TxClose(q,rows,TX_SINGLE,msg)); assert(!TxClose(q,rows,TX_LONG,msg));
      auto changed=rows;changed[1].lots=.2;assert(!TxClose(q,changed,TX_ALL,msg));
      changed[1]=changed[0];assert(!TxClose(q,changed,TX_ALL,msg));
      changed[1].symbol="XAUUSD";changed[1].ticket=15;assert(!TxClose(q,changed,TX_ALL,msg));
      std::vector<TxPosition> win={rows[0]};
      positions[1].profit=-200;assert(!TxClose(q,win,TX_WIN,msg));positions[1].profit=125;
      assert(sent.empty());
      assert(TxClose(q,win,TX_SINGLE,msg));assert(sent.size()==1);
      auto req=sent.back();assert(req.symbol==_Symbol && req.position==505 && req.type==ORDER_TYPE_SELL);
      near(req.volume,.1);assert(req.action==TRADE_ACTION_DEAL);
      afterSend=[](){retcode=TRADE_RETCODE_DONE_PARTIAL;};
      assert(!TxClose(q,rows,TX_ALL,msg));assert(sent.size()==3);assert(msg.find("部分")!=string::npos);
      req=sent.back();assert(req.position==506 && req.type==ORDER_TYPE_BUY);
   } else if(name=="orders"){
      auto changed=orders[0];changed.lots=.15;assert(!TxCancel(q,changed,msg));
      changed=orders[0];changed.symbol="XAUUSD";changed.ticket=21;assert(!TxCancel(q,changed,msg));
      props[SYMBOL_TRADE_FREEZE_LEVEL]=300;assert(!TxCancel(q,orders[0],msg));
      props[SYMBOL_TRADE_FREEZE_LEVEL]=0;assert(TxCancel(q,orders[0],msg));
      assert(sent.size()==1 && sent[0].action==TRADE_ACTION_REMOVE && sent[0].order==22);
      assert(TxBreakEven(q,rows,1,msg));assert(sent.size()==2);
      auto req=sent.back();assert(req.action==TRADE_ACTION_SLTP && req.position==505);
      near(req.sl,99.25);near(req.tp,110);
      positions[1].sl=99.5;assert(!TxBreakEven(q,rows,1,msg));assert(sent.size()==2);
   } else if(name=="netting"){
      positions.pop_back();props[ACCOUNT_MARGIN_MODE]=ACCOUNT_MARGIN_MODE_RETAIL_NETTING;
      assert(TxRead(q,rows,orders));assert(!q.hedging);
      assert(!TxLimit(q,1,.1,96,90.12,100,p));
      assert(!TxLimit(q,1,.1,96,90,100,p)); // 不能静默改写图上已确认的止损线
      assert(TxLimit(q,1,.1,96,92,100,p));near(p.sl,92);near(p.tp,100);
      assert(TxMarket(q,1,.1,0,0,p));near(p.sl,91);near(p.tp,110);
      positions[1].lots=.2;assert(!TxSend(p,msg));positions[1].lots=.1;
      assert(TxSend(p,msg));assert(sent.size()==1);near(sent[0].sl,91);near(sent[0].tp,110);
   } else if(name=="restrictions"){
      assert(TxMarket(q,1,.1,0,0,p));
      props[ACCOUNT_HEDGE_ALLOWED]=0;assert(!TxSend(p,msg));props[ACCOUNT_HEDGE_ALLOWED]=1;
      props[ACCOUNT_FIFO_CLOSE]=1;
      std::vector<TxPosition> newer={rows[1]};
      assert(!TxClose(q,newer,TX_SINGLE,msg));assert(sent.empty());
      std::swap(rows[0],rows[1]);
      afterSend=[](){positions.erase(positions.begin()+1);};
      assert(TxClose(q,rows,TX_ALL,msg));assert(sent.size()==2);
      assert(sent[0].position==505 && sent[1].position==506);
   } else if(name=="outcomes"){
      assert(TxMarket(q,1,.1,0,0,p));
      retcode=TRADE_RETCODE_PLACED;assert(TxSend(p,msg));assert(msg.find("受理")!=string::npos);
      retcode=TRADE_RETCODE_DONE_PARTIAL;assert(!TxSend(p,msg));assert(msg.find("部分")!=string::npos);
      retcode=TRADE_RETCODE_REQUOTE;assert(!TxSend(p,msg));assert(msg.find("报价")!=string::npos);
      retcode=TRADE_RETCODE_TIMEOUT;assert(!TxSend(p,msg));assert(msg.find("超时")!=string::npos);
      retcode=TRADE_RETCODE_DONE;sendOK=false;assert(!TxSend(p,msg));
      assert(sent.size()==5 && checks==5);
   } else if(name=="fills"){
      assert(TxMarket(q,1,.1,0,0,p));
      props[SYMBOL_FILLING_MODE]=SYMBOL_FILLING_FOK|SYMBOL_FILLING_IOC;
      assert(TxSend(p,msg));assert(sent.back().type_filling==ORDER_FILLING_FOK);
      props[SYMBOL_FILLING_MODE]=0;
      props[SYMBOL_TRADE_EXEMODE]=SYMBOL_TRADE_EXECUTION_EXCHANGE;
      assert(TxSend(p,msg));assert(sent.back().type_filling==ORDER_FILLING_RETURN);
      props[SYMBOL_TRADE_EXEMODE]=SYMBOL_TRADE_EXECUTION_INSTANT;
      assert(TxSend(p,msg));assert(sent.back().type_filling==ORDER_FILLING_FOK);
      props[SYMBOL_TRADE_EXEMODE]=SYMBOL_TRADE_EXECUTION_MARKET;
      assert(TxLimit(q,1,.1,99,98,101,p));
      props[SYMBOL_EXPIRATION_MODE]=0;assert(!TxSend(p,msg));
      props[SYMBOL_EXPIRATION_MODE]=SYMBOL_EXPIRATION_DAY;
      assert(TxSend(p,msg));assert(sent.back().type_time==ORDER_TIME_DAY);
      assert(sent.size()==4);
   } else if(name=="levels"){
      row=rows[0];q.simulation=true;q.digits=1;q.tickSize=q.point=.01;
      assert(!TxProtect(q,row,1));q.digits=2;
      q.tickValue=1e-300;row.lots=1e-300;assert(!TxProtect(q,row,1));
      row=rows[0];q.tickValue=1;row.tp=99.95;
      assert(!TxProtect(q,row,1));
   } else return 2;
   return 0;
}
"""


class TradingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        directory = TemporaryDirectory()
        cls.addClassCleanup(directory.cleanup)
        cls.exe = Path(directory.name) / "tx.exe"
        source = HEADER.read_text(encoding="utf-8-sig")
        compile_cpp(MQL_BASE + TERMINAL + "template<class... T> void Print(T... args){}\n" +
                    mql_to_cpp(source, strings=True) + CASES, cls.exe)

    def run_case(self, name):
        result = subprocess.run([str(self.exe), name], capture_output=True,
                                encoding="utf-8", errors="replace", timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_startup_never_reads_terminal(self):
        self.run_case("startup")

    def test_snapshot_filters_full_symbol_and_converts_account_currency_once(self):
        self.run_case("snapshot")

    def test_market_and_limit_volume_side_spread_price_grid_and_distance(self):
        self.run_case("validation")

    def test_protection_frozen_levels_and_missing_profit_conversion(self):
        self.run_case("protection")

    def test_tick_rounding_at_high_precision_and_fractional_entries(self):
        self.run_case("precision")

    def test_simulation_stale_session_unauthorized_and_account_changes_prevent_sending(self):
        self.run_case("guards")

    def test_trade_type_price_volume_limit_and_fill_choice(self):
        self.run_case("entry")

    def test_recheck_after_preflight_rejects_ticket_quotes_or_account_changes(self):
        self.run_case("recheck")

    def test_close_rejects_changed_scope_or_size_and_never_retries_partial_fill(self):
        self.run_case("close")

    def test_cancel_and_breakeven_only_apply_to_exact_eligible_ticket_and_preserve_tp(self):
        self.run_case("orders")

    def test_netting_rechecks_aggregate_position_and_keeps_existing_protection(self):
        self.run_case("netting")

    def test_hedge_ban_and_fifo_restrictions_apply_to_current_symbol(self):
        self.run_case("restrictions")

    def test_accepted_partial_rejected_and_timeout_results_never_cause_resubmission(self):
        self.run_case("outcomes")

    def test_request_fills_and_expiry_follow_broker_flags(self):
        self.run_case("fills")

    def test_invalid_contract_grid_and_crossed_take_profit_skip_protection(self):
        self.run_case("levels")
