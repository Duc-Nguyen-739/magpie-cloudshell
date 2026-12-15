#!/usr/bin/env python3
"""Guard the 7 Pi - * FreePi Inference API provider plugins shipped in providers/."""
from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROVIDERS = ROOT / "providers"
SCRIPT = ROOT / "scripts" / "setup-pi-providers.sh"
PLUGINS_SH = ROOT / "scripts" / "plugins.sh"

EXPECTED = {
    "pi-leader": ("freepi8", "Pi - Leader", "magpie-pi-leader-auth"),
    "pi-reviewer": ("pi-reviewer", "Pi - Reviewer", "magpie-pi-reviewer-auth"),
    "pi-reviewer-plan": ("pi-reviewer-plan", "Pi - Reviewer Plan", "magpie-pi-reviewer-plan-auth"),
    "pi-coder": ("pi-coder", "Pi - Coder", "magpie-pi-coder-auth"),
    "pi-tester": ("pi-tester", "Pi - Tester", "magpie-pi-tester-auth"),
    "pi-tester2": ("pi-tester2", "Pi - Tester 2", "magpie-pi-tester2-auth"),
    "pi-tester3": ("pi-tester3", "Pi - Tester 3", "magpie-pi-tester3-auth"),
}


class PiProviderTests(unittest.TestCase):
    def test_every_provider_is_packaged(self) -> None:
        for slug, (pid, display, pkgname) in EXPECTED.items():
            with self.subTest(provider=pid):
                d = PROVIDERS / slug
                self.assertTrue((d / "package.json").is_file(), slug)
                self.assertTrue((d / "index.mjs").is_file(), slug)
                self.assertTrue((d / "lib" / "upstream.mjs").is_file(), slug)
                pkg = json.loads((d / "package.json").read_text(encoding="utf-8"))
                self.assertEqual(pkg["name"], pkgname)
                self.assertEqual(pkg["magpie"]["name"], display)
                index = (d / "index.mjs").read_text(encoding="utf-8")
                self.assertIn(f'const PROVIDER = "{pid}"', index)
                self.assertIn('type: "api"', index)
                self.assertIn("inference.freepi.ai", (d / "lib" / "upstream.mjs").read_text(encoding="utf-8"))

    def test_installer_script_and_plugins_sh_reference_all(self) -> None:
        script = SCRIPT.read_text(encoding="utf-8")
        plugins = PLUGINS_SH.read_text(encoding="utf-8")
        self.assertIn("setup-pi-providers.sh", plugins)
        for slug, (pid, display, _) in EXPECTED.items():
            with self.subTest(provider=pid):
                self.assertIn(slug, script)
                self.assertIn(pid, script)
                self.assertIn(display, script)

    def test_no_api_keys_or_auth_store_shipped(self) -> None:
        self.assertFalse(list(PROVIDERS.rglob("plugin-auth.json")))
        forbidden = ("sk-", "fpk_", "eyJhbGci")
        for path in PROVIDERS.rglob("*"):
            if not path.is_file() or path.suffix in {".png", ".jpg", ".webp"}:
                continue
            if "test" in path.parts:
                continue  # test fixtures dùng key giả fpk_123
            text = path.read_text(encoding="utf-8", errors="ignore")
            for needle in forbidden:
                self.assertNotIn(needle, text, f"{path}: {needle}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
