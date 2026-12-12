#!/usr/bin/env bash
# ensure-chrome-devtools.sh — bảo đảm chrome-devtools MCP chạy được sau khi
# Cloud Shell restart: Chrome thật + Xvfb (gói hệ thống mất theo VM) và entry
# MCP direct trong OpenCode (file trong $HOME nên thường còn).
#
# Idempotent; khi mọi thứ đã có thì im lặng và trả 0 nhanh.
#
#   bash scripts/ensure-chrome-devtools.sh          # cài/ghi lại nếu thiếu
#   bash scripts/ensure-chrome-devtools.sh --check  # chỉ kiểm, exit 1 nếu thiếu
#
# Được gọi từ openchamber/openmagpie trước khi bật OpenChamber, nên mở Cloud
# Shell rồi chạy `openchamber` là chrome-devtools sẵn sàng, không phải cài tay.
set -uo pipefail

export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1

# OpenCode đọc opencode.jsonc trước opencode.json (magpie cũng ghi vào .jsonc khi
# file đó tồn tại). Kiểm cả hai để không báo thiếu oan.
OC_DIR="$HOME/.config/opencode"
if [ -f "$OC_DIR/opencode.jsonc" ]; then
  CFG="$OC_DIR/opencode.jsonc"
else
  CFG="$OC_DIR/opencode.json"
fi

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }

# node/npm có thể không có trên PATH trong shell mới (Cloud Shell dùng nvm).
ensure_node() {
  command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1 && return 0
  local nd
  for nd in /usr/local/nvm/versions/node/v*/bin "$HOME"/.nvm/versions/node/v*/bin; do
    if [ -x "$nd/node" ] && [ -x "$nd/npm" ]; then export PATH="$nd:$PATH"; return 0; fi
  done
  export NVM_DIR="${NVM_DIR:-/usr/local/nvm}"
  # shellcheck disable=SC1091
  [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" --no-use >/dev/null 2>&1 && nvm use default >/dev/null 2>&1
  command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1
}

# Tìm script anh em: bản trong repo, bản copy ở ~/.local/share (bền khi repo bị
# xoá), bản cài trong ~/.local/bin, hoặc repo mặc định của install.sh.
find_sibling() {
  local name=$1 d
  for d in "$SELF_DIR" \
           "$HOME/.local/share/magpie-cloudshell/scripts" \
           "$HOME/.local/src/magpie-cloudshell/scripts" \
           "$HOME/magpie-cloudshell/scripts"; do
    [ -x "$d/$name" ] && { printf '%s' "$d/$name"; return 0; }
  done
  return 1
}

have_chrome() { [ -x /usr/bin/google-chrome ]; }
have_xvfb()   { command -v xvfb-run >/dev/null 2>&1 && command -v Xvfb >/dev/null 2>&1; }

have_opencode() {
  [ -d "$HOME/.config/opencode" ] || command -v opencode >/dev/null 2>&1
}

# Entry có trong config VÀ lệnh MCP trỏ tới một file JS còn tồn tại (cache npm có
# thể bị dọn). opencode.jsonc có thể chứa comment dòng — bỏ trước khi parse.
mcp_ready() {
  have_opencode || return 0
  [ -f "$CFG" ] || return 1
  python3 - "$CFG" <<'PY' 2>/dev/null
import json, os, re, sys
try:
    text = open(sys.argv[1], encoding="utf-8").read()
    text = re.sub(r"^\s*//.*$", "", text, flags=re.M)
    cfg = json.loads(text)
except Exception:
    sys.exit(1)
entry = (cfg.get("mcp") or {}).get("chrome-devtools")
if not entry:
    sys.exit(1)
cmd = entry.get("command") or []
if not cmd:
    sys.exit(1)
for part in cmd:
    if isinstance(part, str) and part.endswith("chrome-devtools-mcp.js"):
        if not os.path.isfile(part):
            sys.exit(1)
        break
else:
    # Entry npx/cũ không trỏ file cục bộ: chấp nhận nếu có executablePath tồn tại
    # hoặc lệnh có chrome-devtools-mcp.
    joined = " ".join(str(p) for p in cmd)
    if "chrome-devtools-mcp" not in joined:
        sys.exit(1)
    for part in cmd:
        if isinstance(part, str) and part.startswith("--executablePath="):
            path = part.split("=", 1)[1]
            if path and not os.path.exists(path):
                sys.exit(1)
sys.exit(0)
PY
}

missing=()
have_chrome || missing+=("chrome")
have_xvfb || missing+=("xvfb")
mcp_ready || missing+=("mcp")

if [ "${#missing[@]}" -eq 0 ]; then
  exit 0
fi

if [ "$CHECK" = 1 ]; then
  warn "chrome-devtools thiếu: ${missing[*]}"
  exit 1
fi

# 1) Chrome + Xvfb — gói hệ thống, mất sau mỗi VM restart.
if ! have_chrome || ! have_xvfb; then
  installer="$(find_sibling install-chrome.sh || true)"
  [ -n "$installer" ] || die "thiếu Chrome/Xvfb và không thấy install-chrome.sh"
  say "thiếu Chrome/Xvfb — cài lại…"
  bash "$installer" || die "cài Chrome/Xvfb thất bại; chạy tay: bash $installer"
fi

# 2) Entry MCP — file trong $HOME thường còn, nhưng sync/router có thể đổi.
if ! mcp_ready; then
  say "thiếu entry MCP chrome-devtools — ghi lại…"
  ensure_node || warn "chưa có node/npm — không cài được chrome-devtools-mcp"
  if command -v magpie >/dev/null 2>&1; then
    # Direct: mỗi agent có entry riêng để rule permission `chrome-devtools_*`
    # khớp; router shared sẽ giấu tool sau hub magpie.
    magpie library mcp router chrome-devtools direct >/dev/null 2>&1 || true
    magpie library sync >/dev/null 2>&1 || true
  fi
  if ! mcp_ready; then
    setup_mcp="$(find_sibling setup-mcp.sh || true)"
    if [ -n "$setup_mcp" ]; then
      say "cài chrome-devtools-mcp (npm) + ghi entry MCP…"
      bash "$setup_mcp" >/dev/null 2>&1 || true
    fi
  fi
fi

have_chrome || die "vẫn thiếu /usr/bin/google-chrome"
have_xvfb || die "vẫn thiếu xvfb-run/Xvfb"
if ! mcp_ready; then
  warn "chưa ghi được entry MCP chrome-devtools — phiên OpenCode mới sẽ thiếu tool"
  exit 1
fi
ok "chrome-devtools sẵn sàng (Chrome headful + Xvfb + MCP direct)"
