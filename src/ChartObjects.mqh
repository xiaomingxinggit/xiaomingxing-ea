#ifndef XMT_CHART_OBJECTS_MQH
#define XMT_CHART_OBJECTS_MQH

const color COLOR_BACKGROUND = C'13,25,42';
const color COLOR_EDGE       = C'39,59,80';
const color COLOR_TEXT       = C'236,243,251';
const color COLOR_MUTED      = C'163,182,204';
const color COLOR_GAIN       = C'52,209,211';
const color COLOR_LOSS       = C'235,102,163';
const string CHART_FONT_NAME="Microsoft YaHei UI";

double ChartDpiScale()
{
   return MathMax(1.0,TerminalInfoInteger(TERMINAL_SCREEN_DPI)/96.0);
}

// 所有部件均为只读装饰，使用普通图表对象，禁止选中和拖动单个部件。
bool CreateChartPart(const string id,const ENUM_OBJECT kind,const ENUM_BASE_CORNER corner)
{
   if(!ObjectCreate(0,id,kind,0,0,0)) return false;
   ObjectSetInteger(0,id,OBJPROP_CORNER,corner);
   ObjectSetInteger(0,id,OBJPROP_BACK,false);
   ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,id,OBJPROP_SELECTED,false);
   ObjectSetInteger(0,id,OBJPROP_HIDDEN,true);
   ObjectSetString(0,id,OBJPROP_TOOLTIP,"\n");
   if(kind==OBJ_LABEL)
      ObjectSetString(0,id,OBJPROP_FONT,CHART_FONT_NAME);
   else
      ObjectSetInteger(0,id,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   return true;
}

#endif
