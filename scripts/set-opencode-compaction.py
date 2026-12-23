#!/usr/bin/env python3
"""Đặt cấu hình nén hội thoại trong opencode.jsonc (OpenCode V2).

OpenCode V2 tự viết summary khi nén hội thoại. Script đặt:

  - `agents.compaction.model` — model viết summary (repo trỏ `magpie/group/compress`,
    lùi `magpie/group/free` khi máy chưa có compress)
  - `compaction.auto = true`
  - `compaction.background = true`
  - `compaction.buffer = "25%"`
  - `compaction.keep.tokens = 30000`

Chỉ thêm khoá khi thiếu. Nếu người dùng đã đặt giá trị khác, giữ nguyên và báo
`different:<chi tiết>` — không tự ghi đè lựa chọn của họ. JSONC được chấp nhận: bỏ
comment dòng + dấu phẩy cuối trước khi parse; ghi lại dạng JSON chuẩn.

Dùng:
    set-opencode-compaction.py <opencode.jsonc> <model> [--dry-run]

In ra một dòng:
    added | present | different:<chi tiết> | would-add | error:<lý do>
"""

import json
import os
import re
import sys

TARGET_COMPACTION = {
    "auto": True,
    "background": True,
    "buffer": "25%",
    "keep": {"tokens": 30000},
}


def parse_args(argv):
    if len(argv) < 3:
        return None, None, False, "usage: set-opencode-compaction.py <config> <model> [--dry-run]"
    path = argv[1]
    model = argv[2]
    dry_run = False
    for arg in argv[3:]:
        if arg == "--dry-run":
            dry_run = True
        else:
            return None, None, False, f"usage: tham số lạ: {arg}"
    return path, model, dry_run, None


def fmt(value):
    if isinstance(value, str):
        return value
    return json.dumps(value, ensure_ascii=False)


def main() -> int:
    path, model, dry_run, usage_error = parse_args(sys.argv)
    if usage_error:
        print(usage_error)
        return 2

    if not os.path.isfile(path):
        print(f"error:no-config:{path}")
        return 2

    try:
        text = open(path, encoding="utf-8").read()
        text = re.sub(r"^\s*//.*$", "", text, flags=re.M)
        text = re.sub(r",(\s*[}\]])", r"\1", text)
        data = json.loads(text)
    except Exception as exc:  # noqa: BLE001 - báo lỗi cho script gọi
        print(f"error:parse:{exc}")
        return 2

    if not isinstance(data, dict):
        print("error:root-not-object")
        return 2

    agents = data.get("agents")
    if agents is None:
        agents = {}
        data["agents"] = agents
    if not isinstance(agents, dict):
        print("error:agents-not-object")
        return 2

    agent_compaction = agents.get("compaction")
    if agent_compaction is None:
        agent_compaction = {}
        agents["compaction"] = agent_compaction
    if not isinstance(agent_compaction, dict):
        print("error:compaction-not-object")
        return 2

    current = agent_compaction.get("model")
    if isinstance(current, dict):
        current = current.get("model")

    if current and current != model:
        print(f"different:{current}")
        return 0

    compaction = data.get("compaction")
    if compaction is None:
        compaction = {}
    if not isinstance(compaction, dict):
        print("error:compaction-root-not-object")
        return 2

    changes = []
    conflicts = []

    if current != model:
        changes.append("agents.compaction.model")
    if "auto" not in compaction:
        changes.append("compaction.auto")
    elif compaction["auto"] != TARGET_COMPACTION["auto"]:
        conflicts.append(f"auto={fmt(compaction['auto'])}")
    if "background" not in compaction:
        changes.append("compaction.background")
    elif compaction["background"] != TARGET_COMPACTION["background"]:
        conflicts.append(f"background={fmt(compaction['background'])}")
    if "buffer" not in compaction:
        changes.append("compaction.buffer")
    elif compaction["buffer"] != TARGET_COMPACTION["buffer"]:
        conflicts.append(f"buffer={fmt(compaction['buffer'])}")

    keep = compaction.get("keep")
    if keep is None:
        changes.append("compaction.keep")
    elif not isinstance(keep, dict):
        conflicts.append(f"keep={fmt(keep)}")
    elif "tokens" not in keep:
        changes.append("compaction.keep.tokens")
    elif keep["tokens"] != TARGET_COMPACTION["keep"]["tokens"]:
        conflicts.append(f"keep.tokens={fmt(keep['tokens'])}")

    if conflicts:
        print("different:" + ",".join(conflicts))
        return 0
    if not changes:
        print("present")
        return 0
    if dry_run:
        print("would-add")
        return 0

    if current != model:
        agent_compaction["model"] = model
    if "auto" not in compaction:
        compaction["auto"] = TARGET_COMPACTION["auto"]
    if "background" not in compaction:
        compaction["background"] = TARGET_COMPACTION["background"]
    if "buffer" not in compaction:
        compaction["buffer"] = TARGET_COMPACTION["buffer"]
    if keep is None:
        compaction["keep"] = {"tokens": TARGET_COMPACTION["keep"]["tokens"]}
    elif "tokens" not in keep:
        keep["tokens"] = TARGET_COMPACTION["keep"]["tokens"]
    data["compaction"] = compaction

    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("added")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
