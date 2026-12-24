"""在无 MT5、无用户数据的进程中验证面板状态机。"""
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest

from mql_cpp import compile_cpp, mql_to_cpp, MQL_BASE

SRC = Path(__file__).resolve().parents[1] / "src"


def source(name):
    return (SRC / f"{name}.mqh").read_text(encoding="utf-8-sig")


class PanelTests(unittest.TestCase):
    def test_contract_and_drag_rules(self):
        model = source("PanelModel").split("// 终端显示格式")[0] + "\n#endif\n"
        with TemporaryDirectory() as temp:
            exe = Path(temp) / "model.exe"
            compile_cpp(MQL_BASE + r"""
int StringGetCharacter(string s,int i){return (uint8_t)s[i];}
void StringToUpper(string& s){for(auto &c:s)c=std::toupper(c);}
double StringToDouble(string s){return strtod(s.c_str(),nullptr);}
""" + mql_to_cpp(model, strings=True) + r"""
int main(){
    assert(UiDefaultLots("XAUUSDc")==1 && UiDefaultLots("xauusdc")==1);
    assert(UiDefaultLots("XAUUSD")==.1 && UiDefaultLots("XAUUSDcent")==.1);
    assert(UiDefaultLots("MY.futures-6")==.1);
    assert(UiNumber("",true)==0 && UiNumber("",false)<0);
    assert(UiNumber("0.25")==.25 && UiNumber("1.00")==1);
    for(string s:{"-1","abc","1.0.3",".","1E10","0x10","01xyz","10 "}) assert(UiNumber(s)<0);
    double lot[]={.25,.5,1,3,5};
    for(int i=0;i<5;i++) assert(UiPreset(i)==lot[i]);
    UiLevels a={100,97,106},b;
    assert(UiSide(a)==1);
    UiDragLevel(a,0,104,101,102,b);
    assert(b.entry==104 && b.sl==107 && b.tp==98 && UiSide(b)==-1);
    UiDragLevel(a,1,101,101,102,b);
    assert(b.entry==100 && b.sl==101 && b.tp==94 && UiSide(b)==-1);
    UiDragLevel(a,2,99,101,102,b);
    assert(b.sl==103 && b.entry==100 && b.tp==99);
    UiDragLevel(a,1,100,101,102,b);
    assert(UiSide(b)==0);
    for(int side= -1;side<=1;side+=2){
       for(int n=1;n<500;n++){
          double dist=n*.01;
          UiLevels z={30,30-side*dist,30+side*dist*2};
          assert(UiSide(z)==side);
          for(int pos=1;pos<50;pos++){
             UiDragLevel(z,0,pos,12,12.5,b);
             assert(UiSide(b)==(b.sl<=0 || b.tp<=0 ? 0 : pos<12?1:pos>12.5?-1:side));
             assert(fabs(fabs(b.tp-b.entry)-2*dist)<1e-8);
             assert(fabs(fabs(b.sl-b.entry)-dist)<1e-8);
          }
       }
    }
    assert(UiClamp(-5,320,1200)==0 && UiClamp(1200,320,1200)==880);
    assert(UiClamp(90,320,200)==0);
}
""", exe)
            subprocess.run([exe], check=True, timeout=10)

    def test_native_layout_and_periods(self):
        self.assertIn("const int UI_H=562", source("PanelModel"))
        self.assertIn("const int UI_W=320", source("PanelModel"))
        panel = source("Panel")
        for text in ["统计", "交易", "指标", "快捷平仓", "交易助手"]:
            self.assertIn(text, panel)
        for text in ["市价单", "限价单", "盈亏比", "持仓", "挂单", "一键推保本"]:
            self.assertIn(text, source("OrderPad"))
        periods = source("PanelModel")
        for tf in "M1 M2 M3 M4 M5 M6 M10 M12 M15 M20 M30 H1 H2 H3 H4 H6 H8 H12 D1 W1 MN1".split():
            self.assertRegex(periods, rf"PERIOD_{tf}\b")

    def test_no_automatic_action_in_practice_or_render(self):
        for mod in ["Practice", "Overview", "OrderPad", "PanelModel", "Planner",
                    "Preferences", "Controls", "ChartObjects", "Clock", "Session"]:
            self.assertNotRegex(source(mod), r"\b(?:TxSend|TxCancel|TxBreakEven|TxClose|OrderSend|ExecuteAction)\s*\(")

    def test_only_three_themes(self):
        data = source("Preferences")
        for theme in ["TV 红绿", "明亮白", "经典黑"]:
            self.assertIn(theme, data)
        self.assertIn("IndColor(", data)
        self.assertIn("IndReset(", data)

    def test_account_tag_and_practice(self):
        self.assertIn("ACCOUNT_TRADE_MODE_REAL", source("Session"))
        self.assertIn("simulation=true", source("Practice"))
        self.assertIn("演练", source("Preferences"))
        self.assertIn("重置", source("Preferences"))
        self.assertIn("模拟断线", source("Preferences"))
