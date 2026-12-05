#!/usr/bin/env python3
"""Guard the portable billion-context profile and the compress group definition."""
from __future__ import annotations

import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / "config" / "billion-context.json"


class BillionContextConfigTests(unittest.TestCase):
    def setUp(self) -> None:
        self.data = json.loads(CONFIG.read_text(encoding="utf-8"))
        self.models = self.data["providers"]["http://127.0.0.1:3425/v1"]["models"]

    def test_no_secret_values(self) -> None:
        raw = CONFIG.read_text(encoding="utf-8").lower()
        for needle in ("apikey", "api_key", "sk-", "password", "bearer "):
            self.assertNotIn(needle, raw, f"config must not contain {needle!r}")

    def test_external_summary_budget_and_target(self) -> None:
        ext = self.data["compress"]["externalSummary"]
        self.assertTrue(ext["enabled"])
        self.assertEqual(ext["targets"], ["magpie/group/compress"])
        self.assertEqual(ext["concurrency"], 8)
        self.assertEqual(ext["budget"]["targetTimeoutMs"], 300000)
        self.assertEqual(ext["budget"]["totalTimeoutMs"], 600000)
        self.assertEqual(ext["budget"]["maxSummaryBytes"], 131072)

    def test_leader_profile_fits_freepi_byte_limit(self) -> None:
        leader = self.models["group/leader"]["compress"]
        self.assertEqual(leader["nudgeGrowthTokens"], 30000)
        self.assertEqual(leader["preserveRecentTokens"], 40000)
        self.assertEqual(leader["preserveRecentMessages"], 8)
        self.assertEqual(leader["maxSummaryLength"], 30000)
        self.assertEqual(leader["maxContextLimit"], "18%")

    def test_every_gateway_model_folds_at_18_percent(self) -> None:
        # 18% của cửa sổ 1M là ~183k token: kể cả văn xuôi tiếng Việt dày
        # (6,5 byte/token) cũng chỉ ~1,2 MB, dưới trần 1,5 MB của FreePi.
        for name, entry in self.models.items():
            compress = (entry or {}).get("compress") or {}
            self.assertEqual(compress.get("maxContextLimit"), "18%", name)

    def test_new_session_models_have_entries(self) -> None:
        # Trước 01/12 bốn model này không có entry nên rơi về mặc định 75%
        # (~750k token ≈ 2,5 MB) — đúng lỗi 413 của FreePi.
        for name in (
            "group/main",
            "group/free",
            "workbuddy-ai/glm-5.4",
            "workbuddy-ai/hy4flash-free",
        ):
            self.assertIn(name, self.models, name)

    def test_byte_guards(self) -> None:
        self.assertEqual(self.data["network"]["httpOutboundBytes"], 1300000)
        self.assertEqual(self.data["storage"]["jsonWriter"], "on")

    def test_review_protects_recent_reads(self) -> None:
        for name in ("group/review", "group/reviewplan"):
            compress = self.models[name]["compress"]
            self.assertEqual(compress["neverPreserveRecentTools"], [])
            self.assertEqual(compress["preserveRecentTools"], ["bash"])
            self.assertEqual(compress["maxContextLimit"], "18%")
            self.assertEqual(compress["preserveRecentTokens"], 32000)

    def test_compress_provider_output_is_large_enough(self) -> None:
        provider = self.data["providers"]["magpie"]["models"]
        self.assertEqual(provider["group/compress"]["outputTokens"], 32768)
        self.assertEqual(provider["workbuddy-ai/hy4flash-free"]["outputTokens"], 32768)

    def test_compress_provider_context_is_full_window(self) -> None:
        # 262144 là cửa sổ cũ của member opencode-zen-free; group hiện 1M.
        # Giữ entry này ở 1M để plugin không tự hạ ngân sách input xuống ~229k.
        provider = self.data["providers"]["magpie"]["models"]
        self.assertGreaterEqual(provider["group/compress"]["contextWindow"], 1048576)

    def test_resolved_models_are_present(self) -> None:
        for name in (
            "workbuddy-ai/deepseek-v4.1-flash-sg",
            "xingchi/gpt-6.1-sol",
            "freepi4/deepseek-v4.1-flash",
            "freepi/deepseek-v4.1-flash",
            "freepi6/deepseek-v4.1-flash",
            "freepi2/deepseek-v4.1-flash",
            "freepi3/deepseek-v4.1-flash",
            "freepi5/deepseek-v4.1-flash",
            "freepi7/deepseek-v4.1-flash",
            "autoclaw/zai_glm-5.3-flash",
        ):
            self.assertIn(name, self.models, name)


class PatchScriptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        script = ROOT / "scripts" / "patch-billion-context.py"
        spec = importlib.util.spec_from_file_location("patch_billion_context", script)
        assert spec is not None and spec.loader is not None
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        cls.script = script
        cls.patches = module.PATCHES

    def test_patch_script_is_idempotent(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            bundle = Path(td) / "bundle.js"
            bundle.write_text(
                "\n".join(olds[0] for _, olds, _ in self.patches), encoding="utf-8"
            )

            first = subprocess.run(
                [sys.executable, str(self.script), str(bundle)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(first.returncode, 0, first.stderr)
            patched = bundle.read_text(encoding="utf-8")
            for _, _, new in self.patches:
                self.assertIn(new, patched)

            second = subprocess.run(
                [sys.executable, str(self.script), str(bundle)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(second.returncode, 0, second.stderr)
            self.assertEqual(bundle.read_text(encoding="utf-8"), patched)

            check = subprocess.run(
                [sys.executable, str(self.script), "--check", str(bundle)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(check.returncode, 0, check.stderr)

    def test_patch_script_migrates_current_cap_expression(self) -> None:
        reference_new = self.patches[0][2]
        cap_old = self.patches[1][1][-1]
        cap_new = self.patches[1][2]
        with tempfile.TemporaryDirectory() as td:
            bundle = Path(td) / "bundle.js"
            bundle.write_text(
                "\n".join([reference_new, cap_old]), encoding="utf-8"
            )

            result = subprocess.run(
                [sys.executable, str(self.script), str(bundle)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            patched = bundle.read_text(encoding="utf-8")
            self.assertIn(cap_new, patched)
            self.assertNotIn(cap_old, patched)

            check = subprocess.run(
                [sys.executable, str(self.script), "--check", str(bundle)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(check.returncode, 0, check.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
