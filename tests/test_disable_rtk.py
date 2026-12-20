#!/usr/bin/env python3
"""Test script tắt RTK: gỡ plugin OpenCode và hook Claude, giữ hook khác."""
from __future__ import annotations

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "disable-rtk.sh"


class DisableRtkTests(unittest.TestCase):
    def test_disables_plugin_and_claude_hook_only(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            plugins = home / ".config" / "opencode" / "plugins"
            plugins.mkdir(parents=True)
            plugin = plugins / "rtk.ts"
            plugin.write_text("// fake rtk plugin\n", encoding="utf-8")
            claude = home / ".claude"
            claude.mkdir()
            settings = claude / "settings.json"
            settings.write_text(
                json.dumps(
                    {
                        "hooks": {
                            "PreToolUse": [
                                {
                                    "matcher": "Bash",
                                    "hooks": [{"type": "command", "command": "rtk hook claude"}],
                                },
                                {
                                    "matcher": "Bash",
                                    "hooks": [{"type": "command", "command": "keep-me"}],
                                },
                            ]
                        }
                    }
                ),
                encoding="utf-8",
            )
            env = os.environ.copy()
            env["HOME"] = tmp

            result = subprocess.run(
                ["bash", str(SCRIPT)],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertFalse(plugin.exists())
            backups = list((home / ".config" / "opencode" / "plugins-disabled").glob("rtk.ts.*"))
            self.assertEqual(len(backups), 1, backups)
            self.assertEqual(backups[0].read_text(encoding="utf-8"), "// fake rtk plugin\n")

            data = json.loads(settings.read_text(encoding="utf-8"))
            entries = data["hooks"]["PreToolUse"]
            self.assertEqual(len(entries), 1)
            self.assertEqual(entries[0]["hooks"][0]["command"], "keep-me")
            self.assertTrue(list(claude.glob("settings.json.bak-*")))

            # Chạy lại vô hại, không tạo thêm backup hay file rác.
            second = subprocess.run(
                ["bash", str(SCRIPT)],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertEqual(second.returncode, 0, second.stdout + second.stderr)
            self.assertEqual(len(list((home / ".config" / "opencode" / "plugins-disabled").glob("rtk.ts.*"))), 1)

    def test_fresh_home_has_no_side_effects(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            env = os.environ.copy()
            env["HOME"] = tmp
            result = subprocess.run(
                ["bash", str(SCRIPT)],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertFalse((Path(tmp) / ".config" / "opencode" / "plugins-disabled").exists())

    def test_setup_and_finish_call_disable_script(self) -> None:
        setup = (ROOT / "scripts" / "setup-opencode.sh").read_text(encoding="utf-8")
        finish = (ROOT / "scripts" / "finish.sh").read_text(encoding="utf-8")
        self.assertIn("disable-rtk.sh", setup)
        self.assertIn("disable-rtk.sh", finish)
        self.assertTrue(os.access(SCRIPT, os.X_OK), "disable-rtk.sh phải executable")


if __name__ == "__main__":
    unittest.main()
