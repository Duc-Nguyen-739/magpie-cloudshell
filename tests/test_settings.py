#!/usr/bin/env python3
"""Guard the portable settings layer: model prices, input/output and FreePi."""
from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"


class ModelSettingsTests(unittest.TestCase):
    def setUp(self) -> None:
        self.script = (SCRIPTS / "setup-model-settings.sh").read_text(encoding="utf-8")

    def test_every_freepi_provider_is_configured(self) -> None:
        for pid in ("freepi", "freepi2", "freepi3", "freepi4", "freepi5", "freepi6", "freepi7"):
            self.assertIn(pid, self.script, pid)

    def test_input_output_and_efforts_are_pinned(self) -> None:
        self.assertIn("FREEPI_CONTEXT=1048576", self.script)
        self.assertIn("FREEPI_OUTPUT=943718", self.script)
        self.assertIn("FREEPI_EXTRA_OUTPUT=32768", self.script)
        self.assertIn("FREEPI_ALIAS=deepseek-v4.1-flash-1214", self.script)
        self.assertIn("FREEPI_DEEPSEEK_MODELS=(deepseek-v4.1-flash deepseek-v4.1-flash-1214)", self.script)
        self.assertIn("FREEPI_EFFORTS=low,high,max", self.script)
        self.assertIn("FREEPI_EFFORT_OVERRIDE=low,medium,high,max", self.script)
        self.assertIn("--reasoning-override", self.script)
        self.assertIn("--context", self.script)
        self.assertIn("--output", self.script)
        self.assertIn("--vision on", self.script)

    def test_prices_cover_input_and_output(self) -> None:
        self.assertIn("*/deepseek-v4.1-flash", self.script)
        self.assertIn("1,4,0.1,1.25", self.script)
        self.assertIn("*/jev-1.13-free", self.script)
        # FreePi là Free Unlimited: giá 0 tường minh cho cả id cũ và alias 1214.
        self.assertIn("set_price \"$id/$model\" 0,0,0,0", self.script)
        self.assertIn("FREEPI_ALL=(freepi freepi2 freepi3 freepi4 freepi5 freepi6 freepi7)", self.script)
        self.assertIn("+$FREEPI_ALIAS", self.script)

    def test_queue_and_one_slot_per_account(self) -> None:
        self.assertIn("provider queue", self.script)
        self.assertIn(" 32 0", self.script)
        self.assertIn("account-concurrency", self.script)

    def test_account_ids_may_contain_spaces(self) -> None:
        # freepi hybrid dùng account id "Signed in" (có dấu cách): không được
        # word-split danh sách account khi đặt account-concurrency.
        self.assertNotIn("$(freepi_accounts", self.script)
        self.assertIn("while IFS= read -r account", self.script)

    def test_opencode_zen_free_flash_spec(self) -> None:
        self.assertIn("opencode-zen-free/deepseek-v4.1-flash-free", self.script)
        self.assertIn("--context 1048576 --output 32768", self.script)

    def test_no_secret_material(self) -> None:
        for needle in ("sk-", "oc_", "nvapi-", "eyJ"):
            self.assertNotIn(needle, self.script, needle)


class InstallerTests(unittest.TestCase):
    def test_freepi7_is_installable_and_loginable(self) -> None:
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        login = (SCRIPTS / "login.sh").read_text(encoding="utf-8")
        doctor = (SCRIPTS / "doctor.sh").read_text(encoding="utf-8")
        self.assertIn("FreePiLogin7", plugins)
        self.assertIn("freepi7", login)
        self.assertIn("FreePi7:freepi7", doctor)

    def test_freepi_uses_hybrid_and_syncs_private_accounts(self) -> None:
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        login = (SCRIPTS / "login.sh").read_text(encoding="utf-8")
        self.assertIn("github:van90bg/magpie-freepi-hybrid", plugins)
        self.assertNotIn('  "magpie-freepi-auth"', plugins)
        self.assertIn('git -C "$dir" pull --ff-only', plugins)
        self.assertNotIn("mã thiết bị GitHub", login)

    def test_freepi_hybrid_gets_image_sanitize_patch(self) -> None:
        script = SCRIPTS / "patch-freepi-hybrid.mjs"
        self.assertTrue(script.is_file())
        self.assertIn("sanitizeChatText", script.read_text(encoding="utf-8"))
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        doctor = (SCRIPTS / "doctor.sh").read_text(encoding="utf-8")
        self.assertIn("patch-freepi-hybrid.mjs", plugins)
        self.assertIn("sanitizeChatText", doctor)

    def test_freepi_models_patch_covers_all_seven(self) -> None:
        script = SCRIPTS / "patch-freepi-models.mjs"
        self.assertTrue(script.is_file())
        text = script.read_text(encoding="utf-8")
        self.assertIn("MODEL_ALIASES", text)
        self.assertIn("deepseek-v4.1-flash-1214", text)
        self.assertIn("AD_WAIT_MS = 250", text)
        self.assertIn("loadCatalog(doFetch, origin, { force: true })", text)
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        doctor = (SCRIPTS / "doctor.sh").read_text(encoding="utf-8")
        self.assertIn("patch-freepi-models.mjs", plugins)
        self.assertIn("patch-freepi-models.mjs", doctor)

    def test_finish_does_not_reset_user_groups(self) -> None:
        finish = (SCRIPTS / "finish.sh").read_text(encoding="utf-8")
        self.assertNotRegex(finish, r"setup-groups\.sh\"\s+--force")

    def test_settings_seed_has_current_ui_values(self) -> None:
        settings = (SCRIPTS / "setup-settings.sh").read_text(encoding="utf-8")
        self.assertIn('"redactModelName": "astrlink-guard"', settings)
        self.assertIn(
            '"redactKinds": {"birthday": false, "home": true, "iban": false, "ip": true, "serial": true, "ssn": false, "userhost": false}',
            settings,
        )
        self.assertIn('"textSize": 110', settings)
        self.assertIn('"vision": "workbuddy-ai/hy4flash-free"', settings)
        self.assertIn('"visionEffort": "max"', settings)
        self.assertIn('"imageGen": "workbuddy-ai/hy-image-3.5"', settings)
        self.assertIn('"usageOrder"', settings)
        self.assertIn('"checkinAt": "00:10"', settings)
        self.assertIn('"clockZones": {"checkinAt": "Asia/Saigon"}', settings)
        self.assertIn('"compactAt": 200000', settings)
        self.assertIn('"useForHintOff": true', settings)
        self.assertIn('"workbuddy-ai": true', settings)
        self.assertNotIn('"disabledModels"', settings)
        # Provider tắt theo máy hiện tại; agnes và xingchi bật (không nằm trong off-list).
        self.assertIn("qoder antigravity copilot kilo cline autoclaw", settings)
        self.assertNotIn("copilot agnes kilo", settings)

    def test_setup_mcp_assigns_magpie_settings_to_opencode(self) -> None:
        mcp = (SCRIPTS / "setup-mcp.sh").read_text(encoding="utf-8")
        self.assertIn("add_mcp_agents magpie-settings opencode", mcp)
        self.assertIn("magpie library mcp router on", mcp)


class OpenChamberSettingsTests(unittest.TestCase):
    def test_seed_has_current_ui_values(self) -> None:
        data = json.loads((ROOT / "config" / "openchamber-settings.json").read_text(encoding="utf-8"))
        self.assertEqual(data["defaultModel"], "magpie/group/leader")
        self.assertEqual(data["defaultAgent"], "leader")
        self.assertEqual(data["defaultVariant"], "max")
        self.assertEqual(data["smallModelOverride"], "magpie/group/free")
        self.assertEqual(data["titleModelOverride"], "magpie/group/free")
        self.assertEqual(data["walkthroughModelOverride"], "magpie/group/free")
        self.assertFalse(data["smallModelUseDefault"])
        self.assertEqual(data["themeVariant"], "dark")
        self.assertEqual(data["themeId"], "onedarkpro-dark")
        self.assertEqual(data["darkThemeId"], "onedarkpro-dark")
        self.assertEqual(data["fontSize"], 110)
        self.assertEqual(data["permissionDefaultMode"], "auto")
        self.assertTrue(data["autoDeleteEnabled"])
        self.assertTrue(data["showTurnChangedFiles"])
        self.assertFalse(data["agentWorkflowAutoApprove"])
        self.assertTrue(data["agentWorkflowAutoApproveLeads"])
        self.assertTrue(data["notifyOnSubagentErrors"])
        self.assertEqual(data["chatsDefaultAgent"], "build")
        self.assertEqual(data["chatsDefaultVariant"], "max")
        self.assertEqual(data["inputHistoryLimit"], 40)
        self.assertEqual(data["terminalLoginShells"], ["auto"])
        self.assertEqual(data["tunnelMode"], "quick")
        self.assertEqual(data["tunnelProvider"], "cloudflare")
        self.assertNotIn("responseStyleEnabled", data)
        self.assertNotIn("projects", data)
        self.assertNotIn("permissionAutoAccept", data)
        self.assertNotIn("lastSelectedModel", data)
        self.assertNotIn("globalBehaviorPrompt", data)

    def test_setup_script_merges_without_overwriting(self) -> None:
        script = (SCRIPTS / "setup-openchamber.sh").read_text(encoding="utf-8")
        self.assertIn("globalBehaviorPrompt", script)
        self.assertIn("config/opencode/AGENTS.md", script)
        self.assertIn("preferences.json", script)
        self.assertIn("OpenChamber đang chạy", script)

    def test_global_agents_md_is_shipped(self) -> None:
        path = ROOT / "config" / "opencode" / "AGENTS.md"
        self.assertTrue(path.is_file())
        text = path.read_text(encoding="utf-8")
        self.assertIn("LUÔN LUÔN trả lời bằng tiếng Việt", text)

    def test_group_classifier_and_context(self) -> None:
        groups = (SCRIPTS / "setup-groups.sh").read_text(encoding="utf-8")
        self.assertIn("CLASSIFIER=opencode-zen/jev-1.13-free", groups)
        self.assertIn("context=131000", groups)
        self.assertNotIn("apply_agent_rules leader 200k", groups)
        self.assertNotIn("context=$ctx", groups)
        self.assertIn('make_group "Leader" leader turn "max" -', groups)

    def test_group_free_is_not_retired(self) -> None:
        groups = (SCRIPTS / "setup-groups.sh").read_text(encoding="utf-8")
        self.assertNotRegex(groups, r"RETIRED_GROUPS=\([^)]*\bfree\b")

    def test_one_command_installer_exists(self) -> None:
        self.assertTrue((ROOT / "install.sh").is_file())


class ProviderModelSafetyTests(unittest.TestCase):
    def test_setup_settings_does_not_replace_workbuddy_models(self) -> None:
        # `magpie provider models <id> a b c` THAY danh sách; chỉ `+model` mới thêm.
        # Script từng dùng dạng thay thế và làm tắt minimax-m4/deepseek-v4.1-flash.
        script = (SCRIPTS / "setup-settings.sh").read_text(encoding="utf-8")
        self.assertNotIn("wb_want", script)
        self.assertNotIn('provider models workbuddy-ai "${wb_want[@]}"', script)
        self.assertIn("KHÔNG đặt lại danh sách model", script)


if __name__ == "__main__":
    unittest.main(verbosity=2)
