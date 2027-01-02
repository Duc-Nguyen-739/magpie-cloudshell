#!/usr/bin/env bash
# login.sh — đăng nhập provider. Phần duy nhất mà con người phải làm.
# Đăng nhập xong, script tự tạo/cập nhật routing group và trỏ agent (finish.sh).
#
#   bash scripts/login.sh              trạng thái từng provider
#   bash scripts/login.sh autoclaw     AutoClaw (Zhipu) — OAuth Google/z.ai
#   bash scripts/login.sh workbuddy    WorkBuddy AI
#   bash scripts/login.sh freepi       FreePi — tài khoản chính (plugin hybrid công khai)
#   bash scripts/login.sh freepi2      FreePi2 — tài khoản FreePi thứ hai (plugin private, nền hybrid)
#   bash scripts/login.sh freepi3      FreePi3 — tài khoản FreePi thứ ba (plugin private, nền hybrid)
#   bash scripts/login.sh freepi4      FreePi4 — tài khoản FreePi thứ tư (plugin private, nền hybrid)
#   bash scripts/login.sh freepi5      FreePi5 — tài khoản FreePi thứ năm (plugin private, nền hybrid)
#   bash scripts/login.sh freepi6      FreePi6 — tài khoản FreePi thứ sáu (plugin private, nền hybrid)
#   bash scripts/login.sh freepi7      FreePi7 — tài khoản FreePi thứ bảy (plugin private, nền hybrid)
#   bash scripts/login.sh qoder        Qoder
#   bash scripts/login.sh zcode        ZCode
#   bash scripts/login.sh sybil        Sybil (dán API key từ sybil.com/keys)
#   bash scripts/login.sh xingchi      Xingchi (dán API key api.xingchiapi.com)
#   bash scripts/login.sh reviewer             Reviewer (1 API key Xingchi riêng cho group/review)
#   bash scripts/login.sh reviewer-plan        Reviewer Plan (1 API key Xingchi riêng cho group/reviewplan)
#   bash scripts/login.sh coder                Coder (1 API key Xingchi riêng cho group/coder)
#   bash scripts/login.sh omni         Omni (dán API key sub.omniai.cc)
#   bash scripts/login.sh keyruo       KeyRuo (dán API key api.keyruo.com)
#   bash scripts/login.sh keys         dán API key (OpenCode Zen, Kilo)
#
#   thêm --no-finish để không tự chạy finish.sh sau khi đăng nhập
set -uo pipefail

export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.npm-global/bin:$PATH"

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
NO_FINISH=0
CLI_FORCE=0
ARGS=()
for a in "$@"; do
  case "$a" in
    --no-finish) NO_FINISH=1 ;;
    --cli)       CLI_FORCE=1 ;;
    *)           ARGS+=("$a") ;;
  esac
done
set -- ${ARGS[@]+"${ARGS[@]}"}
[ $# -eq 0 ] && set -- status
HEADLESS=0

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }

command -v magpie >/dev/null 2>&1 || die "chưa có magpie trên PATH — chạy bash bootstrap.sh trước"

# Sau khi có provider mới: tạo group + trỏ agent, để "đăng nhập là xong".
finish_after() {
  [ "$NO_FINISH" = 1 ] && return 0
  if [ -x "$REPO_DIR/scripts/finish.sh" ]; then
    say ""
    say "cập nhật routing group + agent theo provider vừa có…"
    bash "$REPO_DIR/scripts/finish.sh" || warn "finish.sh lỗi — chạy lại: bash scripts/finish.sh"
  fi
}

status() {
  say "Provider:"
  magpie providers 2>/dev/null | sed 's/^/  /'
  say ""
  say "Tài khoản đã đăng nhập:"
  magpie accounts 2>/dev/null | sed 's/^/  /'
  say ""
  say "Plugin:"
  magpie plugin list 2>/dev/null | sed 's/^/  /'
  say ""
  say "Đăng nhập: bash scripts/login.sh autoclaw|workbuddy|freepi|freepi2|freepi3|freepi4|freepi5|freepi6|freepi7|qoder|zcode|sybil|xingchi|reviewer|reviewer-plan|coder|omni|keyruo|keys"
}

# Server callback của AutoClaw chỉ nghe 127.0.0.1, nên trình duyệt phải ở cùng máy.
# Trên Cloud Shell, cách đã dùng là đăng nhập qua web UI rồi dán Callback URL.
headless_hint() {
  if [ -n "${WEB_HOST:-}" ] || { [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; }; then
    HEADLESS=1
    say ""
    warn "Máy này không có trình duyệt. Cách gọn nhất: đăng nhập qua web UI của magpie."
    say ""
    say "  1. Mở link web UI (đã kèm key):   openmagpie"
    say "  2. Settings → Providers → Add provider → AutoClaw (Zhipu) → Sign in"
    say "     chọn Google hoặc z.ai"
    say "  3. Trang đăng nhập chạy trên 127.0.0.1:<cổng> của máy này. Nếu laptop không mở"
    say "     được link đó, mở cùng đường dẫn qua preview:  https://<cổng>-<WEB_HOST>/"
    say "     (cổng là 18432 / 19654 / 19723 / 53699)"
    say "     Hoặc để script in link hộ:  bash scripts/autoclaw-link.sh --watch"
    say "     Cách chắc chắn (relay + cloudflared):  bash scripts/autoclaw-link.sh --relay"
    say "     rồi gọi callback:                      bash scripts/autoclaw-link.sh --callback '<URL>'"
    say "  4. Uỷ quyền xong, trình duyệt bị đẩy tới http://localhost:<cổng>/auth/callback-…"
    say "     và trang đó KHÔNG load được (localhost là laptop của bạn). Copy nguyên địa"
    say "     chỉ trên thanh địa chỉ, dán vào ô Callback URL trong hộp đăng nhập, Enter."
    say ""
    say "  Chi tiết từng bước: docs/autoclaw-login.md (Cách A2 nếu preview 403)."
    say ""
    say "  Nếu muốn luồng CLI tự khép kín, dùng SSH tunnel (Cách B) từ máy bạn:"
    say "      gcloud cloud-shell ssh --authorize-session \\"
    say "        --ssh-flag=\"-L 18432:127.0.0.1:18432\" \\"
    say "        --ssh-flag=\"-L 19654:127.0.0.1:19654\" \\"
    say "        --ssh-flag=\"-L 19723:127.0.0.1:19723\" \\"
    say "        --ssh-flag=\"-L 53699:127.0.0.1:53699\""
    say "    rồi chạy lệnh login trong phiên SSH đó."
    say ""
  fi
}

case "$1" in
  status)
    status
    ;;

  autoclaw)
    say "AutoClaw (Zhipu) — chọn 1 = Google, 2 = z.ai, rồi làm theo trang mở ra."
    headless_hint
    if [ "$HEADLESS" = 1 ] && [ "$CLI_FORCE" != 1 ]; then
      say "→ Làm theo Cách A ở trên (web UI + dán Callback URL). Không cần chạy CLI."
      say "  Muốn chạy CLI thật thì thêm --cli (mở tunnel trước)."
      exit 0
    fi
    magpie plugin login autoclaw || exit $?
    finish_after
    ;;

  autoclaw-cn)
    say "AutoClaw 国内 — đăng nhập bằng số điện thoại +86 (nhận SMS)."
    magpie plugin login autoclaw-cn || exit $?
    finish_after
    ;;

  workbuddy)
    say "WorkBuddy AI — chọn 'account (browser)' để đăng nhập trên web."
    headless_hint
    if [ "$HEADLESS" = 1 ] && [ "$CLI_FORCE" != 1 ]; then
      say "→ Dùng web UI (Cách A ở trên). Muốn chạy CLI: thêm --cli."
      exit 0
    fi
    magpie plugin login workbuddy-ai || exit $?
    finish_after
    ;;

  freepi|freepi2|freepi3|freepi4|freepi5|freepi6|freepi7)
    case "$1" in
      freepi)  NAME="FreePi";  NUM="chính";   PRIVATE=0 ;;
      freepi2) NAME="FreePi2"; NUM="thứ hai";  PRIVATE=1 ;;
      freepi3) NAME="FreePi3"; NUM="thứ ba";  PRIVATE=1 ;;
      freepi4) NAME="FreePi4"; NUM="thứ tư"; PRIVATE=1 ;;
      freepi5) NAME="FreePi5"; NUM="thứ năm"; PRIVATE=1 ;;
      freepi6) NAME="FreePi6"; NUM="thứ sáu"; PRIVATE=1 ;;
      freepi7) NAME="FreePi7"; NUM="thứ bảy"; PRIVATE=1 ;;
    esac
    PROVIDER="$1"
    if [ "$PRIVATE" = 1 ]; then
      say "$NAME — tài khoản FreePi $NUM, plugin private nền hybrid, kho riêng ~/.$PROVIDER."
    else
      say "$NAME — tài khoản FreePi $NUM, plugin hybrid github:van90bg/magpie-freepi-hybrid."
    fi
    if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
      say ""
      warn "Máy này không có trình duyệt. Đăng nhập qua web UI của magpie:"
      say "  1. openmagpie"
      if [ "$PRIVATE" = 1 ]; then
        say "  2. Settings → Providers → Add provider → From plugins → $NAME"
      else
        say "  2. Settings → Providers → Add provider → $NAME"
      fi
      say "  3. Chọn “Đăng nhập bằng trình duyệt” hoặc “Dán Bearer token”."
      say ""
      say "  (CLI: magpie plugin login $PROVIDER — chỉ khi trình duyệt ở cùng máy.)"
      exit 0
    fi
    magpie plugin login "$PROVIDER" || exit $?
    finish_after
    ;;

  qoder)
    say "Qoder — đăng nhập trên trang của Qoder."
    headless_hint
    if [ "$HEADLESS" = 1 ] && [ "$CLI_FORCE" != 1 ]; then
      say "→ Dùng web UI (Cách A ở trên). Muốn chạy CLI: thêm --cli."
      exit 0
    fi
    magpie plugin login qoder || exit $?
    finish_after
    ;;

  zcode)
    say "ZCode — tuỳ chọn, không bắt buộc."
    magpie plugin login zcode || exit $?
    finish_after
    ;;

  sybil)
    say "Sybil — dán API key tạo tại https://sybil.com/keys"
    say "  (hoặc web UI: openmagpie → Settings → Providers → Add provider → From plugins → Sybil)"
    magpie plugin login sybil || exit $?
    finish_after
    ;;

  xingchi)
    say "Xingchi — dán API key (tạo tại https://api.xingchiapi.com)"
    bash "$REPO_DIR/scripts/setup-xingchi-provider.sh" || true
    if [ -t 0 ]; then
      printf '  API key Xingchi: '
      read -rsp '' xc_key || true
      printf '\n'
    else
      read -r xc_key || true
    fi
    if [ -z "${xc_key:-}" ]; then
      warn "chưa dán API key — bỏ qua"
      exit 1
    fi
    if printf '%s\n' "$xc_key" | magpie provider key xingchi - >/dev/null 2>&1; then
      ok "đã lưu API key Xingchi"
      magpie provider refresh xingchi >/dev/null 2>&1 || true
      magpie provider test xingchi gpt-6.3-astra 2>&1 | tail -3 || true
      finish_after
    else
      warn "không lưu được API key Xingchi"
      exit 1
    fi
    ;;

  reviewer|reviewer-plan|coder|xingchi-reviewer|xingchi-reviewer-plan|xingchi-coder)
    case "$1" in
      reviewer|xingchi-reviewer)           ROLE_PID="reviewer";      ROLE_LABEL="Reviewer" ;;
      reviewer-plan|xingchi-reviewer-plan) ROLE_PID="reviewer-plan"; ROLE_LABEL="Reviewer Plan" ;;
      coder|xingchi-coder)                 ROLE_PID="coder";         ROLE_LABEL="Coder" ;;
    esac
    say "$ROLE_LABEL ($ROLE_PID) — dán 1 API key Xingchi RIÊNG cho vai này (https://api.xingchiapi.com)"
    say "  Mỗi provider chỉ nên có 1 key và không trùng key của provider Xingchi khác (magpie chặn trùng key)."
    bash "$REPO_DIR/scripts/setup-xingchi-role-providers.sh" || true
    if [ -n "${XINGCHI_API_KEY:-}" ]; then
      role_key="$XINGCHI_API_KEY"
      say "  (lấy API key từ biến môi trường XINGCHI_API_KEY)"
    elif [ -t 0 ]; then
      printf '  API key %s: ' "$ROLE_LABEL"
      read -rsp '' role_key || true
      printf '\n'
    else
      read -r role_key || true
    fi
    if [ -z "${role_key:-}" ]; then
      warn "chưa dán API key — bỏ qua"
      exit 1
    fi
    if printf '%s\n' "$role_key" | magpie provider key "$ROLE_PID" - >/dev/null 2>&1; then
      magpie provider on "$ROLE_PID" >/dev/null 2>&1 || warn "không bật được provider $ROLE_PID"
      ok "đã lưu API key và bật $ROLE_PID"
      magpie provider refresh "$ROLE_PID" >/dev/null 2>&1 || true
      finish_after
      say "  Nếu group chưa trỏ tới $ROLE_PID, chạy một lần: bash scripts/setup-xingchi-role-providers.sh --wire-groups"
    else
      warn "không lưu được API key cho $ROLE_PID — kiểm tra key đã được provider nào khác dùng chưa (magpie chặn trùng key)"
      exit 1
    fi
    ;;

  omni)
    say "Omni — dán API key (tạo tại https://sub.omniai.cc)"
    bash "$REPO_DIR/scripts/setup-omni-provider.sh" || true
    if [ -t 0 ]; then
      printf '  API key Omni: '
      read -rsp '' om_key || true
      printf '\n'
    else
      read -r om_key || true
    fi
    if [ -z "${om_key:-}" ]; then
      warn "chưa dán API key — bỏ qua"
      exit 1
    fi
    if printf '%s\n' "$om_key" | magpie provider key omni - >/dev/null 2>&1; then
      ok "đã lưu API key Omni"
      magpie provider refresh omni >/dev/null 2>&1 || true
      magpie provider test omni gpt-6.3-astra 2>&1 | tail -3 || true
      finish_after
    else
      warn "không lưu được API key Omni"
      exit 1
    fi
    ;;

  keyruo)
    say "KeyRuo — dán API key (tạo tại https://api.keyruo.com)"
    bash "$REPO_DIR/scripts/setup-keyruo-provider.sh" || true
    if [ -t 0 ]; then
      printf '  API key KeyRuo: '
      read -rsp '' kr_key || true
      printf '\n'
    else
      read -r kr_key || true
    fi
    if [ -z "${kr_key:-}" ]; then
      warn "chưa dán API key — bỏ qua"
      exit 1
    fi
    if printf '%s\n' "$kr_key" | magpie provider key keyruo - >/dev/null 2>&1; then
      ok "đã lưu API key KeyRuo"
      magpie provider refresh keyruo >/dev/null 2>&1 || true
      magpie provider test keyruo gpt-6.3-astra 2>&1 | tail -3 || true
      finish_after
    else
      warn "không lưu được API key KeyRuo"
      exit 1
    fi
    ;;

  keys)
    say "API key (không cần trình duyệt). Enter để bỏ qua cái nào không có."
    say ""
    printf '  OpenCode Zen key (oc_…): '
    read -r zen || true
    if [ -n "${zen:-}" ]; then
      magpie provider add opencode-zen "$zen" && ok "đã thêm opencode-zen"
    fi
    printf '  Kilo key (eyJ…): '
    read -r kilo || true
    if [ -n "${kilo:-}" ]; then
      magpie provider add kilo "$kilo" && ok "đã thêm kilo"
    fi
    say ""
    say "Kiểm tra: magpie providers && magpie provider test opencode-zen"
    finish_after
    ;;

  -h|--help)
    sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
    ;;

  *)
    die "không biết provider '$1' (autoclaw, autoclaw-cn, workbuddy, freepi, freepi2…freepi7, qoder, zcode, sybil, xingchi, reviewer, reviewer-plan, coder, omni, keyruo, keys, status)"
    ;;
esac
