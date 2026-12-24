"""用 C++17 离线运行 MQL5 的兼容子集。只适配语法和基础类型，终端由各测试隔离。"""

import os
import re
import shutil
import subprocess
import unittest
from datetime import datetime, timezone
from pathlib import Path


def compile_cpp(source: str, exe: Path) -> None:
    """产物写在调用方的临时目录中。只用现有编译器，不联网、不安装依赖。"""
    env = os.environ.copy()
    local = Path(__file__).resolve().parents[1] / "dist" / "stats-compiler"
    compiler = shutil.which("g++") or shutil.which("clang++")
    if compiler:
        cmd = [compiler]
    elif shutil.which("zig"):
        cmd = ["zig", "c++"]
    elif (local / "ziglang" / "zig.exe").is_file():
        cmd = [str(local / "ziglang" / "zig.exe"), "c++"]
        env["ZIG_GLOBAL_CACHE_DIR"] = str(local / "cache")
        env["ZIG_LOCAL_CACHE_DIR"] = str(local / "local")
    else:
        raise unittest.SkipTest("未找到 C++17 编译器，跳过跨语言离线验证")
    src = exe.with_suffix(".cpp")
    src.write_text(source, encoding="utf-8")
    result = subprocess.run(
        [*cmd, "-std=c++17", "-O0", str(src), "-o", str(exe)], env=env,
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=180,
    )
    if result.returncode:
        raise AssertionError(result.stdout + result.stderr)


def _date(match: re.Match) -> str:
    text = match[1].replace(".", "-")
    seconds = int(datetime.fromisoformat(text).replace(tzinfo=timezone.utc).timestamp())
    return f"datetime({seconds})"


def _color(match: re.Match) -> str:
    r, g, b = map(int, match[1].split(","))
    return str(r | g << 8 | b << 16)


def _arrays(match: re.Match) -> str:
    names = re.sub(r"\s*\[\s*\]", "", match[2])
    return f"std::vector<{match[1]}> {names};"


def mql_to_cpp(source: str, *, strings: bool = False) -> str:
    """保留原业务逻辑和定长数组。可选地把字符串字面量改成 std::string。

    >>> mql_to_cpp('long a[],b[]; string s="long"; // long', strings=True)
    'std::vector<int64_t> a,b; string s="long"s; // long'
    >>> mql_to_cpp('int size(const long &a[]){return ArraySize(a);}')
    'int size(const std::vector<int64_t> &a){return ArraySize(a);}'
    >>> mql_to_cpp('double sample[2]; string caption="double x[];";')
    'double sample[2]; string caption="double x[];";'
    """
    parts = re.split(r'(#\s*include\s+"[^"]+"|//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*")', source)
    for i, part in enumerate(parts):
        if i % 2:
            if strings and part.startswith('"'):
                parts[i] += "s"
            continue
        part = re.sub(r"\blong\b", "int64_t", part)
        part = re.sub(r"\b(\w+)\s+&\s*(\w+)\s*\[\s*\]", r"std::vector<\1> &\2", part)
        part = re.sub(r"\b(\w+)\s+((?:\w+\s*\[\s*\]\s*,\s*)*\w+\s*\[\s*\])\s*;", _arrays, part)
        part = re.sub(r"\bD'([0-9. :]+)'", _date, part)
        parts[i] = re.sub(r"\bC'([0-9, ]+)'", _color, part)
    return "".join(parts)


MQL_BASE = r"""
#include <algorithm>
#include <cassert>
#include <cmath>
#include <codecvt>
#include <locale>
#include <cstdint>
#include <cstdio>
#include <iterator>
#include <string>
#include <vector>
using std::string;
using namespace std::string_literals;
// MQL 的字符串索引按 UTF-16 码元计数，不能用 UTF-8 字节数截断中文。
std::wstring_convert<std::codecvt_utf8_utf16<char16_t>,char16_t> simCodec;
int StringLen(const string &s){return int(simCodec.from_bytes(s).size());}
using datetime = int64_t;
using color = int;
using uint = unsigned int;
using ushort = unsigned short;
using uchar = unsigned char;
using ulong = uint64_t;
#define ZeroMemory(x) ((x) = {})
#define MathAbs std::abs
#define MathFloor std::floor
#define MathCeil std::ceil
#define MathRound std::round
#define MathPow std::pow
#define MathIsValidNumber std::isfinite
template<class T, class U> auto MathMin(T a,U b){return a<b?a:b;}
template<class T, class U> auto MathMax(T a,U b){return a>b?a:b;}
int _LastError = 0;
void ResetLastError(){_LastError=0;}
int GetLastError(){return _LastError;}
template<class A> int ArraySize(const A &v){return static_cast<int>(std::size(v));}
template<class A> int ArrayResize(A &v,int n,int reserve=0){
   if(n<0) return -1;
   if(n>v.capacity()) v.reserve(n+reserve);
   v.resize(n);
   return n;
}
template<class A> void ArrayFree(A &v){A().swap(v);}
template<class A> bool ArraySwap(A &a,A &b){a.swap(b);return true;}
template<class A,class T> int ArrayInitialize(A &v,T value){
   std::fill(std::begin(v),std::end(v),value);
   return ArraySize(v);
}
"""
