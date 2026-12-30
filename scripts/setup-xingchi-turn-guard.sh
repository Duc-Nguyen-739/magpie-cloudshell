#!/usr/bin/env bash
# setup-xingchi-turn-guard.sh — cài + cấu hình 百轮守护 (magpie-turn-guard) v1.4.2
# (middleware magpie, hook onProvider) cho các relay xingchi/omni/keyruo: tự
# tóm tắt/giữ 30 lượt gần nhất khi hội thoại vượt 85 lượt model, tránh lỗi
# 100 lượt của upstream. Các provider khác không bị middleware đụng tới
# (tokenProviders để trống; providers chỉ gồm xingchi/omni/keyruo).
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

# Ghim đúng bản v1.4.2 đang dùng trên máy tham chiếu (repo đã đổi tên từ
# xingchi-turn-guard sang magpie-turn-guard; cài mới theo tên mới + tag).
SPEC="github:q80480305/magpie-turn-guard#v1.4.2"
WANT_VERSION="1.4.2"
OPTS='{"enabled":true,"handoffKeepTurns":12,"hostPatterns":["xingchiapi.com"],"keepRecentTurns":30,"logCompactions":true,"maxDigestChars":18000,"maxTurns":85,"mode":"checkpoint","openMindsEnabled":true,"openMindsFoldStep":50000,"openMindsTokenBudget":260000,"pirtenAutoEnabled":false,"pirtenAutoProject":"","pirtenGuardEnabled":true,"pirtenOutputLimitEnabled":true,"pirtenRedactionEnabled":true,"providers":["xingchi","omni","keyruo"],"rotateCacheKey":true,"tokenProviders":[],"turnGuardEnabled":true}'

# Tên plugin dùng cho `magpie plugin options/on`: bản cài mới là
# magpie-turn-guard; máy cũ còn entry xingchi-turn-guard.
plugin_name() {
  local n
  for n in magpie-turn-guard xingchi-turn-guard; do
    if magpie plugin options "$n" >/dev/null 2>&1; then
      printf '%s' "$n"
      return 0
    fi
  done
  return 1
}

plugin_version() {
  local name=$1
  python3 - "$HOME/.config/magpie/plugins/node_modules/$name/package.json" <<'PY' 2>/dev/null || true
import json, sys
try:
    print(json.load(open(sys.argv[1], encoding="utf-8")).get("version", ""))
except Exception:
    pass
PY
}

plugin_on() {
  local name=$1
  magpie plugin list 2>/dev/null | grep -F "$name" | grep -q ' on'
}

if [ "$CHECK" = 1 ]; then
  name="$(plugin_name || true)"
  if [ -z "$name" ]; then
    warn "chưa cài plugin 百轮守护 (magpie-turn-guard) — chạy: bash scripts/setup-xingchi-turn-guard.sh"
    exit 1
  fi
  ok "đã cài plugin $name"
  ver="$(plugin_version "$name")"
  if [ "$ver" = "$WANT_VERSION" ]; then
    ok "phiên bản $ver"
  else
    warn "phiên bản ${ver:-?} (cần $WANT_VERSION) — chạy: bash scripts/setup-xingchi-turn-guard.sh"
    exit 1
  fi
  magpie plugin options "$name" 2>/dev/null | python3 -c '
import json,sys
want=json.loads(sys.argv[1])
o=json.load(sys.stdin)
bad=[k for k,v in want.items() if o.get(k)!=v]
if bad:
    print("  ! options lệch: "+", ".join(bad))
    sys.exit(1)
print("  ✓ options: xingchi/omni/keyruo · turn strategy · checkpoint 85 lượt · giữ 30 lượt · Pirten protection bật")
' "$OPTS" || exit 1
  if plugin_on "$name"; then
    ok "plugin đang bật (middleware onProvider)"
  else
    warn "plugin chưa bật — chạy: bash scripts/setup-xingchi-turn-guard.sh"
    exit 1
  fi
  exit 0
fi

name="$(plugin_name || true)"
if [ -z "$name" ]; then
  say "cài 百轮守护 (magpie-turn-guard) v$WANT_VERSION từ GitHub…"
  if magpie plugin add "$SPEC" >/dev/null 2>&1; then
    ok "đã cài 百轮守护 v$WANT_VERSION"
  else
    warn "không cài được plugin — chạy tay: magpie plugin add $SPEC"
    exit 1
  fi
  name="$(plugin_name || true)"
  if [ -z "$name" ]; then
    warn "không thấy plugin sau khi cài — kiểm tra: magpie plugin list"
    exit 1
  fi
else
  say "đã có plugin $name"
fi

ver="$(plugin_version "$name")"
if [ "$ver" != "$WANT_VERSION" ]; then
  say "phiên bản hiện tại ${ver:-?} — cài lại v$WANT_VERSION…"
  if [ "$name" = "magpie-turn-guard" ]; then
    magpie plugin add "$SPEC" >/dev/null 2>&1 || true
  else
    # Entry cũ xingchi-turn-guard: gỡ rồi cài lại theo tên mới + tag v1.4.2.
    magpie plugin rm "$name" >/dev/null 2>&1 || true
    magpie plugin add "$SPEC" >/dev/null 2>&1 || true
  fi
  name="$(plugin_name || true)"
  if [ -z "$name" ]; then
    warn "không cài được v$WANT_VERSION — chạy tay: magpie plugin add $SPEC"
    exit 1
  fi
  ver="$(plugin_version "$name")"
  if [ "$ver" != "$WANT_VERSION" ]; then
    warn "plugin vẫn là ${ver:-?} thay vì $WANT_VERSION — chạy tay: magpie plugin add $SPEC"
    exit 1
  fi
  ok "đã cài lại 百轮守护 v$WANT_VERSION"
fi

if magpie plugin options "$name" "$OPTS" >/dev/null 2>&1; then
  ok "百轮守护 v$WANT_VERSION: xingchi/omni/keyruo · turn strategy · checkpoint 85 lượt · giữ 30 lượt"
else
  warn "không đặt được options — chạy tay: magpie plugin options $name '$OPTS'"
  exit 1
fi

if plugin_on "$name"; then
  ok "plugin đang bật (middleware onProvider)"
elif magpie plugin on "$name" >/dev/null 2>&1 && plugin_on "$name"; then
  ok "đã bật plugin (middleware onProvider)"
else
  warn "plugin chưa bật — chạy: magpie plugin on $name"
  exit 1
fi
exit 0
