"""在临时目录中破坏真实源码副本，验证发布检查能拦住退化。"""

import os
import shutil
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from tools import release

ROOT = Path(__file__).resolve().parents[1]
MAIN = "肖鸣兴-MT5.mq5"


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.assertTrue((ROOT / "src" / MAIN).is_file(), "缺少独立的 src 源码目录")
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.src = self.root / "src"
        self.src.mkdir()
        for path in (ROOT / "src").glob("*.mq?"):
            shutil.copyfile(path, self.src / path.name)
        shutil.copyfile(ROOT / "README.md", self.root / "README.md")
        self.binary = self.src / "肖鸣兴-MT5.ex5"

    def replace(self, filename, before, after):
        path = self.src / filename
        source = path.read_text(encoding="utf-8-sig")
        self.assertIn(before, source)
        path.write_text(source.replace(before, after, 1), encoding="utf-8-sig")

    def test_can_check_without_metaeditor_or_binary(self):
        self.assertRegex(release.check(self.root), r"^\d+\.\d{2}$")

    def test_rejects_broken_event_entry(self):
        self.replace(MAIN, "OnChartEvent(", "DisabledEvent(")
        with self.assertRaises(ValueError):
            release.check(self.root)

    def invalid(self, file, before, after):
        self.replace(file, before, after)
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_missing_stats_refresh(self):
        self.invalid("Session.mqh", "uiStats.Refresh(", "UiMissing(")

    def test_rejects_missing_stats_fields(self):
        self.invalid("Overview.mqh", "uiStats.view.equity", "uiStats.view.balance")

    def test_beijing_time_belongs_to_statistics_only(self):
        panel = (self.src / "Overview.mqh").read_text(encoding="utf-8-sig")
        clock = (self.src / "Clock.mqh").read_text(encoding="utf-8-sig")
        self.assertIn("北京时间", panel)
        self.assertNotIn("北京时间", clock)
        self.assertIn("收盘时间", clock)
        self.invalid("Overview.mqh", "BeijingTimeText(desk.utc)", "UnusedTime(desk.utc)")

    def test_rejects_missing_utc_sample(self):
        self.invalid(MAIN, "TimeGMT()", "0")

    def test_rejects_missing_or_external_headers(self):
        self.replace("Session.mqh", '"Stats.mqh"', '<Stats.mqh>')
        with self.assertRaises(ValueError):
            release.check(self.root)
        self.replace("Session.mqh", '<Stats.mqh>', '"..\\Stats.mqh"')
        with self.assertRaises(ValueError):
            release.check(self.root)
        self.replace("Session.mqh", '"..\\Stats.mqh"', '"Stats.mqh"')
        (self.src / "Stats.mqh").unlink()
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_non_bom_sources(self):
        path = self.src / "Clock.mqh"
        path.write_text(path.read_text(encoding="utf-8-sig"), encoding="utf-8")
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_trading_in_nested_header_blocks_packaging(self):
        with (self.src / "Stats.mqh").open("a", encoding="utf-8") as header:
            header.write('\n// OrderSend()\nstring note = "OrderSendAsync()";\n')
        release.check(self.root)
        with (self.src / "Stats.mqh").open("a", encoding="utf-8") as header:
            header.write("\nvoid Trade() { OrderSendAsync(request, result); }\n")
        self.binary.write_bytes(b"EX5")
        with self.assertRaisesRegex(ValueError, "OrderSendAsync"):
            release.package(self.root)
        self.assertFalse(list(self.root.rglob("*.zip")))

    def test_order_send_restricted_to_gateway(self):
        self.invalid("Actions.mqh", "TxSend(", "OrderSend(")

    def test_rejects_automated_orders(self):
        self.invalid(MAIN, "OnTimer()\n{", "OnTimer()\n{\n   ExecuteAction();")

    def test_rejects_programmatic_button_dispatch(self):
        self.invalid(MAIN, "OnTimer()\n{", 'OnTimer()\n{\n   DeskClick("buy");')

    def test_rejects_async_or_external_execution(self):
        self.invalid("Trading.mqh", "OrderSend(", "OrderSendAsync(")

    def test_rejects_disabled_trade_api(self):
        self.invalid("Actions.mqh", "TxBreakEven(", "Unused(")

    def test_rejects_symbol_substitution(self):
        self.invalid("Panel.mqh", "ChartSetSymbolPeriod(0,_Symbol,", 'ChartSetSymbolPeriod(0,"XAUUSD",')

    def test_rejects_deleted_quick_close(self):
        self.invalid("Panel.mqh", "快捷平仓", "操作")

    def test_rejects_changed_refresh_and_startup(self):
        self.invalid(MAIN, "EventSetTimer(1)", "EventSetTimer(30)")
        self.replace(MAIN, "EventSetTimer(30)", "EventSetTimer(1)")
        self.invalid("SelfChecks.mqh", "TxSelfCheck()", "true")

    def test_rejects_scroll_restore_regression(self):
        self.invalid("Panel.mqh", "CHART_MOUSE_SCROLL,uiScroll", "CHART_MOUSE_SCROLL,false")

    def test_rejects_missing_mouse_dispatch(self):
        self.invalid("Panel.mqh", "CHARTEVENT_MOUSE_MOVE", "CHARTEVENT_CLICK")

    def test_rejects_duplicate_version(self):
        with (self.src / MAIN).open("a", encoding="utf-8") as main:
            main.write('\n#property version "2.12"\n')
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_missing_empty_and_stale_binary(self):
        with self.assertRaises(ValueError):
            release.package(self.root)
        self.binary.touch()
        with self.assertRaises(ValueError):
            release.package(self.root)
        self.binary.write_bytes(b"EX5")
        earlier = (self.src / MAIN).stat().st_mtime - 60
        os.utime(self.binary, (earlier, earlier))
        with self.assertRaisesRegex(ValueError, "EX5 早于"):
            release.package(self.root)
        self.assertFalse(list(self.root.rglob("*.zip")))

    def test_package_uses_source_version_and_never_overwrites(self):
        version = release.check(self.root)
        self.replace(MAIN, f'"{version}"', '"9.99"')
        (self.src / "compile.log").write_text("exclude me")
        self.binary.write_bytes(b"EX5")
        dest = release.package(self.root)
        self.assertEqual(dest, self.root / "dist" / "肖鸣兴-MT5-9.99.zip")
        with ZipFile(dest) as archive:
            self.assertIsNone(archive.testzip())
            expected = {"README.md", self.binary.name, f"src/{MAIN}"}
            expected.update(f"src/{p.name}" for p in self.src.glob("*.mqh"))
            self.assertCountEqual(archive.namelist(), expected)
            for name in expected:
                path = self.binary if name == self.binary.name else self.root / name
                self.assertEqual(archive.read(name), path.read_bytes())
        original = dest.read_bytes()
        with self.assertRaises(FileExistsError):
            release.package(self.root)
        self.assertEqual(dest.read_bytes(), original)
