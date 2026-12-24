#ifndef XMT_CONTROLS_MQH
#define XMT_CONTROLS_MQH

#include "Session.mqh"

enum UiStyle {BTN_NORMAL,BTN_ON,BTN_MAIN,BTN_DANGER,BTN_PLAIN,BTN_OFF,BTN_UP,BTN_DOWN};
struct UiHit
{
   int x,y,w,h;
   string id;
};

UiHit uiHits[120];
int uiUsed=0;
bool uiKeyWas=true,uiKeyHeld=false;

color UiTone(const double value)
{
   return value>0 ? pal.up : value<0 ? pal.down : pal.text;
}

bool UiStarts(const string key,const string stem) {return StringFind(key,stem)==0;}
int UiArg(const string key)
{
   int pos=StringFind(key,".");
   return pos<0 ? -1 : (int)StringToInteger(StringSubstr(key,pos+1));
}

void UiRegister(const string id,const int x,const int y,const int w,const int h)
{
   if(id=="" || uiUsed>=ArraySize(uiHits)) return;
   uiHits[uiUsed].id=id;
   uiHits[uiUsed].x=x; uiHits[uiUsed].y=y; uiHits[uiUsed].w=w; uiHits[uiUsed].h=h;
   uiUsed++;
}

string UiHitTest(const int x,const int y)
{
   for(int i=uiUsed-1;i>=0;i--)
      if(x>=uiHits[i].x && x<uiHits[i].x+uiHits[i].w &&
         y>=uiHits[i].y && y<uiHits[i].y+uiHits[i].h) return uiHits[i].id;
   return "";
}

void UiText(const string title,const int x,const int y,const int w,const int h,const color ink,
            const int size=13,const UiAlign align=UI_LEFT,const bool strong=false)
{
   face.Label(title,x,y,w,h,ink,size,align,strong);
}

void UiRule(const int y,const int x=12,const int width=296)
{
   face.Rect(x,y,width,1,pal.line);
}

void UiButton(const string id,const string caption,int x,int y,int w,int h,
              UiStyle style=BTN_NORMAL,int size=13,color special=clrNONE)
{
   bool hot=desk.hover==id && id!="" && style!=BTN_OFF;
   color bg=hot ? pal.hover : pal.button,edge=pal.border,ink=pal.text;
   if(style==BTN_ON)
   {
      bg=UiMix(pal.bg,pal.accent,hot ? 0.25 : 0.16);
      edge=UiMix(pal.bg,pal.accent,0.62); ink=pal.accent;
   }
   if(style==BTN_MAIN || style==BTN_DANGER)
   {
      bg=style==BTN_MAIN ? pal.accent : pal.danger;
      if(hot) bg=UiMix(bg,pal.text,0.12);
      ink=UiContrast(bg); edge=bg;
   }
   if(style==BTN_UP || style==BTN_DOWN)
   {
      ink=style==BTN_UP ? pal.up : pal.down;
      bg=UiMix(pal.bg,ink,hot ? 0.36 : 0.16); edge=UiMix(pal.bg,ink,0.60);
   }
   if(style==BTN_OFF)
   {
      bg=pal.head; edge=pal.line; ink=UiMix(pal.muted,pal.bg,0.32);
   }
   if(style==BTN_PLAIN)
   {
      if(hot) face.Rect(x,y,w,h,pal.hover,255,3);
      ink=hot ? pal.text : pal.muted;
   }
   else face.Box(x,y,w,h,bg,edge,3);
   if(special!=clrNONE && style!=BTN_OFF) ink=special;
   UiText(caption,x+3,y,w-6,h,ink,size,UI_CENTER,style==BTN_MAIN || style==BTN_ON || style==BTN_DANGER);
   if(style!=BTN_OFF) UiRegister(id,x,y,w,h);
}

void UiToggle(const string key,const string label,const bool on,int x,int y,int w,int h,bool check=false)
{
   if(key==desk.hover) face.Rect(x,y,w,h,pal.head,255,3);
   if(check)
   {
      int px=x+1,py=y+(h-14)/2;
      face.Box(px,py,14,14,on ? pal.accent : pal.field,on ? pal.accent : pal.border,3);
      if(on)
      {
         color c=UiContrast(pal.accent);
         face.Line(px+3,py+7,px+6,py+10,c,2);
         face.Line(px+6,py+10,px+11,py+4,c,2);
      }
      UiText(label,x+22,y,w-23,h,pal.muted,12);
   }
   else
   {
      UiText(label,x+1,y,w-40,h,pal.text);
      int px=x+w-34,py=y+(h-18)/2;
      face.Rect(px,py,32,18,on ? pal.accent : pal.border,255,9);
      face.Rect(px+(on ? 16 : 2),py+2,14,14,on ? UiContrast(pal.accent) : pal.bg,255,7);
   }
   UiRegister(key,x,y,w,h);
}

void UiReleaseKeys()
{
   if(!uiKeyHeld) return;
   ChartSetInteger(0,CHART_KEYBOARD_CONTROL,uiKeyWas);
   uiKeyHeld=false;
}

void UiStartEdit(const int id)
{
   if(id<0 || id>=F_COUNT) return;
   if(!uiKeyHeld)
   {
      uiKeyWas=(bool)ChartGetInteger(0,CHART_KEYBOARD_CONTROL);
      uiKeyHeld=ChartSetInteger(0,CHART_KEYBOARD_CONTROL,false);
   }
   desk.previous=form.v[id]; desk.selectAll=true;
   desk.edit=id; desk.cursor=StringLen(desk.previous);
}

void UiFinishEdit(const bool cancel=false)
{
   int id=desk.edit;
   UiReleaseKeys();
   if(id<0 || id>=F_COUNT) return;
   if(cancel) form.v[id]=desk.previous;
   desk.edit=-1; desk.selectAll=false;
   if(id==F_PERIOD)
   {
      double n=UiNumber(form.v[id]);
      if(n<1 || n>500 || n!=MathRound(n))
      {
         UiNote("均线周期应为 1 至 500 的整数",true);
         return;
      }
      if(!cancel && desk.ink>=0 && desk.ink<12)
      {
         cfg.ind.period[desk.ink]=(int)n;
         uiLines.Draw(cfg.ind,cfg.theme,true);
         UiSave();
      }
   }
   if(id==F_LE && !cancel) form.manualEntry=true;
   if(id==F_BE)
   {
      if(!cancel) UiKeepAmount();
      UiRepriceBE();
   }
}

bool UiEditKey(const int vk)
{
   int id=desk.edit;
   if(id<0 || id>=F_COUNT) return false;
   if(vk==27 || vk==13 || vk==9)
   {
      UiFinishEdit(vk==27);
      return true;
   }
   string s=form.v[id],add="";
   int len=StringLen(s);
   int at=(int)MathMax(0,MathMin(desk.cursor,len));
   if(vk==37 || vk==39 || vk==36 || vk==35)
   {
      if(vk==36) at=0;
      if(vk==35) at=len;
      if(vk==37) at=desk.selectAll ? 0 : (int)MathMax(0,at-1);
      if(vk==39) at=desk.selectAll ? len : (int)MathMin(len,at+1);
      desk.cursor=at; desk.selectAll=false;
      return true;
   }
   if(TerminalInfoInteger(TERMINAL_KEYSTATE_CONTROL)<0)
   {
      if(vk==65) desk.selectAll=true;
      return true;
   }
   if(vk>=48 && vk<=57) add=UiInt(vk-48);
   else if(vk>=96 && vk<=105) add=UiInt(vk-96);
   else if(id==F_HEX && vk>=65 && vk<=70) add=StringSubstr("ABCDEF",vk-65,1);
   else if(id!=F_HEX && (vk==110 || vk==190 || vk==188)) add=".";
   else if(vk!=8 && vk!=46) return true;
   if(desk.selectAll) {s=""; at=0; len=0; desk.selectAll=false;}
   if(vk==8 && at>0) {s=StringSubstr(s,0,at-1)+StringSubstr(s,at); at--;}
   if(vk==46 && at<len) s=StringSubstr(s,0,at)+StringSubstr(s,at+1);
   if(add!="")
   {
      if(len>=(id==F_HEX ? 6 : 20)) return true;
      if(add=="." && at==0) add="0.";
      s=StringSubstr(s,0,at)+add+StringSubstr(s,at);
      at+=StringLen(add);
   }
   desk.cursor=at; form.v[id]=s;
   if(id==F_BE) UiRepriceBE();
   return true;
}

void UiInput(const int field,const int x,const int y,const int w,const int h,const string hint="",
             const int size=14,const int line=-1)
{
   string key=line>=0 ? "periodLen."+UiInt(line) : "edit."+UiInt(field);
   bool active=desk.edit==field && (line<0 || line==desk.ink);
   string s=line>=0 && !active ? UiInt(cfg.ind.period[line]) : form.v[field];
   color edge=active || desk.hover==key ? pal.accent : pal.border;
   color bg=active && desk.selectAll ? UiMix(pal.bg,pal.accent,0.28) : pal.field;
   face.Box(x,y,w,h,bg,edge);
   if(active && !desk.selectAll)
   {
      int at=(int)MathMin(StringLen(s),desk.cursor);
      s=StringSubstr(s,0,at)+"|"+StringSubstr(s,at);
   }
   bool blank=StringLen(s)==0;
   UiText(blank ? hint : s,x+4,y,w-8,h,blank ? pal.muted : pal.text,
          blank ? 12 : size,UI_CENTER,size>=16);
   UiRegister(key,x,y,w,h);
}

void UiPair(const string key,const string value,int y,color ink=clrNONE,int h=34)
{
   UiText(key,14,y,114,h,pal.muted);
   UiText(value,127,y,179,h,ink==clrNONE ? pal.text : ink,14,UI_RIGHT,true);
}

void UiPager(const int total,const int size,const int y)
{
   int pages=(int)MathMax(1,(total+size-1)/size);
   UiButton("prev","上一页",12,y,78,26,desk.offset>0 ? BTN_NORMAL : BTN_OFF,12);
   UiText(UiInt(desk.offset/size+1)+" / "+UiInt(pages),95,y,130,26,pal.muted,12,UI_CENTER);
   UiButton("next","下一页",230,y,78,26,desk.offset+size<total ? BTN_NORMAL : BTN_OFF,12);
}

void UiPageStart(const int total,const int size)
{
   int limit=total>0 ? ((total-1)/size)*size : 0;
   desk.offset=(int)MathMax(0,MathMin(desk.offset,limit));
}

void UiMessage()
{
   if(desk.note=="" || GetTickCount64()>=desk.noteEnd || desk.fold) return;
   color ink=desk.bad ? (cfg.theme==1 ? C'184,33,56' : C'255,139,139') : pal.accent;
   int len=StringLen(desk.note);
   int rows=(int)MathMin(3,MathMax(1,(len+20)/21)),h=rows*18+12;
   int top=desk.menu==MENU_NONE ? UI_FOOT-h-3 : 84;
   face.Box(7,top,306,h,UiMix(pal.bg,ink,0.095),ink,4);
   for(int i=0;i<rows;i++)
      UiText(StringSubstr(desk.note,21*i,i==rows-1 ? len : 21),15,top+6+18*i,290,18,ink,12,UI_CENTER);
   UiRegister("dismiss",7,top,306,h);
}
#endif
