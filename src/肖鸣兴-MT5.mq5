#property strict
#property version "3.01"
#property description "肖鸣兴 · 交易助手 | 统计 · 交易 · 指标 · 快捷平仓"
#property description "只处理当前图表品种的手动交易。统计覆盖全账户，支持本地演练。"

#include "Panel.mqh"
#include "SelfChecks.mqh"

int OnInit()
{
   if(InpServerUTC< -12 || InpServerUTC>14) return INIT_PARAMETERS_INCORRECT;
   if(!AssistantChecks()) return INIT_FAILED;
   ResetLastError();
   if(!UiOpen(TimeGMT()))
   {
      Print("交易助手面板初始化失败，错误 ",GetLastError());
      return INIT_FAILED;
   }
   ResetLastError();
   if(!EventSetTimer(1))
   {
      Print("交易助手定时器启动失败，错误 ",GetLastError());
      return INIT_FAILED;
   }
   Print("交易助手已就绪 · ",_Symbol," · ",UiPeriodName(_Period),
         uiDisplayed ? "" : " · 请放大图表以显示面板");
   return INIT_SUCCEEDED;
}

void OnTick()
{
   UiTick();
}

void OnTimer()
{
   UiHeartbeat(TimeGMT());
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   UiEvent(id,lparam,dparam,sparam);
}

void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(!uiRunning || cfg.practice) return;
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD) uiStats.Invalidate(false);
   if(trans.type==TRADE_TRANSACTION_DEAL_UPDATE || trans.type==TRADE_TRANSACTION_DEAL_DELETE)
      uiStats.Invalidate();
   uiRefreshPending=true;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   UiClose(reason);
}
