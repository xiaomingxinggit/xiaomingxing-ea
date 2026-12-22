#ifndef XMT_STATS_CHECKS_MQH
#define XMT_STATS_CHECKS_MQH

// 启动时仅用固定样本，不访问账户、成交历史或持仓。
bool XSChecks()
{
   string date;
   if(XSBegin(D'2026.12.31 15:59:59',date)!=D'2026.12.30 16:00:00' || date!="2026.12.31") return false;
   if(XSBegin(D'2026.12.31 16:00:00',date)!=D'2026.12.31 16:00:00' || date!="2027.01.01") return false;

   XSState s={};
   double scale=XSStart(s,"USC",true);
   if(scale!=0.01 || s.currency!="USD") return false;
   XSFinish(s,true,true,true);
   if(!s.day_ok || !s.float_ok || s.net!=0 || s.exits!=0 || s.floating!=0) return false;

   XSPosition(s,850,-50,scale);
   XSPosition(s,-60,10,scale);
   XSDeal(s,DEAL_TYPE_BUY,DEAL_ENTRY_IN,0,-25,-5,0,scale);
   if(s.exits!=0 || MathAbs(s.net+0.30)>1e-8 || s.floating!=7.50) return false;

   // 两笔分批出场，反向成交扣费后亏损，对冲平仓净额为零。
   XSDeal(s,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,500,-20,-5,-50,scale);
   XSDeal(s,DEAL_TYPE_SELL,DEAL_ENTRY_OUT,100,0,0,0,scale);
   XSDeal(s,DEAL_TYPE_BUY,DEAL_ENTRY_INOUT,10,-25,0,0,scale);
   XSDeal(s,DEAL_TYPE_SELL,DEAL_ENTRY_OUT_BY,25,-25,0,0,scale);
   XSDeal(s,DEAL_TYPE_BALANCE,DEAL_ENTRY_IN,10000,0,0,0,scale);
   XSDeal(s,DEAL_TYPE_CREDIT,DEAL_ENTRY_IN,5000,0,0,0,scale);
   if(s.exits!=4 || s.wins!=2 || s.losses!=1 || s.floating!=7.50 || MathAbs(s.net-4.80)>1e-8) return false;

   XSFinish(s,false,true,true);
   if(s.day_ok || !s.float_ok || s.floating!=7.50) return false;
   scale=XSStart(s,"EUR",true);
   if(scale!=1 || s.currency!="EUR" || s.net!=0 || s.floating!=0 || s.exits!=0 || s.wins!=0 || s.losses!=0) return false;
   XSDeal(s,DEAL_TYPE_BUY,DEAL_ENTRY_OUT,10,-1,-1,0,scale);
   XSFinish(s,true,false,true);
   if(!s.day_ok || s.float_ok || s.net!=8) return false;
   XSFinish(s,true,true,false);
   if(s.day_ok || s.float_ok) return false;
   if(XSStart(s,"USD",false)!=0 || XSStart(s,"",true)!=0) return false;
   return !s.day_ok && !s.float_ok;
}
#endif
