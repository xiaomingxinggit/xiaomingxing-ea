"""用法：python tests/check_release.py [项目根目录]。只读检查，不调用 MT5。"""

import re
import sys
from pathlib import Path


MAIN = "肖鸣兴-MT5.mq5"
HEADERS = ("Stats.mqh", "tests/stats_checks.mqh", "Clock.mqh")
ROWS = ("今日盈亏", "平仓笔数", "盈利 / 亏损", "当前浮盈亏")
STRINGS = r'"(?:\\.|[^"\\])*"'
TRADE = (
    r"\b(?:OrderSend(?:Async)?|CTrade|MqlTradeRequest|MqlTradeResult|"
    r"TRADE_ACTION_\w+|Position(?:Open|Modify|Close\w*)|Order(?:Open|Modify|Delete)|"
    r"Buy(?:Limit|Stop|StopLimit)?|Sell(?:Limit|Stop|StopLimit)?)\b|#\s*import\b"
)
OLD = r"风险计算|持仓风险|带入本品种持仓|清空试算|\b(?:XRCalculate|XPRead|XDRead|OrderCalcProfit)\b"


def function_body(code, name):
    """调用方先剔除注释和字符串，避免受示例文字和缩进影响。"""
    start = re.search(rf"\b{name}\s*\([^)]*\)\s*\{{", code)
    if not start:
        return ""
    depth = 1
    for pos in range(start.end(), len(code)):
        if code[pos] == "{":
            depth += 1
        elif code[pos] == "}":
            depth -= 1
            if not depth:
                return code[start.end():pos]
    return ""


def check(root):
    errors = []
    sources = {}
    for name in (MAIN, *HEADERS):
        try:
            raw = (root / name).read_text(encoding="utf-8-sig")
        except (OSError, UnicodeError):
            errors.append(f"缺少或无法读取 {name}")
            raw = ""
        # 去除注释，保留字符串中的双斜线等符号。
        source = re.sub(f"({STRINGS})|//[^\\n]*|/\\*.*?\\*/",
                        lambda m: m[1] or " ", raw, flags=re.S)
        sources[name] = source
        code = re.sub(STRINGS, '""', source)
        for pattern, why, text in (
            (TRADE, "交易接口或外部导入", code),
            (r"\bOBJ_(?:BUTTON|EDIT)\b", "按钮或输入框", code),
            (OLD, "旧版功能", source),
        ):
            hit = re.search(pattern, text)
            if hit:
                errors.append(f"{name} 仍含{why} {hit[0]}")

    main = sources[MAIN]
    includes = re.findall(r'^\s*#\s*include\s*([^\n]+)', "\n".join(sources.values()), re.M)
    paths = [name.strip().strip('"<>').replace("\\", "/") for name in includes]
    if sorted(paths) != sorted(HEADERS):
        errors.append("仅应引用 " + "、".join(HEADERS) + "，实际引用 " + "、".join(paths))
    if re.findall(r'^\s*#property\s+version\s+"([^"]+)"', main, re.M) != ["2.11"]:
        errors.append("主程序版本应为 2.11")

    # 面板左侧是标题和四个行名，右侧是日期币种和四个对应值。
    calls = re.findall(
        r'\b\w+\s*\(\s*"([^"]+)"\s*,\s*(\d+)\s*,\s*(true|false)\s*,\s*([^,]+),',
        main)
    left = [(int(y), arg.strip()) for key, y, side, arg in calls
            if side == "false" and key != "title"]
    right = [(int(y), arg.strip().split(".")[-1]) for key, y, side, arg in calls
             if side == "true" and key != "context"]
    if [text for _, text in sorted(left)] != [f'"{label}"' for label in ROWS]:
        errors.append("统计行应仅包含以下四项并按顺序排列 " + "、".join(ROWS))
    values = ["net", "exits", "score", "floating"]
    if len(right) != 4 or sorted(right) != list(zip(sorted(y for y, _ in left), values)):
        errors.append("四项统计值与行名未一一对应")
    code = re.sub(STRINGS, '""', main)
    for fn in ("OnInit", "OnTimer", "XSRead", "OnChartEvent", "XCRefresh"):
        if not re.search(rf"\b{fn}\s*\(", code):
            errors.append(f"主程序缺少 {fn}")
    init = function_body(code, "OnInit")
    for fn in ("XSChecks", "XUDragChecks", "XCChecks"):
        if not re.search(rf"\b{fn}\s*\(\s*\)", init):
            errors.append(f"启动时缺少 {fn} 自检")
    if not function_body(code, "XUDragChecks").strip():
        errors.append("主程序未定义 XUDragChecks 拖动自检")
    clock = re.sub(STRINGS, '""', sources["Clock.mqh"])
    for fn in ("XCChecks", "XCRefresh"):
        if not function_body(clock, fn).strip():
            errors.append(f"时钟模块缺少 {fn}")
    if not re.search(r"\binput\b", clock):
        errors.append("时钟模块缺少输入参数")
    if not re.search(r"\bTimeGMT\s*\(\s*\)", clock):
        errors.append("北京时间应取自 TimeGMT()")
    display = sources["Clock.mqh"]
    if "北京收盘" in display:
        errors.append("仍含旧行名「北京收盘」")
    names = re.findall(r'"(北京时间|收盘时间)\s*"', display)
    if names != ["北京时间", "收盘时间"] or len(re.findall(r"\bOBJPROP_TEXT\b", clock)) != 2:
        errors.append("时钟仅显示两行，依次为「北京时间」和「收盘时间」")
    if sorted(re.findall(r"\binput\s+(\w+)\s+\w+", clock)) != ["bool", "color", "int"]:
        errors.append("时钟应只设显示开关、字号和颜色三项参数")
    for prop in ("CHARTEVENT_MOUSE_MOVE", "CHART_EVENT_MOUSE_MOVE", "CHART_MOUSE_SCROLL"):
        if not re.search(rf"\b{prop}\b", code):
            errors.append(f"主程序缺少 {prop}")
    return errors


if __name__ == "__main__":
    if len(sys.argv) > 2 or sys.argv[1:] in (["-h"], ["--help"]):
        print(__doc__)
        sys.exit(2 if len(sys.argv) > 2 else 0)
    root = Path(sys.argv[1]) if len(sys.argv) == 2 else Path(__file__).resolve().parents[1]
    problems = check(root)
    if problems:
        for problem in problems:
            print(f"未通过：{problem}")
        sys.exit(1)
    print("静态检查通过。版本 2.11、四项统计、模块引用、拖动和两行时钟、只读约束符合要求。")
