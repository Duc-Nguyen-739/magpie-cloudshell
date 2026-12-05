#!/usr/bin/env python3
"""Patch the installed billion-context bundle for long sessions.

billion-context 0.1.218 builds the external-summary reference from *all* user
messages plus *all* active block summaries. Once a session is large this
reference alone can exceed the summary target's input budget, so even a tiny
range fails with "External summary input exceeds the target context budget".

This script applies two idempotent replacements to the installed bundle:

1. Reference cap: keep only the last 20 messages and the last 8 active block
   summaries in the read-only reference.
2. Range cap: small ranges use at least 16,000 characters; when the collected
   range content is >= 10,000 characters or the range covers >= 20 messages,
   use compress.maxSummaryLength (30,000). This overrides a lower per-range
   summaryMaxChars so near-miss overshoots are not rejected.

The script is safe to run after every package update. If the bundle no longer
contains the expected anchors (a new billion-context version), it exits 2 and
leaves the file untouched; update the anchors in PATCHES then.

Usage:
    python3 scripts/patch-billion-context.py [BUNDLE]
    python3 scripts/patch-billion-context.py --check [BUNDLE]
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

DEFAULT = Path(
    os.environ.get(
        "BILI_BUNDLE",
        str(
            Path.home()
            / ".local/lib/node_modules/billion-context/dist/agent/opencode-native.js"
        ),
    )
)

PATCHES = [
    (
        "reference-cap",
        [
            'currentContext:messages.filter((message,index2)=>!covered.has(message.id)&&(message.role==="user"||index2>=messages.length-5)).map(({role,text:text2})=>({role,text:text2})),otherSummaries:state8.blocks.filter(candidate=>candidate.active&&!directBlockIds.has(candidate.blockId)).map(({topic,summary})=>({topic,summary}))',
        ],
        'currentContext:messages.filter((message,index2)=>!covered.has(message.id)&&index2>=Math.max(0,messages.length-20)).map(({role,text:text2})=>({role,text:text2})),otherSummaries:state8.blocks.filter(candidate=>candidate.active&&!directBlockIds.has(candidate.blockId)).slice(-8).map(({topic,summary})=>({topic,summary}))',
    ),
    (
        "range-cap",
        [
            "const maxSummaryChars=Math.min(range.summaryMaxChars??Infinity,ctx.config.compress.maxSummaryLength);",
            "const maxSummaryChars=Math.min(Math.max(range.summaryMaxChars??0,content.length>=20000?ctx.config.compress.maxSummaryLength:0)||Infinity,ctx.config.compress.maxSummaryLength);",
            "const maxSummaryChars=Math.min(Math.max(range.summaryMaxChars??0,content.length>=10000||covered.size>=20?ctx.config.compress.maxSummaryLength:0)||Infinity,ctx.config.compress.maxSummaryLength);",
        ],
        "const maxSummaryChars=Math.min(Math.max(range.summaryMaxChars??0,content.length>=10000||covered.size>=20?ctx.config.compress.maxSummaryLength:16000),ctx.config.compress.maxSummaryLength);",
    ),
]


def parse_args(argv: list[str]) -> tuple[bool, Path]:
    check = False
    rest: list[str] = []
    for arg in argv:
        if arg == "--check":
            check = True
        elif arg in ("-h", "--help"):
            print(__doc__.strip())
            raise SystemExit(0)
        elif arg.startswith("-"):
            print(f"unknown option: {arg}", file=sys.stderr)
            raise SystemExit(2)
        else:
            rest.append(arg)
    return check, Path(rest[0]) if rest else DEFAULT


def main() -> int:
    check, path = parse_args(sys.argv[1:])
    if not path.is_file():
        print(f"ERROR: bundle not found: {path}", file=sys.stderr)
        return 2

    text = path.read_text(encoding="utf-8")
    missing: list[str] = []
    applied: list[str] = []

    for name, olds, new in PATCHES:
        if text.count(new) == 1:
            applied.append(name)
            continue
        matches = [old for old in olds if text.count(old) == 1]
        if len(matches) != 1:
            missing.append(name)
            continue
        if check:
            continue
        text = text.replace(matches[0], new, 1)
        applied.append(name)

    if missing:
        print(
            "ERROR: anchor not found exactly once for: " + ", ".join(missing),
            file=sys.stderr,
        )
        print(
            "The installed billion-context version probably changed; "
            "update PATCHES in this script.",
            file=sys.stderr,
        )
        return 2

    if check:
        if len(applied) == len(PATCHES):
            print(f"OK: both patches applied to {path}")
            return 0
        print(
            "NOT PATCHED: " + ", ".join(name for name, _, _ in PATCHES if name not in applied),
            file=sys.stderr,
        )
        return 1

    text = text.replace("\r\n", "\n")
    if "\ufeff" in text:
        print("ERROR: BOM found; refusing to write", file=sys.stderr)
        return 2
    path.write_text(text, encoding="utf-8", newline="")
    print(f"OK: {len(applied)}/{len(PATCHES)} patch(es) applied to {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
