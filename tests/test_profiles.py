#!/usr/bin/env python3
"""Regression tests for per-project agent profiles (config/profiles/<name>)."""
from __future__ import annotations

import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROFILES = ROOT / "config" / "profiles"
SETUP = ROOT / "scripts" / "setup-project-agents.sh"
ROLES = ("leader", "review", "reviewplan", "coder", "tester", "tester2", "tester3")


class ProfileTest(unittest.TestCase):
    def test_profile_has_seven_agents(self) -> None:
        agents = PROFILES / "spx-exception-handling" / "agents"
        self.assertTrue(agents.is_dir(), "missing config/profiles/spx-exception-handling/agents")
        names = sorted(p.stem for p in agents.glob("*.md"))
        self.assertEqual(names, sorted(ROLES))

    def test_each_profile_agent_has_frontmatter(self) -> None:
        agents = PROFILES / "spx-exception-handling" / "agents"
        for role in ROLES:
            text = (agents / f"{role}.md").read_text(encoding="utf-8")
            self.assertTrue(text.startswith("---\n"), f"{role}: thiếu frontmatter")
            head = text.split("---", 2)[1]
            self.assertIn("description: ", head, f"{role}: thiếu description")
            self.assertIn("model: magpie/group/", head, f"{role}: model không theo group")
            self.assertNotIn("\ufeff", text, f"{role}: còn BOM")

    def test_setup_script_accepts_profile(self) -> None:
        text = SETUP.read_text(encoding="utf-8")
        self.assertIn("--profile", text)
        self.assertIn("config/profiles/", text)

    def test_profile_installs_into_a_fresh_repo(self) -> None:
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "repo"
            repo.mkdir()
            subprocess.run(["git", "init", "-q", str(repo)], check=True)
            result = subprocess.run(
                ["bash", str(SETUP), str(repo), "--profile", "spx-exception-handling", "--no-model-check"],
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            installed = repo / ".opencode" / "agents"
            self.assertEqual(sorted(p.stem for p in installed.glob("*.md")), sorted(ROLES))

    def test_check_agents_passes_on_profiles(self) -> None:
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts" / "check-agents.py")],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_check_agents_passes_on_profile_source(self) -> None:
        for name in ("spx-exception-handling", "gas-project-spx-trips", "gas-project-spx-trips2"):
            with self.subTest(profile=name):
                result = subprocess.run(
                    [
                        sys.executable,
                        str(ROOT / "scripts" / "check-agents.py"),
                        "--source",
                        str(PROFILES / name / "agents"),
                    ],
                    capture_output=True,
                    text=True,
                )
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_all_target_profiles_have_seven_agents(self) -> None:
        for name in ("spx-exception-handling", "gas-project-spx-trips", "gas-project-spx-trips2"):
            with self.subTest(profile=name):
                agents = PROFILES / name / "agents"
                self.assertTrue(agents.is_dir(), f"missing config/profiles/{name}/agents")
                names = sorted(p.stem for p in agents.glob("*.md"))
                self.assertEqual(names, sorted(ROLES))


if __name__ == "__main__":
    unittest.main()
