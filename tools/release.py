"""检查交易助手 的源码和依赖，或打包已编译的 EX5。"""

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
    "Stats.mqh", "Trading.mqh", "Indicators.mqh", "PanelModel.mqh", "ChartObjects.mqh",
    "Clock.mqh", "Practice.mqh", "Session.mqh", "Controls.mqh", "Overview.mqh",
    "OrderPad.mqh", "Planner.mqh", "Preferences.mqh", "Actions.mqh", "Panel.mqh",
    "SelfChecks.mqh",
)
SOURCES = (MAIN, *HEADERS)
STRING = r'"(?:\\.|[^"\\])*"'
FORBIDDEN = re.compile(
    r"\b(?:OrderSendAsync|CTrade|WebRequest|SocketCreate|SendMail|SendNotification|"
    r"Position(?:Open|Modify|Close\w*)|Order(?:Open|Modify|Delete)|"
    r"Buy(?:Limit|Stop|StopLimit)?|Sell(?:Limit|Stop|StopLimit)?)\b|#\s*import\b"
)
GATEWAY = re.compile(r"\b(?:OrderSend|OrderCheck|TRADE_ACTION_\w+)\b")
REQUESTS = ("TxSend", "TxCancel", "TxClose", "TxBreakEven")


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
        data = local_file(src / name).read_bytes()
        if not data.startswith(b"\xef\xbb\xbf"):
            raise ValueError(f"{name} 必须为带 BOM 的 UTF-8 文件")
        raw = data.decode("utf-8-sig")
        text = re.sub(f"({STRING})|//[^\n]*|/\\*.*?\\*/",
                      lambda m: m[1] or " ", raw, flags=re.S)
        sources[name] = text
        code = re.sub(STRING, '""', text)
        if hit := FORBIDDEN.search(code):
            raise ValueError(f"{name} 含禁止的接口或控件：{hit[0]}")
        if name != "Trading.mqh" and (hit := GATEWAY.search(code)):
            raise ValueError(f"{name} 不应直接发起交易请求：{hit[0]}")
        for ref in re.findall(r"^\s*#\s*include\b(.*)$", text, re.M):
            if ref.strip() not in allowed:
                raise ValueError(f"{name} 引入清单以外的文件：{ref.strip()}")
            pending.append(allowed[ref.strip()])
    missing = set(SOURCES) - sources.keys()
    if missing:
        raise ValueError("入口未引用：" + "、".join(sorted(missing)))
    return sources


def require(code: dict[str, str], file: str, *items: str) -> None:
    compact = re.sub(r"\s+", "", code[file])
    for item in items:
        if re.sub(r"\s+", "", item) not in compact:
            raise ValueError(f"{file} 缺少必要入口或显示内容：{item}")


def check_events(code: dict[str, str]) -> None:
    """对无宏生成代码的本项目，遍历函数调用，防止定时器或成交回调触达交易网关。"""
    graph: dict[str, set[str]] = {}
    functions = re.compile(r"^\s*\w+\s+(\w+)\s*\([^;{}]*\)\s*(?:const\s*)?\{", re.M)
    for name, text in code.items():
        for match in functions.finditer(text):
            func = match[1]
            if func in {"if", "for", "while", "switch"}:
                continue
            depth = 1
            for end in range(match.end(), len(text)):
                depth += (text[end] == "{") - (text[end] == "}")
                if depth == 0:
                    break
            if depth:
                raise ValueError(f"{name} 函数未闭合：{func}")
            calls = set(re.findall(r"\b(\w+)\s*\(", text[match.end():end]))
            graph.setdefault(func, set()).update(calls)
            if "OrderSend" in calls and (func != "TxSubmit" or name != "Trading.mqh"):
                raise ValueError("发送请求必须经交易网关预检")
            if calls.intersection(REQUESTS) and (func != "ExecuteAction" or name != "Actions.mqh"):
                raise ValueError(f"{name} 的 {func} 绕过按钮控制")

    def reachable(start: str) -> set[str]:
        seen = set()
        pending = [start]
        while pending:
            node = pending.pop()
            if node not in seen:
                seen.add(node)
                pending.extend(graph.get(node, ()))
        return seen

    for event in ("OnInit", "OnTimer", "OnTick", "OnDeinit", "OnTradeTransaction", "OnChartEvent"):
        if event not in graph:
            raise ValueError(f"缺少事件入口：{event}")
        calls = reachable(event)
        if event == "OnChartEvent":
            needed = {"UiEvent", "UiMouse", "DeskClick", "UiRequest", "ExecuteAction",
                      *REQUESTS, "TxSubmit", "OrderCheck", "OrderSend"}
            if missing := needed - calls:
                raise ValueError("图表交互未接通：" + "、".join(sorted(missing)))
        elif calls.intersection({"OrderSend", "ExecuteAction", "UiRequest", "DeskClick", "UiMouse"}):
            raise ValueError(f"{event} 不得触发交易")
    require(code, MAIN, "if(!AssistantChecks())", "UiOpen(TimeGMT())", "EventSetTimer(1)",
            "UiHeartbeat(TimeGMT())", "EventKillTimer()", "UiClose(reason)")
    require(code, "SelfChecks.mqh", "!TxSelfCheck()", "!StSelfCheck()", "!IndSelfCheck()",
            "!UiCheckForms()", "!CheckClock()")
    require(code, "Panel.mqh", "id==CHARTEVENT_MOUSE_MOVE", "CHART_MOUSE_SCROLL,uiScroll",
            "ChartSetSymbolPeriod(0,_Symbol,tf)", "UiHeader()", "UiOverview()", "UiTradePage()",
            "UiIndicatorPage()", "UiQuickPage()")
    require(code, "Session.mqh", "uiStats.Refresh(", "TxRead(", "practice.Read(")
    require(code, "Overview.mqh", "BeijingTimeText(desk.utc)", "uiStats.view.equity", "uiStats.view.balance",
            "uiStats.view.floating", "uiStats.view.net")
    require(code, "Actions.mqh", "uiAct.quote.symbol!=_Symbol", "cfg.practice!=uiAct.quote.simulation",
            "practice.Execute(", "uiAct.job=JOB_NONE")
    require(code, "Trading.mqh", "request.symbol!=_Symbol", "TxIdentity(", "TxFresh(")


def check(root: Path) -> str:
    """返回唯一的主程序版本。检查源码无需 MetaEditor 或账户。"""
    sources = read_sources(root.resolve() / "src")
    versions = re.findall(r"^\s*#\s*property\s+version\b(.*)$", sources[MAIN], re.M)
    if len(versions) != 1 or not re.fullmatch(r'"\d+\.\d{2}"', versions[0].strip()):
        raise ValueError("主程序需要唯一的 #property version，格式如 2.11")
    code = {name: re.sub(STRING, '""', text) for name, text in sources.items()}
    require(sources, "Panel.mqh", '"统计","交易","指标","快捷平仓"')
    require(sources, "OrderPad.mqh", '"市价单","限价单","盈亏比","持仓","挂单"', "一键推保本")
    require(sources, "Clock.mqh", "收盘时间")
    require(sources, "Overview.mqh", "北京时间")
    if "北京时间" in sources["Clock.mqh"]:
        raise ValueError("北京时间应在统计页显示")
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
