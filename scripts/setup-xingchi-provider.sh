#!/usr/bin/env bash
# setup-xingchi-provider.sh — thêm provider custom Xingchi (api.xingchiapi.com)
# nếu máy chưa có. API key KHÔNG nằm trong repo: khi chưa có key, provider được
# thêm với key tạm PASTE_YOUR_XINGCHI_API_KEY để người dùng tự dán key thật sau
# (web UI, `bash scripts/login.sh xingchi`, hoặc `magpie provider key xingchi`).
# Endpoint Responses / stream=only / header Codex CLI và thông số model do
# setup-model-settings.sh đặt (bootstrap.sh và finish.sh đều gọi script đó).
#
#   bash scripts/setup-xingchi-provider.sh
#   XINGCHI_API_KEY=sk-… bash scripts/setup-xingchi-provider.sh   # điền key sẵn
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH"; exit 1; }

PROVIDER="xingchi"
PLACEHOLDER="PASTE_YOUR_XINGCHI_API_KEY"
CONF="$HOME/.config/magpie/providers.json"
CODEX_UA='codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455'

if magpie provider show "$PROVIDER" >/dev/null 2>&1; then
  say "đã có Xingchi ($PROVIDER)"
else
  KEY="${XINGCHI_API_KEY:-}"
  say "thêm provider Xingchi (custom)…"
  if magpie provider add "$PROVIDER" \
      url=https://api.xingchiapi.com \
      responses=https://api.xingchiapi.com \
      models=gpt-6.3-astra \
      name=Xingchi icon=generic \
      key="$PLACEHOLDER" >/dev/null 2>&1; then
    ok "Xingchi → $PROVIDER · model xingchi/gpt-6.3-astra"
  else
    warn "không thêm được Xingchi — chạy tay:"
    warn "  magpie provider add xingchi url=https://api.xingchiapi.com responses=https://api.xingchiapi.com models=gpt-6.3-astra name=Xingchi icon=generic key=<API_KEY>"
    exit 1
  fi
  if [ -n "$KEY" ]; then
    if printf '%s\n' "$KEY" | magpie provider key "$PROVIDER" - >/dev/null 2>&1; then
      ok "đã lưu API key Xingchi từ XINGCHI_API_KEY"
    else
      warn "không lưu được API key Xingchi từ XINGCHI_API_KEY"
    fi
  fi
fi

# Luôn đảm bảo cổng Responses + stream-only + bộ header preset Codex CLI
# (Connection → Headers → Presets → Codex CLI) qua được relay Xingchi.
# routing=order: giữ thứ tự key, KHÔNG xoay vòng (Xingchi cảnh báo chặn
# multi-key rotation và yêu cầu giữ context cache).
if magpie provider set "$PROVIDER" \
    responses=https://api.xingchiapi.com stream=only \
    header.User-Agent="$CODEX_UA" \
    header.originator=codex_cli_rs \
    header.version=0.167.0 \
    routing=order >/dev/null 2>&1; then
  ok "Xingchi: responses + stream=only + header Codex CLI (codex_cli_rs/0.167.0) + routing=order"
else
  warn "Xingchi: không đặt được endpoint Responses/stream/header Codex/routing"
fi
# limit-rest=both: khi bị 429 thì cho key nghỉ (tối đa limit-rest-cap 5m) và để group
# chuyển sang fallback khác, thay vì không rest rồi gọi dồn tiếp vào key đang nghẽn.
if magpie provider limit-rest "$PROVIDER" both >/dev/null 2>&1; then
  ok "Xingchi: limit-rest=both (nghỉ tối đa limit-rest-cap khi bị 429)"
else
  warn "Xingchi: không đặt được limit-rest=both"
fi
if magpie provider limit-rest-cap "$PROVIDER" 5m >/dev/null 2>&1; then
  ok "Xingchi: limit-rest-cap=5m"
else
  warn "Xingchi: không đặt được limit-rest-cap=5m"
fi
if magpie provider retry-in-place "$PROVIDER" no >/dev/null 2>&1; then
  ok "Xingchi: retry-in-place=no"
else
  warn "Xingchi: không đặt được retry-in-place=no"
fi
if magpie provider retries "$PROVIDER" count=0 >/dev/null 2>&1; then
  ok "Xingchi: retries count=0"
else
  warn "Xingchi: không đặt được retries count=0"
fi
if magpie model api xingchi/gpt-6.3-astra responses >/dev/null 2>&1; then
  ok "xingchi/gpt-6.3-astra: Responses API"
else
  warn "xingchi/gpt-6.3-astra: không đặt được API responses (chạy lại sau khi có model/key)"
fi
magpie model api xingchi/gpt-6.1-sol responses >/dev/null 2>&1 \
  && ok "xingchi/gpt-6.1-sol: Responses API" || true

# Nhắc dán key nếu key đang là placeholder hoặc rỗng.
key_now="$(python3 - "$CONF" <<'PY' 2>/dev/null || true
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    for p in d.get("providers", []):
        if p.get("id") == "xingchi":
            print(p.get("key", ""))
            break
except Exception:
    pass
PY
)"
if [ -z "$key_now" ] || [ "$key_now" = "$PLACEHOLDER" ]; then
  say ""
  say "API key chưa có — dán key thật (không nằm trong repo):"
  say "  bash scripts/login.sh xingchi"
  say "  hoặc: magpie provider key xingchi <key>"
  say "  hoặc: openmagpie → Settings → Providers → Xingchi → sửa API key"
fi
exit 0
