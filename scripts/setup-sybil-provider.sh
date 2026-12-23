#!/usr/bin/env bash
# setup-sybil-provider.sh — cài provider Sybil (API OpenAI-compatible của
# sybil.com, xác thực bằng API key) từ thư mục providers/sybil/ trong repo.
#
# API key KHÔNG nằm trong repo: sau khi cài, provider xuất hiện ở trạng thái
# "not signed in"; người dùng tự dán key qua web UI hoặc `magpie plugin login`.
#
#   bash scripts/setup-sybil-provider.sh
#   bash scripts/setup-sybil-provider.sh --sync   # nạp lại plugin đã cài
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYNC=0
[ "${1:-}" = "--sync" ] && SYNC=1

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH"; exit 1; }

SRC="$REPO_DIR/providers/sybil"
DEST="$HOME/.local/src/Sybil"
PROVIDER="sybil"
DISPLAY="Sybil"

if [ ! -f "$SRC/package.json" ]; then
  warn "thiếu $SRC/package.json — bỏ qua $DISPLAY"
  exit 1
fi

mkdir -p "$DEST"
cp -R "$SRC/." "$DEST/"

if [ "$SYNC" = 0 ] && magpie plugin list 2>/dev/null | grep -qF -- "$DEST"; then
  say "đã có $DISPLAY ($PROVIDER)"
else
  say "cài $DISPLAY ($PROVIDER) từ $DEST…"
  if magpie plugin add "$DEST" >/dev/null 2>&1; then
    ok "$DISPLAY → $PROVIDER"
  else
    warn "không cài được $DISPLAY — chạy tay: magpie plugin add $DEST"
    exit 1
  fi
fi

say ""
say "Provider Sybil đã cài. Dán API key (không nằm trong repo):"
say "  openmagpie → Settings → Providers → Add provider → From plugins → Sybil"
say "  hoặc: magpie plugin login sybil"
say "  model: sybil/deepseek-ai/DeepSeek-V4.1-Flash-1214"
say "         sybil/deepseek-ai/DeepSeek-V4.1-Flash-1017"
exit 0
