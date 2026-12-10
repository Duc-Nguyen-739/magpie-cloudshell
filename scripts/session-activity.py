#!/usr/bin/env python3
"""Đọc hoạt động thật của một session từ SQLite, chỉ đọc.

Dùng cho Leader khi con idle: text cuối có thể chỉ là câu kế hoạch, nhưng
session_part cho biết con đã chạy bao nhiêu tool và tool cuối lúc nào.

    python3 scripts/session-activity.py <sessionID>
    python3 scripts/session-activity.py <sessionID> --db /path/opencode.db
"""
import argparse
import json
import os
import sqlite3
import sys
import time
from collections import Counter

DEFAULT_DB = os.path.expanduser("~/.local/share/opencode/opencode.db")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("session_id")
    parser.add_argument("--db", default=DEFAULT_DB)
    parser.add_argument("--now-ms", type=int, default=None)
    args = parser.parse_args()

    if not os.path.exists(args.db):
        print(json.dumps({"ok": False, "error": f"db not found: {args.db}"}))
        return 1

    now_ms = args.now_ms if args.now_ms is not None else int(time.time() * 1000)
    con = sqlite3.connect(f"file:{args.db}?mode=ro", uri=True)
    con.row_factory = sqlite3.Row
    try:
        rows = con.execute(
            "select type, data, time_created from session_part where session_id=? order by time_created",
            (args.session_id,),
        ).fetchall()
    finally:
        con.close()

    counts = Counter(r["type"] for r in rows)
    tools = [r for r in rows if r["type"] == "tool"]
    last = rows[-1] if rows else None
    last_tool = tools[-1] if tools else None
    last_tool_name = None
    if last_tool is not None:
        try:
            last_tool_name = json.loads(last_tool["data"]).get("name")
        except Exception:
            last_tool_name = None

    def age(ms):
        return None if ms is None else round((now_ms - ms) / 1000, 1)

    out = {
        "ok": True,
        "session_id": args.session_id,
        "counts": {k: counts.get(k, 0) for k in ("reasoning", "text", "tool")},
        "tool_count": len(tools),
        "last_part_type": last["type"] if last else None,
        "last_part_age_seconds": age(last["time_created"] if last else None),
        "last_tool_name": last_tool_name,
        "last_tool_age_seconds": age(last_tool["time_created"] if last_tool else None),
    }
    print(json.dumps(out, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
