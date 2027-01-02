#!/usr/bin/env python3
"""Guard cài đặt provider custom Xingchi (Responses API, stream-only, model gpt-6.3-astra)."""
from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"
SCRIPT = SCRIPTS / "setup-xingchi-provider.sh"


class XingchiProviderTests(unittest.TestCase):
    def test_setup_script_configures_provider_without_shipping_key(self) -> None:
        self.assertTrue(SCRIPT.is_file())
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("https://api.xingchiapi.com", text)
        self.assertIn("models=gpt-6.3-astra", text)
        self.assertIn("name=Xingchi", text)
        self.assertIn("PASTE_YOUR_XINGCHI_API_KEY", text)
        self.assertIn("responses=https://api.xingchiapi.com", text)
        self.assertIn("stream=only", text)
        self.assertIn("codex_cli_rs/0.167.0", text)
        self.assertIn("header.originator=codex_cli_rs", text)
        self.assertIn("header.version=0.167.0", text)
        self.assertNotIn("header.User-Agent=opencode/2.3.0", text)
        self.assertIn("routing=order", text)
        self.assertNotIn("routing=rotate", text)
        self.assertIn("magpie provider limit-rest \"$PROVIDER\" both", text)
        self.assertIn("magpie provider limit-rest-cap \"$PROVIDER\" 5m", text)
        self.assertIn("magpie provider retry-in-place \"$PROVIDER\" no", text)
        self.assertIn("magpie provider retries \"$PROVIDER\" count=0", text)
        self.assertIn("magpie model api xingchi/gpt-6.3-astra responses", text)
        # Không được chứa key thật (sk-... dài); placeholder là key giả duy nhất.
        self.assertNotRegex(text, r"sk-[A-Za-z0-9]{20,}")

    def test_plugins_and_login_wire_xingchi(self) -> None:
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        self.assertIn("setup-xingchi-provider.sh", plugins)
        login = (SCRIPTS / "login.sh").read_text(encoding="utf-8")
        self.assertIn("xingchi)", login)
        self.assertIn("setup-xingchi-provider.sh", login)
        self.assertIn("magpie provider key xingchi -", login)

    def test_model_settings_set_full_xingchi_config(self) -> None:
        model = (SCRIPTS / "setup-model-settings.sh").read_text(encoding="utf-8")
        self.assertIn("XINGCHI_PROVIDERS=(xingchi reviewer reviewer-plan coder)", model)
        self.assertIn("for xp in xingchi reviewer reviewer-plan coder; do", model)
        self.assertIn('magpie model tier "$xp/gpt-6.1-sol" ultrafast', model)
        self.assertIn("$xp/gpt-6.3-astra", model)
        self.assertIn("responses=https://api.xingchiapi.com", model)
        self.assertIn("stream=only", model)
        self.assertIn("header.User-Agent=\"$CODEX_UA\"", model)
        self.assertIn("header.originator=codex_cli_rs", model)
        self.assertIn("header.version=0.167.0", model)
        self.assertNotIn("header.User-Agent=opencode/2.3.0", model)
        self.assertIn('magpie model price "$xp/gpt-6.3-astra" 8,40,0.4,10', model)
        self.assertIn("--tier 272k 16,60,0.8,20", model)
        self.assertIn("--context 922000 --output 128000", model)
        self.assertIn("--reasoning high,xhigh,max", model)
        groups = (SCRIPTS / "setup-groups.sh").read_text(encoding="utf-8")
        self.assertIn('for id in review reviewplan; do', groups)
        self.assertIn('apply_agent_rules "$id" "low,high,xhigh,max"', groups)
        self.assertIn('levels=low,high,xhigh,max "classifier=$CLASSIFIER" effort=auto', groups)
        self.assertNotIn('effort=agent', groups)

    def test_setup_settings_keeps_xingchi_on(self) -> None:
        settings = (SCRIPTS / "setup-settings.sh").read_text(encoding="utf-8")
        self.assertIn("for off_id in qoder antigravity copilot kilo cline autoclaw; do", settings)
        self.assertNotIn("for off_id in qoder antigravity copilot kilo xingchi", settings)


if __name__ == "__main__":
    unittest.main(verbosity=2)
