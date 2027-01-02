#!/usr/bin/env python3
"""Tests cho middleware Xingchi Session Cache Key và script cài đặt của nó."""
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
SCRIPT = SCRIPTS / "setup-xingchi-cache-key.sh"
MW_DIR = ROOT / "middlewares" / "xingchi-cache-key"
PKG_JSON = MW_DIR / "package.json"
MW_JS = MW_DIR / "xingchi-cache-key.middleware.js"


NODE_TEST = r"""
import fs from 'node:fs'
import path from 'node:path'
import { pathToFileURL } from 'node:url'

const mwFile = process.argv[1]
const mod = await import(pathToFileURL(path.resolve(mwFile)).href)
const { onProvider } = mod
const ALL_PROVS = ['xingchi', 'reviewer', 'reviewer-plan', 'coder']
if (typeof onProvider !== 'function') throw new Error('missing onProvider export')

const failures = []
let passed = 0
function check(cond, msg) {
  if (!cond) failures.push(msg)
  else passed++
}
function ctxFor(prov = 'xingchi', opts = { enabled: true, providers: ['xingchi'] }, extra = {}) {
  return { provider: { id: prov }, path: '/v1/responses', options: opts, ...extra }
}
function mkBody(pck, brief, turns = 0, instructions = 'You are a reviewer.') {
  const input = [{ type: 'message', role: 'user', content: [{ type: 'input_text', text: brief }] }]
  for (let i = 0; i < turns; i++) {
    input.push({ type: 'function_call', name: 'read', call_id: 'c' + i, arguments: '{}' })
    input.push({ type: 'function_call_output', call_id: 'c' + i, output: 'file body ' + i })
  }
  const b = { model: 'gpt-6.1-sol', stream: true, instructions, input }
  if (pck !== null) b.prompt_cache_key = pck
  return b
}

// 1. Hai subagent cùng root prompt_cache_key, brief khác nhau -> khác khóa
const a1 = onProvider(mkBody('ses_root', 'brief A decision_id=1', 0), ctxFor())
const b1 = onProvider(mkBody('ses_root', 'brief B decision_id=2', 0), ctxFor())
check(a1 && b1 && a1.prompt_cache_key !== b1.prompt_cache_key, 'subagents with different briefs must get distinct keys')
check(a1.prompt_cache_key.startsWith('ses_root-k'), 'original prompt_cache_key prefix preserved')

// 2. Cùng subagent qua nhiều lượt tool -> khóa không đổi, input không đổi
for (const turns of [0, 1, 5, 20, 50]) {
  const orig = mkBody('ses_root', 'brief A decision_id=1', turns)
  const snapshot = JSON.stringify(orig.input)
  const out = onProvider(orig, ctxFor())
  check(out.prompt_cache_key === a1.prompt_cache_key, 'key changed at turns=' + turns)
  check(JSON.stringify(out.input) === snapshot, 'input items mutated at turns=' + turns)
  check(JSON.stringify(orig.prompt_cache_key) === '"ses_root"', 'input body mutated in place')
}

// 3. Brief giống nhau nhưng instructions khác nhau -> khác khóa
const otherInstr = onProvider(mkBody('ses_root', 'brief A decision_id=1', 2, 'You are reviewplan.'), ctxFor())
check(otherInstr.prompt_cache_key !== a1.prompt_cache_key, 'instructions should separate distinct agent roles')

// 4. Idempotent
const once = onProvider(mkBody('ses_root', 'brief A', 3), ctxFor())
const twice = onProvider(once, ctxFor())
check(JSON.stringify(once) === JSON.stringify(twice), 'onProvider must be idempotent')

// 5. Không đụng provider khác
for (const p of ['omni', 'keyruo', 'workbuddy-ai', 'freepi']) {
  check(onProvider(mkBody('ses_root', 'brief'), ctxFor(p)) === undefined, 'must not touch provider ' + p)
}
const upper = onProvider(mkBody('ses_root', 'brief A decision_id=1'), ctxFor('XINGCHI'))
check(upper && upper.prompt_cache_key === a1.prompt_cache_key, 'provider id match is case-insensitive')

// 6. Options enabled/providers
check(onProvider(mkBody('ses_root', 'brief'), ctxFor('xingchi', { enabled: false, providers: ['xingchi'] })) === undefined, 'enabled=false respected')
check(onProvider(mkBody('ses_root', 'brief'), ctxFor('xingchi', { enabled: true, providers: [] })) === undefined, 'empty providers respected')
check(onProvider(mkBody('ses_root', 'brief'), ctxFor('keyruo', { enabled: true, providers: ['keyruo'] })) !== undefined, 'explicit custom providers respected')
check(onProvider(mkBody('ses_root', 'brief'), ctxFor('xingchi', {})) !== undefined, 'default options apply to xingchi')
for (const rp of ALL_PROVS) {
  check(onProvider(mkBody('ses_root', 'brief ' + rp), ctxFor(rp, {})) !== undefined, 'default options apply to ' + rp)
}
const revA = onProvider(mkBody('ses_root', 'brief A decision_id=1'), ctxFor('reviewer', {}))
check(revA && revA.prompt_cache_key === a1.prompt_cache_key, 'reviewer with default options hashes like xingchi')

// 7. /compact skip
check(onProvider(mkBody('ses_root', 'brief'), ctxFor('xingchi', {}, { path: '/v1/responses/compact' })) === undefined, '/compact must pass through')

// 8. Legacy -ep epoch suffix preserved, key <=64 chars, non-accumulating
const epBody = mkBody('ses_root-ep7', 'folded summary of session A', 4)
const ep1 = onProvider(epBody, ctxFor())
const ep2 = onProvider(ep1, ctxFor())
check(ep1.prompt_cache_key.includes('-ep7'), 'epoch suffix -ep7 kept: ' + ep1.prompt_cache_key)
check(ep1.prompt_cache_key === ep2.prompt_cache_key, 'no tag stacking with -ep7')
const veryLong = onProvider(mkBody('k'.repeat(120) + '-ep12345', 'brief', 1), ctxFor())
check(veryLong.prompt_cache_key.length <= 64, 'long key exceeds 64 chars: ' + veryLong.prompt_cache_key.length)
check(veryLong.prompt_cache_key.includes('-ep12345'), 'long key lost epoch suffix')

// 9. Missing prompt_cache_key -> tạo mới ổn định
const miss1 = onProvider(mkBody(null, 'brief X', 0), ctxFor())
const miss2 = onProvider(mkBody(null, 'brief X', 8), ctxFor())
check(typeof miss1.prompt_cache_key === 'string' && miss1.prompt_cache_key.length > 0, 'missing key generated')
check(miss1.prompt_cache_key === miss2.prompt_cache_key, 'generated missing key unstable across turns')

// 10. Fail-open / edge inputs không throw
for (const bad of [null, undefined, 42, 'str', { input: null }, { input: 123 }, {}]) {
  try {
    const r = onProvider(bad, ctxFor())
    check(r === undefined, 'unexpected output for edge input ' + JSON.stringify(bad))
  } catch (e) {
    check(false, 'threw on edge input: ' + String(e))
  }
}
check(onProvider(mkBody('ses_root', 'brief'), null) === undefined, 'null ctx must not touch body')
const strInput = onProvider({ model: 'm', prompt_cache_key: 'p', input: 'plain string prompt' }, ctxFor())
check(strInput && strInput.prompt_cache_key.startsWith('p-k'), 'string input handled')

if (failures.length) {
  console.error(failures.join('\n'))
  process.exit(1)
}
console.log('JS behavioral checks passed:', passed)
"""


class XingchiCacheKeyTests(unittest.TestCase):
    def test_package_is_pure_magpie_middleware(self) -> None:
        pkg = json.loads(PKG_JSON.read_text(encoding="utf-8"))
        self.assertNotIn("main", pkg)
        self.assertNotIn("exports", pkg)
        self.assertEqual(pkg["magpie"]["middleware"], "./xingchi-cache-key.middleware.js")
        self.assertEqual(pkg["magpie"]["options"], {"enabled": True, "providers": ["xingchi", "reviewer", "reviewer-plan", "coder"]})
        self.assertTrue(MW_JS.is_file())
        text = MW_JS.read_text(encoding="utf-8")
        self.assertIn("export function onProvider(", text)
        # moejs không có module node:* -> middleware không được import node:*
        self.assertNotIn("node:", text)

    def test_plugins_sh_wires_setup_and_script_uses_cli(self) -> None:
        plugins = (SCRIPTS / "plugins.sh").read_text(encoding="utf-8")
        self.assertIn("setup-xingchi-cache-key.sh", plugins)
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("--check", text)
        self.assertIn('magpie plugin add --yes "$DEST_DIR"', text)
        self.assertIn('magpie plugin options "$DEST_DIR"', text)
        self.assertIn('magpie plugin on "$DEST_DIR"', text)
        self.assertIn("json.load(", text)
        # Không được sửa/ghi tay plugins.json bằng shell hay python
        self.assertNotIn("json.dump(", text)
        self.assertNotIn('> "$CONF"', text)
        self.assertNotIn('> "$HOME/.config/magpie/plugins.json"', text)
        subprocess.run(["bash", "-n", str(SCRIPT)], check=True)

    @unittest.skipUnless(shutil.which("node"), "node không có trên PATH")
    def test_js_behavior_with_node(self) -> None:
        proc = subprocess.run(
            ["node", "--input-type=module", "-e", NODE_TEST, str(MW_JS)],
            capture_output=True,
            text=True,
            timeout=60,
        )
        self.assertEqual(proc.returncode, 0, msg=f"{proc.stdout}\n{proc.stderr}")
        self.assertIn("JS behavioral checks passed:", proc.stdout)

    @unittest.skipUnless(shutil.which("magpie"), "magpie không có trên PATH")
    def test_setup_script_isolated_home_with_real_magpie(self) -> None:
        magpie_bin = shutil.which("magpie")
        assert magpie_bin is not None
        real_conf = Path.home() / ".config" / "magpie" / "plugins.json"
        before = real_conf.read_bytes() if real_conf.exists() else None

        with tempfile.TemporaryDirectory(prefix="test-xck-home-") as tmp:
            home = Path(tmp)
            xdg = home / ".config"
            dest = home / ".local" / "share" / "magpie" / "middlewares" / "xingchi-cache-key"
            env = dict(os.environ)
            env["HOME"] = str(home)
            env["XDG_CONFIG_HOME"] = str(xdg)
            env["PATH"] = f"{Path(magpie_bin).parent}:{env.get('PATH', '')}"

            def run_script(*args: str) -> subprocess.CompletedProcess[str]:
                return subprocess.run(
                    ["bash", str(SCRIPT), *args],
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=60,
                )

            # 1. Cài lần đầu + --check
            r1 = run_script()
            self.assertEqual(r1.returncode, 0, msg=f"{r1.stdout}\n{r1.stderr}")
            c1 = run_script("--check")
            self.assertEqual(c1.returncode, 0, msg=f"{c1.stdout}\n{c1.stderr}")

            conf_file = xdg / "magpie" / "plugins.json"
            data = json.loads(conf_file.read_text(encoding="utf-8"))
            entries = [e for e in data["plugins"] if e.get("spec") == str(dest)]
            self.assertEqual(len(entries), 1)
            self.assertEqual(entries[0].get("options"), {"enabled": True, "providers": ["xingchi", "reviewer", "reviewer-plan", "coder"]})
            self.assertTrue((dest / "xingchi-cache-key.middleware.js").is_file())

            # 2. Chạy lại idempotent: vẫn đúng 1 entry, không nhân đôi
            r2 = run_script()
            self.assertEqual(r2.returncode, 0, msg=f"{r2.stdout}\n{r2.stderr}")
            data2 = json.loads(conf_file.read_text(encoding="utf-8"))
            entries2 = [e for e in data2["plugins"] if e.get("spec") == str(dest)]
            self.assertEqual(len(entries2), 1)

            # 3. Bị tắt -> --check báo lỗi -> chạy lại script bật lại
            subprocess.run([magpie_bin, "plugin", "off", str(dest)], env=env, check=True, capture_output=True)
            self.assertNotEqual(run_script("--check").returncode, 0)
            self.assertEqual(run_script().returncode, 0)
            self.assertEqual(run_script("--check").returncode, 0)

            # 4. File bị sửa lệch -> --check báo lỗi -> script đồng bộ lại
            mw_copy = dest / "xingchi-cache-key.middleware.js"
            mw_copy.write_text("// drifted\n", encoding="utf-8")
            self.assertNotEqual(run_script("--check").returncode, 0)
            self.assertEqual(run_script().returncode, 0)
            self.assertEqual(run_script("--check").returncode, 0)
            self.assertEqual(mw_copy.read_text(encoding="utf-8"), MW_JS.read_text(encoding="utf-8"))

            # 5. Options cũ còn id xingchi-reviewer... -> --check báo lỗi -> script migrate sang id mới
            legacy_opts = json.dumps({
                "enabled": True,
                "providers": ["xingchi", "xingchi-reviewer", "xingchi-reviewer-plan", "xingchi-coder", "my-extra"],
            }, separators=(",", ":"))
            subprocess.run(
                [magpie_bin, "plugin", "options", str(dest), legacy_opts],
                env=env, check=True, capture_output=True,
            )
            self.assertNotEqual(run_script("--check").returncode, 0)
            self.assertEqual(run_script().returncode, 0)
            self.assertEqual(run_script("--check").returncode, 0)
            data5 = json.loads(conf_file.read_text(encoding="utf-8"))
            opts5 = [e for e in data5["plugins"] if e.get("spec") == str(dest)][0]["options"]
            self.assertEqual(opts5["providers"], ["xingchi", "reviewer", "reviewer-plan", "coder", "my-extra"])

        after = real_conf.read_bytes() if real_conf.exists() else None
        self.assertEqual(before, after, "test must never modify the real ~/.config/magpie/plugins.json")


if __name__ == "__main__":
    unittest.main(verbosity=2)
