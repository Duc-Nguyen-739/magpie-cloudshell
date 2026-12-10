#!/usr/bin/env bash
# install-chrome.sh — cài Chrome thật (headful) + Xvfb để chrome-devtools MCP lái
# được trình duyệt có cookie đăng nhập Google.
#
#   bash scripts/install-chrome.sh
#   bash scripts/install-chrome.sh --check     # chỉ kiểm, không cài
#
# Vì sao cần: Google chặn đăng nhập trong Chrome headless ("This browser or app
# may not be secure"), nên tester3 không mở được webapp GAS bằng
# chrome-headless-shell. Chrome thật chạy dưới xvfb-run vẫn là headful với
# Google nhưng không cần màn hình.
#
# Idempotent: có Chrome + Xvfb rồi thì chỉ in phiên bản và thoát.
set -uo pipefail

CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }

CHROME=/usr/bin/google-chrome

have_chrome() { [ -x "$CHROME" ]; }
have_xvfb()   { command -v xvfb-run >/dev/null 2>&1 && command -v Xvfb >/dev/null 2>&1; }

if have_chrome && have_xvfb; then
  ok "Chrome: $("$CHROME" --version 2>/dev/null | head -1)"
  ok "Xvfb: $(command -v Xvfb)"
  exit 0
fi

if [ "$CHECK" = 1 ]; then
  have_chrome || warn "thiếu $CHROME"
  have_xvfb || warn "thiếu xvfb-run/Xvfb"
  exit 1
fi

command -v apt-get >/dev/null 2>&1 || die "chỉ hỗ trợ Debian/Ubuntu (apt-get)"
if ! sudo -n true 2>/dev/null; then
  die "cần sudo không hỏi mật khẩu — cài tay: sudo apt-get install -y xvfb, rồi tải google-chrome-stable_current_amd64.deb và sudo apt-get install -y ./google-chrome-stable_current_amd64.deb"
fi

if ! have_xvfb; then
  say "cài Xvfb"
  sudo apt-get update -qq || warn "apt-get update lỗi — thử tiếp"
  sudo apt-get install -y xvfb || die "cài xvfb thất bại"
fi

if ! have_chrome; then
  DEB=/tmp/google-chrome-stable_current_amd64.deb
  say "tải Google Chrome stable (.deb)"
  curl -fsSL -o "$DEB" https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb \
    || die "tải Chrome thất bại"
  say "cài Chrome"
  sudo apt-get install -y "$DEB" || die "cài Chrome thất bại"
  rm -f "$DEB"
fi

have_chrome || die "cài xong nhưng không thấy $CHROME"
ok "Chrome: $("$CHROME" --version 2>/dev/null | head -1)"
ok "Xvfb: $(command -v Xvfb)"
say "Bước tiếp: bash scripts/setup-mcp.sh (đăng ký chrome-devtools headful)"
