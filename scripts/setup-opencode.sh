#!/usr/bin/env bash
# setup-opencode.sh — thêm agent Leader + 6 subagent (review, reviewplan, coder,
# tester, tester2, tester3) vào OpenCode. Cũng cài plugin toàn máy:
# sanitize-inline-data (chặn data URI base64 bị cắt) và
# jev-builtin (tool jev.decide + gate staging/main + screen).
# Plugin leader-gate không còn ở đây: nó đi kèm repo dự án
# (<repo>/.opencode/plugins/leader-gate.js + <repo>/.opencode/leader-gate.json).
# Cài skill Jev `jev-judge` + skill vận hành Leader `leader-ops` + design doc;
# thư viện magpie vẫn do `magpie library`.
#
# Mặc định: agent/AGENTS chỉ cài khi thiếu; plugin/skill/design Jev luôn đồng bộ.
#   --sync     cập nhật cả agent/AGENTS đã có (backup, giữ dòng model cục bộ)
#   --no-mcp   không chạy setup-mcp.sh (dùng khi chỉ muốn đồng bộ agent)
set -uo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$HOME/.config/opencode"
export PATH="$HOME/.opencode/bin:$HOME/.local/bin:$PATH"

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

SYNC=0
NO_MCP=0
MANIFEST=""
while [ $# -gt 0 ]; do
  case "$1" in
    --sync)   SYNC=1 ;;
    --no-mcp) NO_MCP=1 ;;
    --expected-manifest)
      shift
      MANIFEST="${1:-}"
      [ -n "$MANIFEST" ] || { warn "--expected-manifest cần đường dẫn"; exit 2; }
      ;;
    --expected-manifest=*) MANIFEST="${1#*=}" ;;
    -h|--help)
      say "dùng: bash scripts/setup-opencode.sh [--sync] [--no-mcp] [--expected-manifest FILE]"
      exit 0
      ;;
    *)
      warn "tham số không hỗ trợ: $1"
      exit 2
      ;;
  esac
  shift
done

mkdir -p "$CONF/agents"
mkdir -p "$CONF/plugins"
# leader-gate đã chuyển vào repo dự án; dọn bản toàn máy cũ để không nạp hai bản.
rm -f "$CONF/plugins/leader-gate.js" "$CONF/leader-gate.json"
ok "không còn leader-gate toàn máy (gate đi kèm repo dự án)"

# RTK đã bị tắt trong bộ này: gỡ plugin nếu máy từng cài RTK riêng, để lệnh shell
# của mọi agent/phiên giữ output thô và không bị rewrite.
if [ -x "$REPO_DIR/scripts/disable-rtk.sh" ]; then
  bash "$REPO_DIR/scripts/disable-rtk.sh" || warn "không gỡ được plugin RTK — kiểm tra tay"
fi

install -m 644 "$REPO_DIR/config/plugins/sanitize-inline-data.js" "$CONF/plugins/sanitize-inline-data.js"
ok "sanitize-inline-data plugin (mọi data URI base64 inline, kể cả bị cắt ngắn, không lọt vào request)"

install -m 644 "$REPO_DIR/config/plugins/jev-builtin.js" "$CONF/plugins/jev-builtin.js"
ok "jev-builtin plugin (jev.decide + staging/main gate + screen)"

mkdir -p "$CONF/scripts"
install -m 644 "$REPO_DIR/scripts/plan-hash.py" "$CONF/scripts/plan-hash.py"
ok "plan-hash helper (SELF hash cho GATE artifact_hash)"

# Instructions toàn cục của OpenCode (cũng là globalBehaviorPrompt của OpenChamber).
# Chỉ cài khi thiếu; --sync mới cập nhật file đã có (có backup).
SRC_AGENTS="$REPO_DIR/config/opencode/AGENTS.md"
GLOBAL_AGENTS="$CONF/AGENTS.md"
if [ -f "$SRC_AGENTS" ]; then
  if [ ! -f "$GLOBAL_AGENTS" ]; then
    install -m 644 "$SRC_AGENTS" "$GLOBAL_AGENTS"
    ok "AGENTS.md toàn cục (instructions + ngôn ngữ)"
  elif cmp -s "$SRC_AGENTS" "$GLOBAL_AGENTS"; then
    ok "AGENTS.md toàn cục đã khớp"
  elif [ "$SYNC" = 1 ]; then
    cp -a "$GLOBAL_AGENTS" "$GLOBAL_AGENTS.bak-$(date +%Y%m%d-%H%M%S)"
    install -m 644 "$SRC_AGENTS" "$GLOBAL_AGENTS"
    ok "AGENTS.md toàn cục đã cập nhật (backup .bak-…)"
  else
    warn "AGENTS.md toàn cục khác mẫu — giữ nguyên (dùng --sync để cập nhật)"
  fi
else
  warn "thiếu $SRC_AGENTS — bỏ qua AGENTS.md toàn cục"
fi

# Phần Jev: nếu AGENTS.md đã có nhưng thiếu section, append (có backup).
JEV_AGENTS="$REPO_DIR/config/opencode/AGENTS.jev.md"
if [ -f "$GLOBAL_AGENTS" ] && [ -f "$JEV_AGENTS" ] && ! grep -qF "## Lớp trọng tài Jev" "$GLOBAL_AGENTS"; then
  cp -a "$GLOBAL_AGENTS" "$GLOBAL_AGENTS.bak-$(date +%Y%m%d-%H%M%S)"
  printf '\n' >> "$GLOBAL_AGENTS"
  cat "$JEV_AGENTS" >> "$GLOBAL_AGENTS"
  ok "AGENTS.md: đã thêm phần Jev (backup .bak-…)"
fi

install -d "$CONF/skills/jev-judge"
install -m 644 "$REPO_DIR/config/skills/jev-judge/SKILL.md" "$CONF/skills/jev-judge/SKILL.md"
ok "skill jev-judge (protocol gọi Jev)"

install -d "$CONF/skills/leader-ops"
install -m 644 "$REPO_DIR/config/skills/leader-ops/SKILL.md" "$CONF/skills/leader-ops/SKILL.md"
ok "skill leader-ops (điều phối & xử lý lỗi subagent cho Leader)"

install -m 644 "$REPO_DIR/config/opencode/jev-phase3-design.md" "$CONF/jev-phase3-design.md"
ok "jev-phase3-design.md (design + rollback)"


if [ "$SYNC" = 1 ]; then
  if ! command -v python3 >/dev/null 2>&1; then
    warn "cần python3 để --sync"
    exit 1
  fi
  sync_args=(
    --source "$REPO_DIR/config/agents"
    --target "$CONF/agents"
    --apply
    --install-missing
  )
  [ -n "$MANIFEST" ] && sync_args+=(--expected-manifest "$MANIFEST")
  python3 "$REPO_DIR/scripts/sync-agents.py" "${sync_args[@]}" || exit $?
  ok "agent profiles đã đồng bộ (backup, nếu có, trong $CONF/agents-backups/)"
else
  if ! command -v magpie >/dev/null 2>&1; then
    warn "chưa có magpie trên PATH — chạy bash bootstrap.sh trước; bỏ qua bước này"
    exit 1
  fi
fi

models_now=""
groups_now=""
if command -v magpie >/dev/null 2>&1; then
  models_now="$(magpie models 2>/dev/null | awk '{print $1}')"
  groups_now="$(magpie groups 2>/dev/null || true)"
fi
has_model() { printf '%s\n' "$models_now" | grep -Fxq "$1"; }

install_agent() { # <tên>
  local name=$1 src="$REPO_DIR/config/agents/$1.md" dst="$CONF/agents/$1.md"
  if [ -f "$dst" ]; then
    warn "$dst đã có — không ghi đè"
    return 0
  fi
  cp "$src" "$dst"
  # Model riêng của agent; nếu máy chưa có group/model đó thì lùi về group/leader.
  local m mid
  m="$(sed -n 's/^model: *//p' "$dst" | head -1)"
  mid="${m#magpie/}"
  mid="${mid%%#*}"                 # bỏ #low/#high/#max trước khi kiểm tra
  if [ -z "$m" ] || [ -n "${m#magpie/}" ]; then
    ok "$dst"
    return 0
  fi
  if [ "${mid#group/}" != "$mid" ]; then
    local gid="${mid#group/}"
    if ! printf '%s\n' "$groups_now" | awk -v g="group/$gid" '{ for (i = 1; i <= NF; i++) if ($i == g) found = 1 } END { exit !found }'; then
      sed -i "s|^model: .*|model: magpie/group/leader|" "$dst"
      warn "$name: chưa có group/$gid, đã đổi sang magpie/group/leader"
    fi
  elif ! has_model "$mid"; then
    sed -i "s|^model: .*|model: magpie/group/leader|" "$dst"
    warn "$name: không có $mid, đã đổi sang magpie/group/leader"
  fi
  ok "$dst"
}

if [ "$SYNC" = 0 ]; then
  install_agent leader
  install_agent review
  install_agent reviewplan
  install_agent coder
  install_agent tester
  install_agent tester2
  install_agent tester3
fi

# Skill Jev: đã cài `jev-judge` ở trên. Thư viện magpie (13 skill) vẫn do
# `magpie library` quản lý và hand over thành symlink trong ~/.config/opencode/skills;
# không đụng các skill khác.

# --------------------------------------------------------------- MCP servers
if [ "$NO_MCP" = 0 ] && [ -x "$REPO_DIR/scripts/setup-mcp.sh" ]; then
  if command -v magpie >/dev/null 2>&1; then
    bash "$REPO_DIR/scripts/setup-mcp.sh" || warn "setup-mcp.sh lỗi — bỏ qua"
  else
    warn "không có magpie — bỏ qua setup-mcp.sh"
  fi
fi

say ""
say "Provider magpie trong opencode.jsonc do chính magpie ghi khi bạn chạy"
say "'magpie opencode group/leader' — không cần sửa tay. Xem docs/opencode.md."
