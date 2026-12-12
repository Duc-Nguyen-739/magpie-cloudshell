#!/usr/bin/env bash
# setup-project-agents.sh — cài 7 agent (leader + review, reviewplan, coder,
# tester, tester2, tester3) vào `.opencode/agents/` của MỘT repo, để repo đó
# mang theo agent riêng thay vì dùng bản toàn máy ở ~/.config/opencode/agents.
# Với --profile, nguồn là config/profiles/<tên>/agents (bộ agent riêng của project).
#
# Model KHÔNG bị ghim bởi repo: mỗi file có dòng `model:`, sửa theo group/model
# máy đang có. Khi máy chưa có group/model đó, script tự lùi về group/leader
# (bỏ qua bằng --no-model-check).
#
#   bash scripts/setup-project-agents.sh <đường-dẫn-repo>
#   bash scripts/setup-project-agents.sh .              # repo hiện tại
#   bash scripts/setup-project-agents.sh . --sync       # cập nhật file đã có (backup)
#   bash scripts/setup-project-agents.sh . --dry-run    # chỉ in việc sẽ làm
#   bash scripts/setup-project-agents.sh . --no-model-check
#   bash scripts/setup-project-agents.sh ~/spx-exception-handling \
#        --profile spx-exception-handling --sync
set -uo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.npm-global/bin:$PATH"

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 2; }

usage() {
  cat <<'EOF'
dùng: bash scripts/setup-project-agents.sh [REPO] [tuỳ chọn]

REPO                thư mục repo đích (mặc định: thư mục hiện tại)
--sync              cập nhật cả file đã có: backup trong
                    REPO/.opencode/agents-backups/, giữ dòng model: cục bộ
--dry-run           in ra việc sẽ làm, không ghi gì
--no-model-check    không kiểm tra group/model với magpie, giữ nguyên model:
--profile TÊN       dùng bộ agent riêng của project trong config/profiles/TÊN/agents
                    (thay cho config/agents generic)
-h, --help          in trợ giúp này
EOF
}

PROJECT="."
DRY=0
SYNC=0
CHECK_MODELS=1
PROFILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --sync)           SYNC=1 ;;
    --dry-run)        DRY=1 ;;
    --no-model-check) CHECK_MODELS=0 ;;
    --profile)        PROFILE="${2:-}"; [ -n "$PROFILE" ] || die "--profile cần tên"; shift ;;
    -h|--help)        usage; exit 0 ;;
    -*)               die "tham số không hỗ trợ: $1 (xem --help)" ;;
    *)                PROJECT="$1" ;;
  esac
  shift
done

[ -d "$PROJECT" ] || die "không thấy thư mục: $PROJECT"
PROJECT="$(cd "$PROJECT" && pwd)"
SOURCE="$REPO_DIR/config/agents"
if [ -n "$PROFILE" ]; then
  SOURCE="$REPO_DIR/config/profiles/$PROFILE/agents"
  [ -d "$SOURCE" ] || { say "profile có sẵn:"; ls "$REPO_DIR/config/profiles" 2>/dev/null | sed 's/^/    /'; die "không có profile $PROFILE"; }
fi

TARGET="$PROJECT/.opencode/agents"

say "repo đích : $PROJECT"
say "agent dir : $TARGET"
if [ ! -d "$PROJECT/.git" ] && [ ! -f "$PROJECT/.git" ]; then
  warn "thư mục này không phải git repo — vẫn cài được, chỉ là không commit theo repo"
fi

# Cài/cập nhật 7 profile. sync-agents.py giữ nguyên dòng `model:` của file đích.
sync_args=(--source "$SOURCE" --target "$TARGET")
if [ "$DRY" = 1 ]; then
  sync_args+=(--check)
elif [ "$SYNC" = 1 ]; then
  sync_args+=(--apply --install-missing)
else
  sync_args+=(--install-missing)
fi

if ! command -v python3 >/dev/null 2>&1; then
  die "cần python3 để cài agent profile"
fi
if [ "$DRY" = 1 ]; then
  # --check trả 1 khi lệch/thiếu; đó là thông tin, không phải lỗi của dry-run.
  python3 "$REPO_DIR/scripts/sync-agents.py" "${sync_args[@]}" || rc=$?
  [ "${rc:-0}" = 1 ] || exit "${rc:-0}"
  say ""
  say "[dry-run] không ghi file nào."
  exit 0
fi
python3 "$REPO_DIR/scripts/sync-agents.py" "${sync_args[@]}" || exit $?

# ------------------------------------------------------------------ model
# Model do người dùng chọn. Chỉ lùi về group/leader khi máy thật sự không có
# model/group đang ghi trong file; file không dùng tiền tố magpie/ thì để yên.
if [ "$CHECK_MODELS" = 1 ] && command -v magpie >/dev/null 2>&1; then
  models_now="$(magpie models 2>/dev/null | awk '{print $1}')"
  groups_now="$(magpie groups 2>/dev/null || true)"
  changed=0
  for f in leader review reviewplan coder tester tester2 tester3; do
    [ -f "$TARGET/$f.md" ] || continue
    m="$(sed -n 's/^model: *//p' "$TARGET/$f.md" | head -1)"
    [ -n "$m" ] || continue
    case "$m" in magpie/*) ;; *) continue ;; esac
    mid="${m#magpie/}"
    mid="${mid%%#*}"
    exists=0
    if [ "${mid#group/}" != "$mid" ]; then
      if printf '%s\n' "$groups_now" | grep -Eq "(^|[[:space:]])${mid}([[:space:]]|$)"; then
        exists=1
      fi
    else
      if printf '%s\n' "$models_now" | grep -Fxq "$mid"; then
        exists=1
      fi
    fi
    if [ "$exists" = 0 ]; then
      if printf '%s\n' "$groups_now" | grep -Eq "(^|[[:space:]])group/leader([[:space:]]|$)"; then
        sed -i.bak "s|^model: .*|model: magpie/group/leader|" "$TARGET/$f.md" && rm -f "$TARGET/$f.md.bak"
        warn "$f: máy chưa có $mid — đã lùi về magpie/group/leader"
        changed=1
      else
        warn "$f: máy chưa có $mid và cũng chưa có group/leader — giữ nguyên, sửa tay dòng model:"
      fi
    fi
  done
  [ "$changed" = 0 ] && ok "model của 7 agent đều có trên máy này"
elif [ "$CHECK_MODELS" = 1 ]; then
  warn "chưa có magpie trên PATH — giữ nguyên dòng model:, kiểm tra lại sau khi đăng nhập provider"
fi

say ""
say "Model từng agent = dòng \`model:\` trong $TARGET/*.md — sửa theo group/model"
say "máy này có (model do bạn chọn, repo không ghim)."
say "Mở OpenCode/OpenChamber TRONG repo này (cd $PROJECT) để nhận 7 agent."
say "Muốn commit cho cả repo dùng: git add .opencode/agents (bỏ qua thư mục backups/)."
