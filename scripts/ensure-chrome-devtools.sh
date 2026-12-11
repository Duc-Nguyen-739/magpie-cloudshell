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

CFG="$HOME/.config/opencode/opencode.json"

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }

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

# Entry có trong config VÀ file JS của chrome-devtools-mcp mà entry trỏ tới còn
# tồn tại (cache npm có thể bị dọn). Không có OpenCode thì coi như không cần.
mcp_ready() {
  have_opencode || return 0
  [ -f "$CFG" ] || return 1
  python3 - "$CFG" <<'PY' 2>/dev/null
import json, os, sys
try:
    cfg = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(1)
entry = (cfg.get("mcp") or {}).get("chrome-devtools")
if not entry:
    sys.exit(1)
for part in entry.get("command") or []:
    if isinstance(part, str) and part.endswith("chrome-devtools-mcp.js") and not os.path.isfile(part):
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
  if command -v magpie >/dev/null 2>&1; then
    # Direct: mỗi agent có entry riêng để rule permission `chrome-devtools_*`
    # khớp; router shared sẽ giấu tool sau hub magpie.
    magpie library mcp router chrome-devtools direct >/dev/null 2>&1 || true
    magpie library sync >/dev/null 2>&1 || true
  fi
  if ! mcp_ready; then
    setup_mcp="$(find_sibling setup-mcp.sh || true)"
    [ -n "$setup_mcp" ] && bash "$setup_mcp" >/dev/null 2>&1 || true
  fi
fi

have_chrome || die "vẫn thiếu /usr/bin/google-chrome"
have_xvfb || die "vẫn thiếu xvfb-run/Xvfb"
if ! mcp_ready; then
  warn "chưa ghi được entry MCP chrome-devtools — phiên OpenCode mới sẽ thiếu tool"
  exit 1
fi
ok "chrome-devtools sẵn sàng (Chrome headful + Xvfb + MCP direct)"
