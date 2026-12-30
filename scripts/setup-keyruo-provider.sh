#!/usr/bin/env bash
# setup-keyruo-provider.sh — thêm provider custom KeyRuo (api.keyruo.com) nếu máy
# chưa có. API key KHÔNG nằm trong repo: khi chưa có key, provider được thêm với
# key tạm PASTE_YOUR_KEYRUO_API_KEY để người dùng tự dán key thật sau (web UI,
# `bash scripts/login.sh keyruo`, hoặc `magpie provider key keyruo`).
# KeyRuo là relay kiểu Codex CLI: chỉ Responses API, header User-Agent/
# originator/version của codex_cli_rs. Thông số model lấy từ vendor/models.dev.
#
#   bash scripts/setup-keyruo-provider.sh
#   KEYRUO_API_KEY=sk-… bash scripts/setup-keyruo-provider.sh   # điền key sẵn
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH"; exit 1; }

PROVIDER="keyruo"
PLACEHOLDER="PASTE_YOUR_KEYRUO_API_KEY"
CONF="$HOME/.config/magpie/providers.json"
BASE="https://api.keyruo.com/v1"
CODEX_UA='codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455'

if magpie provider show "$PROVIDER" >/dev/null 2>&1; then
  say "đã có KeyRuo ($PROVIDER)"
else
  KEY="${KEYRUO_API_KEY:-}"
  say "thêm provider KeyRuo (custom)…"
  if magpie provider add "$PROVIDER" \
      responses="$BASE" \
      models=gpt-6.3-astra \
      name=KeyRuo icon=generic \
      key="$PLACEHOLDER" >/dev/null 2>&1; then
    ok "KeyRuo → $PROVIDER · model keyruo/gpt-6.3-astra"
  else
    warn "không thêm được KeyRuo — chạy tay:"
    warn "  magpie provider add keyruo responses=$BASE models=gpt-6.3-astra name=KeyRuo icon=generic key=<API_KEY>"
    exit 1
  fi
  if [ -n "$KEY" ]; then
    if printf '%s\n' "$KEY" | magpie provider key "$PROVIDER" - >/dev/null 2>&1; then
      ok "đã lưu API key KeyRuo từ KEYRUO_API_KEY"
    else
      warn "không lưu được API key KeyRuo từ KEYRUO_API_KEY"
    fi
  fi
fi

# Luôn đảm bảo chỉ dùng Responses API + header Codex CLI (giống cấu hình KeyRuo
# đang chạy trên máy tham chiếu).
if magpie provider set "$PROVIDER" \
    responses="$BASE" chat= \
    header.User-Agent="$CODEX_UA" \
    header.originator=codex_cli_rs \
    header.version=0.167.0 >/dev/null 2>&1; then
  ok "KeyRuo: responses-only + header Codex CLI (codex_cli_rs/0.167.0)"
else
  warn "KeyRuo: không đặt được endpoint Responses/header Codex"
fi

# Nhắc dán key nếu key đang là placeholder hoặc rỗng.
key_now="$(python3 - "$CONF" <<'PY' 2>/dev/null || true
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    for p in d.get("providers", []):
        if p.get("id") == "keyruo":
            print(p.get("key", ""))
            break
except Exception:
    pass
PY
)"
if [ -z "$key_now" ] || [ "$key_now" = "$PLACEHOLDER" ]; then
  say ""
  say "API key chưa có — dán key thật (không nằm trong repo):"
  say "  bash scripts/login.sh keyruo"
  say "  hoặc: magpie provider key keyruo <key>"
  say "  hoặc: openmagpie → Settings → Providers → KeyRuo → sửa API key"
fi
exit 0
