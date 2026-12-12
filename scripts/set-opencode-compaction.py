#!/usr/bin/env python3
"""Đặt `agents.compaction.model` trong opencode.jsonc (OpenCode V2).

OpenCode V2 tự viết summary khi nén hội thoại. `agents.compaction.model` chọn
model viết summary; repo trỏ về `group/free` (hoặc `group/compress` khi máy chưa
có free) để lượt nén không dùng model của group chính.

Chỉ thêm khi thiếu. Nếu người dùng đã đặt model khác, giữ nguyên và báo
`different:<model>` — không tự ghi đè lựa chọn của họ. JSONC được chấp nhận: bỏ
comment dòng + dấu phẩy cuối trước khi parse; ghi lại dạng JSON chuẩn.

Dùng:
    set-opencode-compaction.py <opencode.jsonc> <model> [--dry-run]

In ra một dòng:
    added | present | different:<model> | would-add | error:<lý do>
"""

import json
import os
import re
import sys


def main() -> int:
    if len(sys.argv) < 3:
        print("usage: set-opencode-compaction.py <config> <model> [--dry-run]")
        return 2

    path = sys.argv[1]
    model = sys.argv[2]
    dry_run = "--dry-run" in sys.argv[3:]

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

    agents = data.get("agents")
    if agents is None:
        agents = {}
        data["agents"] = agents
    if not isinstance(agents, dict):
        print("error:agents-not-object")
        return 2

    compaction = agents.get("compaction")
    if compaction is None:
        compaction = {}
        agents["compaction"] = compaction
    if not isinstance(compaction, dict):
        print("error:compaction-not-object")
        return 2

    current = compaction.get("model")
    if isinstance(current, dict):
        current = current.get("model")

    if current == model:
        print("present")
        return 0
    if current:
        print(f"different:{current}")
        return 0
    if dry_run:
        print("would-add")
        return 0

    compaction["model"] = model
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("added")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
