"""检查只读 EA 的源码和依赖，或打包已编译的 EX5。"""

import argparse
import re
from io import BytesIO
from pathlib import Path
from zipfile import ZIP_DEFLATED, BadZipFile, ZipFile

ROOT = Path(__file__).resolve().parents[1]
NAME = "肖鸣兴-MT5"
MAIN = f"{NAME}.mq5"
BINARY = f"{NAME}.ex5"
HEADERS = (
    "Stats.mqh", "PanelModel.mqh", "ChartObjects.mqh",
    "Panel.mqh", "Clock.mqh", "SelfChecks.mqh",
)
SOURCES = (MAIN, *HEADERS)
STRING = r'"(?:\\.|[^"\\])*"'
FORBIDDEN = re.compile(
    r"\b(?:OrderSend(?:Async)?|CTrade|MqlTradeRequest|MqlTradeResult|"
    r"TRADE_ACTION_\w+|Position(?:Open|Modify|Close\w*)|Order(?:Open|Modify|Delete)|"
    r"Buy(?:Limit|Stop|StopLimit)?|Sell(?:Limit|Stop|StopLimit)?|"
    r"OBJ_BUTTON|OBJ_EDIT|OrderCalcProfit)\b|#\s*import\b"
)


def local_file(path: Path) -> Path:
    if not path.is_file() or path.resolve() != path:
        raise ValueError(f"缺少文件或路径被重定向：{path}")
    return path


def read_sources(src: Path) -> dict[str, str]:
    """从入口遍历实际引用，只接受清单中的同目录头文件。"""
    sources = {}
    pending = [MAIN]
    allowed = {f'"{header}"': header for header in HEADERS}
    while pending:
        name = pending.pop()
        if name in sources:
            continue
        raw = local_file(src / name).read_text(encoding="utf-8-sig")
        text = re.sub(f"({STRING})|//[^\n]*|/\\*.*?\\*/",
                      lambda m: m[1] or " ", raw, flags=re.S)
        sources[name] = text
        code = re.sub(STRING, '""', text)
        if hit := FORBIDDEN.search(code):
            raise ValueError(f"{name} 含禁止的接口或控件：{hit[0]}")
        for ref in re.findall(r"^\s*#\s*include\b(.*)$", text, re.M):
            if ref.strip() not in allowed:
                raise ValueError(f"{name} 引入清单以外的文件：{ref.strip()}")
            pending.append(allowed[ref.strip()])
    missing = set(SOURCES) - sources.keys()
    if missing:
        raise ValueError("入口未引用：" + "、".join(sorted(missing)))
    return sources


def check_panel(panel: str) -> None:
    rows = [("今日盈亏", "net"), ("平仓笔数", "exits"),
            ("盈利 / 亏损", "score"), ("当前浮盈亏", "floating")]
    calls = re.findall(
        r'\bLabel\(\s*"([^"]+)"\s*,\s*(\d+)\s*,\s*(true|false)\s*,\s*([^,]+),',
        panel,
    )
    left = sorted((int(y), arg.strip()) for key, y, side, arg in calls
                  if side == "false" and key != "title")
    right = sorted((int(y), arg.strip().split(".")[-1]) for key, y, side, arg in calls
                   if side == "true" and key != "context")
    if ([label for _, label in left] != [f'"{label}"' for label, _ in rows]
            or [key for _, key in right] != [key for _, key in rows]
            or [y for y, _ in left] != [y for y, _ in right]):
        raise ValueError("四项统计的行名、顺序或数值对应关系错误")


def check_clock(clock: str, code: dict[str, str]) -> None:
    labels = re.findall(r'"(北京时间|收盘时间)\s*"', clock)
    if labels != ["北京时间", "收盘时间"] or code["Clock.mqh"].count("OBJPROP_TEXT") != 2:
        raise ValueError("时钟应依次显示北京时间和收盘时间")
    inputs = re.findall(r"\binput\s+(?!group\b)([^;]+);", "\n".join(code.values()))
    if [re.sub(r"\s+", "", value) for value in inputs] != [
        "boolInpShowClock=true", "intInpClockFontSize=12", "colorInpClockColor=C'52,209,211'"
    ]:
        raise ValueError("时钟的开关、字号、颜色或默认值不符合要求")


def check_events(code: dict[str, str]) -> None:
    entry = code[MAIN]
    init = re.search(r"\bOnInit\s*\(\s*\)\s*\{(.*?)\breturn\s+INIT_SUCCEEDED", entry, re.S)
    if not init or not re.search(r"\bEventSetTimer\s*\(\s*1\s*\)", init[1]):
        raise ValueError("初始化必须开启 1 秒定时器")
    for name in ("CheckStats", "CheckDragging", "CheckClock"):
        if (not re.search(rf"!\s*{name}\s*\(\s*\)", init[1])
                or not re.search(rf"\bbool\s+{name}\s*\(\s*\)\s*\{{", code["SelfChecks.mqh"])):
            raise ValueError(f"缺少启动自检：{name}")
    refresh = re.search(r"\bRefreshChart\s*\(\s*\)\s*\{([^{}]*)\}", entry)
    if (not re.search(r"\bOnTimer\s*\(\s*\)\s*\{\s*RefreshChart\s*\(", entry)
            or not refresh or not re.search(r"\bpanel\.Refresh\s*\(", refresh[1])
            or not re.search(r"\bRefreshClock\s*\(", refresh[1])
            or not re.search(r"\bTimeGMT\s*\(", code["Clock.mqh"])
            or not re.search(r"\bReadStats\s*\(", code["Panel.mqh"])):
        raise ValueError("缺少每秒刷新统计或北京时间的调用")
    panel = code["Panel.mqh"]
    if (not re.search(r"\bOnChartEvent\s*\(", entry)
            or not re.search(r"CHARTEVENT_MOUSE_MOVE\s*\)\s*panel\.MouseMove\s*\(", entry)
            or "CHART_EVENT_MOUSE_MOVE" not in panel):
        raise ValueError("缺少图表鼠标事件或面板事件转发")
    if (not re.search(r"\bif\s*\(\s*was_active\s*\)\s*StopDragging\s*\(", panel)
            or not re.search(r"CHART_MOUSE_SCROLL\s*,\s*true\s*\)", panel)):
        raise ValueError("松开鼠标时应结束拖动并恢复图表滚动")


def check(root: Path) -> str:
    """返回唯一的主程序版本。检查源码无需 MetaEditor 或账户。"""
    sources = read_sources(root.resolve() / "src")
    versions = re.findall(r"^\s*#\s*property\s+version\b(.*)$", sources[MAIN], re.M)
    if len(versions) != 1 or not re.fullmatch(r'"\d+\.\d{2}"', versions[0].strip()):
        raise ValueError("主程序需要唯一的 #property version，格式如 2.11")
    code = {name: re.sub(STRING, '""', text) for name, text in sources.items()}
    check_panel(sources["Panel.mqh"])
    check_clock(sources["Clock.mqh"], code)
    check_events(code)
    return versions[0].strip()[1:-1]


def package(root: Path) -> Path:
    root = root.resolve()
    version = check(root)
    src = root / "src"
    binary = local_file(src / BINARY)
    info = binary.stat()
    if not info.st_size:
        raise ValueError("EX5 为空，请重新编译")
    files = {BINARY: binary, "README.md": local_file(root / "README.md")}
    for name in SOURCES:
        path = src / name
        if path.stat().st_mtime_ns > info.st_mtime_ns:
            raise ValueError(f"EX5 早于 {name}，请重新编译")
        files[f"src/{name}"] = path

    dest = root / "dist" / f"{NAME}-{version}.zip"
    dest.parent.mkdir(exist_ok=True)
    if dest.parent.resolve() != dest.parent:
        raise ValueError("dist 目录被重定向")
    # 包很小，先在内存中完成清单和 CRC 校验，避免校验失败留下同名文件。
    buffer = BytesIO()
    with ZipFile(buffer, "w", compression=ZIP_DEFLATED) as archive:
        for name, path in files.items():
            archive.write(path, arcname=name)
    with ZipFile(buffer) as archive:
        if archive.namelist() != list(files) or archive.testzip() is not None:
            raise BadZipFile("文件清单或 CRC 校验失败")
    with dest.open("xb") as output:
        output.write(buffer.getvalue())
    return dest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("check", "package"))
    args = parser.parse_args()
    try:
        if args.command == "check":
            print(f"{NAME} {check(ROOT)} 静态检查通过")
        else:
            print(f"已生成并校验 {package(ROOT)}")
    except FileExistsError as exc:
        raise SystemExit(f"文件已存在，未覆盖：{exc.filename}")
    except (OSError, ValueError, BadZipFile) as exc:
        raise SystemExit(f"发布检查失败：{exc}")


if __name__ == "__main__":
    main()
