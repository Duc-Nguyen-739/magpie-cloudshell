#!/usr/bin/env python3
"""Tests cho bộ cài 3 provider Xingchi tách key theo vai và việc gỡ Turn Guard."""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"
SCRIPT = SCRIPTS / "setup-xingchi-role-providers.sh"

ROLES = {
    "reviewer": "PASTE_YOUR_XINGCHI_REVIEWER_API_KEY",
    "reviewer-plan": "PASTE_YOUR_XINGCHI_REVIEWER_PLAN_API_KEY",
    "coder": "PASTE_YOUR_XINGCHI_CODER_API_KEY",
}
ROLE_NAMES = {"reviewer": "Reviewer", "reviewer-plan": "Reviewer Plan", "coder": "Coder"}
ROLE_MODEL = "gpt-6.1-sol"


class TurnGuardRemovedTests(unittest.TestCase):
    def test_turn_guard_files_and_wiring_removed(self) -> None:
        self.assertFalse((SCRIPTS / "setup-xingchi-turn-guard.sh").exists())
        self.assertFalse((ROOT / "docs" / "xingchi-turn-guard.md").exists())
        self.assertFalse((SCRIPTS.parent / "tests" / "test_turn_guard.py").exists())
        for rel in ("scripts/plugins.sh", "scripts/finish.sh", "bootstrap.sh"):
            text = (ROOT / rel).read_text(encoding="utf-8")
            self.assertNotIn("turn-guard", text.lower(), rel)
            self.assertNotIn("magpie-turn-guard", text.lower(), rel)

    def test_agents_doc_no_longer_instructs_installing_turn_guard(self) -> None:
        agents = (ROOT / "AGENTS.md").read_text(encoding="utf-8")
        self.assertNotIn("setup-xingchi-turn-guard.sh", agents)
        self.assertNotIn("docs/xingchi-turn-guard.md", agents)
        self.assertNotIn("(xingchi-turn-guard.md)", agents)


class XingchiRoleProvidersStaticTests(unittest.TestCase):
    def test_script_structure_and_no_secret_or_direct_write(self) -> None:
        self.assertTrue(SCRIPT.is_file())
        self.assertTrue(os.access(SCRIPT, os.X_OK), "script phải có quyền thực thi")
        subprocess.run(["bash", "-n", str(SCRIPT)], check=True)
        text = SCRIPT.read_text(encoding="utf-8")
        for pid, ph in ROLES.items():
            self.assertIn(pid, text)
            self.assertIn(ph, text)
        self.assertEqual(len(set(ROLES.values())), 3, "placeholder phải khác nhau để magpie không chặn trùng key")
        self.assertIn("routing=order", text)
        self.assertNotIn("routing=rotate", text)
        self.assertIn('magpie provider limit-rest "$id" both', text)
        self.assertIn("rateRestOff", text)
        self.assertIn("stays=session", text)
        self.assertIn("--wire-groups", text)
        self.assertIn("--check", text)
        self.assertIn('magpie provider set "$old_id" "id=$id"', text)
        self.assertIn('magpie model tier "$id/$DEFAULT_MODEL" ultrafast', text)
        self.assertNotIn("json.dump(", text)
        self.assertNotIn('> "$CONF"', text)
        self.assertNotRegex(text, r"sk-[A-Za-z0-9]{20,}")

    def test_plugins_finish_login_and_doctor_wire_role_providers(self) -> None:
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        self.assertIn("setup-xingchi-role-providers.sh", plugins)
        self.assertLess(
            plugins.index("setup-xingchi-role-providers.sh"),
            plugins.index("setup-xingchi-cache-key.sh"),
            "role providers nên được tạo trước bước đồng bộ cache-key middleware",
        )

        finish = (SCRIPTS / "finish.sh").read_text(encoding="utf-8")
        self.assertIn("setup-xingchi-role-providers.sh", finish)
        self.assertNotIn("setup-xingchi-role-providers.sh --wire-groups", finish, "finish.sh không được reset ladder group")

        login = (SCRIPTS / "login.sh").read_text(encoding="utf-8")
        self.assertIn("reviewer|reviewer-plan|coder|xingchi-reviewer|xingchi-reviewer-plan|xingchi-coder)", login)
        self.assertIn('magpie provider key "$ROLE_PID" -', login)
        self.assertIn('magpie provider on "$ROLE_PID"', login)

        doctor = (SCRIPTS / "doctor.sh").read_text(encoding="utf-8")
        for pid, ph in ROLES.items():
            self.assertIn(pid, doctor)
            self.assertIn(ph, doctor)

    def test_main_xingchi_uses_order_and_rests_on_429(self) -> None:
        text = (SCRIPTS / "setup-xingchi-provider.sh").read_text(encoding="utf-8")
        self.assertIn("routing=order", text)
        self.assertNotIn("routing=rotate", text)
        self.assertIn('magpie provider limit-rest "$PROVIDER" both', text)


@unittest.skipUnless(shutil.which("magpie"), "magpie không có trên PATH")
class XingchiRoleProvidersIsolatedTests(unittest.TestCase):
    def make_env(self, home: Path) -> tuple[dict[str, str], Path]:
        magpie_bin = shutil.which("magpie")
        assert magpie_bin is not None
        xdg = home / ".config"
        env = dict(os.environ)
        env["HOME"] = str(home)
        env["XDG_CONFIG_HOME"] = str(xdg)
        env["PATH"] = f"{Path(magpie_bin).parent}:{env.get('PATH', '')}"
        return env, xdg / "magpie" / "providers.json"

    def test_lifecycle_with_real_magpie_in_temp_home(self) -> None:
        magpie_bin = shutil.which("magpie")
        assert magpie_bin is not None
        real_dir = Path.home() / ".config" / "magpie"
        watched = [real_dir / "providers.json", real_dir / "plugins.json"]
        real_test_key = "TEST_ONLY_NOT_A_REAL_KEY_1234567890"

        with tempfile.TemporaryDirectory(prefix="test-xcrole-home-") as tmp:
            env, conf = self.make_env(Path(tmp))

            def run_cli(*args: str) -> subprocess.CompletedProcess[str]:
                return subprocess.run([magpie_bin, *args], env=env, capture_output=True, text=True, timeout=60)

            def run_script(*args: str) -> subprocess.CompletedProcess[str]:
                return subprocess.run(["bash", str(SCRIPT), *args], env=env, capture_output=True, text=True, timeout=120)

            def providers() -> dict:
                data = json.loads(conf.read_text(encoding="utf-8"))
                return {p["id"]: p for p in data.get("providers", [])}

            def groups() -> dict:
                data = json.loads(conf.read_text(encoding="utf-8"))
                return {g["id"]: g for g in data.get("groups", [])}

            # Chuẩn bị provider xingchi chính + một provider fallback ngoài Xingchi.
            r = run_cli(
                "provider", "add", "xingchi", "url=https://api.xingchiapi.com",
                "responses=https://api.xingchiapi.com", "models=gpt-6.1-sol",
                "name=Xingchi", "key=PASTE_YOUR_XINGCHI_API_KEY",
            )
            self.assertEqual(r.returncode, 0, msg=r.stdout + r.stderr)
            r_fb = run_cli(
                "provider", "add", "other-fb", "url=https://example.invalid",
                "models=fake-model", "name=Other FB", "key=fb-test-key",
            )
            self.assertEqual(r_fb.returncode, 0, msg=r_fb.stdout + r_fb.stderr)

            # 1. Tạo 3 provider vai lần đầu (id mới reviewer / reviewer-plan / coder)
            r1 = run_script()
            self.assertEqual(r1.returncode, 0, msg=r1.stdout + r1.stderr)
            c1 = run_script("--check")
            self.assertEqual(c1.returncode, 0, msg=c1.stdout + c1.stderr)

            ps = providers()
            for pid, ph in ROLES.items():
                self.assertIn(pid, ps)
                self.assertEqual(ps[pid].get("name"), ROLE_NAMES[pid])
                self.assertEqual(ps[pid].get("icon"), "openai")
                self.assertEqual(ps[pid].get("key"), ph)
                self.assertEqual(ps[pid].get("routing"), "order")
                self.assertTrue(ps[pid].get("streamOnly"))
                self.assertIn(ROLE_MODEL, ps[pid].get("models") or [])
                self.assertIs(ps[pid].get("off"), True, "provider còn key tạm phải off để không gửi 401 lên Xingchi")
                self.assertNotIn("xingchi-", pid)
            self.assertNotIn("xingchi-reviewer", ps)
            self.assertNotIn("xingchi-reviewer-plan", ps)
            self.assertNotIn("xingchi-coder", ps)
            self.assertNotEqual(ps["reviewer"]["key"], ps["coder"]["key"])

            settings = json.loads((Path(tmp) / ".config" / "magpie" / "settings.json").read_text(encoding="utf-8"))
            for pid in ROLES:
                self.assertEqual(settings.get("modelAPIs", {}).get(f"{pid}/{ROLE_MODEL}"), "responses")
                self.assertEqual(settings.get("modelTiers", {}).get(f"{pid}/{ROLE_MODEL}"), "ultrafast")

            # Idempotent + không tạo bản sao
            r2 = run_script()
            self.assertEqual(r2.returncode, 0, msg=r2.stdout + r2.stderr)
            self.assertEqual(len([k for k in providers() if k in ROLES]), 3)

            # Giả lập user đã dán key thật cho reviewer và bật nó lên
            subprocess.run([magpie_bin, "provider", "key", "reviewer", real_test_key], env=env, check=True, capture_output=True)
            run_cli("provider", "on", "reviewer")
            r3 = run_script()
            self.assertEqual(r3.returncode, 0, msg=r3.stdout + r3.stderr)
            ps3 = providers()
            self.assertEqual(ps3["reviewer"]["key"], real_test_key, "script KHÔNG được ghi đè key thật đã dán")
            self.assertFalse(ps3["reviewer"].get("off", False), "provider đã có key thật và đang bật thì không bị tắt lại")

            # Tạo sẵn group reviewplan chứa xingchi chung + fallback ngoài + fast/ultra của xingchi
            run_cli("provider", "on", "xingchi")
            run_cli("provider", "on", "other-fb")
            g = run_cli("group", "add", "Reviewplan", "models=xingchi/gpt-6.1-sol,other-fb/fake-model", "routing=order", "stays=turn")
            self.assertEqual(g.returncode, 0, msg=g.stdout + g.stderr)
            gs = run_cli("group", "set", "reviewplan", "models=xingchi/gpt-6.1-sol,other-fb/fake-model", "stays=turn", "fast=xingchi/gpt-6.1-sol", "ultra=xingchi/gpt-6.1-sol")
            self.assertEqual(gs.returncode, 0, msg=gs.stdout + gs.stderr)

            # 2. Wire groups lần 1
            w1 = run_script("--wire-groups")
            self.assertEqual(w1.returncode, 0, msg=w1.stdout + w1.stderr)
            gs1 = groups()
            for gid in ("review", "reviewplan", "coder"):
                self.assertIn(gid, gs1)
                self.assertEqual(gs1[gid].get("affinity"), "session")
                self.assertFalse(
                    any(m.startswith(("xingchi/", "xingchi-reviewer/", "xingchi-reviewer-plan/", "xingchi-coder/")) for m in gs1[gid]["members"]),
                    f"group/{gid} còn xingchi chung/id cũ: {gs1[gid]['members']}",
                )

            self.assertEqual(gs1["review"]["members"][0], "reviewer/gpt-6.1-sol")
            self.assertEqual(gs1["reviewplan"]["members"][0], "reviewer-plan/gpt-6.1-sol")
            self.assertEqual(gs1["coder"]["members"][0], "coder/gpt-6.1-sol")
            self.assertIn("other-fb/fake-model", gs1["reviewplan"]["members"], "fallback ngoài Xingchi phải được giữ lại")
            for gid in ("review", "reviewplan", "coder"):
                self.assertIn(gs1[gid]["members"][0], gs1[gid].get("fast", []), f"group/{gid} fast phải chứa provider vai")
                self.assertFalse(
                    any(m.split("/", 1)[0] in ROLES for m in gs1[gid].get("ultra", [])),
                    f"group/{gid} ultra không được chứa provider vai",
                )

            # Provider key tạm phải quay về off sau khi wire; provider đã có key thật vẫn on và giữ key
            ps_after_w = providers()
            self.assertIs(ps_after_w["reviewer-plan"].get("off"), True)
            self.assertIs(ps_after_w["coder"].get("off"), True)
            self.assertFalse(ps_after_w["reviewer"].get("off", False))
            self.assertEqual(ps_after_w["reviewer"]["key"], real_test_key)

            # 3. Wire groups lần 2: không nhân đôi member, giữ nguyên thứ tự
            members_before = {gid: list(gs1[gid]["members"]) for gid in ("review", "reviewplan", "coder")}
            w2 = run_script("--wire-groups")
            self.assertEqual(w2.returncode, 0, msg=w2.stdout + w2.stderr)
            gs2 = groups()
            for gid in ("review", "reviewplan", "coder"):
                self.assertEqual(gs2[gid]["members"], members_before[gid])

        real_prov_text = watched[0].read_text(encoding="utf-8") if watched[0].exists() else ""
        self.assertNotIn(real_test_key, real_prov_text, "test tuyệt đối không được ghi key của nó vào providers.json thật")

    def test_migrate_from_legacy_ids_keeps_keys_and_group_refs(self) -> None:
        magpie_bin = shutil.which("magpie")
        assert magpie_bin is not None
        legacy_key = "LEGACY_KEY_TEST_ONLY_9876543210"
        real_prov = Path.home() / ".config" / "magpie" / "providers.json"

        with tempfile.TemporaryDirectory(prefix="test-xcrole-mig-") as tmp:
            env, conf = self.make_env(Path(tmp))

            def run_cli(*args: str) -> subprocess.CompletedProcess[str]:
                return subprocess.run([magpie_bin, *args], env=env, capture_output=True, text=True, timeout=60)

            def run_script(*args: str) -> subprocess.CompletedProcess[str]:
                return subprocess.run(["bash", str(SCRIPT), *args], env=env, capture_output=True, text=True, timeout=120)

            r = run_cli(
                "provider", "add", "xingchi-reviewer", "url=https://api.xingchiapi.com",
                "responses=https://api.xingchiapi.com", "models=gpt-6.1-sol",
                "name=Xingchi Reviewer", "icon=openai", f"key={legacy_key}",
            )
            self.assertEqual(r.returncode, 0, msg=r.stdout + r.stderr)
            run_cli("provider", "on", "xingchi-reviewer")
            g = run_cli("group", "add", "Review", "models=xingchi-reviewer/gpt-6.1-sol", "routing=order", "stays=turn")
            self.assertEqual(g.returncode, 0, msg=g.stdout + g.stderr)

            # Chạy thường (không --wire-groups): phải migrate id và giữ key + ladder group
            m = run_script()
            self.assertEqual(m.returncode, 0, msg=m.stdout + m.stderr)
            c = run_script("--check")
            self.assertEqual(c.returncode, 0, msg=c.stdout + c.stderr)

            data = json.loads(conf.read_text(encoding="utf-8"))
            ps = {p["id"]: p for p in data["providers"]}
            self.assertNotIn("xingchi-reviewer", ps)
            self.assertIn("reviewer", ps)
            self.assertEqual(ps["reviewer"]["key"], legacy_key, "migrate phải giữ nguyên API key thật")
            self.assertEqual(ps["reviewer"]["name"], "Reviewer")
            self.assertFalse(ps["reviewer"].get("off", False))

            gs = {x["id"]: x for x in data.get("groups", [])}
            self.assertIn("reviewer/gpt-6.1-sol", gs["review"]["members"], "magpie tự chuyển member sang id mới")
            self.assertFalse(any(m.startswith("xingchi-reviewer/") for m in gs["review"]["members"]))
            self.assertEqual(gs["review"].get("affinity"), "turn", "không --wire-groups thì không được đổi stays của group")

        real_text = real_prov.read_text(encoding="utf-8") if real_prov.exists() else ""
        self.assertNotIn(legacy_key, real_text, "key giả của test migrate không được lọt vào providers.json thật")


if __name__ == "__main__":
    unittest.main(verbosity=2)
