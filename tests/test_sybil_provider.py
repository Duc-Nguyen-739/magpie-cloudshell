#!/usr/bin/env python3
"""Guard the Sybil provider plugin shipped in providers/sybil/."""
from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROVIDER = ROOT / "providers" / "sybil"
SCRIPT = ROOT / "scripts" / "setup-sybil-provider.sh"
PLUGINS_SH = ROOT / "scripts" / "plugins.sh"
MODEL_IDS = (
    "deepseek-ai/DeepSeek-V4.1-Flash-1214",
    "deepseek-ai/DeepSeek-V4.1-Flash-1017",
)


class SybilProviderTests(unittest.TestCase):
    def test_provider_is_packaged(self) -> None:
        self.assertTrue((PROVIDER / "package.json").is_file())
        self.assertTrue((PROVIDER / "index.mjs").is_file())
        self.assertTrue((PROVIDER / "lib" / "upstream.mjs").is_file())
        self.assertTrue((PROVIDER / "icon.svg").is_file())
        pkg = json.loads((PROVIDER / "package.json").read_text(encoding="utf-8"))
        self.assertEqual(pkg["name"], "magpie-sybil-auth")
        self.assertEqual(pkg["magpie"]["name"], "Sybil")
        self.assertTrue(pkg["magpie"]["icon"].startswith("data:image/svg+xml;base64,"))
        index = (PROVIDER / "index.mjs").read_text(encoding="utf-8")
        self.assertIn('const PROVIDER = "sybil"', index)
        self.assertIn('type: "api"', index)
        upstream = (PROVIDER / "lib" / "upstream.mjs").read_text(encoding="utf-8")
        self.assertIn("https://api.hub.sybil.com", upstream)
        catalog = (PROVIDER / "lib" / "catalog.mjs").read_text(encoding="utf-8")
        for model_id in MODEL_IDS:
            self.assertIn(model_id, catalog)

    def test_installer_script_and_plugins_sh_reference_provider(self) -> None:
        script = SCRIPT.read_text(encoding="utf-8")
        plugins = PLUGINS_SH.read_text(encoding="utf-8")
        self.assertIn("setup-sybil-provider.sh", plugins)
        self.assertIn("providers/sybil", script)
        self.assertIn('PROVIDER="sybil"', script)
        self.assertIn('DISPLAY="Sybil"', script)

    def test_no_api_keys_or_auth_store_shipped(self) -> None:
        self.assertFalse(list(PROVIDER.rglob("plugin-auth.json")))
        forbidden = ("sk-", "fpk_", "eyJhbGci")
        for path in PROVIDER.rglob("*"):
            if not path.is_file() or path.suffix in {".png", ".jpg", ".webp"}:
                continue
            if "test" in path.parts:
                continue
            text = path.read_text(encoding="utf-8", errors="ignore")
            for needle in forbidden:
                self.assertNotIn(needle, text, f"{path}: {needle}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
