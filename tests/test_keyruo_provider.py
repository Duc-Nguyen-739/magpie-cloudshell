#!/usr/bin/env python3
"""Guard cài đặt provider custom KeyRuo (Responses API, api.keyruo.com/v1, kiểu Codex CLI)."""
from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"
SCRIPT = SCRIPTS / "setup-keyruo-provider.sh"


class KeyRuoProviderTests(unittest.TestCase):
    def test_setup_script_configures_provider_without_shipping_key(self) -> None:
        self.assertTrue(SCRIPT.is_file())
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("https://api.keyruo.com/v1", text)
        self.assertIn("models=gpt-6.3-astra", text)
        self.assertIn("name=KeyRuo", text)
        self.assertIn("PASTE_YOUR_KEYRUO_API_KEY", text)
        self.assertIn('responses="$BASE"', text)
        self.assertIn("chat=", text)
        self.assertIn("codex_cli_rs/0.167.0", text)
        self.assertIn("header.originator=codex_cli_rs", text)
        self.assertIn("header.version=0.167.0", text)
        # Không được chứa key thật (sk-... dài); placeholder là key giả duy nhất.
        self.assertNotRegex(text, r"sk-[A-Za-z0-9]{20,}")

    def test_plugins_and_login_wire_keyruo(self) -> None:
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        self.assertIn("setup-keyruo-provider.sh", plugins)
        login = (SCRIPTS / "login.sh").read_text(encoding="utf-8")
        self.assertIn("keyruo)", login)
        self.assertIn("setup-keyruo-provider.sh", login)
        self.assertIn("magpie provider key keyruo -", login)

    def test_model_settings_know_keyruo(self) -> None:
        model = (SCRIPTS / "setup-model-settings.sh").read_text(encoding="utf-8")
        self.assertIn("has_provider keyruo", model)
        self.assertIn("responses=https://api.keyruo.com/v1", model)
        self.assertIn("header.originator=codex_cli_rs", model)
        self.assertIn("header.version=0.167.0", model)

    def test_doctor_and_settings_know_keyruo(self) -> None:
        doctor = (SCRIPTS / "doctor.sh").read_text(encoding="utf-8")
        self.assertIn('id="keyruo"', doctor)
        self.assertIn("PASTE_YOUR_KEYRUO_API_KEY", doctor)
        settings = (SCRIPTS / "setup-settings.sh").read_text(encoding="utf-8")
        self.assertIn('"xingchi", "omni", "keyruo"', settings)
        self.assertIn("for off_id in qoder antigravity copilot kilo cline autoclaw; do", settings)


if __name__ == "__main__":
    unittest.main(verbosity=2)
