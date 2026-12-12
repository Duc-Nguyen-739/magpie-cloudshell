#!/usr/bin/env bash
# install.sh — một lệnh cài toàn bộ trên máy mới: tải repo (nếu chưa có) rồi chạy
# bootstrap.sh. Dùng được cả khi đang đứng trong repo.
#
#   bash install.sh
#   bash install.sh --from-source        # build magpie từ repo chính chủ
#   bash install.sh --minimal            # chỉ magpie, bỏ OpenCode/OpenChamber
#   bash install.sh --no-autostart       # không thêm hook vào ~/.bashrc
#   bash install.sh --billion-context    # cài thêm billion-context (mặc định bỏ qua)
#
# Từ máy khác, một dòng:
#   bash <(curl -fsSL https://raw.githubusercontent.com/Duc-Nguyen-739/magpie-cloudshell/master/install.sh)
#
# Biến môi trường:
#   MAGPIE_CLOUD_REPO   URL git khác (fork/private)
#   MAGPIE_CLOUD_DIR    chỗ clone (mặc định ~/.local/src/magpie-cloudshell)
set -euo pipefail

REPO_URL="${MAGPIE_CLOUD_REPO:-https://github.com/Duc-Nguyen-739/magpie-cloudshell.git}"
DIR="${MAGPIE_CLOUD_DIR:-$HOME/.local/src/magpie-cloudshell}"

say() { printf '  %s\n' "$*"; }
die() { printf '  ✗ %s\n' "$*" >&2; exit 1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

# Đang đứng trong repo: khỏi clone.
if [ -f "./bootstrap.sh" ] && [ -d "./config/agents" ]; then
  exec bash ./bootstrap.sh "$@"
fi

command -v git >/dev/null 2>&1 || die "cần git (cài: apt-get install git)"
mkdir -p "$(dirname "$DIR")"

if [ -d "$DIR/.git" ]; then
  say "cập nhật repo: $DIR"
  git -C "$DIR" pull --ff-only || die "git pull thất bại — kiểm tra quyền/mạng rồi chạy lại"
else
  say "clone $REPO_URL"
  say "     → $DIR"
  git clone --depth 1 "$REPO_URL" "$DIR" || die "clone thất bại — repo private thì cần 'gh auth login' hoặc MAGPIE_CLOUD_REPO"
fi

exec bash "$DIR/bootstrap.sh" "$@"
