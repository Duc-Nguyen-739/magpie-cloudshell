#!/usr/bin/env python3
"""Guard cài đặt nén hội thoại (group/compress + compaction buffer/keep)."""
from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"
SETTER = SCRIPTS / "set-opencode-compaction.py"
MODEL = "magpie/group/compress"


class CompactionSetterTests(unittest.TestCase):
    def run_setter(self, initial: str, *args: str):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / "opencode.json"
            cfg.write_text(initial, encoding="utf-8")
            proc = subprocess.run(
                [sys.executable, str(SETTER), str(cfg), MODEL, *args],
                capture_output=True,
                text=True,
                check=False,
            )
            return proc.returncode, proc.stdout.strip(), cfg.read_text(encoding="utf-8")

    def test_adds_model_and_compaction_defaults_when_missing(self) -> None:
        code, out, text = self.run_setter("{}\n")
        self.assertEqual(code, 0)
        self.assertEqual(out, "added")
        data = json.loads(text)
        self.assertEqual(data["agents"]["compaction"]["model"], MODEL)
        self.assertEqual(
            data["compaction"],
            {"auto": True, "background": True, "buffer": "25%", "keep": {"tokens": 30000}},
        )

    def test_present_after_first_run_and_keeps_extra_fields(self) -> None:
        initial = json.dumps(
            {
                "agents": {"title": {"model": "magpie/group/free"}},
                "compaction": {"keep": {"other": 1}, "auto": True, "background": True, "buffer": "25%"},
                "other": True,
            }
        )
        code, out, text = self.run_setter(initial)
        self.assertEqual((code, out), (0, "added"))
        data = json.loads(text)
        self.assertEqual(data["agents"]["title"]["model"], "magpie/group/free")
        self.assertEqual(data["compaction"]["keep"], {"other": 1, "tokens": 30000})
        self.assertTrue(data["other"])
        code, out, text = self.run_setter(text)
        self.assertEqual((code, out), (0, "present"))

    def test_different_model_is_preserved(self) -> None:
        initial = json.dumps({"agents": {"compaction": {"model": "magpie/group/free"}}})
        code, out, text = self.run_setter(initial)
        self.assertEqual(code, 0)
        self.assertEqual(out, "different:magpie/group/free")
        self.assertEqual(json.loads(text)["agents"]["compaction"]["model"], "magpie/group/free")
        self.assertNotIn("compaction", json.loads(text))

    def test_different_buffer_is_preserved(self) -> None:
        initial = json.dumps(
            {
                "agents": {"compaction": {"model": MODEL}},
                "compaction": {"auto": True, "background": True, "buffer": "15%", "keep": {"tokens": 30000}},
            }
        )
        code, out, text = self.run_setter(initial)
        self.assertEqual(code, 0)
        self.assertTrue(out.startswith("different:"), out)
        self.assertIn("buffer=15%", out)
        self.assertEqual(json.loads(text)["compaction"]["buffer"], "15%")

    def test_dry_run_does_not_write(self) -> None:
        code, out, text = self.run_setter("{}\n", "--dry-run")
        self.assertEqual((code, out), (0, "would-add"))
        self.assertEqual(text, "{}\n")

    def test_accepts_jsonc_comments_and_trailing_commas(self) -> None:
        initial = '{\n  // comment\n  "agents": { "title": { "model": "magpie/group/free" }, },\n}\n'
        code, out, text = self.run_setter(initial)
        self.assertEqual((code, out), (0, "added"))
        data = json.loads(text)
        self.assertEqual(data["agents"]["compaction"]["model"], MODEL)
        self.assertEqual(data["compaction"]["buffer"], "25%")


class CompactionInstallTests(unittest.TestCase):
    def test_setup_groups_defines_compress_order_group(self) -> None:
        groups = (SCRIPTS / "setup-groups.sh").read_text(encoding="utf-8")
        self.assertIn("COMPRESS_MODELS=(", groups)
        self.assertIn('make_group "compress" compress off "low" - "${COMPRESS_MODELS[@]}"', groups)
        self.assertIn("workbuddy-ai/deepseek-v4.1-flash", groups)
        self.assertIn("tokenharbor/deepseek-v4.1-flash:free", groups)
        self.assertNotIn("routing=rotate", groups)
        self.assertNotIn("levels=none", groups)

    def test_setup_agents_prefers_compress_for_compaction(self) -> None:
        agents = (SCRIPTS / "setup-agents.sh").read_text(encoding="utf-8")
        self.assertIn('grep -q "group/compress"', agents)
        self.assertIn('compaction_model="magpie/group/compress"', agents)
        self.assertIn('compaction_model="magpie/group/free"', agents)
        self.assertLess(
            agents.index('compaction_model="magpie/group/compress"'),
            agents.index('compaction_model="magpie/group/free"'),
        )
        self.assertIn("buffer 25%", agents)
        self.assertIn("keep 30000", agents)

    def test_doctor_checks_compress_and_compaction(self) -> None:
        doctor = (SCRIPTS / "doctor.sh").read_text(encoding="utf-8")
        self.assertIn("tester-3 compress", doctor)
        self.assertIn('agents.compaction.model', doctor)
        self.assertIn('compaction.buffer', doctor)
        self.assertIn("compaction.keep.tokens", doctor)
        self.assertIn('expected_compaction="magpie/group/compress"', doctor)

    def test_docs_describe_compaction_settings(self) -> None:
        opencode = (ROOT / "docs" / "opencode.md").read_text(encoding="utf-8")
        self.assertIn("magpie/group/free", opencode)
        self.assertIn("magpie/group/compress", opencode)
        self.assertIn('"buffer": "25%"', opencode)
        self.assertIn('"tokens": 30000', opencode)
        groups = (ROOT / "docs" / "groups.md").read_text(encoding="utf-8")
        self.assertIn("group/compress", groups)
        self.assertIn("group/free", groups)


if __name__ == "__main__":
    unittest.main(verbosity=2)
