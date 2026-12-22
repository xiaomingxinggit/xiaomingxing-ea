#ifndef XMT_STATS_MQH
#define XMT_STATS_MQH

struct StatsSnapshot
{
   bool day_ok;
   bool float_ok;
   string currency;
   string date;
   double net;
   int exits;
   int wins;
   int losses;
   double floating;
};

// 此经纪商服务器为 UTC+0，北京零点对应 UTC 前日 16:00。
datetime BeijingDayStart(const datetime utc,string &date)
{
   datetime beijing=utc+8*3600;
   date=TimeToString(beijing,TIME_DATE);
   return utc-(beijing%86400);
}

double BeginSnapshot(StatsSnapshot &s,const string currency,const bool connected)
{
   ZeroMemory(s);
   if(!connected || currency=="") return 0;
   s.currency=currency=="USC" ? "USD" : currency;
   return currency=="USC" ? 0.01 : 1.0;
}

void FinishSnapshot(StatsSnapshot &s,const bool history,const bool positions,const bool connected)
{
   s.day_ok=connected && history && MathIsValidNumber(s.net);
   s.float_ok=connected && positions && MathIsValidNumber(s.floating);
   if(!s.day_ok)
   {
      s.net=0;
      s.exits=s.wins=s.losses=0;
   }
   if(!s.float_ok) s.floating=0;
}

// 当日开仓费用也计入净额。分批出场逐笔计数，保本只增加平仓笔数。
void AccumulateDeal(StatsSnapshot &s,const long type,const long entry,const double profit,
                    const double commission,const double fee,const double swap,const double scale)
{
   if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) return;
   double net=profit+commission+fee+swap;
   s.net+=net*scale;
   if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_INOUT && entry!=DEAL_ENTRY_OUT_BY) return;
   s.exits++;
   if(net>1e-9) s.wins++;
   if(net< -1e-9) s.losses++;
}

void AccumulatePosition(StatsSnapshot &s,const double profit,const double swap,const double scale)
{
   s.floating+=(profit+swap)*scale;
}

bool ReadHistory(StatsSnapshot &s,const double scale)
{
   datetime utc=TimeGMT();
   if(utc<=0) return false;
   datetime first=BeijingDayStart(utc,s.date);
   if(!HistorySelect(first,first+86399)) return false;
   int count=HistoryDealsTotal();
   if(count<0) return false;
   for(int i=0;i<count;i++)
   {
      ulong ticket=HistoryDealGetTicket(i);
      long type,entry;
      if(ticket==0 || !HistoryDealGetInteger(ticket,DEAL_TYPE,type)) return false;
      if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) continue;
      double profit,commission,fee,swap;
      if(!HistoryDealGetInteger(ticket,DEAL_ENTRY,entry) ||
         !HistoryDealGetDouble(ticket,DEAL_PROFIT,profit) ||
         !HistoryDealGetDouble(ticket,DEAL_COMMISSION,commission) ||
         !HistoryDealGetDouble(ticket,DEAL_FEE,fee) ||
         !HistoryDealGetDouble(ticket,DEAL_SWAP,swap)) return false;
      AccumulateDeal(s,type,entry,profit,commission,fee,swap,scale);
   }
   return true;
}

bool ReadPositions(StatsSnapshot &s,const double scale)
{
   int count=PositionsTotal();
   if(count<0) return false;
   for(int i=0;i<count;i++)
   {
      double profit,swap;
      if(PositionGetTicket(i)==0 ||
         !PositionGetDouble(POSITION_PROFIT,profit) ||
         !PositionGetDouble(POSITION_SWAP,swap)) return false;
      AccumulatePosition(s,profit,swap,scale);
   }
   return count==PositionsTotal();
}

void ReadStats(StatsSnapshot &s)
{
   bool connected=TerminalInfoInteger(TERMINAL_CONNECTED)!=0;
   double scale=BeginSnapshot(s,connected ? AccountInfoString(ACCOUNT_CURRENCY) : "",connected);
   if(scale==0) return;
   bool history=ReadHistory(s,scale);
   bool positions=ReadPositions(s,scale);
   FinishSnapshot(s,history,positions,TerminalInfoInteger(TERMINAL_CONNECTED)!=0);
}
#endif
