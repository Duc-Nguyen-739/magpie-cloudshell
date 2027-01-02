#!/usr/bin/env python3
"""Offline tests for the Leader operational skill `leader-ops` and its wiring."""
from __future__ import annotations

import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SKILL_SRC = ROOT / "config" / "skills" / "leader-ops" / "SKILL.md"
SKILL_ID = "leader-ops"
ROLES = ("leader", "review", "reviewplan", "coder", "tester", "tester2", "tester3")
AGENT_SOURCES = [
    ROOT / "config" / "agents",
    ROOT / "config" / "profiles" / "spx-exception-handling" / "agents",
    ROOT / "config" / "profiles" / "gas-project-spx-trips" / "agents",
    ROOT / "config" / "profiles" / "gas-project-spx-trips2" / "agents",
]
CONTRACT = ROOT / "config" / "agent-contract.json"


def load_validator():
    spec = importlib.util.spec_from_file_location("check_agents", ROOT / "scripts" / "check-agents.py")
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


validator = load_validator()


class SkillContentTests(unittest.TestCase):
    def test_skill_frontmatter_and_directory_match(self):
        self.assertTrue(SKILL_SRC.is_file(), f"missing {SKILL_SRC}")
        text = SKILL_SRC.read_bytes().decode("utf-8")
        self.assertFalse(text.startswith("\ufeff"), "SKILL.md must not have BOM")
        self.assertNotIn("\r\n", text, "SKILL.md must use LF")
        self.assertTrue(text.startswith("---\n"), "SKILL.md missing frontmatter")
        frontmatter = text.split("---", 2)[1]
        self.assertIn(f"name: {SKILL_ID}\n", frontmatter)
        self.assertIn("description:", frontmatter)
        self.assertIn("Chỉ Leader tự nạp", frontmatter)

    def test_coordination_checks_are_in_their_own_sections(self):
        text = SKILL_SRC.read_text(encoding="utf-8")
        parts = re.split(r"^## (\d+)\. ", text, flags=re.MULTILINE)
        self.assertEqual(parts[1::2][:14], [str(n) for n in range(1, 15)])
        sections = dict(zip(parts[1::2], parts[2::2]))
        checks = {
            "9": ("session.list", "children: true", "withStatus: true", "BRIEF", "PREP", "quyền ghi"),
            "10": ("PROMOTE", "file:line", "BLOCKED", "AUDIT"),
            "11": ("decision_id", "scope", "báo cáo đến muộn", "PREP"),
            "12": ("hunk", "manifest", "symlink", "hardlink", "BLOCKED"),
            "13": ("STEER", "sessionID", "maxSteers", "độc lập"),
            "14": ("infra_retry", "STEER", "song song", "chưa đo"),
        }
        for number, markers in checks.items():
            with self.subTest(section=number):
                for marker in markers:
                    self.assertIn(marker, sections[number])

    def test_waiting_for_subagents_is_event_driven(self):
        text = SKILL_SRC.read_text(encoding="utf-8")
        hang_check = text.split("\n## 5. ", 1)[1].split("\n## 6. ", 1)[0]
        self.assertIn("waiting", hang_check)
        self.assertIn("suspectLastTs", hang_check)
        self.assertNotIn("wait.start", hang_check)

    def test_skill_covers_real_failure_signatures_and_safe_tools(self):
        text = SKILL_SRC.read_text(encoding="utf-8")
        required_needles = [
            "Requests stay paused until ads load",
            "This conversation belongs to another Freepi account",
            "Our spare capacity is busy right now",
            "session_turn_limit_exceeded",
            "105 model turns",
            "Background work still running:",
            "state=\"running\"",
            "state=\"completed\"",
            "Step interrupted",
            "tools.opencode.session.interrupt",
            "http://127.0.0.1:3000/api/session/active",
            "/message?limit=",
            "infra_retry",
            "judge không chạy được",
            "agent`, `description`, `prompt",
            "cloudshell-keepalive-ssh --ensure",
            "finish: \"stop\"",
            "plugin.loaded",
            "childGates",
            "secret.run",
            "openchamber_secret",
            "action: \"shell\"",
            "ctx.permission.assert",
            "data.answer",
            "endWaits",
            "delivery === \"steer\"",
        ]
        for needle in required_needles:
            with self.subTest(needle=needle):
                self.assertIn(needle, text)

    def test_skill_does_not_invent_disabled_tools(self):
        text = SKILL_SRC.read_text(encoding="utf-8")
        # 'cancel' tool must be mentioned only as unavailable, never as a runnable call recipe.
        self.assertNotIn("await tools.cancel(", text)
        self.assertNotIn('action: "session.abort"', text)
        self.assertIn("Không ghi `Skill: leader-ops` vào handoff của subagent", text)

    def test_new_session_priority_and_two_hang_reminders(self):
        text = SKILL_SRC.read_text(encoding="utf-8")
        self.assertIn("Ưu tiên mở session mới khi gọi subagent", text)
        self.assertIn("3 ngoại lệ hẹp", text)
        self.assertIn("Nhắc tiếp tục vào chính session bị treo đúng 2 lần", text)
        self.assertIn("nhắc lần thứ 3", text)
        self.assertIn("replaced-infra", text)
        self.assertIn("is not a child of the current session", text)
        # Ensure old rule (hủy rồi mở session mới ngay khi treo) is gone from §5.4
        hang_sec = text.split("\n## 5. ", 1)[1].split("\n## 6. ", 1)[0]
        self.assertIn("### 5.4 Nhắc tiếp tục", hang_sec)
        self.assertNotIn("Hủy subagent treo an toàn", hang_sec)
        self.assertNotIn("thực hiện hủy an toàn ở 5.4", text)


class LeaderPermissionTests(unittest.TestCase):
    def test_all_leader_sources_validate_and_allow_only_leader_ops(self):
        contract = json.loads(CONTRACT.read_text(encoding="utf-8"))
        for src in AGENT_SOURCES:
            with self.subTest(source=str(src.relative_to(ROOT))):
                self.assertEqual(validator.validate(src, CONTRACT), [])
                profile_name = validator.profile_name(src)
                overrides = {}
                if profile_name:
                    overrides = contract.get("profiles", {}).get(profile_name, {}).get("leader", {})
                meta, body = validator.parse_profile((src / "leader.md").read_text(encoding="utf-8"), "leader")
                rules = validator.base_rules() + meta["permissions"]
                self.assertEqual(validator.decide(rules, "skill", SKILL_ID), "allow")
                self.assertEqual(
                    validator.decide(rules, "execute", "*"),
                    overrides.get("execute", "deny"),
                )
                # Rule deny * is still present for validator compatibility.
                self.assertIn(
                    "leader-ops",
                    body,
                    "leader.md body must mention leader-ops",
                )
                if overrides.get("skill", "deny") == "deny":
                    for other in ("impeccable", "ui-ux-pro-max", "magpie-skills", "opencode", "report"):
                        self.assertEqual(validator.decide(rules, "skill", other), "deny", other)

    def test_subagents_do_not_get_leader_ops_skill(self):
        for src in AGENT_SOURCES:
            for role in ROLES:
                if role == "leader":
                    continue
                meta, body = validator.parse_profile((src / f"{role}.md").read_text(encoding="utf-8"), role)
                rules = meta["permissions"]
                allowed = [
                    r["resource"] for r in rules
                    if r.get("action") == "skill" and r.get("effect") == "allow"
                ]
                self.assertNotIn(SKILL_ID, allowed, f"{src}/{role} must not allow {SKILL_ID}")

    def test_all_leader_prompts_synced_with_new_session_policy(self):
        for src in AGENT_SOURCES:
            with self.subTest(source=str(src.relative_to(ROOT))):
                body = (src / "leader.md").read_text(encoding="utf-8")
                self.assertIn("Ưu tiên mở session mới", body)
                self.assertIn("đúng 2 lần", body)
                self.assertIn("Nhắc tiếp tục", body)
                self.assertIn("replaced-infra", body)
                self.assertIn("skills/leader-ops/SKILL.md", body)
                self.assertNotIn("STEER con (ưu tiên)", body)
                self.assertNotIn("thử STEER\n", body)


class InstallerWiringTests(unittest.TestCase):
    def test_setup_and_doctor_reference_skill(self):
        setup = (ROOT / "scripts" / "setup-opencode.sh").read_text(encoding="utf-8")
        self.assertIn('"$REPO_DIR/config/skills/leader-ops/SKILL.md"', setup)
        self.assertIn('"$CONF/skills/leader-ops/SKILL.md"', setup)
        doctor = (ROOT / "scripts" / "doctor.sh").read_text(encoding="utf-8")
        self.assertIn("skills/leader-ops/SKILL.md", doctor)

    def test_setup_sync_into_temp_home_installs_skill_and_syncs_leader(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = os.environ.copy()
            env["HOME"] = tmp
            result = subprocess.run(
                ["bash", str(ROOT / "scripts" / "setup-opencode.sh"), "--sync", "--no-mcp"],
                text=True,
                capture_output=True,
                cwd=str(ROOT),
                env=env,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            home = Path(tmp) / ".config" / "opencode"
            installed_skill = home / "skills" / "leader-ops" / "SKILL.md"
            self.assertTrue(installed_skill.is_file())
            self.assertEqual(installed_skill.read_bytes(), SKILL_SRC.read_bytes())
            meta, _ = validator.parse_profile((home / "agents" / "leader.md").read_text(encoding="utf-8"), "leader")
            rules = validator.base_rules() + meta["permissions"]
            self.assertEqual(validator.decide(rules, "skill", SKILL_ID), "allow")
            self.assertEqual(validator.decide(rules, "skill", "impeccable"), "deny")
            self.assertEqual(validator.decide(rules, "execute", "*"), "deny")


if __name__ == "__main__":
    unittest.main(verbosity=2)
