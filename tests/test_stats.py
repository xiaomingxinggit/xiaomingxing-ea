"""用固定数据代替 MT5 读取接口，运行 Stats.mqh 的持仓还原、筛选和缓存逻辑。"""

import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from mql_cpp import MQL_BASE, compile_cpp, mql_to_cpp


ROOT = Path(__file__).resolve().parents[1]
HEADER = ROOT / "src" / "Stats.mqh"


class StatsSourceTests(unittest.TestCase):
    def test_standalone_read_only_header(self):
        raw = HEADER.read_bytes()
        self.assertTrue(raw.startswith(b"\xef\xbb\xbf"))
        header = raw.decode("utf-8-sig")
        self.assertNotRegex(header, r"(?m)^\s*#\s*(?:include|import)\b")
        self.assertNotRegex(header, r"\b(?:OrderSend(?:Async)?|SymbolSelect|_Symbol|Symbol\(\))\b")


TERMINAL = r"""
enum {
   TERMINAL_CONNECTED, ACCOUNT_LOGIN, ACCOUNT_SERVER, ACCOUNT_CURRENCY, ACCOUNT_BALANCE, ACCOUNT_EQUITY,
   POSITION_PROFIT, POSITION_SWAP, DEAL_TYPE, DEAL_ENTRY, DEAL_TIME_MSC, DEAL_POSITION_ID,
   DEAL_VOLUME, DEAL_PRICE, DEAL_PROFIT, DEAL_COMMISSION, DEAL_FEE, DEAL_SWAP, DEAL_SYMBOL,
   DEAL_TYPE_BUY, DEAL_TYPE_SELL, DEAL_TYPE_BALANCE, DEAL_TYPE_CREDIT, DEAL_TYPE_COMMISSION,
   DEAL_ENTRY_IN, DEAL_ENTRY_OUT, DEAL_ENTRY_INOUT, DEAL_ENTRY_OUT_BY
};
struct Fill {
   ulong ticket;
   int64_t ms,id,type,entry;
   double lots,price,profit,commission=0,fee=0,swap=0;
   string symbol="XAUUSDc";
};
std::vector<Fill> fills;
std::vector<ulong> selected;
bool connected=true, history=true, positions=true, account=true;
int reads=0, selects=0, login=23, broken=0;
string currency="USC", server="test";
datetime since=0, until=0;
int TerminalInfoInteger(int){++reads;return connected;}
int AccountInfoInteger(int){++reads;return login;}
string AccountInfoString(int p){++reads;return p==ACCOUNT_SERVER?server:currency;}
double AccountInfoDouble(int p){
   ++reads;
   if(!account){_LastError=1;return 0;}
   return p==ACCOUNT_BALANCE?1210900:1211650;
}
int PositionsTotal(){return 2;}
int index_pos=0;
ulong PositionGetTicket(int i){index_pos=i;return i+101;}
bool PositionGetDouble(int p,double &out){
   out=p==POSITION_SWAP?(index_pos?10:-50):(index_pos?-60:850);
   return positions;
}
bool HistorySelect(datetime start,datetime stop){
   ++selects;
   since=start; until=stop;
   selected.clear();
   for(const auto &f:fills)
      if(start<=f.ms/1000 && f.ms/1000<=stop) selected.push_back(f.ticket);
   return history;
}
int HistoryDealsTotal(){return ArraySize(selected);}
ulong HistoryDealGetTicket(int i){return selected.at(i);}
const Fill &fill(ulong ticket){
   ++reads;
   if(ticket>0 && ticket<=fills.size() && fills[ticket-1].ticket==ticket) return fills[ticket-1];
   for(const auto &f:fills) if(f.ticket==ticket) return f;
   std::abort();
}
bool HistoryDealGetInteger(ulong t,int p,int64_t &x){
   auto &f=fill(t);
   x=p==DEAL_TYPE?f.type:p==DEAL_ENTRY?f.entry:p==DEAL_TIME_MSC?f.ms:f.id;
   return t!=broken;
}
bool HistoryDealGetDouble(ulong t,int p,double &x){
   auto &f=fill(t);
   x=p==DEAL_VOLUME?f.lots:p==DEAL_PRICE?f.price:p==DEAL_PROFIT?f.profit:
     p==DEAL_COMMISSION?f.commission:p==DEAL_SWAP?f.swap:f.fee;
   return t!=broken;
}
bool HistoryDealGetString(ulong t,int,string &x){x=fill(t).symbol;return t!=broken;}
"""


CASES = r"""
constexpr datetime day=1798732800; // 北京 2027-01-01 00:00:00
constexpr int64_t base=(day+7200)*1000; // 服务器 UTC+2
bool near(double x,double want){return std::abs(x-want)<1e-8;}
void seed(){
   fills={
      {1,base-1,91,DEAL_TYPE_BUY, DEAL_ENTRY_IN,2,100,0,-25},
      {2,base,91,DEAL_TYPE_BUY, DEAL_ENTRY_IN,1,130,0,-25,-5},
      {3,base+2010,91,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,.5,122,500,-20,-5,-50},
      {4,base+2010,91,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,1,123,100},
      {5,base+2020,91,DEAL_TYPE_SELL,DEAL_ENTRY_INOUT,2.5,108,10,-25},
      {6,base+2200,91,DEAL_TYPE_BUY,DEAL_ENTRY_OUT_BY,1,108,25,-25},
      {7,base+3000,0,DEAL_TYPE_BALANCE,DEAL_ENTRY_IN,0,0,10000},
      {8,base+3100,0,DEAL_TYPE_COMMISSION,DEAL_ENTRY_IN,0,0,-500},
      {9,base+90000,0,DEAL_TYPE_BUY,DEAL_ENTRY_OUT,.1,1.22,400,0,0,0,"EURUSD"}
   };
}
#define CHECK(expr) if(!(expr)){std::fprintf(stderr,"line %d: %s\n",__LINE__,#expr);return 1;}
int main(int argc,char **argv){
   string name=argv[1];
   StStats s;
   if(name=="demo"){
      CHECK(StSelfCheck());
      CHECK(!s.DemoClose(day,"EURUSD",1,.1,1,1.2,2));
      for(auto [days,total,count]:std::vector<std::tuple<int,double,int>>{
           {1,326.40,12},{7,526.40,24},{30,673.00,38},{0,937.20,50}}){
         CHECK(s.Demo(day+500,days));
         CHECK(near(s.view.net,total) && near(s.view.closed_net,total));
         CHECK(s.view.exits==count && ArraySize(s.rows)==count);
         CHECK(near(s.view.balance,12846.20) && near(s.view.equity,12891.30));
         CHECK(near(s.points.back().value,total) && s.points.front().value==0);
      }
      CHECK(s.DemoClose(day+501,"EURUSD",-1,.1,1.21,1.2,7));
      CHECK(s.Demo(day+502,1,1.25));
      CHECK(near(s.view.net,333.4) && near(s.view.equity,12854.45));
      CHECK(s.rows.back().side==-1 && s.rows.back().symbol=="EURUSD");
      CHECK(s.Demo(day+86400,1) && s.view.exits==0 && near(s.view.net,0));
      CHECK(reads==0 && selects==0);
      connected=false;
      CHECK(!s.Refresh(day+503,7) && !s.view.connected && s.rows.empty() && s.points.empty());
   }
   else if(name=="settlement"){
      seed();
      CHECK(s.Refresh(day+60,1,2));
      CHECK(s.view.start_msc==day*1000 && until==day+7260);
      CHECK(s.view.currency=="USD" && near(s.view.net,4.80) && near(s.view.closed_net,5.10));
      CHECK(s.view.exits==4 && s.view.wins==2 && s.view.losses==1 && s.view.evens==1);
      CHECK(near(s.view.balance,12109) && near(s.view.equity,12116.5) && near(s.view.floating,7.5));
      CHECK(s.rows[0].ticket==3 && s.rows[0].side==1 && s.rows[0].symbol=="XAUUSDc");
      CHECK(near(s.rows[0].open,110) && near(s.rows[0].close,122) && near(s.rows[0].lots,.5));
      CHECK(near(s.rows[2].lots,1.5) && near(s.rows[2].open,110) && near(s.rows[2].net,-.15));
      CHECK(near(s.rows[3].open,108) && s.rows[3].side==-1);
      int hits=0;
      for(auto p:s.points) if(p.time_msc==day*1000+2010){CHECK(near(p.value,4.95));++hits;}
      CHECK(hits==1 && near(s.points.back().value,4.80));
      CHECK(s.Refresh(day+61,7,2) && near(s.view.net,4.55) && selects==1);
      CHECK(s.view.start_msc==(day-6*86400)*1000);
      CHECK(s.Refresh(day+62,0,2) && s.view.start_msc==(day-86400)*1000);
      CHECK(near(s.view.floating,7.5));
   }
   else if(name=="cache"){
      seed();
      CHECK(s.Refresh(day+60,1,2));
      ulong revision=s.revision;
      for(int i=61;i<70;i++){CHECK(s.Refresh(day+i,1,2));}
      CHECK(selects==1 && s.points.back().time_msc==s.view.end_msc && s.revision==revision);
      s.Invalidate(false);
      CHECK(s.Refresh(day+91,1,2) && since>0);
      CHECK(near(s.view.net,8.80) && s.view.exits==5 && s.rows.back().symbol=="EURUSD");
      CHECK(s.revision!=revision);
      CHECK(s.rows.back().open==0 && s.rows.back().side==-1);
      s.Invalidate(false);
      CHECK(s.Refresh(day+92,1,2) && s.view.exits==5);
      fills[2].profit=100;
      s.Invalidate();
      CHECK(s.Refresh(day+93,1,2) && near(s.view.net,4.80));
      currency="EUR";
      CHECK(s.Refresh(day+94,1,2) && s.view.currency=="EUR" && near(s.view.net,480));
      fills.clear(); ++login;
      CHECK(s.Refresh(day+95,1,2) && s.view.exits==0 && s.rows.empty() && s.points.size()==2);
      seed(); server="other";
      CHECK(s.Refresh(day+96,1,2) && s.view.exits==5 && near(s.view.net,880));
      CHECK(s.Refresh(day+86401,1,2) && s.view.start_msc==(day+86400)*1000);
   }
   else if(name=="revision"){
      seed();
      CHECK(s.Refresh(day+60,1,2));
      ulong before=s.revision;
      const auto n=s.points.size();
      const double net=s.view.net;
      fills[2].profit-=100;
      fills[4].profit+=100;
      s.Invalidate();
      CHECK(s.Refresh(day+61,1,2) && s.points.size()==n && near(s.view.net,net));
      CHECK(s.revision!=before && near(s.points[2].value,3.95));
      before=s.revision;
      s.Close();
      CHECK(s.Refresh(day+62,1,2) && s.revision!=before);
   }
   else if(name=="failure"){
      seed();
      CHECK(s.Refresh(day+60,1,2));
      history=false; s.Invalidate(false);
      CHECK(!s.Refresh(day+61,1,2) && !s.view.history_ok && s.rows.empty() && s.points.empty());
      CHECK(s.view.float_ok && s.view.account_ok && s.view.net==0 && s.view.exits==0);
      history=true; broken=3;
      CHECK(!s.Refresh(day+62,1,2) && !s.view.history_ok && s.view.net==0);
      broken=0; positions=false;
      CHECK(!s.Refresh(day+63,1,2) && !s.view.float_ok && s.view.floating==0 && s.view.history_ok);
      positions=true; account=false;
      CHECK(!s.Refresh(day+64,1,2) && !s.view.account_ok && s.view.balance==0 && s.view.equity==0);
      connected=false;
      CHECK(!s.Refresh(day+65,1,2) && !s.view.connected && s.rows.empty() && s.points.empty());
      connected=true; account=true; fills.clear();
      CHECK(s.Refresh(day+66,1,2) && s.view.exits==0 && s.view.net==0);
   }
   else if(name=="late"){
      seed();
      std::reverse(fills.begin(),fills.end());
      CHECK(s.Refresh(day+60,1,2) && s.rows[0].ticket==3 && s.rows[1].ticket==4);
      CHECK(near(s.rows[0].open,110) && near(s.rows.back().open,108));
      fills.push_back({10,base+3100,92,DEAL_TYPE_BUY,DEAL_ENTRY_OUT,.1,1.25,100});
      s.Invalidate(false);
      CHECK(s.Refresh(day+61,1,2) && since>0 && s.view.exits==5 && near(s.view.net,5.8));
      fills.push_back({11,base+2050,93,DEAL_TYPE_BUY,DEAL_ENTRY_OUT,.1,1.23,250});
      s.Invalidate(false);
      CHECK(s.Refresh(day+62,1,2) && s.view.exits==6 && near(s.view.net,8.3));
      CHECK(s.rows[3].ticket==11 && s.rows.back().ticket==10);
      CHECK(s.Refresh(day+93,1,2) && s.view.exits==7 && near(s.view.net,12.3));
      CHECK(s.Refresh(day+59,1,2) && s.view.exits==6 && near(s.view.net,8.3));
   }
   else if(name=="sync"){
      fills={{1,base+50000,90,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,1,100,250}};
      CHECK(s.Refresh(day+61,1,2) && s.view.exits==1 && near(s.view.net,2.50));
      s.Invalidate(false);
      CHECK(s.Refresh(day+62,1,2) && s.view.exits==1);
      // 通知已收到，较早的成交下一秒才进入历史，之后没有新的终端通知。
      fills.push_back({2,base+42000,91,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,1,100,150});
      for(int at:{63,94,125,156}){
         CHECK(s.Refresh(day+at,1,2) && s.view.exits==2 && near(s.view.net,4.00));
         CHECK(s.rows[0].ticket==2 && s.rows[1].ticket==1 && near(s.points.back().value,4.00));
      }
      CHECK(since>0);
      // 第二条通知较早到达，第一轮重试期间仍未同步，还夹着一条正常新增的成交。
      s.Invalidate(false);
      CHECK(s.Refresh(day+157,1,2) && s.Refresh(day+158,1,2));
      fills.push_back({3,base+159000,92,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,1,100,125});
      s.Invalidate(false);
      CHECK(s.Refresh(day+159,1,2) && s.view.exits==3);
      fills.push_back({4,base+13000,93,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,1,100,-200});
      CHECK(s.Refresh(day+190,1,2) && s.view.exits==4 && near(s.view.net,3.25));
      s.Invalidate();
      CHECK(s.Refresh(day+191,1,2) && s.view.exits==4 && near(s.view.net,3.25));
   }
   else if(name=="rewind"){
      CHECK(s.Demo(day+500,1) && s.view.exits==12);
      CHECK(s.Demo(day+100,1) && s.view.exits==2 && near(s.view.net,16.7));
      CHECK(s.view.end_msc==(day+100)*1000 && near(s.view.balance,12536.5));
      CHECK(s.Demo(day+500,1) && s.view.exits==12 && near(s.view.balance,12846.2));
      seed();
      fills.push_back({10,base+59000,92,DEAL_TYPE_BUY,DEAL_ENTRY_OUT,.1,1.25,100});
      CHECK(s.Refresh(day+60,1,2) && s.view.exits==5);
      s.Invalidate(false);
      CHECK(s.Refresh(day+61,1,2));
      CHECK(s.Refresh(day+58,1,2) && s.view.exits==4 && near(s.view.net,4.8));
      CHECK(s.view.end_msc==(day+58)*1000);
   }
   else if(name=="large"){
      constexpr int count=30000;
      for(int i=0;i<count;i++){
         const ulong ticket=2*i+1;
         fills.push_back({ticket,base+i*1000,i+1,DEAL_TYPE_BUY,DEAL_ENTRY_IN,1,20,0});
         fills.push_back({ticket+1,base+i*1000+1,i+1,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,1,21,15});
      }
      CHECK(s.Refresh(day+count,0,2) && s.view.exits==count && s.points.size()==count+2);
      CHECK(near(s.view.net,4500) && s.rows.back().open==20);
      const int before=reads;
      for(int i=1;i<=61;i++){CHECK(s.Refresh(day+count+i,0,2));}
      CHECK(reads-before<1000 && selects==3 && s.points.size()==count+2);
      CHECK(near(s.points.back().value,4500) && s.rows.back().ticket==60000);
      // 重复通知或未生成成交的操作不能导致每秒遍历全账户。
      s.Invalidate(false);
      const auto revision=s.revision;
      const int checks=selects,accesses=reads;
      for(int i=62;i<=181;i++){CHECK(s.Refresh(day+count+i,0,2));}
      CHECK(reads-accesses<2000 && selects-checks<20 && s.revision==revision);
   }
   else return 2;
}
"""


class StatsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        cls.exe = Path(temp.name) / "stats.exe"
        source = HEADER.read_text(encoding="utf-8-sig")
        compile_cpp(MQL_BASE + "#include <tuple>\n" + TERMINAL + mql_to_cpp(source) + CASES, cls.exe)

    def run_case(self, name):
        result = subprocess.run([self.exe, name], capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_demo_does_not_access_terminal_or_leak_into_live_data(self):
        self.run_case("demo")

    def test_beijing_settlement_partial_closes_reversal_and_fees(self):
        self.run_case("settlement")

    def test_cache_reuses_history_and_invalidates_on_account_change(self):
        self.run_case("cache")

    def test_errors_clear_stale_values_and_preserve_independent_results(self):
        self.run_case("failure")

    def test_late_arrival_earlier_than_previous_cursor_is_included_once(self):
        self.run_case("late")

    def test_notice_before_history_sync_retains_earlier_unseen_deals(self):
        self.run_case("sync")

    def test_large_history_is_not_read_on_every_timer_event(self):
        self.run_case("large")

    def test_clock_rollback_excludes_future_rows_from_demo_and_account(self):
        self.run_case("rewind")

    def test_curve_change_without_total_or_count_change_invalidates_display(self):
        self.run_case("revision")
