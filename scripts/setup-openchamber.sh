#!/usr/bin/env bash
# setup-openchamber.sh — đặt settings giao diện OpenChamber giống máy tham chiếu:
# theme dark, chế độ hiển thị, thông báo, response style, small model…
#
# Chỉ **thêm khoá còn thiếu**, không ghi đè giá trị bạn đã đặt trong UI. Chạy lại
# vô hại. `globalBehaviorPrompt` lấy từ config/opencode/AGENTS.md khi chưa có.
#
# OpenChamber đang chạy sẽ tự ghi settings.json khi thoát, nên script bỏ qua việc
# ghi lúc app đang chạy (giống setup-agents.sh). Đóng OpenChamber rồi chạy lại.
#
#   bash scripts/setup-openchamber.sh
#   bash scripts/setup-openchamber.sh --dry-run
set -uo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OC_DIR="$HOME/.config/openchamber"
OC_SETTINGS="$OC_DIR/settings.json"
SEED="$REPO_DIR/config/openchamber-settings.json"
AGENTS="$REPO_DIR/config/opencode/AGENTS.md"
PORT="${OPENCHAMBER_PORT:-3000}"

# group/free là group tác vụ phụ do người dùng tạo; máy mới có thể chưa có. Chỉ trỏ
# small model vào đó khi group tồn tại, không thì lùi group/compress hoặc mặc định.
GROUPS_NOW="$(magpie groups 2>/dev/null || true)"
have_group() { printf '%s\n' "$GROUPS_NOW" | grep -q "group/$1"; }
HAVE_FREE=0; have_group free && HAVE_FREE=1
HAVE_COMPRESS=0; have_group compress && HAVE_COMPRESS=1

DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

[ -f "$SEED" ] || { warn "thiếu seed: $SEED"; exit 1; }
command -v python3 >/dev/null 2>&1 || { warn "cần python3"; exit 1; }

if curl -fsS -o /dev/null -m 1 "http://127.0.0.1:$PORT/" 2>/dev/null; then
  warn "OpenChamber đang chạy ở cổng $PORT — không ghi settings.json lúc này"
  warn "đóng OpenChamber rồi chạy lại: bash scripts/setup-openchamber.sh"
  exit 0
fi

if [ "$DRY" = 1 ]; then
  OC_SETTINGS="$OC_SETTINGS" SEED="$SEED" AGENTS="$AGENTS" HAVE_FREE="$HAVE_FREE" HAVE_COMPRESS="$HAVE_COMPRESS" python3 - <<'PY'
import json, os
seed = json.load(open(os.environ["SEED"], encoding="utf-8"))
p = os.environ["OC_SETTINGS"]
data = {}
if os.path.exists(p):
    data = json.load(open(p, encoding="utf-8"))
have_free = os.environ.get("HAVE_FREE") == "1"
have_compress = os.environ.get("HAVE_COMPRESS") == "1"
missing = []
for k, v in seed.items():
    if k in ("smallModelOverride", "walkthroughModelOverride") and v == "magpie/group/free" and not have_free:
        if have_compress:
            v = "magpie/group/compress"
        else:
            continue
    if k == "smallModelUseDefault" and not have_free and not have_compress:
        if data.get("smallModelOverride"):
            continue
        v = True
    if k not in data:
        missing.append(k)
if not data.get("globalBehaviorPrompt") and os.path.exists(os.environ["AGENTS"]):
    missing.append("globalBehaviorPrompt")
if missing:
    print("  \033[2m[dry-run]\033[0m thêm:", ", ".join(missing))
else:
    print("  \033[2m[dry-run]\033[0m đã đủ, không đổi gì")
PY
  exit 0
fi

mkdir -p "$OC_DIR"
OC_SETTINGS="$OC_SETTINGS" SEED="$SEED" AGENTS="$AGENTS" HAVE_FREE="$HAVE_FREE" HAVE_COMPRESS="$HAVE_COMPRESS" python3 - <<'PY'
import json, os, sys
seed = json.load(open(os.environ["SEED"], encoding="utf-8"))
p = os.environ["OC_SETTINGS"]
data = {}
if os.path.exists(p):
    try:
        with open(p, encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        print("  ! settings.json hiện tại không đọc được — để nguyên", file=sys.stderr)
        sys.exit(0)
have_free = os.environ.get("HAVE_FREE") == "1"
have_compress = os.environ.get("HAVE_COMPRESS") == "1"
changed = []
for k, v in seed.items():
    if k in ("smallModelOverride", "walkthroughModelOverride") and v == "magpie/group/free" and not have_free:
        if have_compress:
            v = "magpie/group/compress"
        else:
            continue
    if k == "smallModelUseDefault" and not have_free and not have_compress:
        if data.get("smallModelOverride"):
            continue
        v = True
    if k not in data:
        data[k] = v
        changed.append(k)
# Prompt toàn cục của OpenChamber trùng nội dung AGENTS.md toàn cục của OpenCode.
if not data.get("globalBehaviorPrompt"):
    agents = os.environ.get("AGENTS", "")
    if agents and os.path.exists(agents):
        with open(agents, encoding="utf-8") as f:
            data["globalBehaviorPrompt"] = f.read()
        changed.append("globalBehaviorPrompt")
with open(p, "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False, indent=2)
    f.write("\n")
os.chmod(p, 0o600)
if changed:
    print("  \u2713 thêm:", ", ".join(changed))
else:
    print("  \u2713 đã đủ, không đổi gì")
PY
ok "OpenChamber settings: $OC_SETTINGS"
