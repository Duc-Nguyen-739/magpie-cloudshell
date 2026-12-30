#!/usr/bin/env python3
"""Guard cài đặt 百轮守护 (magpie-turn-guard) v1.4.2 cho xingchi/omni/keyruo."""
from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"
SCRIPT = SCRIPTS / "setup-xingchi-turn-guard.sh"


class TurnGuardSetupTests(unittest.TestCase):
    def test_script_pins_v1_4_2_and_configures_live_options(self) -> None:
        self.assertTrue(SCRIPT.is_file())
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("/magpie-turn-guard#v1.4.2", text)
        self.assertIn('WANT_VERSION="1.4.2"', text)
        self.assertIn('"providers":["xingchi","omni","keyruo"]', text)
        self.assertIn('"hostPatterns":["xingchiapi.com"]', text)
        self.assertIn('"tokenProviders":[]', text)
        self.assertIn('"maxTurns":85', text)
        self.assertIn('"keepRecentTurns":30', text)
        self.assertIn('"handoffKeepTurns":12', text)
        self.assertIn('"mode":"checkpoint"', text)
        self.assertIn('"pirtenGuardEnabled":true', text)
        self.assertIn('"pirtenRedactionEnabled":true', text)
        self.assertIn('"pirtenOutputLimitEnabled":true', text)
        self.assertIn('"pirtenAutoEnabled":false', text)
        self.assertIn('"openMindsTokenBudget":260000', text)
        # Options cũ của bản 1.3.x không còn trong v1.4.2.
        self.assertNotIn("callProviders", text)
        self.assertNotIn("callFoldEnabled", text)
        # Hỗ trợ cả tên plugin mới và entry cũ trên máy đã cài trước.
        self.assertIn("magpie-turn-guard", text)
        self.assertIn("xingchi-turn-guard", text)
        self.assertIn("--check", text)

    def test_plugins_wire_turn_guard(self) -> None:
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        self.assertIn("setup-xingchi-turn-guard.sh", plugins)


if __name__ == "__main__":
    unittest.main(verbosity=2)
