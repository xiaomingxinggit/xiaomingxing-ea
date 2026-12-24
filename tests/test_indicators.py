"""离线执行指标头文件。固定行情和内存图表替代终端，均线、绘图及恢复均走生产代码。"""

import re
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HEADER = ROOT / "src" / "Indicators.mqh"


def prototype_colors():
    css = (ROOT / "prototype" / "panel.css").read_text(encoding="utf-8")
    for theme in ("tv", "light", "classic"):
        body = re.search(rf"\[data-theme={theme}\]\s*\{{([^}}]+)\}}", css)[1]
        colors = dict(re.findall(r"--([\w-]+):([^;]+);", body))
        row = " ".join(colors[key] for key in ("ema", "ma", "bb"))
        row = row.replace("var(--ma-fast)", colors["ma-fast"])
        yield [int.from_bytes(bytes.fromhex(c[1:]), "little") for c in row.split()]


class IndicatorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from mql_cpp import MQL_BASE, compile_cpp, mql_to_cpp
        temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        exe = Path(temp.name) / "indicators.exe"
        code = mql_to_cpp(HEADER.read_text(encoding="utf-8-sig"))
        palette = ",".join(str(c) for row in prototype_colors() for c in row)
        compile_cpp(MQL_BASE + CHART + code + SAMPLES.replace("PALETTE", palette), exe)
        cls.runner = exe

    def check_case(self, name):
        result = subprocess.run([self.runner, name], capture_output=True, text=True, timeout=20)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_auto_colors_match_css_and_reset_only_current_theme_and_kind(self):
        self.check_case("settings")

    def test_ema_uses_sma_seed_and_bands_use_population_variance(self):
        self.check_case("values")

    def test_chart_colors_and_volume_are_restored_after_reinitialization(self):
        self.check_case("appearance")

    def test_draw_tracks_pan_zoom_and_last_close_then_releases_resources(self):
        self.check_case("draw")

    def test_bitmap_collision_and_partial_theme_failure_do_not_damage_user_chart(self):
        self.check_case("cleanup")

    def test_deleted_overlay_is_rebuilt_and_replacement_is_preserved(self):
        self.check_case("replacement")

    def test_last_tick_repaints_only_changed_segment_including_dashed_lines(self):
        self.check_case("tick")

    def test_each_enabled_line_renders_with_its_own_color(self):
        self.check_case("lines")

    def test_missing_history_leaves_no_invisible_click_targets(self):
        self.check_case("history")


CHART = r"""
#include <map>
#include <cmath>
#include <cstdio>
#define CHECK(x) if (!(x)) {fprintf(stderr,"line %d: %s\n",__LINE__,#x);return 1;}
using std::vector;
const int clrNONE=-1;
const double EMPTY_VALUE=1.7976931348623157e308;
const string _Symbol="XAUUSD.c";
const int _Period=15;
const auto IntegerToString=[](int n){return std::to_string(n);};
double MathSqrt(double x){return std::sqrt(x);}
double MathMod(double x,double y){return std::fmod(x,y);}
uint ColorToARGB(color c,uchar a=255) {
    return (uint(a)<<24)|((c&255)<<16)|(c&65280)|((c>>16)&255);
}
enum ENUM_CHART_PROPERTY_INTEGER {
    CHART_MODE,CHART_FOREGROUND,CHART_SHOW_GRID,CHART_SHOW_VOLUMES,
    CHART_COLOR_BACKGROUND,CHART_COLOR_FOREGROUND,CHART_COLOR_GRID,CHART_COLOR_VOLUME,
    CHART_COLOR_CHART_UP,CHART_COLOR_CHART_DOWN,CHART_COLOR_CHART_LINE,
    CHART_COLOR_CANDLE_BULL,CHART_COLOR_CANDLE_BEAR,CHART_COLOR_BID,CHART_COLOR_ASK,CHART_COLOR_LAST,
    CHART_WIDTH_IN_PIXELS,CHART_HEIGHT_IN_PIXELS,CHART_WIDTH_IN_BARS,CHART_FIRST_VISIBLE_BAR
};
enum {CHART_PRICE_MIN,CHART_PRICE_MAX,CHART_VOLUME_HIDE,CHART_VOLUME_TICK,CHART_VOLUME_REAL,
      CHART_CANDLES,CHART_LINE,
      OBJ_BITMAP_LABEL,OBJPROP_ANCHOR,OBJPROP_CORNER,OBJPROP_BACK,OBJPROP_HIDDEN,
      OBJPROP_SELECTABLE,OBJPROP_SELECTED,OBJPROP_ZORDER,OBJPROP_TOOLTIP,OBJPROP_BMPFILE,
      OBJPROP_XSIZE,OBJPROP_YSIZE,OBJPROP_XDISTANCE,OBJPROP_YDISTANCE,
      CORNER_LEFT_UPPER,ANCHOR_LEFT_UPPER,COLOR_FORMAT_ARGB_NORMALIZE};
std::map<int,int64_t> chart;
int fail_write=-1;
int64_t ChartGetInteger(int,int p,int=0){return chart[p];}
bool ChartGetInteger(int,int p,int,int64_t &out){out=chart[p];return true;}
bool ChartSetInteger(int,int p,int64_t value){if(fail_write==p)return false;chart[p]=value;return true;}
void ChartRedraw(int){}
double ChartGetDouble(int,int p,int=0){return p==CHART_PRICE_MAX?100:0;}
struct MqlRates { datetime time; double close; };
vector<MqlRates> bars;
int Bars(string symbol,int period){return symbol==_Symbol && period==_Period?bars.size():0;}
int CopyRates(string symbol,int period,int shift,int count,vector<MqlRates> &out) {
    if(shift<0||count<=0||shift+count>Bars(symbol,period))return -1;
    out.assign(bars.end()-shift-count,bars.end()-shift);
    return count;
}
bool ChartTimePriceToXY(int,int,datetime t,double p,int &x,int &y){
    int step=chart[CHART_WIDTH_IN_PIXELS]/chart[CHART_WIDTH_IN_BARS];
    x=(chart[CHART_FIRST_VISIBLE_BAR]-(bars.back().time-t)/900)*step+step/2;
    y=std::lround((100-p)*chart[CHART_HEIGHT_IN_PIXELS]/100);
    return true;
}
std::map<string,std::map<int,int64_t>> objects;
std::map<string,string> links;
std::map<string,vector<uint>> images;
int writes=0,pixel_count=0;
int ObjectFind(int,string id){return objects.count(id)?0:-1;}
bool ObjectCreate(int,string id,int,int,int,int){objects[id]={};return true;}
bool ObjectSetInteger(int,string id,int p,int64_t value){objects.at(id)[p]=value;return true;}
bool ObjectSetString(int,string id,int p,int,string value){if(p==OBJPROP_BMPFILE)links[id]=value;return true;}
bool ObjectSetString(int c,string id,int p,string value){return ObjectSetString(c,id,p,0,value);}
string ObjectGetString(int,string id,int,int=0){return links[id];}
bool ObjectDelete(int,string id){links.erase(id);return objects.erase(id);}
bool ResourceFree(string id){return images.erase(id);}
bool ResourceCreate(string id,const vector<uint> &data,int w,int h,int x,int y,int stride,int fmt){
    if(w*h*4>16777216||fmt!=COLOR_FORMAT_ARGB_NORMALIZE||x+w>stride)return false;
    auto &img=images[id]; img.resize(w*h);
    for(int row=0;row<h;row++)
        std::copy_n(&data.at((y+row)*stride+x),w,img.begin()+row*w);
    writes++;pixel_count+=w*h;return true;
}
uint pixel(int x,int y){
    for(auto &[id,props]:objects){
        int left=props[OBJPROP_XDISTANCE],w=props[OBJPROP_XSIZE];
        if(x>=left&&x<left+w)return images.at(links.at(id)).at(y*w+x-left);
    }
    return 0;
}
"""

SAMPLES = r"""
int main(int argc,char** argv){
    string test=argv[1];
    IndSettings s;
    IndDefaults(s);
    IndEngine engine;
    for(int i=CHART_COLOR_BACKGROUND;i<CHART_WIDTH_IN_PIXELS;i++)chart[i]=1000+i;
    chart[CHART_MODE]=CHART_LINE; chart[CHART_FOREGROUND]=true;
    chart[CHART_SHOW_GRID]=false; chart[CHART_SHOW_VOLUMES]=CHART_VOLUME_REAL;
    chart[CHART_WIDTH_IN_PIXELS]=1000;
    chart[CHART_HEIGHT_IN_PIXELS]=100;
    chart[CHART_WIDTH_IN_BARS]=50;
    chart[CHART_FIRST_VISIBLE_BAR]=49;
    const auto saved=chart;
    for(int i=1;i<=80;i++)bars.push_back({i*900,double(i)});
    if(test=="settings"){
        CHECK(IndSelfCheck());
        int periods[]={9,21,34,55,89,144,5,10,20,60,120,250};
        color expected[]={PALETTE};
        CHECK(!s.bb && !IndValidPeriod(0) && !IndValidPeriod(501));
        CHECK(IndValidPeriod(1) && IndValidPeriod(500));
        for(int i=0;i<12;i++){CHECK(s.period[i]==periods[i] && s.enabled[i]==(i<2));}
        for(int t=0;t<3;t++)for(int i=0;i<15;i++){
            CHECK(s.colors[t][i]==clrNONE && IndColor(s,t,i)==expected[t*15+i]);
        }
        s.colors[0][1]=0x1000000;
        CHECK(IndColor(s,0,1)==expected[1]);
        s.colors[0][1]=0; s.colors[1][1]=123; s.colors[0][8]=456;
        s.period[1]=500; s.enabled[1]=false; s.enabled[8]=true; s.bb=true;
        CHECK(IndColor(s,0,1)==0 && IndColor(s,1,1)==123);
        IndReset(s,0,0);
        CHECK(s.period[1]==21 && s.enabled[1] && s.enabled[8] && s.bb);
        CHECK(IndColor(s,0,1)==expected[1] && IndColor(s,1,1)==123 && IndColor(s,0,8)==456);
        IndReset(s,0,2);
        CHECK(!s.bb && s.enabled[8]);
    }else if(test=="values"){
        vector<double> out,upper,middle,lower;
        vector<MqlRates> sample={{0,2},{1,4},{2,9},{3,13},{4,-1}};
        IndAverage(sample,3,true,out);
        CHECK(out[1]==EMPTY_VALUE && out[2]==5 && out[3]==9 && out[4]==4);
        IndAverage(sample,3,false,out);
        CHECK(out[2]==5 && std::abs(out[3]-26.0/3)<1e-10 && out[4]==7);
        IndAverage(sample,1,true,out);
        CHECK(out[0]==2 && out[4]==-1);
        IndBands(bars,upper,middle,lower);
        CHECK(upper[18]==EMPTY_VALUE && middle[19]==10.5 && middle[79]==70.5);
        CHECK(std::abs(upper[19]-22.032562594670797)<1e-10);
        CHECK(std::abs(lower[79]-58.9674374053292)<1e-10);
    }else if(test=="appearance"){
        for(int pass=0;pass<2;pass++){
            CHECK(engine.Begin("ea."));
            CHECK(engine.Apply(0,false,true,false));
            CHECK(chart[CHART_MODE]==CHART_CANDLES && !chart[CHART_FOREGROUND]);
            CHECK(chart[CHART_COLOR_BACKGROUND]==0x221713 && chart[CHART_COLOR_CHART_UP]==0x9aa626);
            CHECK(chart[CHART_SHOW_GRID] && chart[CHART_SHOW_VOLUMES]==CHART_VOLUME_HIDE);
            CHECK(engine.Apply(1,true,false,true));
            CHECK(chart[CHART_COLOR_CANDLE_BULL]==0x432ac4 && chart[CHART_COLOR_CANDLE_BEAR]==0x4c7500);
            CHECK(!chart[CHART_SHOW_GRID] && chart[CHART_SHOW_VOLUMES]==CHART_VOLUME_TICK);
            CHECK(engine.Apply(2,false,true,false));
            CHECK(chart[CHART_COLOR_CANDLE_BULL]==0 && chart[CHART_COLOR_CHART_UP]==0x37de00);
            engine.Stop();
            CHECK(chart==saved);
        }
        CHECK(engine.Begin("ea.") && engine.Apply(0,false,true,false));
        chart[CHART_COLOR_FOREGROUND]=0x040506;
        engine.Stop();
        CHECK(chart[CHART_COLOR_FOREGROUND]==0x040506);
    }else if(test=="draw"){
        CHECK(engine.Begin("ea.") && engine.Draw(s,0,true));
        CHECK(engine.Owns("ea.Ind") && !engine.Owns("ea.Other"));
        auto &props=objects.at("ea.Ind");
        CHECK(props[OBJPROP_BACK] && props[OBJPROP_HIDDEN] && !props[OBJPROP_SELECTABLE]);
        CHECK(pixel(990,24)==0xffedb74d && pixel(990,30)==0xff709dff);
        int previous=writes;
        CHECK(!engine.Draw(s,0) && writes==previous);
        bars.back().close=90;
        CHECK(engine.Draw(s,0) && pixel(990,22)==0xffedb74d);
        chart[CHART_FIRST_VISIBLE_BAR]=69;
        CHECK(engine.Draw(s,0) && pixel(990,44)==0xffedb74d);
        chart[CHART_WIDTH_IN_BARS]=25;
        // 左端是第 11 根，线性序列的 EMA9 为 7，故 y=93。
        CHECK(engine.Draw(s,0) && pixel(20,93)==0xffedb74d);
        chart[CHART_WIDTH_IN_PIXELS]=3840; chart[CHART_HEIGHT_IN_PIXELS]=2160;
        s.bb=true; s.enabled[6]=true;
        CHECK(engine.Draw(s,0,true) && images.size()>1 && objects.size()==images.size());
        for(auto &obj:objects){CHECK(engine.Owns(obj.first));}
        IndDefaults(s);s.enabled[0]=false;s.enabled[1]=false;
        CHECK(engine.Draw(s,0,true) && images.empty() && objects.empty());
        engine.Stop();
    }else if(test=="lines"){
        chart[CHART_WIDTH_IN_PIXELS]=1280;chart[CHART_HEIGHT_IN_PIXELS]=800;
        chart[CHART_FIRST_VISIBLE_BAR]=159;chart[CHART_WIDTH_IN_BARS]=160;
        bars.clear();
        for(int i=1;i<=700;i++)
            bars.push_back({i*900,25+i/20.0+13*std::sin(i*.03)+6*std::cos(i*.3)});
        for(int i=0;i<15;i++)s.colors[0][i]=0xff0000+i*0x0101;
        s.period[0]=500;
        CHECK(engine.Begin("ea."));
        for(int pass=0;pass<2;pass++){
            for(int i=0;i<12;i++)s.enabled[i]=(pass==0||i%2==1);
            s.bb=(pass==0);
            CHECK(engine.Draw(s,0));
            std::map<uint,int> counts;
            for(auto &[id,img]:images)for(uint c:img)if(c>>24)counts[c&0xffffff]++;
            for(int i=0;i<15;i++){
                bool enabled=(i<12?s.enabled[i]:s.bb);
                CHECK((counts[ColorToARGB(s.colors[0][i],0)]>0)==enabled);
            }
        }
        engine.Stop();
    }else if(test=="history"){
        CHECK(engine.Begin("ea."));
        s.enabled[0]=false; s.enabled[1]=false; s.bb=true;
        bars.resize(20);
        CHECK(!engine.Draw(s,0) && objects.empty() && images.empty());
        bars.push_back({21*900,21.0});
        CHECK(engine.Draw(s,0) && !images.empty());
        bars.clear();
        CHECK(engine.Draw(s,0) && objects.empty() && images.empty());
        engine.Stop();
    }else if(test=="tick"){
        s.enabled[6]=true; s.bb=true;
        CHECK(engine.Begin("ea.") && engine.Draw(s,0));
        pixel_count=0;
        bars.back().close=5;
        CHECK(engine.Draw(s,0));
        CHECK(pixel_count>0 && pixel_count<10000);
        const auto updated=images;
        CHECK(engine.Draw(s,0,true) && images==updated);
        bars[40].close=93;
        CHECK(engine.Draw(s,0));
        const auto corrected=images;
        CHECK(engine.Draw(s,0,true) && images==corrected);
        engine.Stop();
    }else if(test=="replacement"){
        CHECK(engine.Begin("ea.") && engine.Draw(s,0));
        ObjectDelete(0,"ea.Ind");
        CHECK(engine.Draw(s,0) && objects.count("ea.Ind"));
        ObjectDelete(0,"ea.Ind");
        objects["ea.Ind"][OBJPROP_ZORDER]=72;
        links["ea.Ind"]="user.bmp";
        engine.Stop();
        CHECK(objects.size()==1 && objects.at("ea.Ind").at(OBJPROP_ZORDER)==72);
        CHECK(links.at("ea.Ind")=="user.bmp" && images.empty());
    }else if(test=="cleanup"){
        CHECK(engine.Begin("ea."));
        fail_write=CHART_COLOR_GRID;
        CHECK(!engine.Apply(0,false,true,false));
        objects["ea.Ind"][OBJPROP_ZORDER]=42;
        engine.Draw(s,0,true);
        engine.Stop();
        CHECK(chart==saved && images.empty());
        CHECK(objects.size()==1 && objects.at("ea.Ind").at(OBJPROP_ZORDER)==42);
    }else return 2;
    return 0;
}
"""
