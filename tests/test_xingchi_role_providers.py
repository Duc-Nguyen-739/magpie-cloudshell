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
    "xingchi-reviewer": "PASTE_YOUR_XINGCHI_REVIEWER_API_KEY",
    "xingchi-reviewer-plan": "PASTE_YOUR_XINGCHI_REVIEWER_PLAN_API_KEY",
    "xingchi-coder": "PASTE_YOUR_XINGCHI_CODER_API_KEY",
}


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
        self.assertIn("xingchi-reviewer|xingchi-reviewer-plan|xingchi-coder)", login)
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
    def test_lifecycle_with_real_magpie_in_temp_home(self) -> None:
        magpie_bin = shutil.which("magpie")
        assert magpie_bin is not None
        real_dir = Path.home() / ".config" / "magpie"
        watched = [real_dir / "providers.json", real_dir / "plugins.json"]
        before = {p: (p.read_bytes() if p.exists() else None) for p in watched}

        with tempfile.TemporaryDirectory(prefix="test-xcrole-home-") as tmp:
            home = Path(tmp)
            xdg = home / ".config"
            env = dict(os.environ)
            env["HOME"] = str(home)
            env["XDG_CONFIG_HOME"] = str(xdg)
            env["PATH"] = f"{Path(magpie_bin).parent}:{env.get('PATH', '')}"

            def run_cli(*args: str) -> subprocess.CompletedProcess[str]:
                return subprocess.run([magpie_bin, *args], env=env, capture_output=True, text=True, timeout=60)

            def run_script(*args: str) -> subprocess.CompletedProcess[str]:
                return subprocess.run(["bash", str(SCRIPT), *args], env=env, capture_output=True, text=True, timeout=120)

            conf = xdg / "magpie" / "providers.json"

            def providers() -> dict:
                data = json.loads(conf.read_text(encoding="utf-8"))
                return {p["id"]: p for p in data.get("providers", [])}

            def groups() -> dict:
                data = json.loads(conf.read_text(encoding="utf-8"))
                return {g["id"]: g for g in data.get("groups", [])}

            # Chuẩn bị provider xingchi chính + group reviewplan mẫu có member xingchi cũ.
            r = run_cli(
                "provider", "add", "xingchi", "url=https://api.xingchiapi.com",
                "responses=https://api.xingchiapi.com", "models=gpt-6.1-sol",
                "name=Xingchi", "key=PASTE_YOUR_XINGCHI_API_KEY",
            )
            self.assertEqual(r.returncode, 0, msg=r.stdout + r.stderr)

            # 1. Tạo 3 provider vai lần đầu
            r1 = run_script()
            self.assertEqual(r1.returncode, 0, msg=r1.stdout + r1.stderr)
            c1 = run_script("--check")
            self.assertEqual(c1.returncode, 0, msg=c1.stdout + c1.stderr)

            ps = providers()
            for pid, ph in ROLES.items():
                self.assertIn(pid, ps)
                self.assertEqual(ps[pid].get("key"), ph)
                self.assertEqual(ps[pid].get("routing"), "order")
                self.assertTrue(ps[pid].get("streamOnly"))
                self.assertIs(ps[pid].get("off"), True, "provider còn key tạm phải off để không gửi 401 lên Xingchi")
            self.assertNotEqual(ps["xingchi-reviewer"]["key"], ps["xingchi-coder"]["key"])

            # Idempotent + không tạo bản sao
            r2 = run_script()
            self.assertEqual(r2.returncode, 0, msg=r2.stdout + r2.stderr)
            self.assertEqual(len([k for k in providers() if k.startswith("xingchi-")]), 3)

            # Giả lập user đã dán key thật cho reviewer và bật nó lên
            real_test_key = "TEST_ONLY_NOT_A_REAL_KEY_1234567890"
            subprocess.run([magpie_bin, "provider", "key", "xingchi-reviewer", real_test_key], env=env, check=True, capture_output=True)
            run_cli("provider", "on", "xingchi-reviewer")
            r3 = run_script()
            self.assertEqual(r3.returncode, 0, msg=r3.stdout + r3.stderr)
            ps3 = providers()
            self.assertEqual(ps3["xingchi-reviewer"]["key"], real_test_key, "script KHÔNG được ghi đè key thật đã dán")
            self.assertFalse(ps3["xingchi-reviewer"].get("off", False), "provider đã có key thật và đang bật thì không bị tắt lại")

            # Tạo sẵn group reviewplan chứa xingchi chung + fast/ultra của xingchi
            run_cli("provider", "on", "xingchi")
            g = run_cli("group", "add", "Reviewplan", "models=xingchi/gpt-6.1-sol", "routing=order", "stays=turn")
            self.assertEqual(g.returncode, 0, msg=g.stdout + g.stderr)
            gs = run_cli("group", "set", "reviewplan", "models=xingchi/gpt-6.1-sol", "stays=turn", "fast=xingchi/gpt-6.1-sol", "ultra=xingchi/gpt-6.1-sol")
            self.assertEqual(gs.returncode, 0, msg=gs.stdout + gs.stderr)

            # 2. Wire groups lần 1
            w1 = run_script("--wire-groups")
            self.assertEqual(w1.returncode, 0, msg=w1.stdout + w1.stderr)
            gs1 = groups()
            for gid in ("review", "reviewplan", "coder"):
                self.assertIn(gid, gs1)
                self.assertEqual(gs1[gid].get("affinity"), "session")
                self.assertFalse(any(m.startswith("xingchi/") for m in gs1[gid]["members"]), f"group/{gid} còn xingchi chung: {gs1[gid]['members']}")

            self.assertEqual(gs1["review"]["members"][0], "xingchi-reviewer/gpt-6.1-sol")
            self.assertEqual(gs1["reviewplan"]["members"][0], "xingchi-reviewer-plan/gpt-6.1-sol")
            self.assertIn("xingchi-coder/gpt-6.1-sol", gs1["coder"]["members"])
            for gid in ("review", "reviewplan", "coder"):
                self.assertFalse(any(m.startswith("xingchi") for m in gs1[gid].get("fast", [])), f"group/{gid} fast còn xingchi")
                self.assertFalse(any(m.startswith("xingchi") for m in gs1[gid].get("ultra", [])), f"group/{gid} ultra còn xingchi")

            # Provider key tạm phải quay về off sau khi wire; provider đã có key thật vẫn on và giữ key
            ps_after_w = providers()
            self.assertIs(ps_after_w["xingchi-reviewer-plan"].get("off"), True)
            self.assertIs(ps_after_w["xingchi-coder"].get("off"), True)
            self.assertFalse(ps_after_w["xingchi-reviewer"].get("off", False))
            self.assertEqual(ps_after_w["xingchi-reviewer"]["key"], real_test_key)

            # 3. Wire groups lần 2: không nhân đôi member, giữ nguyên thứ tự
            members_before = {gid: list(gs1[gid]["members"]) for gid in ("review", "reviewplan", "coder")}
            w2 = run_script("--wire-groups")
            self.assertEqual(w2.returncode, 0, msg=w2.stdout + w2.stderr)
            gs2 = groups()
            for gid in ("review", "reviewplan", "coder"):
                self.assertEqual(gs2[gid]["members"], members_before[gid])

        # Guard chống ghi nhầm file thật: dù ngường dùng có sửa cấu hình thật trên web UI
        # đúng lúc test chạy thì key giả đặc biệt của test tuyệt đối không xuất hiện ở
        # file thật, và mọi record test phải nằm trong HOME tạm.
        real_prov_text = watched[0].read_text(encoding="utf-8") if watched[0].exists() else ""
        self.assertNotIn(real_test_key, real_prov_text, "test tuyệt đối không được ghi key của nó vào providers.json thật")


if __name__ == "__main__":
    unittest.main(verbosity=2)
