#!/usr/bin/env bash
# setup-pi-providers.sh — cài 7 provider Pi - * (Inference API chính thức của
# FreePi, xác thực bằng API key) từ thư mục providers/ trong repo.
#
# API key KHÔNG nằm trong repo: sau khi cài, provider xuất hiện ở trạng thái
# "not signed in"; người dùng tự dán key qua web UI hoặc `magpie plugin login`.
#
#   bash scripts/setup-pi-providers.sh
#   bash scripts/setup-pi-providers.sh --sync   # nạp lại cả plugin đã cài
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYNC=0
[ "${1:-}" = "--sync" ] && SYNC=1

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH"; exit 1; }

# slug trong providers/ : thư mục cài dưới ~/.local/src : provider id : tên hiển thị
PROVIDERS=(
  "pi-leader:FreePiLogin8:freepi8:Pi - Leader"
  "pi-reviewer:PiReviewer:pi-reviewer:Pi - Reviewer"
  "pi-reviewer-plan:PiReviewerPlan:pi-reviewer-plan:Pi - Reviewer Plan"
  "pi-coder:PiCoder:pi-coder:Pi - Coder"
  "pi-tester:PiTester:pi-tester:Pi - Tester"
  "pi-tester2:PiTester2:pi-tester2:Pi - Tester 2"
  "pi-tester3:PiTester3:pi-tester3:Pi - Tester 3"
)

installed="$(magpie plugin list 2>/dev/null || true)"
rc=0

for entry in "${PROVIDERS[@]}"; do
  IFS=':' read -r slug localdir provider display <<< "$entry"
  src="$REPO_DIR/providers/$slug"
  dest="$HOME/.local/src/$localdir"

  if [ ! -f "$src/package.json" ]; then
    warn "thiếu $src/package.json — bỏ qua $display"
    rc=1
    continue
  fi

  mkdir -p "$dest"
  cp -R "$src/." "$dest/"

  if [ "$SYNC" = 0 ] && printf '%s\n' "$installed" | grep -q -- "$provider"; then
    say "đã có $display ($provider)"
    continue
  fi

  say "cài $display ($provider) từ $dest…"
  if magpie plugin add "$dest" >/dev/null 2>&1; then
    ok "$display → $provider"
  else
    warn "không cài được $display — chạy tay: magpie plugin add $dest"
    rc=1
  fi
done

say ""
say "Provider Pi - * đã cài. API key không nằm trong repo — dán key trong web UI:"
say "  openmagpie → Settings → Providers → Add provider → From plugins"
say "  chọn Pi - Leader / Pi - Reviewer / Pi - Reviewer Plan / Pi - Coder / Pi - Tester / Pi - Tester 2 / Pi - Tester 3"
say "hoặc: magpie plugin login <provider-id>"
exit "$rc"
