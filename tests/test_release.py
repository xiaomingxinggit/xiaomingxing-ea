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

    def test_rejects_missing_stats_refresh(self):
        self.replace(MAIN, "panel.Refresh();", "")
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_swapped_stats_values(self):
        self.replace("Panel.mqh", "v.exits,", "v.score,")
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_extra_clock_line(self):
        self.replace("Clock.mqh", "string box=", 'ObjectSetString(0,"extra",OBJPROP_TEXT,"extra");\n   string box=')
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_missing_or_external_headers(self):
        self.replace("PanelModel.mqh", '"Stats.mqh"', '<Stats.mqh>')
        with self.assertRaises(ValueError):
            release.check(self.root)
        self.replace("PanelModel.mqh", '<Stats.mqh>', '"..\\Stats.mqh"')
        with self.assertRaises(ValueError):
            release.check(self.root)
        self.replace("PanelModel.mqh", '"..\\Stats.mqh"', '"Stats.mqh"')
        (self.src / "Stats.mqh").unlink()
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

    def test_rejects_changed_refresh_and_startup(self):
        self.replace(MAIN, "EventSetTimer(1)", "EventSetTimer(30)")
        with self.assertRaises(ValueError):
            release.check(self.root)
        self.replace(MAIN, "EventSetTimer(30)", "EventSetTimer(1)")
        self.replace(MAIN, "CheckDragging()", "true")
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_disabled_clock(self):
        self.replace("Clock.mqh", "InpShowClock=true", "InpShowClock=false")
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_scroll_restore_regression(self):
        self.replace("Panel.mqh", "CHART_MOUSE_SCROLL,true", "CHART_MOUSE_SCROLL,false")
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_missing_mouse_dispatch(self):
        self.replace(MAIN, "panel.MouseMove(", "Print(")
        with self.assertRaises(ValueError):
            release.check(self.root)

    def test_rejects_missing_mouse_release(self):
        self.replace("Panel.mqh", "if(was_active) StopDragging();", "")
        with self.assertRaises(ValueError):
            release.check(self.root)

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
