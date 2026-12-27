#!/usr/bin/env bash
# xingchi-link.sh — đăng nhập 星驰 Xingchi (plugin magpie-plugin-xingchi) vào
# magpie khi magpie chạy trên máy headless (Cloud Shell, VPS, container) và
# trình duyệt của bạn ở máy khác.
#
#   bash scripts/xingchi-link.sh              mở trang đăng nhập, in link
#   bash scripts/xingchi-link.sh --status     phiên còn sống không, link
#   bash scripts/xingchi-link.sh --watch      chờ tới khi đăng nhập xong
#   bash scripts/xingchi-link.sh --cancel     tắt trang + tunnel
#
# Plugin Xingchi có 3 cách đăng nhập: Chrome trên máy chạy magpie (không dùng
# được trên máy headless), API key (chỉ 1 model, không điểm danh được), và
# "Xingchi 网页令牌" (access_token/refresh_token của panel — đủ model, điểm danh,
# hạn mức). Trang này nhận token từ trình duyệt của bạn rồi tự chạy
# `magpie plugin login xingchi 3` để lưu tài khoản (kèm panel token).
#
# Vì sao có cloudflared: trang local được phục vụ qua Cloud Shell preview, mà
# preview đòi đăng nhập Google nên fetch từ xingchiapi.com (origin khác) không
# tới được server (Safari chặn cookie bên thứ ba, fetch không gửi cookie Google).
# cloudflared quick tunnel mở một URL https công khai (trycloudflare.com) cho
# server local, để userscript/Console gửi token thẳng về mà không cần cookie.
#
# Trang sống 30 phút (mặc định); hết thì chạy lại script.
set -uo pipefail

PATH="$HOME/.local/bin:$PATH"
export PATH

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE="$HOME/.local/state/magpie/xingchi-signin"
LOG="$STATE/server.log"
PIDF="$STATE/pid"
KEYF="$STATE/key"
STATEF="$STATE/state.json"
CFPID="$STATE/cf.pid"
CFLOG="$STATE/cf.log"
CFURLF="$STATE/cf.url"
PORT="${XINGCHI_PAGE_PORT:-3456}"

say()  { printf '  %s\n' "$*"; }
bold() { printf '  \033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }

alive() { [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF" 2>/dev/null)" 2>/dev/null; }
cf_alive() { [ -f "$CFPID" ] && kill -0 "$(cat "$CFPID" 2>/dev/null)" 2>/dev/null; }

ensure_node() {
  command -v node >/dev/null 2>&1 && return 0
  for nd in /usr/local/nvm/versions/node/v*/bin "$HOME"/.nvm/versions/node/v*/bin; do
    [ -x "$nd/node" ] && { export PATH="$nd:$PATH"; return 0; }
  done
  export NVM_DIR="${NVM_DIR:-/usr/local/nvm}"
  # shellcheck disable=SC1091
  [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" --no-use && nvm use default >/dev/null 2>&1
  command -v node >/dev/null 2>&1
}

ensure_plugin() {
  command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH — chạy bootstrap.sh trước"; return 1; }
  local out
  out="$(magpie plugin list --json 2>/dev/null || true)"
  [[ "$out" == *"magpie-plugin-xingchi"* ]] && return 0
  say "chưa có plugin magpie-plugin-xingchi — đang cài từ GitHub…"
  if magpie plugin add github:2228293026/magpie-plugin-xingchi >/dev/null 2>&1; then
    ok "đã cài plugin magpie-plugin-xingchi"
    return 0
  fi
  warn "không cài được plugin — chạy tay: magpie plugin add github:2228293026/magpie-plugin-xingchi"
  return 1
}

ensure_cloudflared() {
  local bin
  bin="$(command -v cloudflared 2>/dev/null || true)"
  if [ -z "$bin" ]; then
    [ -x "$HOME/.local/bin/cloudflared" ] && bin="$HOME/.local/bin/cloudflared"
  fi
  if [ -z "$bin" ]; then
    printf '  chưa có cloudflared — đang tải về ~/.local/bin/cloudflared…\n' >&2
    mkdir -p "$HOME/.local/bin"
    local arch="amd64"
    [ "$(uname -m)" = "aarch64" ] && arch="arm64"
    curl -fsSL -m 120 -o "$HOME/.local/bin/cloudflared" \
      "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${arch}" \
      || return 1
    chmod +x "$HOME/.local/bin/cloudflared"
    bin="$HOME/.local/bin/cloudflared"
  fi
  printf '%s' "$bin"
}

kill_cf() {
  local pid
  pid="$(cat "$CFPID" 2>/dev/null || true)"
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
    sleep 0.3
    kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null
  fi
  rm -f "$CFPID" "$CFURLF"
}

cleanup() {
  local pid
  kill_cf
  pid="$(cat "$PIDF" 2>/dev/null || true)"
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
    sleep 0.4
    kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null
  fi
  rm -f "$PIDF" "$KEYF" "$STATEF"
}

free_port() { # <bắt đầu> — in cổng trống đầu tiên
  local p=$1 n=0
  while [ "$n" -lt 20 ]; do
    if ! ss -ltn 2>/dev/null | grep -qE ":$p\b"; then printf '%s' "$p"; return 0; fi
    p=$((p+1)); n=$((n+1))
  done
  return 1
}

start_tunnel() { # <port> — mở cloudflared quick tunnel, in URL https://*.trycloudflare.com
  local port=$1 bin url n
  bin="$(ensure_cloudflared)" || { warn "không có cloudflared — dùng link Cloud Shell preview (có thể lỗi khi gửi token)"; return 1; }
  kill_cf
  rm -f "$CFLOG"
  setsid "$bin" tunnel --no-autoupdate --url "http://127.0.0.1:$port" >"$CFLOG" 2>&1 </dev/null &
  printf '%s' "$!" > "$CFPID"
  n=0
  while [ "$n" -lt 80 ]; do
    url="$(grep -oE 'https://[a-zA-Z0-9.-]+\.trycloudflare\.com' "$CFLOG" 2>/dev/null | head -1)"
    [ -n "$url" ] && break
    cf_alive || break
    sleep 0.25; n=$((n+1))
  done
  if [ -z "$url" ]; then
    warn "cloudflared không mở được tunnel:"
    tail -8 "$CFLOG" 2>/dev/null | sed 's/^/    /' >&2
    kill_cf
    return 1
  fi
  # chờ tunnel trả lời healthz qua Internet (không cần cookie Google)
  n=0
  while [ "$n" -lt 120 ]; do
    if curl -fsS -m 3 "$url/healthz" >/dev/null 2>&1; then
      printf '%s' "$url" > "$CFURLF"
      printf '%s' "$url"
      return 0
    fi
    cf_alive || break
    sleep 0.5; n=$((n+1))
  done
  warn "tunnel đã mở ($url) nhưng chưa trả lời healthz"
  printf '%s' "$url" > "$CFURLF"
  printf '%s' "$url"
  return 0
}

link() { # <port> <key>
  if [ -f "$CFURLF" ] && [ -s "$CFURLF" ] && cf_alive; then
    printf '%s/?k=%s' "$(cat "$CFURLF")" "$2"
  elif [ -n "${WEB_HOST:-}" ]; then
    printf 'https://%s-%s/?k=%s' "$1" "$WEB_HOST" "$2"
  else
    printf 'http://127.0.0.1:%s/?k=%s' "$1" "$2"
  fi
}

show_link() { # <port> <key>
  local url
  url="$(link "$1" "$2")"
  printf '\n'
  ok "trang đăng nhập 星驰 Xingchi đang chạy"
  printf '\n'
  bold "Link (mở bằng trình duyệt của bạn):"
  printf '\n    %s\n\n' "$url"
  bold "Các bước"
  say "  Trang mở ra có các cách:"
  say "  • iPhone: mở link bằng Safari, làm theo mục “Safari + tiện ích"
  say "    Userscripts” (bạn đã bật sẵn Userscripts trong Cài đặt → Safari →"
  say "    Phần mở rộng). Chrome iOS không chạy được tiện ích/Console."
  say "  • Máy tính: mở xingchiapi.com/dashboard, F12 → Console, dán đoạn mã"
  say "    trên trang (hoặc dán JSON token thủ công)."
  say "  Đăng nhập xingchiapi.com bằng trình duyệt của bạn trước, rồi gửi token."
  say "  Trang tự lưu tài khoản vào magpie (kèm panel token để điểm danh / xem"
  say "  hạn mức). Không cần gửi URL hay token vào chat."
  printf '\n'
  say "Kiểm tra sau khi xong: magpie plugin list | grep -i xingchi"
  say "Trang sống 30 phút; tắt sớm: bash scripts/xingchi-link.sh --cancel"
  printf '\n'
}

start() {
  mkdir -p "$STATE"
  chmod 700 "$STATE" 2>/dev/null
  if alive && cf_alive && [ -s "$CFURLF" ]; then
    local p k
    p="$(cat "$STATE/port" 2>/dev/null || echo "$PORT")"
    k="$(cat "$KEYF" 2>/dev/null || true)"
    if [ -n "$k" ]; then show_link "$p" "$k"; return 0; fi
  fi
  cleanup
  rm -f "$LOG"
  ensure_node || die "không có node. Cài node rồi chạy lại."
  ensure_plugin || true
  PORT="$(free_port "$PORT")" || die "không tìm được cổng trống quanh $PORT"
  local key
  key="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  printf '%s' "$key" > "$KEYF"
  chmod 600 "$KEYF"
  printf '%s' "$PORT" > "$STATE/port"

  XINGCHI_PAGE_KEY="$key" XINGCHI_PAGE_PORT="$PORT" XINGCHI_STATE_DIR="$STATE" \
    setsid node "$HERE/xingchi-login.mjs" >"$LOG" 2>&1 </dev/null &
  printf '%s' "$!" > "$PIDF"

  local n=0
  while [ "$n" -lt 60 ]; do
    curl -fsS -m 1 "http://127.0.0.1:$PORT/healthz" >/dev/null 2>&1 && break
    alive || { warn "trang không khởi động được:"; tail -10 "$LOG" 2>/dev/null | sed 's/^/    /'; cleanup; exit 1; }
    sleep 0.25; n=$((n+1))
  done
  curl -fsS -m 1 "http://127.0.0.1:$PORT/healthz" >/dev/null 2>&1 \
    || { warn "trang không trả lời:"; tail -10 "$LOG" 2>/dev/null | sed 's/^/    /'; cleanup; exit 1; }

  start_tunnel "$PORT" >/dev/null || true
  show_link "$PORT" "$key"
}

result() { # 0 = đã xong hoặc lỗi (đã in), 1 = chưa
  [ -f "$STATEF" ] || return 1
  local st
  st="$(python3 - "$STATEF" <<'PY' 2>/dev/null || true
import json,sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8"))
    print(d.get("state",""))
except Exception:
    pass
PY
)"
  case "$st" in
    done)
      printf '\n'
      local acct
      acct="$(python3 - "$STATEF" <<'PY' 2>/dev/null || true
import json,sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8"))
    print(d.get("account","") or "")
except Exception:
    pass
PY
)"
      ok "đã đăng nhập 星驰 Xingchi${acct:+ — $acct}"
      say "  kiểm tra: magpie plugin list | grep -i xingchi"
      printf '\n'
      return 0 ;;
    failed)
      local err
      err="$(python3 - "$STATEF" <<'PY' 2>/dev/null || true
import json,sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8"))
    print(d.get("error","") or "")
except Exception:
    pass
PY
)"
      warn "${err:-đăng nhập thất bại}"
      return 0 ;;
  esac
  return 1
}

do_watch() {
  if ! alive; then
    result && return 0
    die "không có phiên nào đang chạy — chạy bash scripts/xingchi-link.sh để mở"
  fi
  say "đang chờ bạn đăng nhập trên trang… Ctrl-C để dừng."
  local n=0
  while [ "$n" -lt 3600 ]; do
    result && { cleanup; return 0; }
    alive || { result || warn "trang đã tắt mà chưa đăng nhập"; return 1; }
    sleep 1; n=$((n+1))
  done
  warn "hết 30 phút vẫn chưa xong."
}

case "${1:-}" in
  ""|--start)  start ;;
  --status)
    if alive; then
      show_link "$(cat "$STATE/port" 2>/dev/null || echo "$PORT")" "$(cat "$KEYF" 2>/dev/null || true)"
    else
      result || warn "không có phiên nào đang chạy"
    fi ;;
  --link)
    alive || die "chưa chạy — bash scripts/xingchi-link.sh"
    link "$(cat "$STATE/port")" "$(cat "$KEYF")"; printf '\n' ;;
  --watch)     do_watch ;;
  --cancel)    cleanup; ok "đã tắt trang" ;;
  -h|--help)   sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//' ;;
  *)           printf 'tham số lạ: %s (xem --help)\n' "$1" >&2; exit 2 ;;
esac
