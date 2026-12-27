#!/usr/bin/env bash
# setup-xingchi-turn-guard.sh — cài + cấu hình plugin xingchi-turn-guard (middleware
# magpie) chỉ cho Xingchi: tự tóm tắt/giữ 30 lượt gần nhất khi hội thoại vượt 85 lượt
# model, tránh lỗi 100 lượt của 星驰. Các provider khác (OpenMinds, Pirten…) không bị
# middleware này đụng tới (tokenProviders/callProviders để trống).
#
#   bash scripts/setup-xingchi-turn-guard.sh
#   bash scripts/setup-xingchi-turn-guard.sh --check   # chỉ kiểm tra
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"

CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH — chạy bootstrap.sh trước"; exit 1; }

SPEC="github:q80480305/xingchi-turn-guard"
OPTS='{"enabled":true,"turnGuardEnabled":true,"mode":"checkpoint","maxTurns":85,"keepRecentTurns":30,"handoffKeepTurns":12,"providers":["xingchi","xingchi-plugin"],"hostPatterns":["xingchiapi.com"],"tokenProviders":[],"callProviders":[],"openMindsTokenBudget":260000,"openMindsFoldStep":50000,"callGuardEnabled":true,"callPolicyVersion":3,"callRotateMinutes":0,"callRotateTurns":75,"pirtenQualityAssistEnabled":true,"callFoldEnabled":true,"callFoldMaxTurns":80,"callFoldKeepTurns":20,"callFoldTokenBudget":240000,"openMindsEnabled":true,"rotateCacheKey":true,"maxDigestChars":18000,"logCompactions":true}'

have_plugin() {
  local out
  out="$(magpie plugin list --json 2>/dev/null || true)"
  [[ "$out" == *"xingchi-turn-guard"* ]]
}

if [ "$CHECK" = 1 ]; then
  if have_plugin; then
    ok "đã cài plugin xingchi-turn-guard"
  else
    warn "chưa cài plugin xingchi-turn-guard — chạy: bash scripts/setup-xingchi-turn-guard.sh"
    exit 1
  fi
  magpie plugin options xingchi-turn-guard 2>/dev/null | python3 -c '
import json,sys
o=json.load(sys.stdin)
want={"providers":["xingchi","xingchi-plugin"],"tokenProviders":[],"callProviders":[],"enabled":True,"turnGuardEnabled":True,"mode":"checkpoint","maxTurns":85,"keepRecentTurns":30}
bad=[k for k,v in want.items() if o.get(k)!=v]
print("  ! options lệch: "+", ".join(bad) if bad else "  ✓ options chỉ áp dụng cho xingchi/xingchi-plugin (turn, 85 lượt)")
sys.exit(1 if bad else 0)
' || exit 1
  exit 0
fi

if have_plugin; then
  say "đã có plugin xingchi-turn-guard"
else
  say "cài plugin xingchi-turn-guard từ GitHub…"
  if magpie plugin add "$SPEC" >/dev/null 2>&1; then
    ok "đã cài plugin xingchi-turn-guard"
  else
    warn "không cài được plugin — chạy tay: magpie plugin add $SPEC"
    exit 1
  fi
fi

if magpie plugin options xingchi-turn-guard "$OPTS" >/dev/null 2>&1; then
  ok "xingchi-turn-guard: chỉ xingchi/xingchi-plugin · turn strategy · checkpoint 85 lượt · giữ 30 lượt"
else
  warn "không đặt được options — chạy tay: magpie plugin options xingchi-turn-guard '$OPTS'"
  exit 1
fi

list_out="$(magpie plugin list 2>/dev/null || true)"
if [[ "$list_out" == *"xingchi-turn-guard"* && "$list_out" == *"  on"* ]]; then
  ok "xingchi-turn-guard đang bật (middleware onProvider)"
else
  warn "plugin chưa bật — chạy: magpie plugin on xingchi-turn-guard"
  exit 1
fi
exit 0
