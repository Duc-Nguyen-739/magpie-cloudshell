#!/usr/bin/env bash
# setup-openchamber.sh — đặt settings giao diện OpenChamber giống máy tham chiếu:
# theme dark, chế độ hiển thị, thông báo, small model…
#
# OpenChamber 2.12 tách settings hồ sơ (profile) sang preferences.json; script
# ghi cả settings.json lẫn preferences.json khi file sau đã có. Chỉ **thêm khoá
# còn thiếu**, không ghi đè giá trị bạn đã đặt trong UI. Chạy lại vô hại.
# `globalBehaviorPrompt` lấy từ config/opencode/AGENTS.md khi chưa có.
#
# OpenChamber đang chạy sẽ tự ghi settings.json/preferences.json khi thoát, nên
# script bỏ qua việc ghi lúc app đang chạy (giống setup-agents.sh). Đóng
# OpenChamber rồi chạy lại.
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
# small/title/walkthrough model vào đó khi group tồn tại, không thì để mặc định.
GROUPS_NOW="$(magpie groups 2>/dev/null || true)"
have_group() { printf '%s\n' "$GROUPS_NOW" | grep -q "group/$1"; }
HAVE_FREE=0; have_group free && HAVE_FREE=1

DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

# Sửa triệt để thẻ bí mật OpenChamber bị khoá vì proxy preview Google thiếu X-Forwarded-Proto.
# Idempotent; chỉ chạy trên Cloud Shell khi ensure (install vẫn ghi script + hook .bashrc an toàn).
if [ "${DRY:-0}" != "1" ]; then
  bash "$REPO_DIR/scripts/openchamber-https-bridge" install || warn "chưa cài được openchamber-https-bridge"
fi

[ -f "$SEED" ] || { warn "thiếu seed: $SEED"; exit 1; }
command -v python3 >/dev/null 2>&1 || { warn "cần python3"; exit 1; }

if curl -fsS -o /dev/null -m 1 "http://127.0.0.1:$PORT/" 2>/dev/null; then
  warn "OpenChamber đang chạy ở cổng $PORT — không ghi settings.json lúc này"
  warn "đóng OpenChamber rồi chạy lại: bash scripts/setup-openchamber.sh"
  exit 0
fi

if [ "$DRY" = 1 ]; then
  OC_SETTINGS="$OC_SETTINGS" SEED="$SEED" AGENTS="$AGENTS" HAVE_FREE="$HAVE_FREE" python3 - <<'PY'
import json, os
seed = json.load(open(os.environ["SEED"], encoding="utf-8"))
p = os.environ["OC_SETTINGS"]
prefs_path = os.path.join(os.path.dirname(p), "preferences.json")
data = {}
if os.path.exists(p):
    data = json.load(open(p, encoding="utf-8"))
prefs = None
if os.path.exists(prefs_path):
    try:
        raw = json.load(open(prefs_path, encoding="utf-8"))
        if isinstance(raw, dict) and raw.get("version") == 1 and isinstance(raw.get("fields"), dict):
            prefs = raw
    except Exception:
        prefs = None
have_free = os.environ.get("HAVE_FREE") == "1"
prefs_values = {}
if prefs:
    prefs_values = {k: v["value"] for k, v in prefs["fields"].items()
                    if isinstance(v, dict) and "value" in v}
merged = {**data, **prefs_values}
registry = os.path.expanduser("~/.npm-global/lib/node_modules/@openchamber/web/build/server/lib/settings/settings-registry.json")
profile_keys = None
if os.path.exists(registry):
    try:
        fields = json.load(open(registry, encoding="utf-8")).get("fields", {})
        profile_keys = {k for k, v in fields.items() if v.get("scope") == "profile"}
    except Exception:
        profile_keys = None
missing_settings = []
missing_prefs = []
for k, v in seed.items():
    if k in ("smallModelOverride", "titleModelOverride", "walkthroughModelOverride") and v == "magpie/group/free" and not have_free:
        continue
    if k == "smallModelUseDefault" and not have_free:
        if merged.get("smallModelOverride"):
            continue
        v = True
    if k not in merged:
        missing_settings.append(k)
    if prefs is not None and (profile_keys is None or k in profile_keys) and k not in prefs["fields"]:
        missing_prefs.append(k)
prompt = merged.get("globalBehaviorPrompt") or ""
if not prompt and os.path.exists(os.environ["AGENTS"]):
    missing_settings.append("globalBehaviorPrompt")
    if prefs is not None:
        missing_prefs.append("globalBehaviorPrompt")
if missing_settings:
    print("  \033[2m[dry-run]\033[0m settings.json thêm:", ", ".join(missing_settings))
if missing_prefs:
    print("  \033[2m[dry-run]\033[0m preferences.json thêm:", ", ".join(missing_prefs))
if not missing_settings and not missing_prefs:
    print("  \033[2m[dry-run]\033[0m đã đủ, không đổi gì")
PY
  exit 0
fi

mkdir -p "$OC_DIR"
OC_SETTINGS="$OC_SETTINGS" SEED="$SEED" AGENTS="$AGENTS" HAVE_FREE="$HAVE_FREE" python3 - <<'PY'
import json, os, sys, time
seed = json.load(open(os.environ["SEED"], encoding="utf-8"))
p = os.environ["OC_SETTINGS"]
prefs_path = os.path.join(os.path.dirname(p), "preferences.json")
data = {}
if os.path.exists(p):
    try:
        with open(p, encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        print("  ! settings.json hiện tại không đọc được — để nguyên", file=sys.stderr)
        sys.exit(0)
if not isinstance(data, dict):
    data = {}

prefs = None
if os.path.exists(prefs_path):
    try:
        with open(prefs_path, encoding="utf-8") as f:
            raw = json.load(f)
        if isinstance(raw, dict) and raw.get("version") == 1 and isinstance(raw.get("fields"), dict):
            prefs = raw
    except Exception:
        prefs = None

registry = os.path.expanduser("~/.npm-global/lib/node_modules/@openchamber/web/build/server/lib/settings/settings-registry.json")
profile_keys = None
if os.path.exists(registry):
    try:
        fields = json.load(open(registry, encoding="utf-8")).get("fields", {})
        profile_keys = {k for k, v in fields.items() if v.get("scope") == "profile"}
    except Exception:
        profile_keys = None

have_free = os.environ.get("HAVE_FREE") == "1"
prefs_values = {}
if prefs:
    prefs_values = {k: v["value"] for k, v in prefs["fields"].items()
                    if isinstance(v, dict) and "value" in v}
merged = {**data, **prefs_values}
changed_settings = []
changed_prefs = []
now_ms = int(time.time() * 1000)

for k, v in seed.items():
    if k in ("smallModelOverride", "titleModelOverride", "walkthroughModelOverride") and v == "magpie/group/free" and not have_free:
        continue
    if k == "smallModelUseDefault" and not have_free:
        if merged.get("smallModelOverride"):
            continue
        v = True
    if k not in merged:
        data[k] = v
        changed_settings.append(k)
        merged[k] = v
    if prefs is not None and (profile_keys is None or k in profile_keys) and k not in prefs["fields"]:
        value = merged.get(k, v)
        prefs["fields"][k] = {"value": value, "updatedAt": now_ms}
        changed_prefs.append(k)

# Prompt toàn cục của OpenChamber trùng nội dung AGENTS.md toàn cục của OpenCode.
prompt = data.get("globalBehaviorPrompt") or merged.get("globalBehaviorPrompt") or ""
if not prompt:
    agents = os.environ.get("AGENTS", "")
    if agents and os.path.exists(agents):
        with open(agents, encoding="utf-8") as f:
            prompt = f.read()
if prompt:
    if not data.get("globalBehaviorPrompt"):
        data["globalBehaviorPrompt"] = prompt
        changed_settings.append("globalBehaviorPrompt")
    if prefs is not None and "globalBehaviorPrompt" not in prefs["fields"]:
        prefs["fields"]["globalBehaviorPrompt"] = {"value": prompt, "updatedAt": now_ms}
        changed_prefs.append("globalBehaviorPrompt")

with open(p, "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False, indent=2)
    f.write("\n")
os.chmod(p, 0o600)
if prefs is not None and changed_prefs:
    with open(prefs_path, "w", encoding="utf-8") as f:
        json.dump(prefs, f, ensure_ascii=False, indent=2)
        f.write("\n")
    os.chmod(prefs_path, 0o600)
if changed_settings:
    print("  \u2713 settings.json thêm:", ", ".join(changed_settings))
if changed_prefs:
    print("  \u2713 preferences.json thêm:", ", ".join(changed_prefs))
if not changed_settings and not changed_prefs:
    print("  \u2713 đã đủ, không đổi gì")
PY
ok "OpenChamber settings: $OC_SETTINGS"
