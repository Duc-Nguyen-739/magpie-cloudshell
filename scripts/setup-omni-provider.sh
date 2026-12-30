#!/usr/bin/env bash
# setup-omni-provider.sh — thêm provider custom Omni (sub.omniai.cc) nếu máy
# chưa có. API key KHÔNG nằm trong repo: khi chưa có key, provider được thêm với
# key tạm PASTE_YOUR_OMNI_API_KEY để người dùng tự dán key thật sau (web UI,
# `bash scripts/login.sh omni`, hoặc `magpie provider key omni`).
# Omni là relay kiểu Codex CLI giống KeyRuo: chỉ Responses API + header
# User-Agent/originator/version của codex_cli_rs. Endpoint Responses và thông số
# model do setup-model-settings.sh đặt (bootstrap.sh và finish.sh đều gọi script đó).
#
#   bash scripts/setup-omni-provider.sh
#   OMNI_API_KEY=sk-… bash scripts/setup-omni-provider.sh   # điền key sẵn
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH"; exit 1; }

PROVIDER="omni"
PLACEHOLDER="PASTE_YOUR_OMNI_API_KEY"
CONF="$HOME/.config/magpie/providers.json"
BASE="https://sub.omniai.cc/v1"
CODEX_UA='codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455'

if magpie provider show "$PROVIDER" >/dev/null 2>&1; then
  say "đã có Omni ($PROVIDER)"
else
  KEY="${OMNI_API_KEY:-}"
  say "thêm provider Omni (custom)…"
  if magpie provider add "$PROVIDER" \
      responses="$BASE" \
      models=gpt-6.3-astra \
      name=Omni icon=generic \
      key="$PLACEHOLDER" >/dev/null 2>&1; then
    ok "Omni → $PROVIDER · model omni/gpt-6.3-astra"
  else
    warn "không thêm được Omni — chạy tay:"
    warn "  magpie provider add omni responses=$BASE models=gpt-6.3-astra name=Omni icon=generic key=<API_KEY>"
    exit 1
  fi
  if [ -n "$KEY" ]; then
    if printf '%s\n' "$KEY" | magpie provider key "$PROVIDER" - >/dev/null 2>&1; then
      ok "đã lưu API key Omni từ OMNI_API_KEY"
    else
      warn "không lưu được API key Omni từ OMNI_API_KEY"
    fi
  fi
fi

# Luôn đảm bảo chỉ dùng Responses API + header Codex CLI (giống KeyRuo);
# bỏ chat để base API là responses, stream=on để không ghim stream-only.
# routing=rotate chia request khi có nhiều key.
if magpie provider set "$PROVIDER" \
    responses="$BASE" chat= stream=on \
    header.User-Agent="$CODEX_UA" \
    header.originator=codex_cli_rs \
    header.version=0.167.0 \
    routing=rotate >/dev/null 2>&1; then
  ok "Omni: responses-only + header Codex CLI (codex_cli_rs/0.167.0) + routing=rotate"
else
  warn "Omni: không đặt được endpoint Responses/header Codex/routing"
fi
# Relay Omni có thể trả 429 (giới hạn nhóm) không kèm Retry-After: đừng để
# magpie nghỉ key 1→2→… phút và thử lại cùng key nhiều lần; chuyển key/group
# kế tiếp ngay để session không treo.
if magpie provider limit-rest "$PROVIDER" quota >/dev/null 2>&1; then
  ok "Omni: limit-rest=quota (429 tạm thời không rest key)"
else
  warn "Omni: không đặt được limit-rest=quota"
fi
if magpie provider limit-rest-cap "$PROVIDER" 5m >/dev/null 2>&1; then
  ok "Omni: limit-rest-cap=5m"
else
  warn "Omni: không đặt được limit-rest-cap=5m"
fi
if magpie provider retry-in-place "$PROVIDER" no >/dev/null 2>&1; then
  ok "Omni: retry-in-place=no"
else
  warn "Omni: không đặt được retry-in-place=no"
fi
if magpie provider retries "$PROVIDER" count=0 >/dev/null 2>&1; then
  ok "Omni: retries count=0"
else
  warn "Omni: không đặt được retries count=0"
fi

# Nhắc dán key nếu key đang là placeholder hoặc rỗng.
key_now="$(python3 - "$CONF" <<'PY' 2>/dev/null || true
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    for p in d.get("providers", []):
        if p.get("id") == "omni":
            print(p.get("key", ""))
            break
except Exception:
    pass
PY
)"
if [ -z "$key_now" ] || [ "$key_now" = "$PLACEHOLDER" ]; then
  say ""
  say "API key chưa có — dán key thật (không nằm trong repo):"
  say "  bash scripts/login.sh omni"
  say "  hoặc: magpie provider key omni <key>"
  say "  hoặc: openmagpie → Settings → Providers → Omni → sửa API key"
fi
exit 0
