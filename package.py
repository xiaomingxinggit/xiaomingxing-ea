"""从项目目录生成经过校验的本地安装包，不覆盖同名文件。"""

import re
from pathlib import Path
from zipfile import ZIP_DEFLATED, BadZipFile, ZipFile


ROOT = Path(__file__).resolve().parent
NAME = "肖鸣兴-MT5"
VERSION = "2.11"
EX5 = f"{NAME}.ex5"
MAIN = f"{NAME}.mq5"
SOURCES = (MAIN, "Stats.mqh", "Clock.mqh", "tests/stats_checks.mqh")
FILES = (EX5, "README.md", *SOURCES)


def package():
    for name in FILES:
        path = ROOT / name
        if not path.is_file() or path.resolve() != path:
            raise ValueError(f"缺少本地文件或路径被重定向，无法打包 {name}")

    source = (ROOT / MAIN).read_text(encoding="utf-8-sig")
    versions = re.findall(r'^[ \t]*#property[ \t]+version[ \t]+"([^"]+)"', source, re.M)
    if versions != [VERSION]:
        raise ValueError(f"主程序版本应为 {VERSION}，请核对 #property version")
    binary = (ROOT / EX5).stat()
    if not binary.st_size:
        raise ValueError("EX5 为空，请重新编译")
    for name in SOURCES:
        if (ROOT / name).stat().st_mtime_ns > binary.st_mtime_ns:
            raise ValueError(f"EX5 早于 {name}，请重新编译")

    dest = ROOT / f"{NAME}-{VERSION}.zip"
    with ZipFile(dest, "x", compression=ZIP_DEFLATED) as archive:
        for name in FILES:
            archive.write(ROOT / name, arcname=name)
    with ZipFile(dest, "r") as archive:
        if archive.namelist() != list(FILES) or archive.testzip() is not None:
            raise BadZipFile("文件清单或 CRC 校验失败")
    return dest.name


if __name__ == "__main__":
    try:
        print(f"已生成并校验 {package()}")
    except FileExistsError:
        raise SystemExit("同名安装包已存在，未覆盖")
    except (OSError, ValueError, BadZipFile) as exc:
        raise SystemExit(f"打包失败，{exc}")
