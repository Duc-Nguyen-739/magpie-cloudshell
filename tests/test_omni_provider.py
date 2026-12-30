#!/usr/bin/env python3
"""Guard cài đặt provider custom Omni (Responses API, sub.omniai.cc/v1, kiểu Codex CLI)."""
from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"
SCRIPT = SCRIPTS / "setup-omni-provider.sh"


class OmniProviderTests(unittest.TestCase):
    def test_setup_script_configures_provider_without_shipping_key(self) -> None:
        self.assertTrue(SCRIPT.is_file())
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("https://sub.omniai.cc/v1", text)
        self.assertIn("models=gpt-6.3-astra", text)
        self.assertIn("name=Omni", text)
        self.assertIn("PASTE_YOUR_OMNI_API_KEY", text)
        self.assertIn('responses="$BASE"', text)
        self.assertIn("chat= stream=on", text)
        self.assertIn("codex_cli_rs/0.167.0", text)
        self.assertIn("header.originator=codex_cli_rs", text)
        self.assertIn("header.version=0.167.0", text)
        self.assertNotIn("header.User-Agent=opencode/2.3.0", text)
        self.assertNotIn("stream=only", text)
        self.assertIn("routing=rotate", text)
        self.assertIn("magpie provider limit-rest \"$PROVIDER\" quota", text)
        self.assertIn("magpie provider limit-rest-cap \"$PROVIDER\" 5m", text)
        self.assertIn("magpie provider retry-in-place \"$PROVIDER\" no", text)
        self.assertIn("magpie provider retries \"$PROVIDER\" count=0", text)
        # Không được chứa key thật (sk-... dài); placeholder là key giả duy nhất.
        self.assertNotRegex(text, r"sk-[A-Za-z0-9]{20,}")

    def test_plugins_and_login_wire_omni(self) -> None:
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        self.assertIn("setup-omni-provider.sh", plugins)
        login = (SCRIPTS / "login.sh").read_text(encoding="utf-8")
        self.assertIn("omni)", login)
        self.assertIn("setup-omni-provider.sh", login)
        self.assertIn("magpie provider key omni -", login)

    def test_model_settings_set_omni_config(self) -> None:
        model = (SCRIPTS / "setup-model-settings.sh").read_text(encoding="utf-8")
        self.assertIn("omni/gpt-6.3-astra", model)
        self.assertIn("responses=https://sub.omniai.cc/v1 chat=", model)
        self.assertIn("header.originator=codex_cli_rs", model)
        self.assertIn("header.version=0.167.0", model)
        self.assertIn("--context 1050000 --output 128000", model)
        self.assertIn("--reasoning low,medium,high,xhigh,max", model)

    def test_doctor_and_settings_know_omni(self) -> None:
        doctor = (SCRIPTS / "doctor.sh").read_text(encoding="utf-8")
        self.assertIn('id="omni"', doctor)
        self.assertIn("PASTE_YOUR_OMNI_API_KEY", doctor)
        settings = (SCRIPTS / "setup-settings.sh").read_text(encoding="utf-8")
        self.assertIn('"xingchi", "omni", "keyruo"', settings)
        self.assertIn("for off_id in qoder antigravity copilot kilo cline autoclaw; do", settings)


if __name__ == "__main__":
    unittest.main(verbosity=2)
