"""Windows 专用的原生启动回归。显式运行，永不使用用户终端数据目录。"""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parents[1]
CONFIG = """[Common]
ProxyEnable=1
ProxyType=0
ProxyAddress=127.0.0.1:1
KeepPrivate=0
NewsEnable=0
CertInstall=0
[Experts]
Enabled=0
AllowLiveTrading=0
AllowDllImport=0
[StartUp]
Symbol=EURUSD
Period=H1
Expert=NativeStartup
"""


def run_hidden(args, cwd):
    info = subprocess.STARTUPINFO()
    info.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    info.wShowWindow = subprocess.SW_HIDE
    return subprocess.run(args, cwd=cwd, startupinfo=info, timeout=60, check=False)


def check(home: Path, box: Path):
    experts = box / "MQL5" / "Experts"
    files = box / "MQL5" / "Files"
    experts.mkdir(parents=True)
    files.mkdir()
    # 只复制标准安装文件。禁止复制 Config 整目录、用户模板和经纪商数据库。
    for relative in ("terminal64.exe", "Config/terminal.lic",
                     "Bases/Default/Symbols/selected-0.dat", "Bases/Default/Symbols/symbols-0.dat"):
        target = box / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(home / relative, target)
    history = Path("Bases/Default/History/EURUSD")
    for path in (home / history).glob("*.hcc"):
        (box / history).mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, box / history / path.name)
    (files / "isolated.test").write_text(str(box), encoding="utf-16")
    ini = box / "check.ini"
    ini.write_text(CONFIG, encoding="utf-16")
    for path in (ROOT / "src").glob("*.mqh"):
        shutil.copyfile(path, experts / path.name)
    entry = "肖鸣兴-MT5.mq5"
    shutil.copyfile(ROOT / "src" / entry, experts / entry)
    probe = experts / "NativeStartup.mq5"
    shutil.copyfile(ROOT / "tests" / probe.name, probe)
    log = box / "compile.log"
    run_hidden([home / "MetaEditor64.exe", f"/compile:{probe}", f"/log:{log}"], box)
    output = log.read_text(encoding="utf-16")
    if not probe.with_suffix(".ex5").is_file() or not re.search(
            r"(?<!\d)0 (?:errors?|个错误), 0 (?:warnings?|个警告)", output):
        raise RuntimeError(output)
    print(output.strip().splitlines()[-1], flush=True)
    result = run_hidden([box / "terminal64.exe", "/portable", "/skipupdate", f"/config:{ini}"], box)
    report = files / "XmxProbe.log"
    lines = report.read_text(encoding="utf-16").splitlines() if report.is_file() else []
    print("\n".join(lines), flush=True)
    if result.returncode or not lines or lines[-1] != "PASS ALL":
        raise RuntimeError(f"原生启动验证失败，隔离终端退出码 {result.returncode}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mt5", type=Path, help="标准 MT5 安装目录，默认使用 Program Files")
    args = parser.parse_args()
    if os.name != "nt":
        parser.error("需要 Windows 和已安装的 MetaTrader 5")
    home = args.mt5 or Path(os.environ["ProgramFiles"]) / "MetaTrader 5"
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    if dist.resolve() != dist:
        raise RuntimeError("原生测试只能写入本仓库的 dist")
    with TemporaryDirectory(dir=dist, prefix="mt5-check-") as tmp:
        box = Path(tmp).resolve()
        if box.parent != dist or not box.name.startswith("mt5-check-"):
            raise RuntimeError("隔离终端路径异常")
        check(home.resolve(), box)


if __name__ == "__main__":
    main()
