#!/usr/bin/env bash
# setup-billion-context.sh — cài plugin + config billion-context cho OpenCode.
#
#   bash scripts/setup-billion-context.sh            cài nếu thiếu, giữ config hiện có
#   bash scripts/setup-billion-context.sh --force    ghi đè config (có backup)
#   bash scripts/setup-billion-context.sh --dry-run  chỉ in việc sẽ làm
#   bash scripts/setup-billion-context.sh --start    bật proxy nếu chưa chạy
#
# Config mẫu: config/billion-context.json. Không chứa key; credential `magpie`
# vẫn phải thêm một lần qua web UI (xem cuối script).
set -uo pipefail

export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.npm-global/bin:$PATH"

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FORCE=0
DRY=0
START=0
for a in "$@"; do
  case "$a" in
    --force)   FORCE=1 ;;
    --dry-run) DRY=1 ;;
    --start)   START=1 ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf 'tham số lạ: %s (dùng --force, --dry-run, --start)\n' "$a" >&2; exit 2 ;;
  esac
done

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }

run() {
  if [ "$DRY" = 1 ]; then printf '  \033[2m[dry-run]\033[0m %s\n' "$*" >&2; else "$@"; fi
}

BILI_VERSION="${BILI_VERSION:-0.1.218}"
PREFIX="${BILI_PREFIX:-$HOME/.local}"
BILI_ROOT="$PREFIX/lib/node_modules/billion-context"
CONFIG_DIR="$HOME/.config/billion-context"
CONFIG="$CONFIG_DIR/billion-context.json"
CRED="$CONFIG_DIR/billion-context.json.summary-credentials.json"
TEMPLATE="$REPO_DIR/config/billion-context.json"
PLUGIN_DIR="$HOME/.config/opencode/plugins/billion-context"
PLUGIN="$PLUGIN_DIR/index.js"
# OpenCode V2 dùng opencode.json; bản cũ dùng opencode.jsonc. Chọn file đang có.
if [ -f "$HOME/.config/opencode/opencode.jsonc" ]; then
  OC_CONFIG="$HOME/.config/opencode/opencode.jsonc"
else
  OC_CONFIG="$HOME/.config/opencode/opencode.json"
fi

command -v node >/dev/null 2>&1 || die "chưa có node trên PATH"
command -v npm  >/dev/null 2>&1 || die "chưa có npm trên PATH"
[ -f "$TEMPLATE" ] || die "thiếu config mẫu: $TEMPLATE"

say "billion-context $BILI_VERSION → $PREFIX"

# ---------------------------------------------------------------- package
if [ -f "$BILI_ROOT/dist/agent/opencode-native.js" ]; then
  ok "đã có package: $BILI_ROOT"
else
  say "cài package (npm -g --prefix $PREFIX)…"
  if ! run npm install -g "billion-context@$BILI_VERSION" --prefix "$PREFIX"; then
    warn "cài package thất bại — kiểm tra mạng/quyền ghi $PREFIX"
    exit 1
  fi
  ok "đã cài package"
fi

# ---------------------------------------------------------------- patch
# Reference cap + large-range cap; xem docs/billion-context.md mục 2026-12-05.
PATCHER="$REPO_DIR/scripts/patch-billion-context.py"
if [ -f "$PATCHER" ]; then
  say "patch bundle: reference cap + large-range cap"
  if [ "$DRY" = 1 ]; then
    say "[dry-run] python3 $PATCHER $BILI_ROOT/dist/agent/opencode-native.js"
  elif python3 "$PATCHER" "$BILI_ROOT/dist/agent/opencode-native.js"; then
    ok "bundle đã patch"
  else
    warn "patch bundle thất bại (version mới?) — xem scripts/patch-billion-context.py"
  fi
else
  warn "thiếu $PATCHER — bỏ qua patch bundle"
fi

# ---------------------------------------------------------------- plugin
if [ -f "$PLUGIN" ] && grep -qF "$BILI_ROOT/dist/agent/opencode-native.js" "$PLUGIN" 2>/dev/null; then
  ok "plugin đã trỏ đúng package"
else
  say "tạo plugin shim: $PLUGIN"
  run mkdir -p "$PLUGIN_DIR"
  if [ "$DRY" = 1 ]; then
    say "[dry-run] ghi export default từ $BILI_ROOT/dist/agent/opencode-native.js"
  else
    printf 'export { default } from "%s";\n' "$BILI_ROOT/dist/agent/opencode-native.js" > "$PLUGIN"
    ok "đã tạo plugin shim"
  fi
fi

# ---------------------------------------------------------------- config
if [ -f "$CONFIG" ] && [ "$FORCE" != 1 ]; then
  if cmp -s "$TEMPLATE" "$CONFIG"; then
    ok "config đã khớp mẫu: $CONFIG"
  else
    warn "config hiện có khác mẫu — giữ nguyên; dùng --force để ghi đè (có backup)"
  fi
else
  run mkdir -p "$CONFIG_DIR"
  if [ -f "$CONFIG" ]; then
    backup="$CONFIG.bak-$(date +%Y%m%d-%H%M%S)"
    run cp -a "$CONFIG" "$backup"
    say "backup: $backup"
  fi
  run cp "$TEMPLATE" "$CONFIG"
  run chmod 600 "$CONFIG"
  ok "đã đặt config: $CONFIG"
fi

# ------------------------------------------------- compaction.auto = false
if [ -f "$OC_CONFIG" ]; then
  if grep -q '"compaction"' "$OC_CONFIG"; then
    if grep -Eq '"auto"[[:space:]]*:[[:space:]]*false' "$OC_CONFIG"; then
      ok "OpenCode: compaction.auto=false"
    else
      warn "OpenCode có compaction nhưng auto không false — sửa tay: \"compaction\": {\"auto\": false}"
    fi
  else
    say "thêm compaction.auto=false vào $OC_CONFIG"
    if [ "$DRY" = 1 ]; then
      say "[dry-run] chèn khối compaction"
    else
      python3 - "$OC_CONFIG" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if '"compaction"' not in s:
    s2 = re.sub(r'^\s*\{', '{\n  "compaction": {"auto": false},', s, count=1, flags=re.M)
    if s2 == s:
        raise SystemExit("không tìm thấy dấu { đầu file")
    open(p, "w", encoding="utf-8").write(s2)
PY
      ok "đã thêm compaction.auto=false"
    fi
  fi
else
  warn "chưa có $OC_CONFIG — cài OpenCode trước rồi chạy lại"
fi

# ------------------------------------------- OpenCode nạp plugin billion-context
# OpenCode V2 chỉ nạp plugin khai báo trong `plugins` của opencode.json; shim nằm
# trong ~/.config/opencode/plugins/ không tự được nạp. Giữ nguyên thứ tự cũ, chỉ
# thêm khi thiếu.
if [ -f "$OC_CONFIG" ]; then
  if [ "${OC_CONFIG##*.}" = "json" ]; then
    if [ "$DRY" = 1 ]; then
      if OC_CONFIG="$OC_CONFIG" PLUGIN_DIR="$PLUGIN_DIR" python3 - <<'PY'
import json, os, sys
try:
    data = json.load(open(os.environ["OC_CONFIG"], encoding="utf-8"))
except Exception:
    raise SystemExit(1)
raise SystemExit(0 if os.environ["PLUGIN_DIR"] in (data.get("plugins") or []) else 1)
PY
      then
        ok "OpenCode: billion-context đã có trong plugins"
      else
        say "[dry-run] sẽ thêm billion-context vào plugins"
      fi
    else
      state="$(OC_CONFIG="$OC_CONFIG" PLUGIN_DIR="$PLUGIN_DIR" python3 - <<'PY'
import json, os, sys
p = os.environ["OC_CONFIG"]
plugin = os.environ["PLUGIN_DIR"]
with open(p, encoding="utf-8") as f:
    data = json.load(f)
plugins = data.get("plugins")
if not isinstance(plugins, list):
    plugins = []
if plugin in plugins:
    print("present")
else:
    plugins.append(plugin)
    data["plugins"] = plugins
    with open(p, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("added")
PY
)" || { warn "không đọc/ghi được $OC_CONFIG — thêm tay vào plugins: $PLUGIN_DIR"; state=""; }
      case "$state" in
        added)   ok "OpenCode: đã thêm billion-context vào plugins" ;;
        present) ok "OpenCode: billion-context đã có trong plugins" ;;
      esac
    fi
  else
    warn "OpenCode dùng $OC_CONFIG (JSONC) — thêm tay vào plugins: $PLUGIN_DIR"
  fi
fi

# ---------------------------------------------------------------- port
# 0.1.218: plugin tự sinh proxy trên 18788 mỗi khi mở phiên; 18787 chỉ còn là
# lane chạy tay của bản cũ. Dò 18788 trước, rồi 18787, mặc định 18788.
BILI_PORT="${BILI_PORT:-}"
if [ -z "$BILI_PORT" ]; then
  for p in 18788 18787; do
    if curl -fsS -o /dev/null --max-time 2 "http://127.0.0.1:$p/__bili/" 2>/dev/null; then
      BILI_PORT="$p"; break
    fi
  done
fi
[ -n "$BILI_PORT" ] || BILI_PORT=18788
say "proxy: 127.0.0.1:$BILI_PORT"

# ---------------------------------------------------------------- credential
if [ -f "$CRED" ]; then
  ok "đã có credential file (không đọc/in nội dung)"
else
  warn "chưa có credential 'magpie' — mở http://127.0.0.1:$BILI_PORT/__bili/ → Settings → Credentials → thêm tên 'magpie'"
fi

# ---------------------------------------------------------------- proxy
if curl -fsS -o /dev/null --max-time 2 "http://127.0.0.1:$BILI_PORT/__bili/" 2>/dev/null; then
  if [ "$DRY" = 1 ]; then
    say "[dry-run] POST /__bili/config/reload"
  elif curl -fsS -X POST --max-time 10 "http://127.0.0.1:$BILI_PORT/__bili/config/reload" >/dev/null; then
    ok "đã reload config"
  else
    warn "reload thất bại — xem ~/.local/state/billion-context/bili.log"
  fi
else
  if [ "$START" = 1 ]; then
    say "bật proxy 127.0.0.1:$BILI_PORT…"
    run mkdir -p "$HOME/.local/state/billion-context"
    if [ "$DRY" != 1 ]; then
      nohup "$PREFIX/bin/bili" start --host 127.0.0.1 --port "$BILI_PORT" \
        >>"$HOME/.local/state/billion-context/bili.log" 2>&1 &
      sleep 2
      if curl -fsS -o /dev/null --max-time 2 "http://127.0.0.1:$BILI_PORT/__bili/" 2>/dev/null; then
        ok "proxy đã chạy"
      else
        warn "proxy chưa trả lời — xem ~/.local/state/billion-context/bili.log"
      fi
    fi
  else
    say "proxy chưa chạy. Bật bằng một trong hai:"
    say "  mở một phiên OpenCode (0.1.218 tự bật proxy trên $BILI_PORT)"
    say "  $PREFIX/bin/bili start --host 127.0.0.1 --port $BILI_PORT"
    say "hoặc chạy lại script với --start"
  fi
fi

# ---------------------------------------------------------------- target group
# Config trỏ external summary vào magpie/group/compress; thiếu group thì chain
# bị tắt lúc chạy (chỉ cảnh báo, không lỗi) và model tự viết summary.
if command -v magpie >/dev/null 2>&1; then
  if magpie group compress >/dev/null 2>&1; then
    ok "đã có group/compress (target của external summary)"
  else
    warn "chưa có group/compress — external summary sẽ bị tắt; tạo group (routing=rotate, stays=off) rồi thêm model, xem docs/billion-context.md"
  fi
else
  warn "chưa có magpie trên PATH — bỏ qua kiểm tra group/compress"
fi

say ""
ok "xong. Mở phiên OpenCode mới để plugin nạp."
