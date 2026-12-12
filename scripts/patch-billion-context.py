#!/usr/bin/env python3
"""Patch the installed billion-context bundles for long sessions.

billion-context 0.1.218 builds the external-summary reference from *all* user
messages plus *all* active block summaries. Once a session is large this
reference alone can exceed the summary target's input budget, so even a tiny
range fails with "External summary input exceeds the target context budget".

Two bundles carry the same external-summary builder and both must be patched:

* ``dist/agent/opencode-native.js`` — the OpenCode plugin (nudge/auto path);
* ``dist/index.js`` — the proxy the plugin spawns (tool ``compress`` path).

This script applies seven idempotent replacements to each bundle:

1. Reference cap: keep only the last 20 messages and the last 8 active block
   summaries in the read-only reference.
2. Range cap: small ranges use at least 16,000 characters; when the collected
   range content is >= 10,000 characters or the range covers >= 20 messages,
   use compress.maxSummaryLength. This overrides a lower per-range
   summaryMaxChars so near-miss overshoots are not rejected whole.
3. Tool length gate: the same floor for the tool ``compress`` length check
   (``effectiveMax``), so a model-passed summaryMaxChars of 6,000 does not
   reject a 9,025-char summary that the external summarizer already accepted.
4. Cap sync + 20% headroom: write the computed generation cap back onto the
   range (so the tool gate validates against the same cap), ask the summarizer
   for 80% of it, and accept up to 100% in the proxy validator
   (``maxAcceptedSummaryChars``).

The script is safe to run after every package update. If a bundle no longer
contains the expected anchors (a new billion-context version), it exits 2 and
leaves that file untouched; update the anchors in the two patch tables then.

Usage:
    python3 scripts/patch-billion-context.py            # patch both bundles
    python3 scripts/patch-billion-context.py --check    # verify both
    python3 scripts/patch-billion-context.py BUNDLE...  # extra bundles too
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

ROOT = Path(
    os.environ.get(
        "BILI_ROOT",
        str(Path.home() / ".local/lib/node_modules/billion-context"),
    )
)

# Filename -> patch set. First match wins; extra bundles get the union.
DEFAULT_BUNDLES = [
    Path(os.environ.get("BILI_BUNDLE", str(ROOT / "dist/agent/opencode-native.js"))),
    Path(os.environ.get("BILI_PROXY_BUNDLE", str(ROOT / "dist/index.js"))),
]

# --- dist/agent/opencode-native.js (OpenCode plugin: nudge/auto path) ---------
NATIVE_PATCHES = [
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
    (
        "tool-length-gate",
        [
            "const effectiveMax=spec.summaryMaxChars??cfg.maxSummaryLength;",
        ],
        "const effectiveMax=spec.summaryMaxChars===void 0?cfg.maxSummaryLength:Math.max(spec.summaryMaxChars,Math.min(16000,cfg.maxSummaryLength));",
    ),
]

# --- dist/index.js (proxy spawned by the plugin: tool compress path) ----------
PROXY_PATCHES = [
    (
        "reference-cap",
        [
            'currentContext:messages.filter((message,index2)=>!covered.has(message.id)&&(message.role==="user"||index2>=messages.length-5)).map(({role,text:text2})=>({role,text:text2})),otherSummaries:state7.blocks.filter(candidate=>candidate.active&&!directBlockIds.has(candidate.blockId)).map(({topic,summary})=>({topic,summary}))',
        ],
        'currentContext:messages.filter((message,index2)=>!covered.has(message.id)&&index2>=Math.max(0,messages.length-20)).map(({role,text:text2})=>({role,text:text2})),otherSummaries:state7.blocks.filter(candidate=>candidate.active&&!directBlockIds.has(candidate.blockId)).slice(-8).map(({topic,summary})=>({topic,summary}))',
    ),
    (
        "range-cap",
        [
            "const maxSummaryChars=Math.min(range.summaryMaxChars??Infinity,ctx.config.compress.maxSummaryLength);",
        ],
        "const maxSummaryChars=Math.min(Math.max(range.summaryMaxChars??0,content.length>=10000||covered.size>=20?ctx.config.compress.maxSummaryLength:16000),ctx.config.compress.maxSummaryLength);",
    ),
    (
        "tool-length-gate",
        [
            "const effectiveMax=spec.summaryMaxChars??cfg.maxSummaryLength;",
        ],
        "const effectiveMax=spec.summaryMaxChars===void 0?cfg.maxSummaryLength:Math.max(spec.summaryMaxChars,Math.min(16000,cfg.maxSummaryLength));",
    ),
]

# --- cap sync + 20% headroom (both bundles) -----------------------------------
# The builder used to compute a generation cap that could be larger than the cap
# the tool later validated against (the caller's summaryMaxChars). Write the
# computed cap back onto the range so both steps agree, ask the summarizer for
# 80% of it, and accept anything up to the full cap in the proxy validator.
CAP_SYNC_PATCHES = [
    (
        "cap-writeback",
        [
            ";work.push({content,reference,minSummaryChars:ctx.config.compress.minSummaryLength,maxSummaryChars,instructions:",
        ],
        ";range.summaryMaxChars=maxSummaryChars;const summaryRequestChars=Math.max(64,Math.floor(maxSummaryChars*.8));work.push({content,reference,minSummaryChars:ctx.config.compress.minSummaryLength,maxSummaryChars:summaryRequestChars,maxAcceptedSummaryChars:maxSummaryChars,instructions:",
    ),
    (
        "budget-clause",
        [
            "summaryLengthBudgetClause(maxSummaryChars,ctx.config.compress.minSummaryLength)",
        ],
        "summaryLengthBudgetClause(summaryRequestChars,ctx.config.compress.minSummaryLength)",
    ),
    (
        "accept-cap-check",
        [
            "(request.maxSummaryChars??0)>0&&result.value.trim().length>request.maxSummaryChars",
        ],
        "(request.maxAcceptedSummaryChars??request.maxSummaryChars??0)>0&&result.value.trim().length>(request.maxAcceptedSummaryChars??request.maxSummaryChars)",
    ),
    (
        "accept-cap-detail",
        [
            "return`summary ${chars} chars exceeds cap ${request.maxSummaryChars}`",
        ],
        "return`summary ${chars} chars exceeds cap ${request.maxAcceptedSummaryChars??request.maxSummaryChars}`",
    ),
]
NATIVE_PATCHES += CAP_SYNC_PATCHES
PROXY_PATCHES += CAP_SYNC_PATCHES

PATCH_SETS = {
    "opencode-native.js": NATIVE_PATCHES,
    "index.js": PROXY_PATCHES,
}


def patches_for(path: Path) -> list:
    exact = PATCH_SETS.get(path.name)
    if exact is not None:
        return exact
    return NATIVE_PATCHES + PROXY_PATCHES


def bundle_paths(extra: list[str]) -> list[Path]:
    # Có đường dẫn truyền vào thì chỉ patch đúng những file đó: test và máy không
    # cài billion-context không cần bản trong ~/.local/lib.
    if extra:
        paths: list[Path] = []
        for raw in extra:
            p = Path(raw)
            if p not in paths:
                paths.append(p)
        return paths
    return list(DEFAULT_BUNDLES)


def parse_args(argv: list[str]) -> tuple[bool, list[str]]:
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
    return check, rest


def patch_bundle(path: Path, check: bool) -> tuple[bool, str]:
    """Return (ok, message). Writes the file when not checking."""
    if not path.is_file():
        return False, f"ERROR: bundle not found: {path}"

    patches = patches_for(path)
    text = path.read_text(encoding="utf-8")
    missing: list[str] = []
    applied: list[str] = []

    for name, olds, new in patches:
        if text.count(new) == 1:
            applied.append(name)
            continue
        matches = [old for old in olds if text.count(old) == 1]
        if len(matches) != 1:
            missing.append(name)
            continue
        if check:
            applied.append(name)
            continue
        text = text.replace(matches[0], new, 1)
        applied.append(name)

    if missing:
        return False, (
            f"ERROR: {path.name}: anchor not found exactly once for "
            + ", ".join(missing)
            + " (bundle changed? update PATCH_SETS in this script)"
        )

    if check:
        if len(applied) == len(patches):
            return True, f"OK: {path.name}: {len(applied)}/{len(patches)} patch(es) present"
        pending = [name for name, _, _ in patches if name not in applied]
        return False, f"NOT PATCHED: {path.name}: " + ", ".join(pending)

    text = text.replace("\r\n", "\n")
    if "\ufeff" in text:
        return False, f"ERROR: BOM found in {path}; refusing to write"
    path.write_text(text, encoding="utf-8", newline="")
    return True, f"OK: {path.name}: {len(applied)}/{len(patches)} patch(es) applied"


def main() -> int:
    check, extra = parse_args(sys.argv[1:])
    ok_all = True
    for path in bundle_paths(extra):
        ok, message = patch_bundle(path, check)
        ok_all = ok_all and ok
        print(message, file=sys.stdout if ok else sys.stderr)
    return 0 if ok_all else (1 if check else 2)


if __name__ == "__main__":
    raise SystemExit(main())
