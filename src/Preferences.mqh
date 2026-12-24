#ifndef XMT_PREFERENCES_MQH
#define XMT_PREFERENCES_MQH
#include "OrderPad.mqh"

string UiThemeTitle(int theme)
{
   return theme==0 ? "TV 红绿" : theme==1 ? "明亮白" : "经典黑";
}

string UiIndName(const int line)
{
   if(line>=12) return line==12 ? "上轨" : line==13 ? "中轨" : "下轨";
   return (line<6 ? "EMA " : "MA ")+UiInt(line%6+1);
}

void UiScreenTitle(const string caption,const string back="完成")
{
   UiText(caption,13,45,212,34,pal.text,16,UI_LEFT,true);
   UiButton("back",back,238,47,69,29,BTN_ON,13);
   UiRule(83);
}

void UiThemeSample(const int theme,const int x,const int y)
{
   UiPalette sample;
   UiTheme(theme,cfg.reverse,sample);
   string key="theme."+UiInt(theme);
   bool on=cfg.theme==theme;
   face.Box(x,y,94,62,sample.bg,on ? pal.accent : desk.hover==key ? pal.muted : pal.border,4);
   face.Rect(x+2,y+2,90,34,sample.field,255,2);
   const int top[8]={18,11,14,10,16,13,8,10};
   const int bottom[8]={27,22,20,21,24,24,17,21};
   for(int i=0;i<8;i++)
   {
      int cx=x+12+i*10;
      color c=IndCandle(theme,cfg.reverse,i==0 || i==1 || i==3 || i==5 || i==6);
      face.Line(cx,y+top[i]-4,cx,y+bottom[i]+4,c);
      face.Rect(cx-2,y+top[i],5,bottom[i]-top[i],c);
   }
   UiText(UiThemeTitle(theme),x+2,y+35,90,25,on ? sample.accent : sample.text,12,UI_CENTER,on);
   UiRegister(key,x,y,94,62);
}

void UiPreferencesPage()
{
   UiScreenTitle("面板设置");
   UiToggle("set.volume","显示成交量",cfg.volume,13,88,294,32);
   UiToggle("set.grid","显示网格",cfg.grid,13,121,294,32);
   UiRule(156);
   UiText("图表和面板主题",14,158,161,27,pal.muted,12);
   UiText(UiThemeTitle(cfg.theme),178,158,128,27,pal.accent,12,UI_RIGHT,true);
   for(int i=0;i<3;i++) UiThemeSample(i,12+101*i,187);
   UiToggle("set.reverse","红涨绿跌",cfg.reverse,13,252,294,27);
   UiToggle("set.large","大号面板",cfg.large,13,279,294,27);
   UiToggle("set.details","显示账户余额和净值",cfg.details,13,306,294,27);
   UiToggle("set.clock","显示右上角收盘倒计时",cfg.clock,13,333,294,27);
   UiToggle("set.confirm","下单前确认（市价 / 限价）",desk.askMarket && desk.askLimit,13,360,294,27);
   UiRule(390);
   UiToggle("set.practice","本地演练 · 不向终端下单",cfg.practice,13,395,294,34);
   if(cfg.practice)
   {
      UiToggle("set.offline","模拟断线",desk.offline,13,431,294,33);
      UiButton("sample","演练报价与合约",12,472,296,30);
      UiButton("defaults","恢复面板设置",12,514,144,34);
      UiButton("sampleReset","重置演练账户",164,514,144,34);
   }
   else
   {
      UiPair("服务器时区","UTC"+(InpServerUTC>=0 ? "+" : "")+UiInt(InpServerUTC),434,pal.muted,28);
      UiText(uiQuote.blocked,13,465,294,28,pal.accent,12);
      UiButton("defaults","恢复面板设置",12,510,296,37);
   }
}

void UiSamplePage()
{
   UiScreenTitle("演练报价与合约","返回");
   UiText(_Symbol+"   ·   USD",13,94,294,31,pal.accent,14,UI_LEFT,true);
   const string captions[6]={"卖价 Bid","买价 Ask","最小跳动","每手每跳 USD","止损距离（点）","冻结距离（点）"};
   for(int i=0;i<6;i++)
   {
      int x=12+i%2*152,y=137+i/2*79;
      UiText(captions[i],x+1,y,143,25,pal.muted,12);
      UiInput(F_BID+i,x,y+27,144,36);
   }
   UiToggle("seed","添加 3 笔演练持仓",desk.seed,13,384,294,31,true);
   UiText("应用新报价会重置本图表的演练记录",13,424,294,29,pal.muted,12);
   UiButton("sampleApply","重置并应用",12,495,296,44,BTN_MAIN,14);
}

void UiEditSample()
{
   form.v[F_BID]=UiPrice(uiQuote.bid); form.v[F_ASK]=UiPrice(uiQuote.ask);
   form.v[F_TICK]=UiPrice(uiQuote.tickSize); form.v[F_VAL]=UiCompact(uiQuote.tickValue,8);
   form.v[F_STOPS]=UiInt(uiQuote.stops); form.v[F_FREEZE]=UiInt(uiQuote.freeze);
   desk.seed=true; desk.menu=MENU_SAMPLE;
}

bool UiApplySample()
{
   if(!cfg.practice) return false;
   double bid=UiNumber(form.v[F_BID]),ask=UiNumber(form.v[F_ASK]);
   double step=UiNumber(form.v[F_TICK]),value=UiNumber(form.v[F_VAL]);
   double stops=UiNumber(form.v[F_STOPS]),freeze=UiNumber(form.v[F_FREEZE]);
   if(bid<=0 || ask<bid || step<=0 || value<=0 || step<0.00000001 ||
      !TxWhole(bid/step) || !TxWhole(ask/step) || !TxWhole(step*100000000.0) ||
      stops<0 || freeze<0 || MathMax(stops,freeze)>100000000 || !TxWhole(stops) || !TxWhole(freeze))
   {
      UiNote("请核对 Bid、Ask、最小跳动、跳值及距离",true);
      return false;
   }
   int precision=TxLotDigits(step);
   practice.Reset(_Symbol,bid,ask,precision,step,value,(int)stops,(int)freeze,desk.seed);
   return true;
}

void UiColorRow(const int line,const int y)
{
   string value=UiInt(line);
   color ink=IndColor(cfg.ind,cfg.theme,line);
   bool autoColor=cfg.ind.colors[cfg.theme][line]==clrNONE;
   string key="ink."+value;
   face.Box(193,y,49,28,ink,desk.hover==key ? pal.text : pal.border,3);
   UiRegister(key,193,y,49,28);
   UiButton("auto."+value,autoColor ? "自动" : "恢复",248,y,57,28,
            autoColor ? BTN_PLAIN : BTN_NORMAL,11);
}

void UiIndicatorPage()
{
   UiChartRow(true);
   int ema=0,ma=0;
   for(int i=0;i<6;i++)
   {
      if(cfg.ind.enabled[i]) ema++;
      if(cfg.ind.enabled[i+6]) ma++;
   }
   string captions[3];
   captions[0]="EMA  "+UiInt(ema)+"/6"; captions[1]="MA  "+UiInt(ma)+"/6";
   captions[2]=cfg.ind.bb ? "布林带  开" : "布林带  关";
   face.Rect(10,107,300,31,pal.head,255,3);
   for(int i=0;i<3;i++)
      UiButton("kind."+UiInt(i),captions[i],10+100*i,107,100,31,desk.kind==i ? BTN_ON : BTN_PLAIN,12);
   if(desk.kind==2)
   {
      UiToggle("bb","显示布林带",cfg.ind.bb,14,155,292,39);
      UiPair("周期","20",201,pal.text,31);
      UiPair("标准差","2",234,pal.text,31);
      UiPair("平移","0",267,pal.text,31);
      UiRule(308);
      for(int i=0;i<3;i++)
      {
         int y=327+i*46;
         UiText(UiIndName(i+12),14,y,62,28,pal.text);
         UiText(i==0 ? "+2σ" : i==1 ? "MA 20" : "−2σ",90,y,88,28,pal.muted);
         UiColorRow(i+12,y);
      }
   }
   else
   {
      for(int g=0;g<3;g++)
      {
         int k=desk.kind*6+g*2,y=147+g*108;
         if(g>0) UiRule(y-4);
         UiText("第 "+UiInt(g+1)+" 组",14,y,82,26,pal.text,12,UI_LEFT,true);
         UiText("周期",108,y,73,26,pal.muted,11,UI_CENTER);
         bool both=cfg.ind.enabled[k] && cfg.ind.enabled[k+1];
         UiButton("group."+UiInt(k),both ? "整组关闭" : "整组开启",226,y,79,24,BTN_PLAIN,11,pal.accent);
         for(int i=0;i<2;i++)
         {
            int line=k+i,cy=y+30+35*i;
            UiToggle("line."+UiInt(line),UiIndName(line),cfg.ind.enabled[line],14,cy,88,28,true);
            UiInput(F_PERIOD,107,cy,75,28,"",13,line);
            UiColorRow(line,cy);
         }
      }
   }
   UiRule(473);
   UiText("已开 "+UiInt(ema+ma)+" 条均线"+(cfg.ind.bb ? " · 布林带" : ""),13,480,176,32,pal.muted,12);
   UiButton("indReset",desk.kind==0 ? "重置 EMA" : desk.kind==1 ? "重置 MA" : "重置布林带",196,481,112,30,BTN_NORMAL,12);
}

color UiSwatch(const int index)
{
   const color extra[9]={C'239,83,80',C'38,166,154',C'255,178,23',C'136,85,238',C'74,137,255',
      C'232,70,150',C'0,195,244',clrWhite,clrBlack};
   return index<15 ? IndDefaultColor(cfg.theme,index) : extra[index-15];
}

void UiInkPage()
{
   UiScreenTitle(UiIndName(desk.ink)+" 颜色","取消");
   UiText(UiThemeTitle(cfg.theme),13,94,294,27,pal.accent,13,UI_LEFT,true);
   for(int i=0;i<24;i++)
   {
      int x=13+i%6*50,y=132+i/6*49;
      color c=UiSwatch(i);
      string id="swatch."+UiInt(i);
      bool selected=c==UiHexColor(form.v[F_HEX]);
      face.Box(x,y,43,40,c,selected || desk.hover==id ? pal.text : pal.border,4);
      if(selected)
      {
         face.Line(x+12,y+20,x+19,y+26,UiContrast(c),2);
         face.Line(x+19,y+26,x+32,y+13,UiContrast(c),2);
      }
      UiRegister(id,x,y,43,40);
   }
   UiText("自定义色值",13,342,180,27,pal.muted,12);
   UiText("#",13,375,23,37,pal.text,16,UI_CENTER);
   UiInput(F_HEX,40,375,167,37,"RRGGBB",15);
   color c=UiHexColor(form.v[F_HEX]);
   face.Box(218,375,89,37,c==clrNONE ? pal.field : c,pal.border);
   UiText("自选颜色仅用于当前主题",13,422,294,28,pal.muted,12);
   UiButton("inkAuto","恢复主题色",12,494,138,42);
   UiButton("inkApply","应用颜色",158,494,150,42,c==clrNONE ? BTN_OFF : BTN_MAIN);
}

void UiSwitchMode(const bool practiceMode,const bool reset)
{
   cfg.practice=practiceMode;
   if(reset) practice.Clear();
   else practice.Detach();
   desk.offline=false;
   UiResetForms();
   uiStats.Close();
   ZeroMemory(uiQuote);
   ArrayFree(uiPos);
   ArrayFree(uiOrders);
   UiRefresh(desk.utc);
   desk.menu=MENU_SETTINGS;
   UiSave();
}

void UiSettingsClick(const string key)
{
   if(key=="sample") {UiEditSample();return;}
   if(key=="sampleReset")
   {
      if(cfg.practice) {UiSwitchMode(true,true);UiNote("已重置演练账户");}
      return;
   }
   if(key=="set.practice")
   {
      UiSwitchMode(!cfg.practice,false);
      UiNote(cfg.practice ? "已进入本地演练" : "已切回终端账户 · "+desk.badge);
      return;
   }
   if(key=="set.offline" && cfg.practice)
   {
      desk.offline=!desk.offline;
      UiRefresh(desk.utc);
      return;
   }
   if(key=="defaults") {UiDefaults();cfg.x=-1;cfg.y=-1;}
   else if(UiStarts(key,"theme.")) cfg.theme=UiArg(key);
   else if(key=="set.volume") cfg.volume=!cfg.volume;
   else if(key=="set.grid") cfg.grid=!cfg.grid;
   else if(key=="set.reverse") cfg.reverse=!cfg.reverse;
   else if(key=="set.details") cfg.details=!cfg.details;
   else if(key=="set.clock") cfg.clock=!cfg.clock;
   else if(key=="set.large") cfg.large=!cfg.large;
   else if(key=="set.confirm")
   {
      bool next=!(desk.askMarket && desk.askLimit);
      desk.askMarket=next; desk.askLimit=next;
      return;
   }
   else return;
   UiAppearance(); UiSave();
}

void UiInkClick(const string key)
{
   if(UiStarts(key,"swatch."))
   {
      int i=UiArg(key);
      if(i>=0 && i<24) form.v[F_HEX]=UiHexText(UiSwatch(i));
      return;
   }
   if(key!="inkAuto" && key!="inkApply") return;
   color value=UiHexColor(form.v[F_HEX]);
   if(key=="inkApply" && value==clrNONE) {UiNote("请输入六位十六进制颜色",true);return;}
   cfg.ind.colors[cfg.theme][desk.ink]=key=="inkAuto" ? clrNONE : value;
   desk.menu=MENU_NONE;
   uiLines.Draw(cfg.ind,cfg.theme,true);
   UiSave();
}

void UiIndicatorsClick(const string key)
{
   int k=UiArg(key);
   if(UiStarts(key,"kind.")) {desk.kind=k;return;}
   if(key=="bb") cfg.ind.bb=!cfg.ind.bb;
   else if(key=="indReset") IndReset(cfg.ind,cfg.theme,desk.kind);
   else if(k<0 || k>=15) return;
   else if(UiStarts(key,"group.") && k<11)
   {
      bool on=!(cfg.ind.enabled[k] && cfg.ind.enabled[k+1]);
      cfg.ind.enabled[k]=on; cfg.ind.enabled[k+1]=on;
   }
   else if(UiStarts(key,"line.") && k<12) cfg.ind.enabled[k]=!cfg.ind.enabled[k];
   else if(UiStarts(key,"periodLen.") && k<12)
   {
      desk.ink=k;
      form.v[F_PERIOD]=UiInt(cfg.ind.period[k]);
      UiStartEdit(F_PERIOD);
      return;
   }
   else if(UiStarts(key,"ink."))
   {
      desk.ink=k;
      form.v[F_HEX]=UiHexText(IndColor(cfg.ind,cfg.theme,k));
      desk.menu=MENU_INK;
      return;
   }
   else if(UiStarts(key,"auto.")) cfg.ind.colors[cfg.theme][k]=clrNONE;
   else return;
   uiLines.Draw(cfg.ind,cfg.theme,true);
   UiSave();
}
#endif
