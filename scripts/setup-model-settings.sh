#!/usr/bin/env bash
# setup-model-settings.sh — đồng bộ phần cài đặt **theo model** và **theo provider**
# mà `setup-settings.sh` không đụng tới:
#
#   - giá model (input/output/cache read/cache write) — `magpie model price`
#   - context window (input) + max output — `magpie model spec`
#   - reasoning levels — `magpie model efforts` / `--reasoning`
#   - API của model (chat/responses/anthropic/gemini) — `magpie model api`
#   - FreePi: model expose, queue, account-concurrency, routing
#
# Chỉ áp cho model/provider **đang có**; thiếu thì cảnh báo rồi bỏ qua. Chạy lại
# nhiều lần vô hại. Đây là script duy nhất cần chạy lại sau khi đăng nhập provider.
#
#   bash scripts/setup-model-settings.sh
#   bash scripts/setup-model-settings.sh --dry-run
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"

DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

run() {
  if [ "$DRY" = 1 ]; then printf '  \033[2m[dry-run]\033[0m %s\n' "$*" >&2; else "$@"; fi
}

command -v magpie >/dev/null 2>&1 || { echo "chưa có magpie trên PATH" >&2; exit 1; }

models="$(magpie models 2>/dev/null | awk '{print $1}')"
providers="$(magpie providers 2>/dev/null || true)"
has_model()    { printf '%s\n' "$models" | grep -Fxq "$1"; }
has_provider() { printf '%s\n' "$providers" | awk -v id="$1" '{ for (i = 1; i <= NF; i++) if ($i == id) { found = 1; exit } } END { exit !found }'; }
PROVIDER_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/magpie/providers.json"
# provider_lists_model: kiểm tra model có trong cấu hình provider, kể cả khi provider
# đang off (chờ dán key) nên `magpie models` không liệt kê. Chỉ đọc JSON.
provider_lists_model() {
  python3 - "$PROVIDER_CONF" "$1" "$2" <<'PYCFG'
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    sys.exit(1)
pid, mid = sys.argv[2], sys.argv[3]
for p in d.get("providers", []):
    if p.get("id") == pid:
        ms = p.get("models")
        if ms is None:
            sys.exit(1)
        sys.exit(0 if mid in ms else 1)
sys.exit(1)
PYCFG
}
# Header Codex CLI dùng cho relay Omni và KeyRuo (giống nhau trên máy tham chiếu).
CODEX_UA='codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455'

# ------------------------------------------------------------------ giá model
# Giá tính bằng USD / 1 triệu token: in,out,cache-read,cache-write.
# `*/<model>` là giá chung cho mọi provider chưa có giá riêng.
set_price() { # <provider/model|*/model> <in,out,cache-read,cache-write>
  local m=$1 p=$2
  case "$m" in
    *'*'*) ;;
    *) has_model "$m" || { warn "bỏ qua giá $m — model chưa có"; return 0; } ;;
  esac
  if run magpie model price "$m" "$p" >/dev/null 2>&1; then
    ok "giá $m = $p"
  else
    warn "không đặt được giá $m"
  fi
}

say "giá model (input/output/cache)"
set_price '*/deepseek-v4.1-flash'            1,4,0.1,1.25
set_price '*/jev-1.13-free'                  0,0,0,0
set_price 'workbuddy-ai/deepseek-v4.1-flash-sg' 1,4,0.1,1.25
set_price 'workbuddy-ai/glm-5.3-flash'       1,4,0.1,1.25
set_price 'workbuddy-ai/hy3'                 0,0,0,0
set_price 'workbuddy-ai/hy4free'             0,0,0,0

# FreePi là Free Unlimited → đặt giá 0 tường minh cho model 1214 (alias mới và
# id cũ) ở cả bảy tài khoản, thay cho giá chung */deepseek-v4.1-flash.
FREEPI_ALL=(freepi freepi2 freepi3 freepi4 freepi5 freepi6 freepi7)
FREEPI_DEEPSEEK_MODELS=(deepseek-v4.1-flash deepseek-v4.1-flash-1214)
for id in "${FREEPI_ALL[@]}"; do
  for model in "${FREEPI_DEEPSEEK_MODELS[@]}"; do
    has_model "$id/$model" && set_price "$id/$model" 0,0,0,0
  done
done

# -------------------------------------------------------- context / output
# FreePi công bố cho DeepSeek V4.1 Flash 1214 (trang /models/deepseek-v4.1-flash):
# context/input 1.048.576 token, max output 943.718 token. Áp cho cả alias
# `deepseek-v4.1-flash-1214` lẫn id cũ `deepseek-v4.1-flash` ở cả 7 provider.
FREEPI_IDS=(freepi2 freepi3 freepi4 freepi5 freepi6 freepi7)
FREEPI_ALIAS=deepseek-v4.1-flash-1214
# freepi (tài khoản chính) đứng riêng: chỉ đặt routing=drain + 1 slot/tài khoản,
# thêm alias 1214 theo kiểu cộng dồn (+model), không thay danh sách model người
# dùng đã chọn.
FREEPI_MAIN=freepi
# Giữ các model đang expose; đừng để provider models chỉ còn deepseek.
FREEPI_MODELS=(deepseek-v4.1-flash deepseek-v4.1-flash-1214 glm-5.3-flash particle)
FREEPI_EXTRA_MODELS=(glm-5.3-flash particle)
FREEPI_CONTEXT=1048576
FREEPI_OUTPUT=943718
FREEPI_EXTRA_OUTPUT=32768
# Catalog FreePi chỉ khai low/medium/high, nên `max` bị lọc mất nếu chỉ đặt
# `--reasoning`. `--reasoning-override` khai lại danh sách model hỗ trợ để giữ
# `max`; sau đó `--reasoning` mới thu hẹp được còn low/high/max.
FREEPI_EFFORT_OVERRIDE=low,medium,high,max
FREEPI_EFFORTS=low,high,max

# Provider FreePi: một request một lúc mỗi tài khoản, queue 32, không giới hạn RPM.
# Mỗi FreePi có thể có nhiều entry tài khoản trong providers.json nên đặt theo từng account id;
# provider mới đăng nhập có thể chưa có entry → đọc account id từ `magpie accounts`.
freepi_accounts() { # <provider-id> — mỗi tài khoản đang đăng nhập một dòng
  # Dòng `magpie accounts`: "● freepi7 <tên hiển thị> · <account-id> · <quota>".
  # providers.json có thể còn entry cũ đã đăng xuất; đặt concurrency cho entry đó
  # sẽ lỗi, nên lấy danh sách từ `magpie accounts`. Account id có thể chứa dấu
  # cách (freepi hybrid: "Signed in") nên in mỗi id một dòng, không gộp bằng space.
  magpie accounts 2>/dev/null \
    | awk -v id="$1" '$2 == id { n = split($0, a, "·"); if (n >= 2) { gsub(/^[ \t]+|[ \t]+$/, "", a[2]); print a[2] } }' \
    | sort -u
}

# freepi (tài khoản chính): drain một tài khoản hết budget rồi mới sang tài
# khoản kế; mỗi tài khoản 1 request cùng lúc. Danh sách model để người dùng tự
# chọn (máy tham chiếu chỉ expose deepseek-v4.1-flash).
if has_provider "$FREEPI_MAIN"; then
  run magpie provider set "$FREEPI_MAIN" routing=drain >/dev/null 2>&1 \
    && ok "$FREEPI_MAIN: routing=drain" \
    || warn "$FREEPI_MAIN: không đặt được routing=drain"
  while IFS= read -r account; do
    [ -n "$account" ] || continue
    run magpie provider account-concurrency "$FREEPI_MAIN" "$account" 1 >/dev/null 2>&1 \
      && ok "$FREEPI_MAIN/$account: 1 request cùng lúc" \
      || warn "$FREEPI_MAIN/$account: không đặt được account-concurrency"
  done < <(freepi_accounts "$FREEPI_MAIN")
  # Thêm alias 1214 theo kiểu cộng dồn để không mất các model người dùng đã chọn.
  run magpie provider models "$FREEPI_MAIN" "+$FREEPI_ALIAS" >/dev/null 2>&1 \
    && ok "$FREEPI_MAIN: thêm model $FREEPI_ALIAS" \
    || warn "$FREEPI_MAIN: không thêm được model $FREEPI_ALIAS"
else
  say "$FREEPI_MAIN chưa đăng nhập — bỏ qua cấu hình provider"
fi

for id in "${FREEPI_IDS[@]}"; do
  if ! has_provider "$id"; then
    say "$id chưa đăng nhập — bỏ qua cấu hình provider"
    continue
  fi
  run magpie provider models "$id" "${FREEPI_MODELS[@]}" >/dev/null 2>&1 \
    && ok "$id: expose ${FREEPI_MODELS[*]}" \
    || warn "$id: không đặt được danh sách model"
  run magpie provider queue "$id" 32 0 >/dev/null 2>&1 \
    && ok "$id: queue 32, chờ không giới hạn" \
    || warn "$id: không đặt được queue"
  run magpie provider rpm "$id" off >/dev/null 2>&1 \
    && ok "$id: rpm không giới hạn" \
    || warn "$id: không đặt được rpm"
  while IFS= read -r account; do
    [ -n "$account" ] || continue
    run magpie provider account-concurrency "$id" "$account" 1 >/dev/null 2>&1 \
      && ok "$id/$account: 1 request cùng lúc" \
      || warn "$id/$account: không đặt được account-concurrency"
  done < <(freepi_accounts "$id")
done

# Đọc lại danh sách model sau khi expose, rồi mới ghim context/output/vision/efforts.
say ""
say "FreePi — input/output, vision, reasoning"
models="$(magpie models 2>/dev/null | awk '{print $1}')"
for id in "${FREEPI_ALL[@]}"; do
  for model in "${FREEPI_DEEPSEEK_MODELS[@]}"; do
    m="$id/$model"
    if ! has_model "$m"; then
      warn "bỏ qua $m — provider chưa đăng nhập hoặc chưa expose model"
      continue
    fi
    if run magpie model spec "$m" --reasoning-override "$FREEPI_EFFORT_OVERRIDE" >/dev/null 2>&1 \
       && run magpie model spec "$m" --context "$FREEPI_CONTEXT" --output "$FREEPI_OUTPUT" \
            --vision on --reasoning "$FREEPI_EFFORTS" >/dev/null 2>&1; then
      ok "$m: input $FREEPI_CONTEXT · output $FREEPI_OUTPUT · vision on · efforts $FREEPI_EFFORTS"
    else
      warn "$m: không đặt được context/output/efforts"
    fi
  done
done

# GLM-5.3-Flash (vision) và Particle-1 (text-only) giữ context 1.048.576 và
# output 32.768 như trước; Particle-1 tắt vision.
for extra in "${FREEPI_EXTRA_MODELS[@]}"; do
  vision=on
  [ "$extra" = particle ] && vision=off
  for id in "${FREEPI_ALL[@]}"; do
    m="$id/$extra"
    if ! has_model "$m"; then
      warn "bỏ qua $m — chưa expose"
      continue
    fi
    if run magpie model spec "$m" --reasoning-override "$FREEPI_EFFORT_OVERRIDE" >/dev/null 2>&1 \
       && run magpie model spec "$m" --context "$FREEPI_CONTEXT" --output "$FREEPI_EXTRA_OUTPUT" \
            --vision "$vision" --reasoning "$FREEPI_EFFORTS" >/dev/null 2>&1; then
      ok "$m: input $FREEPI_CONTEXT · output $FREEPI_EXTRA_OUTPUT · vision $vision · efforts $FREEPI_EFFORTS"
    else
      warn "$m: không đặt được context/output/efforts"
    fi
  done
done

# --------------------------------------------------------------- Sybil
# Hai model DeepSeek V4.1 Flash của provider sybil; preview miễn phí đến 1/1/2027.
SYBIL_MODELS=(
  "sybil/deepseek-ai/DeepSeek-V4.1-Flash-1214"
  "sybil/deepseek-ai/DeepSeek-V4.1-Flash-1017"
)
for m in "${SYBIL_MODELS[@]}"; do
  set_price "$m" 0,0,0,0
  if has_model "$m"; then
    run magpie model spec "$m" --context 262144 --output 32768 \
        --vision off --reasoning low,medium,high >/dev/null 2>&1 \
      && ok "$m: input 262144 · output 32768 · vision off · efforts low,medium,high" \
      || warn "$m: không đặt được context/output/efforts"
  fi
done

# --------------------------------------------------------------- OpenCode Zen Free
# Model duy nhất provider này expose. Catalog báo context 258.624 nhưng
# DeepSeek V4.1 Flash Free có context thật 1.048.576, output 32.768.
if has_model opencode-zen-free/deepseek-v4.1-flash-free; then
  run magpie model spec opencode-zen-free/deepseek-v4.1-flash-free \
      --context 1048576 --output 32768 >/dev/null 2>&1 \
    && ok "opencode-zen-free/deepseek-v4.1-flash-free: input 1048576 · output 32768" \
    || warn "opencode-zen-free/deepseek-v4.1-flash-free: không đặt được context/output"
fi

# --------------------------------------------------------------- Xingchi
# Relay Xingchi đã tắt /v1/chat/completions cho model OpenAI: phải dùng /v1/responses.
# Cấu hình giống nhau cho xingchi chính và 3 provider Xingchi theo vai
# (reviewer, reviewer-plan, coder): Responses endpoint,
# stream=only, bộ header preset Codex CLI, giá/spec gpt-6.3-astra, tier ultrafast
# cho gpt-6.1-sol. Không đổi routing hay key ở đây; chạy được cả khi provider vai
# đang off chờ dán key.
XINGCHI_PROVIDERS=(xingchi reviewer reviewer-plan coder)
for xp in "${XINGCHI_PROVIDERS[@]}"; do
  has_provider "$xp" || continue
  if run magpie provider set "$xp" responses=https://api.xingchiapi.com \
       stream=only header.User-Agent="$CODEX_UA" header.originator=codex_cli_rs \
       header.version=0.167.0 >/dev/null 2>&1; then
    ok "$xp: responses endpoint + stream=only + header Codex CLI (codex_cli_rs/0.167.0)"
  else
    warn "$xp: không đặt được endpoint Responses/stream/header Codex"
  fi
  if has_model "$xp/gpt-6.3-astra" || provider_lists_model "$xp" gpt-6.3-astra; then
    run magpie model price "$xp/gpt-6.3-astra" 8,40,0.4,10 \
        --tier 272k 16,60,0.8,20 >/dev/null 2>&1 \
      && ok "$xp/gpt-6.3-astra: giá 8/40, cache 0.4/10, tier 272k 16/60" \
      || warn "$xp/gpt-6.3-astra: không đặt được giá"
    run magpie model spec "$xp/gpt-6.3-astra" --context 922000 --output 128000 \
        --vision on --reasoning high,xhigh,max >/dev/null 2>&1 \
      && ok "$xp/gpt-6.3-astra: context 922k · output 128k · vision on · efforts high,xhigh,max" \
      || warn "$xp/gpt-6.3-astra: không đặt được context/output/efforts"
  fi
  if has_model "$xp/gpt-6.1-sol" || provider_lists_model "$xp" gpt-6.1-sol; then
    run magpie model tier "$xp/gpt-6.1-sol" ultrafast >/dev/null 2>&1 \
      && ok "$xp/gpt-6.1-sol: tier ultrafast" \
      || warn "$xp/gpt-6.1-sol: không đặt được tier ultrafast"
  fi
done

# --------------------------------------------------------------- Omni
# Relay Omni là kiểu Codex CLI giống KeyRuo: chỉ nhận /v1/responses với header
# codex_cli_rs (User-Agent/originator/version); bỏ chat để base API là responses.
if has_provider omni; then
  if run magpie provider set omni responses=https://sub.omniai.cc/v1 chat= \
       stream=on header.User-Agent="$CODEX_UA" header.originator=codex_cli_rs \
       header.version=0.167.0 >/dev/null 2>&1; then
    ok "omni: responses-only + header Codex CLI (codex_cli_rs/0.167.0)"
  else
    warn "omni: không đặt được endpoint Responses/header Codex"
  fi
  if has_model omni/gpt-6.3-astra; then
    run magpie model spec omni/gpt-6.3-astra --context 1050000 --output 128000 \
        --vision on --reasoning low,medium,high,xhigh,max >/dev/null 2>&1 \
      && ok "omni/gpt-6.3-astra: context 1050k · output 128k · vision on · efforts low,medium,high,xhigh,max" \
      || warn "omni/gpt-6.3-astra: không đặt được context/output/efforts"
  fi
fi

# --------------------------------------------------------------- KeyRuo
# Relay KeyRuo cũng kiểu Codex CLI: chỉ Responses API + header codex_cli_rs.
if has_provider keyruo; then
  if run magpie provider set keyruo responses=https://api.keyruo.com/v1 chat= \
       header.User-Agent="$CODEX_UA" header.originator=codex_cli_rs \
       header.version=0.167.0 >/dev/null 2>&1; then
    ok "keyruo: responses-only + header Codex CLI (codex_cli_rs/0.167.0)"
  else
    warn "keyruo: không đặt được endpoint Responses/header Codex"
  fi
fi

# --------------------------------------------------------------- API model
# Xingchi (chính + 3 provider vai) ghim model sang Responses API;
# Omni/KeyRuo chỉ có một API (responses) nên magpie tự dùng, không cần ghim.
say ""
say "API model"
for xp in xingchi reviewer reviewer-plan coder; do
  has_provider "$xp" || continue
  for mid in gpt-5.3-codex-spark gpt-6 gpt-6.1-sol gpt-6.3-astra; do
    m="$xp/$mid"
    if ! has_model "$m" && ! provider_lists_model "$xp" "$mid"; then
      continue
    fi
    run magpie model api "$m" responses >/dev/null 2>&1 \
      && ok "$m: responses" \
      || warn "$m: không đặt được API responses"
  done
done

say ""
if [ "$DRY" = 1 ]; then
  say "dry-run: không thay đổi gì."
else
  ok "xong. Xem: magpie model prices · magpie model specs · magpie provider freepi7"
fi
