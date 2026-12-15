#!/usr/bin/env python3
"""Guard the sanitize-inline-data OpenCode plugin and its installer."""
from __future__ import annotations

import json
import shutil
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGIN = ROOT / "config" / "plugins" / "sanitize-inline-data.js"
SETUP = ROOT / "scripts" / "setup-opencode.sh"

HARNESS = textwrap.dedent(
    """
    import fs from "node:fs";
    const src = fs.readFileSync(__PLUGIN__, "utf8");
    const { default: plugin } = await import(
      "data:text/javascript;base64," + Buffer.from(src).toString("base64")
    );
    const hooks = {};
    await plugin.setup({
      tool: { hook: async (name, fn) => { hooks["tool:" + name] = fn; } },
      session: { hook: async (name, fn) => { hooks["session:" + name] = fn; } },
    });
    __BODY__
    """
)


class PluginFileTests(unittest.TestCase):
    def test_plugin_is_lf_utf8_without_bom(self) -> None:
        data = PLUGIN.read_bytes()
        self.assertFalse(data.startswith(b"\xef\xbb\xbf"), "plugin must not have BOM")
        self.assertNotIn(b"\r\n", data, "plugin must use LF")
        text = data.decode("utf-8")
        self.assertIn('id: "sanitize-inline-data"', text)
        self.assertIn("execute.after", text)
        self.assertIn('"context", "compaction", "generate", "title"', text)

    def test_installer_copies_plugin(self) -> None:
        text = SETUP.read_text(encoding="utf-8")
        self.assertIn("config/plugins/sanitize-inline-data.js", text)
        self.assertIn('"$CONF/plugins/sanitize-inline-data.js"', text)


@unittest.skipUnless(shutil.which("node"), "node is required for the plugin smoke test")
class PluginBehaviourTests(unittest.TestCase):
    def run_plugin(self, body: str) -> None:
        source = HARNESS.replace("__PLUGIN__", json.dumps(str(PLUGIN))).replace(
            "__BODY__", textwrap.dedent(body)
        )
        with tempfile.TemporaryDirectory() as tmp:
            harness = Path(tmp) / "harness.mjs"
            harness.write_text(source, encoding="utf-8")
            proc = subprocess.run(
                ["node", str(harness)],
                text=True,
                capture_output=True,
                timeout=30,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr or proc.stdout)

    def test_long_data_uri_is_replaced_in_tool_output(self) -> None:
        self.run_plugin(
            """
            for (const name of ["context", "compaction", "generate", "title"]) {
              if (!hooks["session:" + name]) throw new Error("missing session hook " + name);
            }
            const event = { output: "before data:image/webp;base64," + "A".repeat(600) + " after" };
            await hooks["tool:execute.after"](event);
            const want = "[inline data image/webp omitted: 600 base64 chars]";
            if (!event.output.includes(want)) throw new Error(event.output);
            if (event.output.includes("A".repeat(600))) throw new Error("base64 not removed");
            """
        )

    def test_short_and_truncated_data_uri_is_scrubbed(self) -> None:
        self.run_plugin(
            """
            const cut = "1482:#splash{--sp-bg-d:url('data:image/webp;base64,UklGRsBoAQBXRUJQVlA4WAoAAAAgAAAAnwUAKQMASUNDUMgB')}";
            const empty = "docs: data:image/png;base64,…";
            const event = { output: cut + "\\n" + empty };
            await hooks["tool:execute.after"](event);
            const want = "[inline data image/webp omitted: 48 base64 chars]";
            if (!event.output.includes(want)) throw new Error(event.output);
            if (event.output.includes("data:image/")) throw new Error(event.output);
            if (!event.output.includes("[inline data image/png omitted: 0 base64 chars]")) {
              throw new Error(event.output);
            }
            """
        )

    def test_truncated_shell_tail_is_scrubbed(self) -> None:
        self.run_plugin(
            """
            const event = {
              output:
                "1482:#splash{--sp-bg-d:url('[inline data image/webp omitted: 48 base64 chars]')\\n\\n" +
                "[part of line 1 of 56 cut (174 KB); full output saved to /tmp/x.out]\\n\\n" +
                "B".repeat(600) + "');\\n1486:#splash.is-done{}",
            };
            await hooks["tool:execute.after"](event);
            if (event.output.includes("B".repeat(600))) throw new Error("orphan base64 tail remains");
            if (!event.output.includes("[base64 blob omitted: 600 chars]")) throw new Error(event.output);
            if (!event.output.includes("1486:#splash.is-done{}")) throw new Error("following line lost");
            """
        )

    def test_real_image_part_is_untouched(self) -> None:
        self.run_plugin(
            """
            const file = { type: "file", url: "data:image/png;base64," + "B".repeat(600) };
            await hooks["session:context"]({ messages: [{ content: [file] }] });
            if (file.url !== "data:image/png;base64," + "B".repeat(600)) {
              throw new Error("file part was scrubbed");
            }
            """
        )

    def test_screenshot_image_part_is_replaced(self) -> None:
        self.run_plugin(
            """
            const event = {
              tool: "execute",
              input: { code: "chrome-devtools__take_screenshot" },
              result: { content: [{ type: "image", data: "AAAA", mimeType: "image/png" }] },
            };
            await hooks["tool:execute.after"](event);
            const part = event.result.content[0];
            if (part.type !== "text" || !part.text.includes("screenshot omitted")) {
              throw new Error(JSON.stringify(part));
            }
            if (part.data || part.mimeType) throw new Error("image payload remains");
            """
        )

    def test_data_uri_in_url_is_scrubbed(self) -> None:
        self.run_plugin(
            """
            const event = { output: { url: "data:image/png;base64," + "D".repeat(600) } };
            await hooks["tool:execute.after"](event);
            if (event.output.url.includes("D".repeat(600))) throw new Error("url not scrubbed");
            if (!event.output.url.includes("[inline data image/png omitted: 600 base64 chars]")) {
              throw new Error(event.output.url);
            }
            """
        )

    def test_context_tool_arguments_are_scrubbed(self) -> None:
        self.run_plugin(
            """
            const msg = {
              role: "assistant",
              content: [{
                type: "tool-call",
                toolName: "shell",
                input: { command: "printf 'data:image/webp;base64,UklGRsBoAQBXRUJQVlA4WAoAAAAg'" },
                arguments: "{\\"command\\":\\"printf 'data:image/webp;base64,UklGRsBoAQBXRUJQVlA4WAoAAAAg'\\"}",
              }],
            };
            await hooks["session:context"]({ messages: [msg] });
            const s = JSON.stringify(msg);
            if (s.includes("data:image")) throw new Error(s);
            if (!s.includes("[inline data image/webp omitted: 28 base64 chars]")) throw new Error(s);
            """
        )

    def test_context_message_is_scrubbed(self) -> None:
        self.run_plugin(
            """
            const msg = { content: "x data:image/png;base64," + "C".repeat(600) };
            const truncated = {
              role: "tool",
              content: [{ type: "text", text: "grep: data:image/webp;base64,UklGRsBoAQBXRUJQVlA4WAoAAAAg" }],
            };
            await hooks["session:context"]({ messages: [msg, truncated] });
            if (!msg.content.includes("[inline data image/png omitted: 600 base64 chars]")) {
              throw new Error(msg.content);
            }
            if (!truncated.content[0].text.includes("[inline data image/webp omitted: 28 base64 chars]")) {
              throw new Error(truncated.content[0].text);
            }
            """
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
