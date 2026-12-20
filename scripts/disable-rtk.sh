#!/usr/bin/env bash
# disable-rtk.sh — tắt RTK cho OpenCode/OpenChamber (và gỡ hook Claude Code nếu có).
# Chuyển plugin rtk.ts ra khỏi ~/.config/opencode/plugins/ để OpenCode không nạp;
# backup nằm ở ~/.config/opencode/plugins-disabled/. Không xoá binary rtk, không
# đụng ~/.config/rtk, chạy lại nhiều lần vô hại.
set -uo pipefail

CONF="$HOME/.config/opencode"
DISABLED="$CONF/plugins-disabled"
stamp="$(date +%Y%m%d-%H%M%S)"
found=()
for p in \
  "$CONF/plugins/rtk.ts" \
  "$CONF/plugins/rtk.js" \
  "$CONF/plugin/rtk.ts" \
  "$CONF/plugin/rtk.js"; do
  [ -f "$p" ] && found+=("$p")
done

if [ "${#found[@]}" -gt 0 ]; then
  mkdir -p "$DISABLED"
  moved=0
  for p in "${found[@]}"; do
    ext="${p##*.}"
    name="rtk.$ext.$stamp"
    dest="$DISABLED/$name"
    n=1
    while [ -e "$dest" ]; do dest="$DISABLED/$name.$n"; n=$((n + 1)); done
    mv -- "$p" "$dest" && moved=$((moved + 1))
  done
  printf '  ✓ đã gỡ plugin RTK khỏi OpenCode (%d file, backup trong %s)\n' "$moved" "$DISABLED"
else
  printf '  ✓ RTK plugin OpenCode không có trong %s/plugins\n' "$CONF"
fi

# Claude Code (nếu từng chạy `rtk init -g`): bỏ hook `rtk hook claude`, giữ hook khác.
if [ -f "$HOME/.claude/settings.json" ] && command -v python3 >/dev/null 2>&1; then
  python3 - "$HOME/.claude/settings.json" <<'PY'
import json, shutil, sys, time

path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
except Exception as exc:
    print(f"  ! không đọc được {path}: {exc}", file=sys.stderr)
    raise SystemExit(0)

changed = False
hooks = data.get("hooks") if isinstance(data, dict) else None
if isinstance(hooks, dict):
    for event, entries in list(hooks.items()):
        if not isinstance(entries, list):
            continue
        kept = []
        for entry in entries:
            cmds = entry.get("hooks") if isinstance(entry, dict) else None
            if isinstance(cmds, list) and any(
                isinstance(item, dict) and "rtk hook" in str(item.get("command", ""))
                for item in cmds
            ):
                changed = True
                continue
            kept.append(entry)
        if kept:
            hooks[event] = kept
        else:
            hooks.pop(event, None)

if changed:
    shutil.copy2(path, f"{path}.bak-{time.strftime('%Y%m%d-%H%M%S')}")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("  ✓ đã gỡ hook `rtk hook` khỏi ~/.claude/settings.json (backup .bak-…)")
else:
    print("  ✓ không có hook `rtk hook` trong ~/.claude/settings.json")
PY
fi

# Cảnh báo nếu còn file khác chứa rtk trong thư mục plugin OpenCode.
if command -v find >/dev/null 2>&1; then
  leftover="$(find "$CONF/plugins" "$CONF/plugin" -maxdepth 2 -type f -iname '*rtk*' 2>/dev/null || true)"
  if [ -n "$leftover" ]; then
    printf '  ! vẫn còn file *rtk* trong thư mục plugin:\n%s\n' "$leftover" >&2
  fi
fi
