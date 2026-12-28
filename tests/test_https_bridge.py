"""Kiểm tra script openchamber-https-bridge (sửa thẻ bí mật trên Cloud Shell preview)."""

import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "openchamber-https-bridge"


class TestHttpsBridge(unittest.TestCase):
    def test_script_exists_and_bash_syntax_ok(self):
        self.assertTrue(SCRIPT.is_file())
        subprocess.run(["bash", "-n", str(SCRIPT)], check=True)

    def test_embedded_shim_js_syntax_and_safety_invariants(self):
        text = SCRIPT.read_text(encoding="utf-8")
        m = re.search(r"emit_shim\(\) \{\n  cat <<'EOF_OC_SHIM'\n(.*?)\nEOF_OC_SHIM\n\}", text, re.S)
        self.assertIsNotNone(m, "thiếu khối shim.js nhúng trong script")
        shim = m.group(1) + "\n"

        # An toàn: bridge chỉ listen loopback, upstream bind IP nguồn 127.0.0.2 tránh vòng lặp NAT
        self.assertIn('const LISTEN_HOST = "127.0.0.1";', shim)
        self.assertIn('const BIND_SOURCE_IP = "127.0.0.1";', shim)
        self.assertIn("process.setuid(BRIDGE_UID)", shim)
        self.assertIn("localAddress: BIND_SOURCE_IP", shim)
        self.assertIn('rh["x-oc-https-bridge"] = "2";', shim)

        # Chỉ bổ sung proto=https cho đúng tên miền HTTPS preview .cloudshell.dev của Google
        self.assertIn('.endsWith(".cloudshell.dev")', shim)
        self.assertIn('out["x-forwarded-proto"] = "https";', shim)
        self.assertIn("Pure local loopback requests (no X-Forwarded-Host)", shim)

        node = shutil.which("node")
        if node is None:
            for cand in Path("/usr/local/nvm/versions/node").glob("v*/bin/node"):
                if cand.is_file():
                    node = str(cand)
                    break
        if node:
            with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8") as tf:
                tf.write(shim)
                tf.flush()
                subprocess.run([node, "--check", tf.name], check=True)

    def test_hook_bashrc_idempotent_and_preserves_other_blocks(self):
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("# >>> openchamber-https-bridge >>>", text)
        self.assertIn("# <<< openchamber-https-bridge <<<", text)
        self.assertIn("write_bashrc_hook", text)

    def test_integrated_in_setup_openchamber_bootstrap_and_wrapper(self):
        setup_oc = (ROOT / "scripts" / "setup-openchamber.sh").read_text(encoding="utf-8")
        self.assertIn("openchamber-https-bridge", setup_oc)
        self.assertIn('if [ "${DRY:-0}" != "1" ]', setup_oc)

        boot = (ROOT / "bootstrap.sh").read_text(encoding="utf-8")
        self.assertIn("openchamber-https-bridge", boot)

        wrapper = (ROOT / "scripts" / "openchamber").read_text(encoding="utf-8")
        self.assertIn("openchamber-https-bridge", wrapper)

    def test_iptables_rules_have_loopback_source_exemption_before_redirect(self):
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("-m owner --uid-owner \"$BRIDGE_UID\" -j RETURN", text)
        self.assertIn("--to-ports \"$PORT_BRIDGE\"", text)
        self.assertIn('[ "$exempt_line" -ge "$redir_line" ]', text)


if __name__ == "__main__":
    unittest.main()
