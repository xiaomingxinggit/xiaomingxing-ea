#ifndef XMT_TRADING_MQH
#define XMT_TRADING_MQH

// 显示层的金额已换算为 currency。只有原始账户数值进入模型时才乘以 scale。
struct TxQuote
{
   string symbol,server,rawCurrency,currency,error,blocked;
   long login;
   bool connected,simulation,hedging,fifo;
   int digits,lotDigits,stops,freeze;
   double bid,ask,point,tickSize,tickValue,minLot,maxLot,lotStep,scale,contractSize;
   ulong stamp;
   long mode,execution,filling,orderModes,expiration;
   double low,high,volumeLimit,longLots,shortLots;
   ulong netTicket,netIdentifier;
   int netSide;
   double netLots,netOpen,netSL,netTP;
};

struct TxPosition
{
   ulong ticket,identifier;
   string symbol;
   int side;
   double lots,open,sl,tp,profit,be;
   string reason;
   long opened;
};

struct TxOrder
{
   ulong ticket;
   string symbol,label;
   int side;
   ENUM_ORDER_TYPE type;
   double lots,entry,sl,tp,stopLimit;
};

struct TxPreview
{
   TxQuote quote;
   bool valid,limit,estimated;
   int side;
   double lots,entry,sl,tp,initial,loss,gain,ratio;
   string error,warning;
};

enum TxScope {TX_ALL,TX_LONG,TX_SHORT,TX_WIN,TX_LOSS,TX_SINGLE};

void TxCurrency(TxQuote &q)
{
   q.currency=q.rawCurrency=="USC" ? "USD" : q.rawCurrency;
   q.scale=q.rawCurrency=="USC" ? 0.01 : 1.0;
}

bool TxPositive(const double n)
{
   return MathIsValidNumber(n) && n>0 && n<EMPTY_VALUE;
}

bool TxWhole(const double value)
{
   return MathIsValidNumber(value) && MathAbs(value)<9007199254740992.0 &&
          MathAbs(value-MathRound(value))<=MathMin(0.01,8*DBL_EPSILON*MathMax(1.0,MathAbs(value)));
}

int TxLotDigits(const double step)
{
   for(int i=0;i<8;i++)
      if(TxWhole(step*MathPow(10,i))) return i;
   return 8;
}

double TxLots(const TxQuote &q,const double value)
{
   if(!TxPositive(q.lotStep) || !TxPositive(q.minLot) || q.maxLot<q.minLot ||
      !MathIsValidNumber(value)) return 0;
   double n=MathMax(q.minLot,MathMin(q.maxLot,value));
   return NormalizeDouble(MathMin(q.maxLot,MathMax(q.minLot,MathRound(n/q.lotStep)*q.lotStep)),q.lotDigits);
}

double TxPrice(const TxQuote &q,const double value)
{
   if(!TxPositive(q.tickSize) || !MathIsValidNumber(value)) return 0;
   return NormalizeDouble(MathRound(value/q.tickSize)*q.tickSize,q.digits);
}

bool TxGrid(const TxQuote &q,const double value)
{
   return TxPositive(value) && TxPositive(q.tickSize) && TxWhole(value/q.tickSize);
}

bool TxInBands(const TxQuote &q,const double value)
{
   return (q.low<=0 || value>=q.low) && (q.high<=0 || value<=q.high);
}

// 先按报价精度转成整数点，再算距离，避免临界值少一报价点。
double TxDelta(const TxQuote &q,const double a,const double b)
{
   return MathRound(a/q.point)-MathRound(b/q.point);
}

bool TxPriceWithin(const TxQuote &q,const double requested,const double current,const ulong deviation)
{
   return TxPositive(q.point) && TxPositive(requested) && TxPositive(current) &&
          MathAbs(TxDelta(q,current,requested))<=(double)deviation;
}

bool TxInSession(const long seconds,const long start,const long finish)
{
   // to 可以包含次日部分，不能对它取模。兼容经纪商返回当天的结束时分。
   long endTime=finish<start ? finish+86400 : finish;
   return seconds>=start && seconds<endTime;
}

bool TxFresh(const TxQuote &before,const TxQuote &now)
{
   return !before.simulation && !now.simulation && before.connected && now.connected &&
          before.login>0 && before.login==now.login && before.hedging==now.hedging &&
          StringLen(before.server)>0 && before.server==now.server &&
          StringLen(before.symbol)>0 && before.symbol==now.symbol &&
          StringLen(before.rawCurrency)>0 && before.rawCurrency==now.rawCurrency &&
          before.point==now.point && before.tickSize==now.tickSize && before.digits==now.digits &&
          before.contractSize==now.contractSize && before.lotStep==now.lotStep &&
          before.minLot==now.minLot && before.maxLot==now.maxLot &&
          before.stamp>0 && now.stamp>=before.stamp && now.stamp-before.stamp<30000;
}

bool TxMatch(const TxPosition &row,const TxScope scope,const ulong ticket=0)
{
   if(scope==TX_SINGLE) return ticket>0 && row.ticket==ticket;
   if(scope==TX_LONG) return row.side==1;
   if(scope==TX_SHORT) return row.side==-1;
   if(scope==TX_WIN) return row.profit>0;
   if(scope==TX_LOSS) return row.profit<0;
   return scope==TX_ALL;
}

bool TxSamePosition(const TxPosition &a,const TxPosition &b)
{
   return a.ticket>0 && a.ticket==b.ticket && a.identifier==b.identifier && a.symbol==b.symbol &&
          a.side==b.side && a.open==b.open && a.opened==b.opened && a.lots==b.lots && a.sl==b.sl && a.tp==b.tp;
}

bool TxSameOrder(const TxOrder &a,const TxOrder &b)
{
   return a.ticket>0 && a.ticket==b.ticket && a.symbol==b.symbol && a.type==b.type && a.side==b.side &&
          a.lots==b.lots && a.entry==b.entry && a.sl==b.sl && a.tp==b.tp && a.stopLimit==b.stopLimit;
}

string TxQuoteError(const TxQuote &q)
{
   // 结构体零初始化后的字符串为 NULL。按长度识别已记录的错误，继续检查原始报价。
   if(StringLen(q.error)>0) return q.error;
   if(!q.connected || StringLen(q.symbol)==0) return "未连接";
   if(!TxPositive(q.point) || !TxPositive(q.tickSize) || q.tickSize<q.point ||
      !TxWhole(q.tickSize/q.point) || q.digits<0 || q.digits>8 ||
      MathAbs(q.point*MathPow(10,q.digits)-1)>8*DBL_EPSILON ||
      q.stops<0 || q.freeze<0) return "合约参数不可用";
   if(!TxGrid(q,q.bid) || !TxGrid(q,q.ask) || q.ask<q.bid) return "报价无效";
   return "";
}

string TxVolumeError(const TxQuote &q,const double lots)
{
   if(!TxPositive(q.lotStep) || !TxPositive(q.minLot) || !TxPositive(q.maxLot) ||
      q.maxLot<q.minLot) return "手数规格不可用";
   if(!TxPositive(lots) || lots<q.minLot || lots>q.maxLot || !TxWhole(lots/q.lotStep))
      return "手数 "+DoubleToString(q.minLot,q.lotDigits)+" 至 "+DoubleToString(q.maxLot,q.lotDigits)+
             "，步长 "+DoubleToString(q.lotStep,q.lotDigits);
   return "";
}

// OrderCalcProfit 返回账户原币，缺少换算报价时不伪造估值。
// 模拟合约的 tickValue 是每手每跳的显示币种金额。
double TxGross(const TxQuote &q,const int side,const double lots,const double entry,const double price)
{
   if(q.simulation)
   {
      if(!TxPositive(q.tickValue)) return EMPTY_VALUE;
      return side*TxDelta(q,price,entry)*lots*q.tickValue/MathRound(q.tickSize/q.point);
   }
   double gross=0;
   if(q.symbol!=_Symbol || !OrderCalcProfit(side>0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,
      q.symbol,lots,entry,price,gross) || !MathIsValidNumber(gross)) return EMPTY_VALUE;
   return gross*q.scale;
}

string TxLevelsError(const TxQuote &q,const TxPreview &p)
{
   if(!TxGrid(q,p.entry) || (p.sl!=0 && !TxGrid(q,p.sl)) || (p.tp!=0 && !TxGrid(q,p.tp)))
      return "价格须为正数，最小跳动 "+DoubleToString(q.tickSize,q.digits);
   if(!TxInBands(q,p.entry) || (p.sl!=0 && !TxInBands(q,p.sl)) || (p.tp!=0 && !TxInBands(q,p.tp)))
      return "价格超出当日允许范围";
   if(p.limit && (p.entry>5*q.bid || p.sl>5*q.bid || p.tp>5*q.bid)) return "价格超过当前报价的五倍";
   if(p.sl!=0 && p.side*TxDelta(q,p.entry,p.sl)<=0) return "止损方向错误";
   if(p.tp!=0 && p.side*TxDelta(q,p.tp,p.entry)<=0) return "止盈方向错误";
   return "";
}

// 拖动图上入场线时，满足三线方向关系即可估算，提交还要符合当前报价和最小距离。
string TxDistanceError(const TxQuote &q,const TxPreview &p)
{
   if(p.limit)
   {
      double distance=p.side*TxDelta(q,p.side>0 ? q.ask : q.bid,p.entry);
      if(distance<=0) return p.side>0 ? "买限价须低于 Ask" : "卖限价须高于 Bid";
      if(distance<q.stops) return "挂单价与市价距离不足";
   }
   // 市价单止损止盈以平仓侧报价为准，限价单以指定入场价为准。
   double reference=p.limit ? p.entry : (p.side>0 ? q.bid : q.ask);
   double loss=p.side*TxDelta(q,reference,p.sl),gain=p.side*TxDelta(q,p.tp,reference);
   if(p.sl!=0 && (loss<=0 || loss<q.stops)) return "止损距离不足，请检查点差和最小距离";
   if(p.tp!=0 && (gain<=0 || gain<q.stops)) return "止盈距离不足";
   return "";
}

bool TxEstimate(const TxQuote &q,TxPreview &p)
{
   if(p.error=="") p.error=TxVolumeError(q,p.lots);
   if(p.error=="" && p.side!=1 && p.side!=-1) p.error="请先确定买卖方向";
   if(p.error=="") p.error=TxLevelsError(q,p);
   if(p.error!="") return false;
   // 合并净持仓时，空白保护价不能意外清除原有保护。
   if(!q.simulation && !q.hedging && q.netTicket!=0 && q.netSide==p.side)
   {
      if(p.sl==0) p.sl=q.netSL;
      else if(q.netSL>0 && p.side*(q.netSL-p.sl)>0)
      {
         p.error="新止损弱于已有净持仓保护";
         return false;
      }
      if(p.tp==0) p.tp=q.netTP;
      p.error=TxLevelsError(q,p);
      if(p.error!="") return false;
   }
   if(p.sl>0 && p.tp>0) p.ratio=MathAbs(TxDelta(q,p.tp,p.entry)/TxDelta(q,p.entry,p.sl));
   if(p.sl>0) p.loss=TxGross(q,p.side,p.lots,p.entry,p.sl);
   if(p.tp>0) p.gain=TxGross(q,p.side,p.lots,p.entry,p.tp);
   if(!p.limit) p.initial=TxGross(q,p.side,p.lots,p.entry,p.side>0 ? q.bid : q.ask);
   p.estimated=p.initial!=EMPTY_VALUE && p.loss!=EMPTY_VALUE && p.gain!=EMPTY_VALUE;
   if(!p.estimated)
   {
      p.initial=p.loss=p.gain=0;
      p.warning="金额暂不可估算";
   }
   if(!q.simulation && !q.hedging)
      p.warning="净持仓账户，同品种成交将合并、减仓或反向";
   p.error=TxDistanceError(q,p);
   p.valid=p.error=="";
   return p.valid;
}

bool TxMarket(const TxQuote &q,const int side,const double lots,const double slPoints,
              const double tpPoints,TxPreview &p)
{
   ZeroMemory(p);
   p.quote=q;
   p.side=side;
   p.lots=lots;
   p.entry=side>0 ? q.ask : q.bid;
   p.error=TxQuoteError(q);
   if(p.error!="") return false;
   if(slPoints<0 || tpPoints<0 || !TxWhole(slPoints) || !TxWhole(tpPoints) ||
      !TxWhole(slPoints*q.point/q.tickSize) || !TxWhole(tpPoints*q.point/q.tickSize))
      p.error="止损止盈须为整点并符合最小跳动";
   else
   {
      if(slPoints>0) p.sl=NormalizeDouble(p.entry-side*slPoints*q.point,q.digits);
      if(tpPoints>0) p.tp=NormalizeDouble(p.entry+side*tpPoints*q.point,q.digits);
      if((slPoints>0 && !TxPositive(p.sl)) || (tpPoints>0 && !TxPositive(p.tp)))
         p.error="止损止盈价须大于零";
   }
   return TxEstimate(q,p);
}

bool TxLimit(const TxQuote &q,const int side,const double lots,const double entry,
             const double sl,const double tp,TxPreview &p)
{
   ZeroMemory(p);
   p.quote=q;
   p.limit=true;
   p.side=side;
   p.lots=lots;
   p.entry=entry;
   p.sl=sl;
   p.tp=tp;
   p.error=TxQuoteError(q);
   return TxEstimate(q,p);
}

bool TxFrozen(const TxQuote &q,const TxPosition &row)
{
   double price=row.side>0 ? q.bid : q.ask;
   return q.freeze>0 &&
          ((row.sl>0 && MathAbs(TxDelta(q,price,row.sl))<=q.freeze) ||
           (row.tp>0 && MathAbs(TxDelta(q,price,row.tp))<=q.freeze));
}

// 固定合约以最近的一跳为基准。均价可能在两跳之间，正金额即便小于一跳也向盈利方向取整。
double TxFixedStop(const TxQuote &q,const TxPosition &row,const double amount)
{
   double factor=MathPow(10,q.digits),step=MathRound(q.tickSize*factor);
   double base=MathRound(row.open/q.tickSize);
   bool aligned=row.open==base*step/factor;
   double offset=aligned ? 0 : (row.open*factor-base*step)/step;
   double perTick=row.lots*q.tickValue;
   if(amount>0 && !TxPositive(perTick)) return EMPTY_VALUE;
   double gain=amount>0 ? amount/perTick : 0;
   double ticks=row.side*offset+gain;
   double tolerance=8*DBL_EPSILON*MathMax(MathAbs(ticks),aligned ? 0 : base);
   double grid=base+row.side*MathCeil(ticks-tolerance);
   if(grid<=0 || grid*step>9007199254740991.0) return 0;
   return grid*step/factor;
}

// 真实合约以平台估算毛利为准。按可用的整跳区间二分，兼容跳值随价格变化的品种。
double TxLiveStop(const TxQuote &q,const TxPosition &row,const double amount)
{
   double first=TxFixedStop(q,row,0);
   double quote=row.side>0 ? q.bid : q.ask;
   if(!TxPositive(first) || row.side*(quote-first)<=0) return 0;
   double start=MathRound(first/q.tickSize);
   double left=0,right=row.side*(MathRound(quote/q.tickSize)-start);
   while(left<right)
   {
      double mid=left+MathFloor((right-left)/2);
      double price=NormalizeDouble((start+row.side*mid)*q.tickSize,q.digits);
      double gross=TxGross(q,row.side,row.lots,row.open,price);
      if(gross==EMPTY_VALUE) return EMPTY_VALUE;
      if(gross>=amount) right=mid;
      else left=mid+1;
   }
   return NormalizeDouble((start+row.side*left)*q.tickSize,q.digits);
}

bool TxProtect(const TxQuote &q,TxPosition &row,const double amount)
{
   row.be=0;
   row.reason=TxQuoteError(q);
   if(StringLen(row.reason)>0) return false;
   if(row.symbol!=q.symbol || (row.side!=1 && row.side!=-1) || !TxPositive(row.open) ||
      !TxPositive(row.lots) || (row.sl!=0 && !TxPositive(row.sl)) || (row.tp!=0 && !TxPositive(row.tp)))
      row.reason="数据无效";
   else if(amount<0 || !TxWhole(amount*100)) row.reason="金额无效";
   else if(amount>0 && q.simulation && !TxPositive(q.tickValue)) row.reason="跳值不可用";
   if(StringLen(row.reason)>0) return false;
   double target=q.simulation || amount==0 ? TxFixedStop(q,row,amount) : TxLiveStop(q,row,amount);
   if(target==EMPTY_VALUE)
   {
      row.reason="无法估算";
      return false;
   }
   double quote=row.side>0 ? q.bid : q.ask;
   double distance=row.side*TxDelta(q,quote,target);
   if(!TxPositive(target) || distance<=0) row.reason="浮盈不足";
   else if(!TxInBands(q,target)) row.reason="超出报价";
   else if(row.sl>0 && row.side*TxDelta(q,row.sl,target)>=0) row.reason="已保护";
   else if(distance<q.stops) row.reason="距离不足";
   else if((q.freeze>0 && distance<=q.freeze) || TxFrozen(q,row)) row.reason="冻结中";
   else if(row.tp>0 && row.side*TxDelta(q,row.tp,quote)<=0) row.reason="止盈冲突";
   if(StringLen(row.reason)>0) return false;
   row.be=target;
   return true;
}

bool TxSampleFailed(const string step,const string detail="")
{
   Print("交易计算固定样本自检失败 · ",step,StringLen(detail)>0 ? " · "+detail : "");
   return false;
}

// 固定样本自检，所有价格、金额和持仓均为本地常量。
bool TxSelfCheck()
{
   TxQuote q={};
   q.simulation=true;
   q.connected=true;
   q.symbol="XAUUSDc";
   q.rawCurrency="USC";
   TxCurrency(q);
   if(q.currency!="USD" || q.scale!=0.01) return TxSampleFailed("金额换算");
   q.digits=2;
   q.point=0.01;
   q.tickSize=0.25;
   q.tickValue=1.25;
   q.minLot=0.05;
   q.maxLot=10;
   q.lotStep=0.05;
   q.lotDigits=TxLotDigits(q.lotStep);
   q.bid=100;
   q.ask=100.25;
   q.stops=25;
   TxPreview p={};
   if(!TxMarket(q,1,0.1,50,100,p) || p.entry!=100.25 || p.sl!=99.75 || p.tp!=101.25 ||
      p.initial!=-0.125) return TxSampleFailed("市价单预览",p.error);
   if(TxMarket(q,1,0.1,25,0,p) || StringLen(p.error)==0) return TxSampleFailed("最小止损距离");
   if(TxMarket(q,1,0.06,0,0,p) || StringLen(p.error)==0) return TxSampleFailed("手数步长");
   if(!TxLimit(q,-1,0.1,101,102,98,p) || p.ratio!=3 || p.loss!=-0.5 || p.gain!=1.5)
      return TxSampleFailed("限价单预览",p.error);
   if(TxLimit(q,-1,0.1,100,0,0,p) || StringLen(p.error)==0) return TxSampleFailed("限价方向");
   if(TxLimit(q,1,0.1,99.12,0,0,p) || StringLen(p.error)==0) return TxSampleFailed("报价最小跳动");
   TxPosition row={};
   row.symbol=q.symbol;
   row.side=1;
   row.lots=0.1;
   row.open=97.125;
   row.tp=105;
   if(!TxProtect(q,row,0) || row.be!=97.25) return TxSampleFailed("开仓价保本",row.reason);
   if(!TxProtect(q,row,1) || row.be!=99.25 || row.tp!=105) return TxSampleFailed("金额保本",row.reason);
   q.freeze=75;
   if(TxProtect(q,row,1) || row.be!=0) return TxSampleFailed("冻结区");
   q.freeze=0;
   row.sl=99.50;
   if(TxProtect(q,row,1) || row.sl!=99.50) return TxSampleFailed("已有止损保护");
   if(!TxPriceWithin(q,100,100.25,25) || TxPriceWithin(q,100,100.25,24)) return TxSampleFailed("报价偏差");
   if(!TxInSession(90000,75600,115200) || TxInSession(115200,75600,115200)) return TxSampleFailed("跨日时段");
   return true;
}

// 当前品种的只读快照。交易入口会另取新快照，不使用列表索引执行操作。
bool TxIdentity(const TxQuote &q)
{
   return !q.simulation && !IsStopped() && q.symbol==_Symbol && ChartSymbol(0)==_Symbol &&
          q.login>0 && StringLen(q.server)>0 && StringLen(q.rawCurrency)>0 &&
          TerminalInfoInteger(TERMINAL_CONNECTED)!=0 && q.login==AccountInfoInteger(ACCOUNT_LOGIN) &&
          q.server==AccountInfoString(ACCOUNT_SERVER) && q.rawCurrency==AccountInfoString(ACCOUNT_CURRENCY);
}

bool TxTradingHours(const datetime now)
{
   MqlDateTime parts={};
   if(now<=0 || !TimeToStruct(now,parts)) return false;
   long start=SymbolInfoInteger(_Symbol,SYMBOL_START_TIME);
   long expiry=SymbolInfoInteger(_Symbol,SYMBOL_EXPIRATION_TIME);
   if((start>0 && now<start) || (expiry>0 && now>=expiry)) return false;
   for(int previous=0;previous<=1;previous++)
   {
      ENUM_DAY_OF_WEEK day=(ENUM_DAY_OF_WEEK)((parts.day_of_week+7-previous)%7);
      datetime from,to;
      for(uint i=0;SymbolInfoSessionTrade(_Symbol,day,i,from,to);i++)
         if(TxInSession(now%86400+previous*86400,from,to)) return true;
   }
   return false;
}

string TxPermissions(const TxQuote &q)
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return "终端未允许算法交易";
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) return "本助手未获交易权限";
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) || !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return "账户未允许 EA 交易";
   if(q.mode==SYMBOL_TRADE_MODE_DISABLED) return "当前品种禁止交易";
   if(SymbolInfoInteger(_Symbol,SYMBOL_SUBSCRIPTION_DELAY)) return "延时报价，不能交易";
   if(!TxTradingHours(TimeTradeServer())) return "当前不在交易时段";
   return "";
}

bool TxReadQuote(TxQuote &q)
{
   ZeroMemory(q);
   q.symbol=_Symbol;
   q.digits=_Digits;
   q.point=_Point;
   q.stamp=GetTickCount64();
   q.login=AccountInfoInteger(ACCOUNT_LOGIN);
   q.server=AccountInfoString(ACCOUNT_SERVER);
   q.rawCurrency=AccountInfoString(ACCOUNT_CURRENCY);
   TxCurrency(q);
   q.hedging=AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
   q.fifo=AccountInfoInteger(ACCOUNT_FIFO_CLOSE)!=0;
   q.minLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   q.maxLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   q.lotStep=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   q.lotDigits=TxLotDigits(q.lotStep);
   q.tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   q.contractSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_CONTRACT_SIZE);
   q.tickValue=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_PROFIT)*q.scale;
   q.low=SymbolInfoDouble(_Symbol,SYMBOL_SESSION_PRICE_LIMIT_MIN);
   q.high=SymbolInfoDouble(_Symbol,SYMBOL_SESSION_PRICE_LIMIT_MAX);
   q.volumeLimit=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_LIMIT);
   q.stops=(int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   q.freeze=(int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   q.mode=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE);
   q.execution=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_EXEMODE);
   q.filling=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   q.orderModes=SymbolInfoInteger(_Symbol,SYMBOL_ORDER_MODE);
   q.expiration=SymbolInfoInteger(_Symbol,SYMBOL_EXPIRATION_MODE);
   MqlTick tick={};
   q.connected=TxIdentity(q);
   if(q.connected && SymbolInfoTick(_Symbol,tick) && tick.time>0)
   {
      q.bid=tick.bid;
      q.ask=tick.ask;
   }
   q.error=TxQuoteError(q);
   if(StringLen(q.error)>0)
   {
      q.connected=false;
      return false;
   }
   q.blocked=TxPermissions(q);
   datetime serverTime=TimeTradeServer();
   if(q.blocked=="" && (serverTime<=0 || serverTime-tick.time>60 || tick.time-serverTime>10))
      q.blocked="报价时间异常或已超过 60 秒，请等待新报价";
   return true;
}

bool TxLoadPosition(const TxQuote &q,const ulong ticket,TxPosition &row)
{
   ZeroMemory(row);
   if(ticket==0 || q.symbol!=_Symbol || !PositionSelectByTicket(ticket)) return false;
   ResetLastError();
   row.symbol=PositionGetString(POSITION_SYMBOL);
   row.ticket=(ulong)PositionGetInteger(POSITION_TICKET);
   row.identifier=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
   row.opened=PositionGetInteger(POSITION_TIME_MSC);
   long type=PositionGetInteger(POSITION_TYPE);
   row.side=type==POSITION_TYPE_BUY ? 1 : type==POSITION_TYPE_SELL ? -1 : 0;
   row.lots=PositionGetDouble(POSITION_VOLUME);
   row.open=PositionGetDouble(POSITION_PRICE_OPEN);
   row.sl=PositionGetDouble(POSITION_SL);
   row.tp=PositionGetDouble(POSITION_TP);
   row.profit=(PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP))*q.scale;
   return GetLastError()==0 && row.symbol==q.symbol && row.ticket==ticket && row.identifier!=0 &&
          row.side!=0 && TxPositive(row.open) && TxPositive(row.lots) && MathIsValidNumber(row.profit);
}

int TxPendingSide(const ENUM_ORDER_TYPE type)
{
   if(type==ORDER_TYPE_BUY_LIMIT || type==ORDER_TYPE_BUY_STOP || type==ORDER_TYPE_BUY_STOP_LIMIT) return 1;
   if(type==ORDER_TYPE_SELL_LIMIT || type==ORDER_TYPE_SELL_STOP || type==ORDER_TYPE_SELL_STOP_LIMIT) return -1;
   return 0;
}

bool TxLoadOrder(const TxQuote &q,const ulong ticket,TxOrder &row)
{
   ZeroMemory(row);
   if(ticket==0 || q.symbol!=_Symbol || !OrderSelect(ticket)) return false;
   ResetLastError();
   row.symbol=OrderGetString(ORDER_SYMBOL);
   row.ticket=(ulong)OrderGetInteger(ORDER_TICKET);
   row.type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
   row.side=TxPendingSide(row.type);
   row.label=row.side>0 ? "买" : "卖";
   if(row.type==ORDER_TYPE_BUY_LIMIT || row.type==ORDER_TYPE_SELL_LIMIT) row.label+="限价";
   else if(row.type==ORDER_TYPE_BUY_STOP || row.type==ORDER_TYPE_SELL_STOP) row.label+="止损";
   else row.label+="止损限价";
   long state=OrderGetInteger(ORDER_STATE);
   row.lots=OrderGetDouble(ORDER_VOLUME_CURRENT);
   row.entry=OrderGetDouble(ORDER_PRICE_OPEN);
   row.sl=OrderGetDouble(ORDER_SL);
   row.tp=OrderGetDouble(ORDER_TP);
   row.stopLimit=OrderGetDouble(ORDER_PRICE_STOPLIMIT);
   return GetLastError()==0 && row.symbol==q.symbol && row.ticket==ticket && row.side!=0 &&
          (state==ORDER_STATE_PLACED || state==ORDER_STATE_PARTIAL) && TxPositive(row.lots) &&
          TxPositive(row.entry);
}

bool TxPortfolio(TxQuote &q,TxPosition &rows[],TxOrder &orders[],const double beAmount)
{
   int positions=PositionsTotal(),pending=OrdersTotal(),n=0,m=0;
   if(positions<0 || pending<0 || ArrayResize(rows,positions)!=positions ||
      ArrayResize(orders,pending)!=pending) return false;
   for(int i=0;i<positions;i++)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) return false;
      if(PositionGetString(POSITION_SYMBOL)!=q.symbol) continue;
      if(!TxLoadPosition(q,ticket,rows[n])) return false;
      if(rows[n].side>0) q.longLots+=rows[n].lots;
      else q.shortLots+=rows[n].lots;
      if(!q.hedging)
      {
         if(n>0) return false;
         q.netTicket=ticket;
         q.netIdentifier=rows[n].identifier;
         q.netSide=rows[n].side;
         q.netLots=rows[n].lots;
         q.netOpen=rows[n].open;
         q.netSL=rows[n].sl;
         q.netTP=rows[n].tp;
      }
      TxProtect(q,rows[n],beAmount);
      n++;
   }
   for(int i=0;i<pending;i++)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) return false;
      if(OrderGetString(ORDER_SYMBOL)!=q.symbol ||
         TxPendingSide((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE))==0) continue;
      if(!TxLoadOrder(q,ticket,orders[m])) return false;
      if(orders[m].side>0) q.longLots+=orders[m].lots;
      else q.shortLots+=orders[m].lots;
      m++;
   }
   return ArrayResize(rows,n)==n && ArrayResize(orders,m)==m &&
          positions==PositionsTotal() && pending==OrdersTotal() && TxIdentity(q);
}

bool TxRead(TxQuote &q,TxPosition &rows[],TxOrder &orders[],const double beAmount=1.0)
{
   if(TxReadQuote(q) && TxPortfolio(q,rows,orders,beAmount)) return true;
   ArrayResize(rows,0);
   ArrayResize(orders,0);
   q.connected=false;
   if(StringLen(q.error)==0) q.error="账户或委托有变化，请刷新";
   return false;
}

// 交易意图只由明确的界面操作构造，不在刷新、定时器或成交事件中保存或重发。
enum TxAction {TX_ENTRY,TX_EXIT,TX_PROTECT,TX_REMOVE};
enum TxOutcome {TX_FAILED,TX_COMPLETED,TX_ACCEPTED,TX_PARTIAL,TX_STALE};

struct TxIntent
{
   TxAction action;
   TxPreview entry;
   TxPosition row;
   TxOrder order;
   TxScope scope;
   double amount;
   ulong deviation;
};

bool TxReject(string &msg,const string reason)
{
   msg=reason;
   return false;
}

string TxTicket(const ulong ticket)
{
   return StringFormat("#%I64u",ticket);
}

bool TxCurrent(const TxQuote &saved,TxQuote &now,string &msg)
{
   if(saved.simulation || saved.symbol!=_Symbol || !saved.connected)
      return TxReject(msg,"交易环境或品种已变化");
   if(!TxReadQuote(now)) return TxReject(msg,now.error);
   if(!TxFresh(saved,now)) return TxReject(msg,"账户或报价已变化，请重新确认");
   if(now.blocked!="") return TxReject(msg,now.blocked);
   return true;
}

bool TxDealRequest(const TxQuote &now,const int side,const double price,const ulong deviation,
                   MqlTradeRequest &request,string &msg)
{
   if((now.orderModes&SYMBOL_ORDER_MARKET)==0) return TxReject(msg,"不支持市价单");
   if(!TxPriceWithin(now,price,side>0 ? now.ask : now.bid,deviation))
      return TxReject(msg,"价格已超出允许偏差，请重新确认");
   request.action=TRADE_ACTION_DEAL;
   request.type=side>0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   request.deviation=deviation;
   // 即时、请求执行以确认时的报价为基准。市场和交易所执行的最终价格由服务器决定。
   request.price=price;
   if(now.execution==SYMBOL_TRADE_EXECUTION_INSTANT || now.execution==SYMBOL_TRADE_EXECUTION_REQUEST ||
      (now.filling&SYMBOL_FILLING_FOK)!=0) request.type_filling=ORDER_FILLING_FOK;
   else if((now.filling&SYMBOL_FILLING_IOC)!=0) request.type_filling=ORDER_FILLING_IOC;
   else if(now.execution==SYMBOL_TRADE_EXECUTION_EXCHANGE) request.type_filling=ORDER_FILLING_RETURN;
   else return TxReject(msg,"无可用成交方式");
   return true;
}

bool TxSameNet(const TxQuote &a,const TxQuote &b)
{
   return a.netTicket==b.netTicket && a.netIdentifier==b.netIdentifier && a.netSide==b.netSide &&
          a.netLots==b.netLots && a.netOpen==b.netOpen && a.netSL==b.netSL && a.netTP==b.netTP;
}

bool TxPrepareEntry(TxQuote &now,const TxPreview &p,const ulong deviation,
                    MqlTradeRequest &request,string &msg)
{
   if(!p.valid || p.error!="" || (p.side!=1 && p.side!=-1)) return TxReject(msg,"请核对下单参数");
   if(now.mode==SYMBOL_TRADE_MODE_CLOSEONLY) return TxReject(msg,"当前品种只允许平仓");
   if((now.mode==SYMBOL_TRADE_MODE_LONGONLY && p.side<0) ||
      (now.mode==SYMBOL_TRADE_MODE_SHORTONLY && p.side>0)) return TxReject(msg,"该方向不允许开仓");
   if((p.sl!=0 && (now.orderModes&SYMBOL_ORDER_SL)==0) ||
      (p.tp!=0 && (now.orderModes&SYMBOL_ORDER_TP)==0)) return TxReject(msg,"合约不支持所选止损止盈");
   // 保留确认时的原始报价校验偏差。两次预检都按最新买卖价核对保护方向。
   TxPreview live=p;
   if(!p.limit) live.entry=p.side>0 ? now.ask : now.bid;
   msg=TxVolumeError(now,p.lots);
   if(msg=="") msg=TxLevelsError(now,live);
   if(msg=="") msg=TxDistanceError(now,live);
   if(msg!="") return false;
   TxPosition rows[];
   TxOrder orders[];
   if(!TxPortfolio(now,rows,orders,-1)) return TxReject(msg,"无法复核当前品种持仓与挂单");
   if(!now.hedging)
   {
      if(!TxSameNet(p.quote,now)) return TxReject(msg,"净持仓已变化，请重新确认");
      if(now.netSide==p.side &&
         ((now.netSL>0 && (p.sl==0 || p.side*(now.netSL-p.sl)>0)) || (now.netTP>0 && p.tp==0)))
         return TxReject(msg,"不能降低已有净持仓保护");
   }
   else if(!AccountInfoInteger(ACCOUNT_HEDGE_ALLOWED))
   {
      for(int i=0;i<ArraySize(rows);i++)
         if(rows[i].side==-p.side) return TxReject(msg,"该账户不允许同品种双向持仓");
   }
   double used=p.side>0 ? now.longLots : now.shortLots;
   double added=p.lots;
   if(!now.hedging && !p.limit && now.netSide==-p.side) added=MathMax(0.0,added-now.netLots);
   if(now.volumeLimit>0 && added>0 && used+added>now.volumeLimit+now.lotStep*1e-8)
      return TxReject(msg,"持仓和挂单已达同向手数上限");
   request.volume=p.lots;
   request.sl=p.sl;
   request.tp=p.tp;
   if(!p.limit)
   {
      if(p.entry!=(p.side>0 ? p.quote.ask : p.quote.bid)) return TxReject(msg,"确认报价已变化");
      return TxDealRequest(now,p.side,p.entry,deviation,request,msg);
   }
   if((now.orderModes&SYMBOL_ORDER_LIMIT)==0) return TxReject(msg,"当前品种不支持限价单");
   request.action=TRADE_ACTION_PENDING;
   request.type=p.side>0 ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT;
   request.price=p.entry;
   request.type_filling=ORDER_FILLING_RETURN;
   if((now.expiration&SYMBOL_EXPIRATION_GTC)!=0) request.type_time=ORDER_TIME_GTC;
   else if((now.expiration&SYMBOL_EXPIRATION_DAY)!=0) request.type_time=ORDER_TIME_DAY;
   else return TxReject(msg,"经纪商要求指定挂单到期时间");
   return true;
}

bool TxIsOldest(const TxPosition &row)
{
   int count=PositionsTotal();
   for(int i=0;i<count;i++)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) return false;
      if(ticket==row.ticket || PositionGetString(POSITION_SYMBOL)!=row.symbol) continue;
      long opened=PositionGetInteger(POSITION_TIME_MSC);
      if(opened<row.opened || (opened==row.opened && ticket<row.ticket)) return false;
   }
   return count==PositionsTotal();
}

bool TxPrepare(const TxQuote &saved,const TxIntent &intent,MqlTradeRequest &request,string &msg)
{
   ZeroMemory(request);
   TxQuote now={};
   if(!TxCurrent(saved,now,msg)) return false;
   request.symbol=_Symbol;
   if(intent.action==TX_ENTRY) return TxPrepareEntry(now,intent.entry,intent.deviation,request,msg);
   if(intent.action==TX_REMOVE)
   {
      TxOrder current={};
      if(!TxLoadOrder(now,intent.order.ticket,current) || !TxSameOrder(intent.order,current))
         return TxReject(msg,"挂单已变化或不存在");
      double ref=current.side>0 ? now.ask : now.bid;
      if(now.freeze>0 && MathAbs(TxDelta(now,current.entry,ref))<=now.freeze) return TxReject(msg,"挂单冻结中");
      request.action=TRADE_ACTION_REMOVE;
      request.order=current.ticket;
      return true;
   }
   TxPosition row={};
   if(!TxLoadPosition(now,intent.row.ticket,row) || !TxSamePosition(intent.row,row))
      return TxReject(msg,"持仓已变化或不存在");
   if(TxFrozen(now,row)) return TxReject(msg,"持仓冻结中");
   request.position=row.ticket;
   if(intent.action==TX_PROTECT)
   {
      if((now.orderModes&SYMBOL_ORDER_SL)==0) return TxReject(msg,"不支持设置止损");
      if(!TxProtect(now,row,intent.amount)) return TxReject(msg,row.reason);
      if(row.be!=intent.row.be || row.be<=0) return TxReject(msg,"保本目标价已变化");
      request.action=TRADE_ACTION_SLTP;
      request.sl=row.be;
      request.tp=row.tp;
      return true;
   }
   if(intent.action!=TX_EXIT || !TxMatch(row,intent.scope,intent.row.ticket))
      return TxReject(msg,"持仓不再符合平仓条件");
   if(now.fifo && !TxIsOldest(row)) return TxReject(msg,"账户要求先平最早的持仓");
   if(row.lots>now.maxLot && now.maxLot>0)
      return TxReject(msg,"持仓超过单笔上限 "+DoubleToString(now.maxLot,now.lotDigits)+" 手，需分批减仓");
   msg=TxVolumeError(now,row.lots);
   if(msg!="") return false;
   request.volume=row.lots;
   return TxDealRequest(now,-row.side,row.side>0 ? saved.bid : saved.ask,intent.deviation,request,msg);
}

string TxError(const uint code,const string comment,const int err)
{
   string reason=comment;
   switch(code)
   {
      case TRADE_RETCODE_REQUOTE: reason="需要重新报价"; break;
      case TRADE_RETCODE_REJECT: reason="服务器拒绝"; break;
      case TRADE_RETCODE_TIMEOUT: reason="请求超时，请核对成交"; break;
      case TRADE_RETCODE_INVALID_VOLUME: reason="手数无效"; break;
      case TRADE_RETCODE_INVALID_PRICE: reason="价格无效"; break;
      case TRADE_RETCODE_INVALID_STOPS: reason="止损止盈无效"; break;
      case TRADE_RETCODE_TRADE_DISABLED: reason="交易被禁用"; break;
      case TRADE_RETCODE_MARKET_CLOSED: reason="市场休市"; break;
      case TRADE_RETCODE_NO_MONEY: reason="保证金不足"; break;
      case TRADE_RETCODE_PRICE_CHANGED: reason="报价已变化"; break;
      case TRADE_RETCODE_PRICE_OFF: reason="暂无报价"; break;
      case TRADE_RETCODE_TOO_MANY_REQUESTS: reason="请求过于频繁"; break;
      case TRADE_RETCODE_SERVER_DISABLES_AT: reason="服务器禁止 EA 交易"; break;
      case TRADE_RETCODE_CLIENT_DISABLES_AT: reason="终端禁止 EA 交易"; break;
      case TRADE_RETCODE_FROZEN: reason="订单或持仓已冻结"; break;
      case TRADE_RETCODE_INVALID_FILL: reason="成交方式无效"; break;
      case TRADE_RETCODE_CONNECTION: reason="连接中断，请核对成交"; break;
      case TRADE_RETCODE_LIMIT_VOLUME: reason="手数超过品种上限"; break;
      case TRADE_RETCODE_POSITION_CLOSED: reason="持仓已经平仓"; break;
      case TRADE_RETCODE_CLOSE_ORDER_EXIST: reason="已有平仓请求"; break;
      case TRADE_RETCODE_FIFO_CLOSE: reason="账户要求先进先出"; break;
   }
   if(StringLen(reason)==0) reason="交易请求失败";
   return reason+" ("+IntegerToString(code!=0 ? (long)code : err)+")";
}

// 预检完毕再取一次账户、品种、报价和票号。只有校验过的同一份请求能到达发送点。
TxOutcome TxSubmit(const TxQuote &saved,const TxIntent &intent,string &msg)
{
   MqlTradeRequest request={},fresh={};
   MqlTradeCheckResult check={};
   MqlTradeResult result={};
   if(!TxPrepare(saved,intent,request,msg)) return TX_FAILED;
   ResetLastError();
   if(!OrderCheck(request,check) || (check.retcode!=0 && check.retcode!=TRADE_RETCODE_DONE))
   {
      msg="预检失败 · "+TxError(check.retcode,check.comment,GetLastError());
      return TX_FAILED;
   }
   if(!TxPrepare(saved,intent,fresh,msg)) return TX_STALE;
   if(request.symbol!=_Symbol || request.symbol!=fresh.symbol || request.action!=fresh.action ||
      request.position!=fresh.position || request.order!=fresh.order || request.type!=fresh.type ||
      request.type_time!=fresh.type_time || request.type_filling!=fresh.type_filling ||
      request.volume!=fresh.volume || request.price!=fresh.price || request.sl!=fresh.sl ||
      request.tp!=fresh.tp || request.deviation!=fresh.deviation || !TxIdentity(saved))
   {
      msg="交易条件已变化，请重新确认";
      return TX_STALE;
   }
   ResetLastError();
   bool sent=OrderSend(request,result);
   if(!sent || (result.retcode!=TRADE_RETCODE_DONE && result.retcode!=TRADE_RETCODE_DONE_PARTIAL &&
                result.retcode!=TRADE_RETCODE_PLACED))
   {
      msg="交易未完成 · "+TxError(result.retcode,result.comment,GetLastError());
      return TX_FAILED;
   }
   if(result.retcode==TRADE_RETCODE_DONE_PARTIAL)
   {
      msg="部分成交 "+DoubleToString(result.volume,saved.lotDigits)+" 手，请核对剩余数量";
      return TX_PARTIAL;
   }
   if(result.retcode==TRADE_RETCODE_PLACED)
   {
      msg=request.action==TRADE_ACTION_PENDING ? "限价单已挂出" : "请求已受理，等待服务器执行";
      if(result.order>0) msg+=" "+TxTicket(result.order);
      return TX_ACCEPTED;
   }
   if(request.action==TRADE_ACTION_REMOVE) msg="已撤单 "+TxTicket(request.order);
   else if(request.action==TRADE_ACTION_SLTP) msg="已推保本 "+TxTicket(request.position);
   else if(request.action==TRADE_ACTION_PENDING) msg="限价单已提交 "+TxTicket(result.order);
   else
   {
      msg=request.position!=0 ? "平仓已完成" : (request.type==ORDER_TYPE_BUY ? "买入已完成" : "卖出已完成");
      if(result.volume>0) msg+=" "+DoubleToString(result.volume,saved.lotDigits)+" 手";
      if(result.deal>0) msg+=" "+TxTicket(result.deal);
   }
   return TX_COMPLETED;
}

bool TxSend(const TxPreview &p,string &msg,const ulong deviation=20)
{
   TxIntent intent={};
   intent.action=TX_ENTRY;
   intent.entry=p;
   intent.deviation=deviation;
   TxOutcome result=TxSubmit(p.quote,intent,msg);
   return result==TX_COMPLETED || result==TX_ACCEPTED;
}

bool TxCancel(const TxQuote &q,const TxOrder &order,string &msg)
{
   TxIntent intent={};
   intent.action=TX_REMOVE;
   intent.order=order;
   TxOutcome result=TxSubmit(q,intent,msg);
   return result==TX_COMPLETED || result==TX_ACCEPTED;
}

// 平仓确认绑定当时选中的票号和手数。从不把确认后新增的持仓补进来。
bool TxBatch(const TxQuote &saved,const TxPosition &rows[],TxIntent &intent,string &msg)
{
   int count=ArraySize(rows);
   bool closing=intent.action==TX_EXIT;
   if(count<=0) return TxReject(msg,"当前品种暂无持仓");
   if(closing && intent.scope==TX_SINGLE && count!=1) return TxReject(msg,"请重新选择单笔持仓");
   TxQuote now={};
   if(!TxCurrent(saved,now,msg)) return false;
   int sequence[];
   if(ArrayResize(sequence,count)!=count) return TxReject(msg,"无法准备持仓列表");
   int n=0;
   for(int i=0;i<count;i++)
   {
      if(rows[i].symbol!=_Symbol || rows[i].ticket==0) return TxReject(msg,"持仓与当前品种不符");
      if(!closing && rows[i].be<=0) continue;
      for(int j=0;j<n;j++)
         if(rows[sequence[j]].ticket==rows[i].ticket) return TxReject(msg,"持仓编号重复，请刷新");
      if(closing)
      {
         TxPosition current={};
         if(!TxMatch(rows[i],intent.scope,rows[i].ticket) ||
            !TxLoadPosition(now,rows[i].ticket,current) || !TxSamePosition(rows[i],current) ||
            !TxMatch(current,intent.scope,rows[i].ticket))
            return TxReject(msg,TxTicket(rows[i].ticket)+" 已变化，请重新确认平仓");
      }
      int at=n++;
      if(closing && now.fifo)
      {
         while(at>0)
         {
            int prior=sequence[at-1];
            if(rows[prior].opened<rows[i].opened ||
               (rows[prior].opened==rows[i].opened && rows[prior].ticket<rows[i].ticket)) break;
            sequence[at]=sequence[at-1];
            at--;
         }
      }
      sequence[at]=i;
   }
   if(n==0) return TxReject(msg,"暂无可推保本的持仓");
   int completed=0,accepted=0,partial=0,failed=0;
   string detail="",reply="";
   for(int i=0;i<n;i++)
   {
      intent.row=rows[sequence[i]];
      TxOutcome outcome=TxSubmit(saved,intent,reply);
      if(n>1 || outcome!=TX_COMPLETED)
         Print("交易助手 · ",saved.symbol," · ",TxTicket(intent.row.ticket)," · ",reply);
      if(outcome==TX_COMPLETED) completed++;
      else if(outcome==TX_ACCEPTED) accepted++;
      else
      {
         if(outcome==TX_PARTIAL) partial++;
         else failed++;
         if(detail=="") detail=TxTicket(intent.row.ticket)+" "+reply;
         // 同一票的预检前后状态不同，停止这一批，剩余票号留给用户重新确认。
         if(outcome==TX_STALE)
         {
            n=i+1;
            break;
         }
      }
   }
   if(n==1) msg=detail!="" ? detail : reply;
   else
   {
      msg=closing ? "平仓" : "推保本";
      if(completed>0) msg+=" · 完成 "+IntegerToString(completed);
      if(accepted>0) msg+=" · 已受理 "+IntegerToString(accepted);
      if(partial>0) msg+=" · 部分成交 "+IntegerToString(partial);
      if(failed>0) msg+=" · 失败 "+IntegerToString(failed);
      if(detail!="") msg+=" · "+detail;
   }
   if(n<count) msg+=" · 跳过 "+IntegerToString(count-n);
   return failed==0 && partial==0;
}

bool TxClose(const TxQuote &q,const TxPosition &selected[],const TxScope scope,
             string &msg,const ulong deviation=20)
{
   TxIntent intent={};
   intent.action=TX_EXIT;
   intent.scope=scope;
   intent.deviation=deviation;
   return TxBatch(q,selected,intent,msg);
}

bool TxBreakEven(const TxQuote &q,const TxPosition &rows[],const double amount,string &msg)
{
   TxIntent intent={};
   intent.action=TX_PROTECT;
   intent.amount=amount;
   return TxBatch(q,rows,intent,msg);
}

#endif
