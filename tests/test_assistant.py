"""实际主入口的离线交互回归。每个用例都使用独立内存终端，绝不加载 EX5。"""

import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from mql_cpp import compile_cpp
from panel_harness import panel_source

SCENARIOS = r"""
void clickKey(string key){
    for(int i=uiUsed-1;i>=0;i--){
        if(uiHits[i].id!=key)continue;
        auto hit=uiHits[i];
        int x=face.Left()+face.Px(hit.x+hit.w/2), y=face.Top()+face.Px(hit.y+hit.h/2);
        assert(UiTarget(x,y)==key);
        SimClick(x,y,desk.prefix+"Panel");return;
    }
    fprintf(stderr,"button not found %s\n",key.c_str());abort();
}
void startupErrors(){
    SimChart(1440,900);
    simFailDisplay=true;
    assert(OnInit()==INIT_FAILED && simTimer==0);
    assert(!simLog.empty() && simLog.back().find("面板初始化失败")!=string::npos);
    OnDeinit(REASON_INITFAILED);
    simFailDisplay=false; simFailTimer=true;
    assert(OnInit()==INIT_FAILED && simTimer==0);
    assert(simLog.back().find("定时器启动失败")!=string::npos && simLog.back().find("4014")!=string::npos);
    OnDeinit(REASON_INITFAILED);
    assert(objects.empty() && images.empty() && !uiRunning && checks==0 && sent.empty());
    simFailTimer=false;
    assert(OnInit()==INIT_SUCCEEDED && uiRunning && simTimer==1000);
    assert(simLog.back().find("交易助手已就绪")!=string::npos);
    OnDeinit(REASON_REMOVE);
}
void lifecycle(){
    InpServerUTC=15;assert(OnInit()==INIT_PARAMETERS_INCORRECT && simTimer==0 && !uiRunning); InpServerUTC=0;
    SimChart(1440,900);assert(OnInit()==0 && simTimer==1000);
    MqlTradeTransaction tx={};tx.type=TRADE_TRANSACTION_DEAL_ADD;
    OnTradeTransaction(tx,{},{});assert(uiRefreshPending && sent.empty()); SimAdvance(230); OnTick(); OnTimer();
    assert(!uiRefreshPending && sent.empty());
    assert(uiRunning && desk.page==PAGE_STATS && face.Width()==320 && face.Height()==562);
    clickKey("main.2");assert(desk.page==PAGE_INDICATORS);
    clickKey("periodLen.0");SimKey('3');SimKey('6');SimKey(13);assert(cfg.ind.period[0]==36);
    clickKey("kind.2");clickKey("bb");assert(cfg.ind.bb);
    clickKey("cycle"); assert(cfg.theme==1);
    clickKey("tf.14");assert(simRequestedPeriod==PERIOD_H4 && simRequestedSymbol==_Symbol);
    OnDeinit(REASON_CHARTCHANGE);
    assert(images.empty()&&objects.empty()&&simLabels.empty());
    assert(chart[CHART_KEYBOARD_CONTROL] && chart[CHART_QUICK_NAVIGATION] && chart[CHART_MOUSE_SCROLL]);
    SimMarket("XAUUSDc",100,100.25,2,.25,125,PERIOD_H4);
    assert(OnInit()==0 && desk.page==PAGE_INDICATORS && desk.kind==2);
    assert(cfg.ind.bb && cfg.ind.period[0]==36 && cfg.theme==1);
    clickKey("main.1");clickKey("pad.2");
    assert(map.active && map.allowed);
    int gx=guide.Left()+map.tagX+30,gy=map.chip[0];
    SimMouse(gx,gy,1);SimMouse(gx,gy-240,1);SimMouse(gx,gy-240,0);
    assert(UiSide(UiPlan())==-1);
    clickKey("pad.0");clickKey("market.buy");assert(desk.menu==MENU_CONFIRM);
    SimKey(27);assert(desk.menu==MENU_NONE);
    clickKey("settings");clickKey("set.practice");assert(cfg.practice);uiRefreshPending=false;OnTradeTransaction(tx,{},{});assert(!uiRefreshPending);
    clickKey("back");clickKey("main.0");clickKey("deals");
    assert(desk.detail && desk.offset==0);
    SimWheel(face.Left()+40,face.Top()+250,-120);assert(desk.offset==7);
    SimKey(27);
    SimMouse(face.Left()+30,face.Top()+18,1);SimMouse(550,200,1);SimMouse(550,200,0);
    assert(face.Left()==520 && face.Top()==182);
    clickKey("fold");assert(desk.fold);clickKey("fold");assert(!desk.fold);
    SimAdvance(1000);OnTimer();
    assert(sent.empty() && !checks);
    OnDeinit(REASON_REMOVE);assert(objects.empty() && images.empty());
    assert(simTimer==0 && !uiRunning && !chart[CHART_EVENT_MOUSE_MOVE]&&!chart[CHART_EVENT_MOUSE_WHEEL]);
    printf("PASS UI and chart lifecycle\n");
}

std::pair<int,int> xy(string key){
   for(int i=uiUsed-1;i>=0;i--){
      auto h=uiHits[i];
      if(h.id==key) return {face.Left()+face.Px(h.x+h.w/2),face.Top()+face.Px(h.y+h.h/2)};
   }
   fprintf(stderr,"missing %s at menu %d; note %s\n",key.c_str(),desk.menu,desk.note.c_str());
   abort();
}
void confirm(){
   assert(desk.menu==MENU_CONFIRM && uiAct.job!=JOB_NONE);
   SimAdvance(420);clickKey("execute");
   assert(desk.menu==MENU_NONE && uiAct.job==JOB_NONE);
}
void field(int index,string value){
   clickKey("edit."+UiInt(index));
   for(char c:value)SimKey(c=='.'?190:c);
   SimKey(13);
}
void waitQuote(){
   SimAdvance(1100);tick.time=TimeTradeServer();OnTimer();
}
void test(string name){
   assert(OnInit()==0 && uiRunning && sent.empty() && checks==0);
   int h=face.Height();
   for(int i=0;i<4;i++){clickKey("main."+UiInt(i));assert(face.Height()==h && desk.page==i);}
   clickKey("main.1");
   if(name=="market"){
      assert(form.v[F_LOT]=="1.00");
      for(int i=0;i<5;i++){clickKey("lot."+UiInt(i));assert(UiNumber(form.v[F_LOT])==UiPreset(i));}
      clickKey("less");assert(form.v[F_LOT]=="4.95");clickKey("more");assert(form.v[F_LOT]=="5.00");
      field(F_LOT,"0.5");field(F_MSL,"75");field(F_MTP,"150");
      clickKey("market.buy");assert(sent.empty() && checks==0);
      clickKey("execute");assert(sent.empty());
      confirm();assert(sent.size()==1 && sent[0].symbol=="XAUUSDc");
      auto r=sent[0];assert(r.action==TRADE_ACTION_DEAL && r.volume==.5 && r.type==ORDER_TYPE_BUY);
      assert(r.sl==99.5 && r.tp==101.75);
   }else if(name=="arbitrary"){
      for(string symbol:{"EURUSD.a","US30.cash","BTCUSD-z","MY.TEST#1"}){
         OnDeinit(REASON_CHARTCHANGE);
         SimMarket(symbol,100,100.25,2,.25,125);
         assert(OnInit()==0 && uiPos.empty() && uiOrders.empty());
         clickKey("main.1");
         assert(form.v[F_LOT]=="0.10" && uiQuote.symbol==symbol);
         clickKey("market.sell");confirm();
         assert(!sent.empty() && sent.back().symbol==symbol && sent.back().type==ORDER_TYPE_SELL);
         assert(sent.back().volume==.1 && sent.back().position==0);
      }
      assert(sent.size()==4);
   }else if(name=="frozenRequest"){
      clickKey("market.buy");
      props[SYMBOL_TRADE_CONTRACT_SIZE]=1000;confirm();assert(sent.empty());
   }else if(name=="noImplicit"){
      clickKey("ask.market");clickKey("market.buy");assert(sent.size()==1);
      for(int i=0;i<25;i++){
         MqlTradeTransaction tx={};tx.type=TRADE_TRANSACTION_ORDER_UPDATE;
         OnTradeTransaction(tx,{},{});SimAdvance(500);OnTick();OnTimer();SimKey(13);
      }
      assert(sent.size()==1);
   }else if(name=="expiration"){
      clickKey("market.sell");SimAdvance(30001);OnTimer();
      assert(sent.empty() && desk.menu==MENU_NONE);
   }else if(name=="limit"){
      clickKey("pad.1");clickKey("side.sell");
      field(F_LE,"102.50");field(F_LS,"103.50");field(F_LT,"97.50");
      clickKey("onChart");assert(desk.pad==PAD_PLAN && map.active && map.allowed);
      int gx=guide.Left()+guide.Px(map.width-15),gy=guide.Px(map.chip[0]);
      SimClick(gx,gy);confirm();
      assert(sent.size()==1 && sent[0].symbol=="XAUUSDc" && sent[0].action==TRADE_ACTION_PENDING);
      assert(sent[0].type==ORDER_TYPE_SELL_LIMIT && sent[0].sl==103.5 && sent[0].tp==97.5);
      assert(!form.plan && !map.active);
   }else if(name=="subcent"){
      assert(UiCash(.001)=="<+0.01" && UiCash(-.001)==">-0.01" && UiCash(0)=="0.00");
      UiPractice rounding;
      rounding.Reset(_Symbol,100.01,100.02,2,.01,.50,0,0,false);
      TxQuote q={};vector<TxPosition> rows;vector<TxOrder> orders;
      rounding.Read(q,rows,orders,1,false);TxPreview preview={};assert(TxMarket(q,1,.01,0,0,preview));
      TxOrder zero={};string reply;
      assert(rounding.Execute(JOB_MARKET,preview,rows,zero,uiStats,desk.utc,reply));
      rounding.Read(q,rows,orders,1,false);assert(rows.size()==1 && rows[0].profit==-.01);
   }else if(name=="inline"){
      clickKey("pad.1");clickKey("inlinePending");clickKey("cancel.22");clickKey("back");
      assert(sent.empty() && desk.pad==PAD_LIMIT);
      clickKey("inlineBack");clickKey("pad.2");clickKey("inlinePending");clickKey("cancel.23");
      confirm();assert(sent.size()==1 && sent.front().order==23 && desk.pad==PAD_PLAN);
   }else if(name=="tickets"){
      for(int i=0;i<6;i++){
         auto p=positions[1];p.id=ulong(4120+i);positions.push_back(p);
      }
      waitQuote();clickKey("main.3");clickKey("batch.0");
      auto visible=[](string text){
         for(auto &item:simLabels.at(desk.prefix+"Panel"))if(item.text.find(text)!=string::npos)return true;
         return false;
      };
      assert(visible("#505") && visible("#506"));
      clickKey("tickets.next");assert(visible("#4125"));
      clickKey("back");assert(sent.empty());
   }else if(name=="pending"){
      clickKey("pad.4");clickKey("cancel.22");confirm();
      assert(sent.size()==1 && sent[0].order==22 && sent[0].symbol=="XAUUSDc");
   }else if(name=="close"){
      clickKey("pad.3");clickKey("close.506");confirm();
      assert(sent.size()==1 && sent[0].position==506 && sent[0].type==ORDER_TYPE_BUY);
   }else if(name=="profit"){
      clickKey("main.3");clickKey("batch.3");assert(selection.size()==1);
      positions[1].profit=-350;confirm();assert(sent.empty());
   }else if(name=="protect"){
      positions.push_back({"XAUUSDc",601,POSITION_TYPE_SELL,.2,104,0,99,300,0});
      waitQuote();clickKey("protect");assert(sent.size()==2);
      for(auto &r:sent){
         assert(r.action==TRADE_ACTION_SLTP && r.symbol==_Symbol);
         if(r.position==505)assert(r.sl==99.25 && r.tp==110);
         else assert(r.position==601 && r.sl==103 && r.tp==99);
      }
   }else if(name=="practice"){
      clickKey("settings");clickKey("set.practice");clickKey("back");
      assert(uiQuote.simulation && cfg.practice && uiPos.size()==3);
      clickKey("market.sell");confirm();assert(uiPos.size()==4);
      waitQuote();clickKey("pad.1");clickKey("limit.send");confirm();assert(uiOrders.size()==1);
      waitQuote();clickKey("pad.4");clickKey("cancel."+UiTicket(uiOrders[0].ticket));confirm();
      assert(uiOrders.empty());waitQuote();
      clickKey("main.3");clickKey("batch.0");confirm();
      assert(uiPos.empty() && uiStats.view.exits==28);
      clickKey("settings");clickKey("sampleReset");assert(uiPos.size()==3 && uiStats.view.exits==24);
      clickKey("set.offline");assert(!uiQuote.connected && uiPos.empty());
      clickKey("set.offline");clickKey("set.practice");assert(!cfg.practice && !uiQuote.simulation);
      assert(sent.empty() && !checks);
   }else if(name=="escape"||name=="timeout"){
      auto [x,y]=xy("protect");
      SimMouse(800,600,1);SimMouse(x,y,1);
      if(name=="escape") SimKey(27); else {SimAdvance(16000);OnTimer();}
      SimMouse(x+1,y,1);SimMouse(x+1,y,0);assert(sent.empty() && !checks);
   }else if(name=="switch"||name=="add"||name=="all"){
      if(name=="all"){clickKey("main.3");clickKey("ask.close");}
      auto [x,y]=xy(name=="all"?"batch.0":"protect");
      SimMouse(x,y,1);
      if(name=="switch"){props[ACCOUNT_LOGIN]=23;positions[1].id=325;}
      else positions.push_back({"XAUUSDc",333,POSITION_TYPE_BUY,.1,95,91,110,125,-25});
      SimAdvance(500);OnTimer();SimMouse(x,y,0);
      if(name=="switch")assert(sent.empty());
      for(auto &r:sent)assert(r.position!=333 && r.position!=325);
   }else if(name=="hidden"||name=="moved"||name=="foreign"){
      clickKey("ask.market");
      auto [x,y]=xy("market.buy");
      auto id=desk.prefix+"Panel";
      if(name=="hidden")ObjectDelete(0,id);
      else if(name=="moved")ObjectSetInteger(0,id,OBJPROP_XDISTANCE,x+100);
      else ObjectSetString(0,id,OBJPROP_BMPFILE,0,"foreign-resource");
      SimClick(x,y);assert(sent.empty() && !checks);
      OnDeinit(REASON_REMOVE);
      if(name=="foreign")assert(ObjectFind(0,id)>=0 && links[id]=="foreign-resource");
      return;
   }else if(name=="foreignClick"){
      clickKey("ask.market");auto [x,y]=xy("market.buy");SimMouse(x,y,1);
      OnChartEvent(CHARTEVENT_OBJECT_CLICK,x,y,"foreign");SimMouse(x,y,0);assert(sent.empty());
   }else if(name=="covered"){
      clickKey("ask.market");auto [x,y]=xy("market.buy");SimClick(x,y,"ThirdPartyForeground");
      assert(sent.empty() && !checks);
   }else if(name=="slowClick"){
      clickKey("ask.market");auto [x,y]=xy("market.buy");SimMouse(x,y,1);
      OnChartEvent(CHARTEVENT_OBJECT_CLICK,x,y,desk.prefix+"Panel");
      SimMouse(x,y,0);assert(sent.size()==1);
   }else if(name=="renderFailure"){
      clickKey("ask.market");clickKey("main.0");simFailDisplay=true;clickKey("main.1");
      SimClick(face.Left()+220,face.Top()+345);assert(sent.empty());
      simFailDisplay=false;OnTimer();
   }else if(name=="delay"){
      clickKey("ask.market");afterSend=[](){SimAdvance(950);};
      clickKey("market.buy");clickKey("market.buy");assert(sent.size()==1);
   }else if(name=="partial"){
      retcode=TRADE_RETCODE_DONE_PARTIAL;clickKey("main.3");clickKey("batch.0");confirm();
      assert(sent.size()==2);string log;for(auto &msg:simLog)log+=msg;
      assert(log.find("#505")!=string::npos && log.find("#506")!=string::npos);
   }else if(name=="fraction"){
      field(F_MTP,"1.5");TxPreview p={};assert(!UiMarketPreview(1,p));
      assert(form.v[F_MTP]=="1.5" && sent.empty());
   }else if(name=="narrow"){
      clickKey("pad.2");
      for(auto [w,h]:std::vector<std::pair<int,int>>{{375,720},{320,550},{420,820}}){
        SimChart(w,h);OnTimer();assert(map.active && map.allowed);
        int x=guide.Left()+guide.Px(map.width-15), y=guide.Top()+guide.Px(map.chip[0]);
        assert(UiTarget(x,y)=="plan.send" && !face.Inside(x,y));
      }
   }else if(name=="demoHistory"){
      clickKey("settings");clickKey("set.practice");clickKey("back");clickKey("pad.3");
      clickKey("close."+UiTicket(uiPos[0].ticket));confirm();
      assert(uiStats.view.exits==25 && uiPos.size()==2);
      double balance=uiStats.view.balance;
      clickKey("settings");clickKey("set.practice");clickKey("set.practice");
      assert(uiStats.view.exits==25 && uiPos.size()==2 && uiStats.view.balance==balance);
      clickKey("set.offline");clickKey("back");clickKey("tf.14");OnDeinit(REASON_CHARTCHANGE);
      simFiles.clear();
      SimMarket("XAUUSDc",100,100.25,2,.25,125,PERIOD_H4);
      assert(OnInit()==0 && desk.offline && !uiQuote.connected && cfg.practice);
      assert(sent.empty());
   }else if(name=="price"){
      SimMarket("XAUUSDc",100,100.01,2,.01,125);props[SYMBOL_TRADE_STOPS_LEVEL]=0;
      OnTimer();field(F_MTP,"5");clickKey("market.buy");
      tick.bid=100.04;tick.ask=100.16;confirm();assert(sent.empty());
   }else if(name=="stale"){
      SimAdvance(86400000);OnTimer();
      assert(uiQuote.blocked!="");
      clickKey("ask.market");clickKey("market.buy");assert(sent.empty());
   }else if(name=="persistence"){
      field(F_BE,"2.5");OnDeinit(REASON_REMOVE);assert(OnInit()==0);
      assert(form.v[F_BE]=="2.50");
      OnDeinit(REASON_CHARTCHANGE);SimMarket("XAUUSD");assert(OnInit()==0);
      assert(form.v[F_BE]=="1.00" && form.v[F_LOT]=="0.10");
      OnDeinit(REASON_CHARTCHANGE);SimMarket("XAUUSDc");assert(OnInit()==0);
      assert(form.v[F_BE]=="2.50" && form.v[F_LOT]=="1.00");
      OnDeinit(REASON_ACCOUNT);props[ACCOUNT_LOGIN]=55;assert(OnInit()==0);
      assert(form.v[F_BE]=="1.00");
      OnDeinit(REASON_ACCOUNT);props[ACCOUNT_LOGIN]=42;currency="EUR";assert(OnInit()==0);
      assert(form.v[F_BE]=="1.00");
   }else if(name=="corner"){
      // 低矮图表中，MT5 的标志会盖住左下角的 M1。只调整首次放置，拖动后尊重用户坐标。
      for(int dpi:{96,120,144}){
         SimChart(1844,560,dpi);cfg.x=cfg.y=-1;OnTimer();
         assert(face.Left()>=40*dpi/96 && face.Top()+face.Height()<=560);
         int x=face.Left(),y=face.Top(),height=face.Height();
         assert(xy("tf.0").first>x);
         for(int i=0;i<4;i++){
            clickKey("main."+UiInt(i));
            assert(face.Left()==x && face.Top()==y && face.Height()==height);
         }
         cfg.x=8;cfg.y=5;OnTimer();assert(face.Left()==8 && face.Top()==5);
      }
      SimChart(1440,900);cfg.x=cfg.y=-1;OnTimer();assert(face.Left()==12);
   }else if(name=="avoid"){
      chart[CHART_SHOW_ONE_CLICK]=true;
      for(auto [w,h]:std::vector<std::pair<int,int>>{{980,610},{420,516},{1090,850},{290,490}}){
         SimChart(w,h);
         cfg.x=15;cfg.y=25;OnTimer();
         assert(!face.Width()||face.Left()>=246||face.Top()>=108);
         assert(face.Left()+face.Width()<=w && face.Top()+face.Height()<=h);
      }
      assert(sent.empty());
   }else if(name=="periods"){
      for(int i=0;i<21;i++){
         clickKey("periods");clickKey("tf."+UiInt(i));
         assert(_Symbol=="XAUUSDc");
         if(_Period!=UiPeriod(i))assert(simRequestedPeriod==UiPeriod(i) && simRequestedSymbol==_Symbol);
      }
      assert(sent.empty());
   }else abort();
   OnDeinit(REASON_REMOVE);
   assert(!simTimer && !uiRunning && objects.empty() && images.empty());
}
int main(int argc,char** argv){
   if(argc!=2)return 1;
   string name=argv[1];
   if(name=="startupErrors")startupErrors();
   else if(name=="lifecycle")lifecycle();
   else test(name);
   return 0;
}
"""


class AssistantTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        cls.exe = Path(temp.name) / "assistant.exe"
        compile_cpp(panel_source("肖鸣兴-MT5.mq5") + SCENARIOS, cls.exe)

    def run_cases(self, cases):
        for case in cases.split():
            with self.subTest(case=case):
                result = subprocess.run([self.exe, case], capture_output=True, timeout=30)
                self.assertEqual(result.returncode, 0, result.stderr.decode("utf-8", errors="replace"))

    def test_startup_failures_report_stage_and_clean_up(self):
        self.run_cases("startupErrors")

    def test_complete_chart_lifecycle(self):
        self.run_cases("lifecycle periods avoid corner persistence narrow demoHistory")

    def test_confirmed_clicks_and_currency(self):
        self.run_cases("market limit pending close profit protect practice expiration partial fraction delay subcent inline tickets arbitrary frozenRequest noImplicit")

    def test_no_stale_or_invisible_gestures(self):
        self.run_cases("escape timeout switch add all hidden moved foreign foreignClick covered slowClick renderFailure")

    def test_no_stale_or_changed_price(self):
        self.run_cases("price stale")
