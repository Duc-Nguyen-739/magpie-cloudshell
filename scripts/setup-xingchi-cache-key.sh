#!/usr/bin/env bash
# setup-xingchi-cache-key.sh — cài/đồng bộ gateway middleware Xingchi Session
# Cache Key (magpie-xingchi-cache-key) cho magpie.
#
# Middleware này chỉ đổi body.prompt_cache_key cho request gửi tới các provider
# `xingchi`, `reviewer`, `reviewer-plan`, `coder` để các
# subagent song song dưới cùng một session cha không dùng chung
# khóa phiên (giảm lỗi 400 session history turn regression / session_turn_limit_exceeded
# của Xingchi). Không đụng provider/model/ladder, không đụng API key, không restart
# gateway (magpie tự hot-reload middleware khi file thay đổi, ~1 giây).
#
#   bash scripts/setup-xingchi-cache-key.sh           # cài/đồng bộ (idempotent)
#   bash scripts/setup-xingchi-cache-key.sh --check   # chỉ kiểm tra, không ghi gì
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"

CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  ! %s\n' "$*" >&2; }

command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH — chạy bootstrap.sh trước"; exit 1; }
command -v python3 >/dev/null 2>&1 || { warn "chưa có python3 trên PATH"; exit 1; }

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_DIR="$REPO_DIR/middlewares/xingchi-cache-key"
DEST_DIR="${XINGCHI_CACHE_KEY_DIR:-$HOME/.local/share/magpie/middlewares/xingchi-cache-key}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}/magpie/plugins.json"
ROLE_PROVIDERS='["xingchi","reviewer","reviewer-plan","coder"]'
WANT_OPTS='{"enabled":true,"providers":["xingchi","reviewer","reviewer-plan","coder"]}'
FILES=("package.json" "xingchi-cache-key.middleware.js")

for f in "${FILES[@]}"; do
  if [ ! -f "$SRC_DIR/$f" ]; then
    warn "thiếu file nguồn của plugin: $SRC_DIR/$f"
    exit 1
  fi
done

# Kiểm tra qua python nhưng CHỈ ĐỌC plugins.json; mọi thay đổi đều qua lệnh `magpie`.
registered() {
  python3 - "$CONF" "$DEST_DIR" <<'PY'
import json, os, sys
conf, dest = sys.argv[1], sys.argv[2]
try:
    with open(conf, encoding="utf-8") as f:
        data = json.load(f)
except Exception:
    sys.exit(1)
for e in data.get("plugins", []):
    if isinstance(e, dict) and os.path.normpath(str(e.get("spec", ""))) == os.path.normpath(dest):
        sys.exit(0)
sys.exit(1)
PY
}

opts_ok() {
  python3 - "$CONF" "$DEST_DIR" <<'PY'
import json, os, sys
conf, dest = sys.argv[1], sys.argv[2]
want_provs = ["xingchi", "reviewer", "reviewer-plan", "coder"]
legacy_provs = ["xingchi-reviewer", "xingchi-reviewer-plan", "xingchi-coder"]
try:
    with open(conf, encoding="utf-8") as f:
        data = json.load(f)
except Exception:
    sys.exit(1)
for e in data.get("plugins", []):
    if isinstance(e, dict) and os.path.normpath(str(e.get("spec", ""))) == os.path.normpath(dest):
        o = e.get("options") or {}
        provs = o.get("providers") if isinstance(o, dict) else None
        ok = (
            isinstance(o, dict) and o.get("enabled") is True and isinstance(provs, list)
            and all(w in provs for w in want_provs)
            and not any(l in provs for l in legacy_provs)
        )
        sys.exit(0 if ok else 1)
sys.exit(1)
PY
}

plugin_on() {
  magpie plugin list 2>/dev/null | grep -F "$DEST_DIR" | head -n 1 | grep -qE '[[:space:]]on[[:space:]]*$'
}

files_in_sync() {
  local f
  for f in "${FILES[@]}"; do
    [ -f "$DEST_DIR/$f" ] && cmp -s "$SRC_DIR/$f" "$DEST_DIR/$f" || return 1
  done
  return 0
}

if [ "$CHECK" = 1 ]; then
  bad=0
  if files_in_sync; then
    ok "file middleware tại $DEST_DIR khớp bản trong repo"
  else
    warn "file middleware chưa đồng bộ với $SRC_DIR — chạy: bash scripts/setup-xingchi-cache-key.sh"
    bad=1
  fi
  if registered; then
    ok "đã đăng ký trong plugins.json"
  else
    warn "chưa đăng ký plugin với magpie — chạy: bash scripts/setup-xingchi-cache-key.sh"
    bad=1
  fi
  if opts_ok; then
    ok "options đúng: enabled=true, providers gồm xingchi + 3 provider vai (reviewer/reviewer-plan/coder)"
  else
    warn "options lệch — chạy lại: bash scripts/setup-xingchi-cache-key.sh"
    bad=1
  fi
  if plugin_on; then
    ok "middleware đang bật (onProvider)"
  else
    warn "middleware chưa bật — chạy: magpie plugin on $DEST_DIR"
    bad=1
  fi
  [ "$bad" = 0 ] && exit 0 || exit 1
fi

# 1. Đồng bộ file vào vị trí cài ổn định ngoài repo (atomic mv để magpie không đọc
# file đang ghi dở). Chỉ thay khi nội dung đổi để tránh hot-reload thừa.
if ! files_in_sync; then
  mkdir -p "$DEST_DIR" || { warn "không tạo được thư mục $DEST_DIR"; exit 1; }
  for f in "${FILES[@]}"; do
    if ! cmp -s "$SRC_DIR/$f" "$DEST_DIR/$f" 2>/dev/null; then
      tmp="$DEST_DIR/.${f}.tmp.$$"
      cp "$SRC_DIR/$f" "$tmp" || { rm -f "$tmp"; warn "không copy được $f"; exit 1; }
      chmod 0644 "$tmp" 2>/dev/null || true
      mv -f "$tmp" "$DEST_DIR/$f" || { rm -f "$tmp"; warn "không thay được $f"; exit 1; }
    fi
  done
  ok "đã đồng bộ middleware vào $DEST_DIR"
else
  say "file middleware đã mới nhất"
fi

# 2. Đăng ký với magpie qua CLI (không sửa tay plugins.json).
if ! registered; then
  say "đăng ký middleware với magpie…"
  if ! magpie plugin add --yes "$DEST_DIR" >/dev/null 2>&1; then
    warn "không add được plugin — chạy tay: magpie plugin add --yes $DEST_DIR"
    exit 1
  fi
  if ! registered; then
    warn "sau khi add vẫn không thấy entry trong plugins.json"
    exit 1
  fi
  ok "đã đăng ký plugin với magpie"
else
  say "plugin đã có trong danh sách của magpie"
fi

# 3. Options mặc định: bật cho xingchi và 3 provider Xingchi theo vai. Merge giữ lại
# key phụ và các provider bổ sung khác nếu ngường dùng tự thêm; chỉ gọi
# `magpie plugin options` khi giá trị cần thiết bị lệch.
if ! opts_ok; then
  merged="$(python3 - "$CONF" "$DEST_DIR" <<'PY'
import json, sys
conf, dest = sys.argv[1], sys.argv[2]
try:
    data = json.load(open(conf, encoding="utf-8"))
except Exception:
    data = {}
out = {}
for e in data.get("plugins", []):
    if isinstance(e, dict) and e.get("spec") == dest and isinstance(e.get("options"), dict):
        out.update(e["options"])
raw_provs = list(out.get("providers")) if isinstance(out.get("providers"), list) else []
legacy_map = {
    "xingchi-reviewer": "reviewer",
    "xingchi-reviewer-plan": "reviewer-plan",
    "xingchi-coder": "coder",
}
provs = []
for p in raw_provs:
    mapped = legacy_map.get(p, p)
    if mapped not in provs:
        provs.append(mapped)
for w in ("xingchi", "reviewer", "reviewer-plan", "coder"):
    if w not in provs:
        provs.append(w)
out["enabled"] = True
out["providers"] = provs
print(json.dumps(out, separators=(",", ":"), ensure_ascii=False))
PY
)"
  if [ -n "$merged" ] && magpie plugin options "$DEST_DIR" "$merged" >/dev/null 2>&1; then
    ok "đã đặt options: enabled=true, providers gồm xingchi + 3 provider vai"
  else
    warn "không đặt được options — chạy tay: magpie plugin options $DEST_DIR '$WANT_OPTS'"
    exit 1
  fi
else
  say "options đã đúng"
fi

# 4. Đảm bảo plugin bật.
if plugin_on; then
  ok "middleware đang bật (onProvider) — magpie áp dụng ngay, không cần restart"
elif magpie plugin on "$DEST_DIR" >/dev/null 2>&1 && plugin_on; then
  ok "đã bật middleware (onProvider) — magpie áp dụng ngay, không cần restart"
else
  warn "plugin chưa bật — chạy: magpie plugin on $DEST_DIR"
  exit 1
fi

exit 0
