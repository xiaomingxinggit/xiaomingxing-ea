#ifndef XMT_PANEL_MQH
#define XMT_PANEL_MQH

#include "PanelModel.mqh"

struct PanelPart
{
   string id;
   int x, y;
};

// 每个实例只管理自己的图表对象和临时改动过的鼠标设置。
class CStatsPanel
{
private:
   string      m_prefix;
   double      m_scale, m_dpi;
   bool        m_built, m_placed;
   PanelBounds m_bounds;
   DragState   m_drag;
   PanelPart   m_parts[14];  // 4 个矩形、5 个固定标签、5 个值
   int         m_count;
   bool        m_restore_move, m_restore_scroll;
   ulong       m_last_move;

   int Pixels(const int units)
   {
      return (int)MathRound(units*m_scale);
   }

   void MoveParts()
   {
      for(int i=0;i<m_count;i++)
      {
         ObjectSetInteger(0,m_parts[i].id,OBJPROP_XDISTANCE,m_drag.x+m_parts[i].x);
         ObjectSetInteger(0,m_parts[i].id,OBJPROP_YDISTANCE,m_drag.y+m_parts[i].y);
      }
   }

   void Clear()
   {
      StopDragging();
      if(StringLen(m_prefix)>0) ObjectsDeleteAll(0,m_prefix,0);
      m_count=0;
      m_built=false;
   }

   // 在左上角保留原生交易区。过小的主图暂时隐藏整块，放大后恢复。
   bool Layout()
   {
      int w=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS,0);
      int h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
      double dpi=ChartDpiScale();
      int x=(int)MathRound(12*dpi);
      int y=(int)MathRound(108*dpi);
      double scale=MathMin(dpi,MathMin((w-2.0*x)/PANEL_WIDTH,(h-y-x)*1.0/PANEL_HEIGHT));
      if(m_built && (scale!=m_scale || dpi!=m_dpi)) Clear();
      if(scale<0.76*dpi) return false;
      m_scale=scale;
      m_dpi=dpi;
      int max_x=w-Pixels(PANEL_WIDTH);
      int max_y=h-Pixels(PANEL_HEIGHT);
      int safe_x=ChartGetInteger(0,CHART_SHOW_ONE_CLICK) ? (int)MathRound(246*dpi) : 0;
      if(m_drag.active && (max_x!=m_bounds.max_x || max_y!=m_bounds.max_y || safe_x!=m_bounds.safe_x))
         StopDragging();
      m_bounds.width=Pixels(PANEL_WIDTH);
      m_bounds.header=Pixels(37);
      m_bounds.max_x=max_x;
      m_bounds.max_y=max_y;
      m_bounds.safe_x=safe_x;
      m_bounds.safe_y=y;
      int old_x=m_drag.x, old_y=m_drag.y;
      ConstrainPanel(m_drag,m_bounds,m_placed ? old_x : x,m_placed ? old_y : y);
      if(m_built && (old_x!=m_drag.x || old_y!=m_drag.y)) MoveParts();
      return true;
   }

   bool CreatePart(const string id,const ENUM_OBJECT kind,const int x,const int y)
   {
      if(m_count>=ArraySize(m_parts) || !CreateChartPart(id,kind,CORNER_LEFT_UPPER)) return false;
      m_parts[m_count].id=id;
      m_parts[m_count].x=Pixels(x);
      m_parts[m_count].y=Pixels(y);
      ObjectSetInteger(0,id,OBJPROP_XDISTANCE,m_drag.x+m_parts[m_count].x);
      ObjectSetInteger(0,id,OBJPROP_YDISTANCE,m_drag.y+m_parts[m_count].y);
      m_count++;
      return true;
   }

   bool Box(const string key,const int x,const int y,const int w,const int h,
            const color fill,const color edge)
   {
      string id=m_prefix+key;
      if(!CreatePart(id,OBJ_RECTANGLE_LABEL,x,y)) return false;
      ObjectSetInteger(0,id,OBJPROP_XSIZE,Pixels(w));
      ObjectSetInteger(0,id,OBJPROP_YSIZE,Pixels(h));
      ObjectSetInteger(0,id,OBJPROP_COLOR,edge);
      ObjectSetInteger(0,id,OBJPROP_BGCOLOR,fill);
      return true;
   }

   bool Label(const string key,const int y,const bool right,
              const string text,const int size,const color ink)
   {
      string id=m_prefix+key;
      if(!m_built)
      {
         if(!CreatePart(id,OBJ_LABEL,right ? PANEL_WIDTH-15 : 15,y)) return false;
         ObjectSetInteger(0,id,OBJPROP_ANCHOR,right ? ANCHOR_RIGHT : ANCHOR_LEFT);
      }
      int points=(int)MathMax(6,MathRound(size*m_scale/m_dpi));
      ObjectSetInteger(0,id,OBJPROP_FONTSIZE,points);
      ObjectSetInteger(0,id,OBJPROP_COLOR,ink);
      ObjectSetString(0,id,OBJPROP_TEXT,text);
      return true;
   }

   bool DrawFrame()
   {
      return Box("body",0,0,PANEL_WIDTH,PANEL_HEIGHT,COLOR_BACKGROUND,COLOR_EDGE)
          && Box("accent",0,11,3,16,COLOR_GAIN,COLOR_GAIN)
          && Box("rule1",15,37,222,1,COLOR_EDGE,COLOR_EDGE)
          && Box("rule2",15,140,222,1,COLOR_EDGE,COLOR_EDGE)
          && Label("title",19,false,"肖鸣兴 · 统计",10,COLOR_TEXT)
          && Label("netL",62,false,"今日盈亏",10,COLOR_TEXT)
          && Label("exitsL",96,false,"平仓笔数",9,COLOR_MUTED)
          && Label("scoreL",123,false,"盈利 / 亏损",9,COLOR_MUTED)
          && Label("floatL",159,false,"当前浮盈亏",9,COLOR_MUTED);
   }

   bool Draw(const PanelView &v)
   {
      if(!m_built && !DrawFrame()) return false;
      int main_size=StringLen(v.net)>11 ? 12 : 15;
      return Label("context",19,true,v.context,9,COLOR_MUTED)
          && Label("net",62,true,v.net,main_size,v.net_color)
          && Label("exits",96,true,v.exits,10,COLOR_TEXT)
          && Label("score",123,true,v.score,10,COLOR_TEXT)
          && Label("float",159,true,v.floating,11,v.float_color);
   }

public:
   CStatsPanel()
   {
      m_prefix="";
      m_scale=0;
      m_dpi=1;
      m_built=m_placed=false;
      m_count=0;
      m_restore_move=m_restore_scroll=false;
      m_last_move=0;
      ZeroMemory(m_bounds);
      ZeroMemory(m_drag);
   }

   bool Init(const string prefix)
   {
      m_prefix=prefix;
      m_drag.down=m_drag.active=false;
      long previous=0;
      if(!ChartGetInteger(0,CHART_EVENT_MOUSE_MOVE,0,previous)) return false;
      if(previous==0)
      {
         if(!ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,true)) return false;
         m_restore_move=true;
      }
      return true;
   }

   // Esc 取消拖动时若左键仍按下，不允许滑回标题栏就重新开始。
   void StopDragging(const bool released=false)
   {
      m_drag.active=false;
      if(released) m_drag.down=false;
      if(m_restore_scroll && ChartSetInteger(0,CHART_MOUSE_SCROLL,true))
         m_restore_scroll=false;
   }

   // 只有在标题栏按下的那一刻才读滚动设置。移动期间只平移已登记的对象。
   void MouseMove(const int x,const int y,const bool down)
   {
      if(!m_built)
      {
         m_drag.down=down;
         return;
      }
      int old_x=m_drag.x, old_y=m_drag.y;
      bool was_active=m_drag.active;
      TrackMouse(m_drag,m_bounds,x,y,down);
      if(!m_drag.active)
      {
         if(was_active) StopDragging();
         return;
      }
      if(!was_active)
      {
         long scroll=0;
         if(!ChartGetInteger(0,CHART_MOUSE_SCROLL,0,scroll) ||
            (scroll!=0 && !ChartSetInteger(0,CHART_MOUSE_SCROLL,false)))
         {
            StopDragging();
            return;
         }
         if(scroll!=0) m_restore_scroll=true;
      }
      m_last_move=GetTickCount64();
      if(old_x==m_drag.x && old_y==m_drag.y) return;
      m_placed=true;
      MoveParts();
      ChartRedraw(0);
   }

   void Refresh()
   {
      // 图外松键可能没有抬起事件。若恢复滚动失败，下一秒重试。
      if(m_drag.active && GetTickCount64()-m_last_move>=4000) StopDragging();
      if(!m_drag.active && m_restore_scroll) StopDragging();
      if(!Layout()) return;

      StatsSnapshot snapshot={};
      ReadStats(snapshot);
      PanelView view={};
      FormatStats(snapshot,view);
      if(Draw(view)) m_built=true;
      else Clear();
   }

   void Shutdown(const int reason)
   {
      Clear();
      m_prefix="";
      if(m_restore_move && ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,false))
         m_restore_move=false;
      if(reason!=REASON_PARAMETERS && reason!=REASON_CHARTCHANGE) m_placed=false;
   }
};

#endif
