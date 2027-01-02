#!/usr/bin/env bash
# doctor.sh — kiểm tra toàn bộ: binary, gateway, provider, đăng nhập, group,
# agent, cổng, key, dung lượng. Không sửa gì.
set -uo pipefail

export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.npm-global/bin:$PATH"

CONF="$HOME/.config/magpie"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY_FILE="$CONF/web-key"
MP_PORT="${MAGPIE_WEB_PORT:-3430}"
OC_PORT="${OPENCHAMBER_PORT:-3000}"

# OpenCode V2 ghi opencode.jsonc; bản cũ dùng opencode.json. Chọn file đang có.
OC_CFG=""
for f in "$HOME/.config/opencode/opencode.jsonc" "$HOME/.config/opencode/opencode.json"; do
  [ -f "$f" ] && { OC_CFG="$f"; break; }
done

ok_n=0; warn_n=0; bad_n=0
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; ok_n=$((ok_n+1)); }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; warn_n=$((warn_n+1)); }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$*"; bad_n=$((bad_n+1)); }
head_() { printf '\n\033[1m%s\033[0m\n' "$*"; }

head_ "Cài đặt"
if command -v magpie >/dev/null 2>&1; then
  ok "magpie $(magpie --version 2>/dev/null | head -1) — $(command -v magpie)"
else
  bad "không có magpie trên PATH (chạy bash bootstrap.sh)"
fi

if command -v opencode >/dev/null 2>&1; then
  ok "OpenCode $(opencode --version 2>/dev/null | head -1)"
else
  warn "không có OpenCode (tuỳ chọn: bash scripts/install-opencode.sh)"
fi

if [ -x "$HOME/.npm-global/bin/openchamber" ]; then
  v="$(node -p "require('$HOME/.npm-global/lib/node_modules/@openchamber/web/package.json').version" 2>/dev/null || echo '?')"
  ok "OpenChamber $v"
else
  warn "không có OpenChamber (tuỳ chọn: bash scripts/install-openchamber.sh)"
fi

if [ -x /usr/bin/google-chrome ] && command -v xvfb-run >/dev/null 2>&1; then
  ok "Chrome headful $(/usr/bin/google-chrome --version 2>/dev/null | head -1) + xvfb-run"
else
  warn "thiếu Chrome headful/Xvfb (bash scripts/ensure-chrome-devtools.sh) — tester3 không đăng nhập Google được"
fi

if [ -n "$OC_CFG" ] && python3 - "$OC_CFG" <<'PY' 2>/dev/null
import json, re, sys
try:
    text = open(sys.argv[1], encoding="utf-8").read()
    text = re.sub(r"^\s*//.*$", "", text, flags=re.M)
    cfg = json.loads(text)
except Exception:
    sys.exit(1)
sys.exit(0 if "chrome-devtools" in (cfg.get("mcp") or {}) else 1)
PY
then
  ok "chrome-devtools MCP đã đăng ký trong OpenCode"
else
  warn "thiếu entry chrome-devtools MCP (bash scripts/ensure-chrome-devtools.sh) — phiên mới không có tool"
fi

head_ "Gateway và web UI"
if magpie healthcheck >/dev/null 2>&1; then
  ok "gateway 127.0.0.1:3425 trả lời"
else
  bad "gateway không trả lời — bật bằng: openmagpie"
fi

if curl -fsS -o /dev/null -m 2 "http://127.0.0.1:$MP_PORT/?k=$(cat "$KEY_FILE" 2>/dev/null)" 2>/dev/null; then
  ok "web UI cổng $MP_PORT đang chạy"
else
  warn "web UI cổng $MP_PORT chưa chạy"
fi

if [ -s "$KEY_FILE" ]; then
  perm="$(stat -c '%a' "$KEY_FILE" 2>/dev/null || echo '?')"
  [ "$perm" = "600" ] && ok "web-key có (quyền 600)" || warn "web-key quyền $perm (nên là 600)"
else
  warn "chưa có web-key (openmagpie sẽ tạo)"
fi

head_ "Provider"
np="$(magpie providers 2>/dev/null | grep -c . || true)"
[ "$np" -gt 0 ] && ok "$np provider" || bad "chưa có provider nào"
magpie providers 2>/dev/null | sed 's/^/      /'

# FreePi2…FreePi7: plugin riêng, kho riêng ~/.freepiN. Chụp danh sách một lần:
# `magpie plugin list | grep -q` dưới pipefail hay hỏng vì magpie chết SIGPIPE
# khi grep thoát sớm, làm vài provider bị bỏ qua một cách ngẫu nhiên.
freepi_plugins="$(magpie plugin list 2>/dev/null || true)"
freepi_providers="$(magpie providers 2>/dev/null || true)"
if [[ "$freepi_plugins" == *"magpie-freepi-hybrid"* ]]; then
  ok "FreePi chính dùng plugin magpie-freepi-hybrid"
else
  warn "FreePi chính chưa dùng magpie-freepi-hybrid — chạy: bash scripts/plugins.sh"
fi
for pair in "FreePi2:freepi2" "FreePi3:freepi3" "FreePi4:freepi4" "FreePi5:freepi5" "FreePi6:freepi6" "FreePi7:freepi7"; do
  name="${pair%%:*}"
  provider="${pair##*:}"
  if [[ "$freepi_plugins" == *"$provider"* ]]; then
    if [ -s "$HOME/.$provider/session-id" ]; then
      perm="$(stat -c '%a' "$HOME/.$provider/session-id" 2>/dev/null || echo '?')"
      [ "$perm" = "600" ] && ok "$name: session id riêng (~/.$provider, quyền 600)" \
        || warn "$name: ~/.$provider/session-id quyền $perm (nên là 600)"
    else
      warn "$name chưa có ~/.$provider/session-id — sẽ tạo ở lần đăng nhập đầu"
    fi
    [[ "$freepi_providers" == *"$provider"* ]] \
      && ok "$name đã đăng nhập" \
      || warn "$name chưa đăng nhập — web UI → Add provider → $name"
  fi
done

if [[ "$freepi_plugins" == *"Sybil"* || "$freepi_plugins" == *"magpie-sybil-auth"* ]]; then
  ok "Sybil: plugin đã cài"
  if printf '%s\n' "$freepi_providers" | awk -v id="sybil" '$2 == id { found = 1 } END { exit !found }'; then
    ok "Sybil đã đăng nhập"
  else
    warn "Sybil chưa đăng nhập — web UI → Add provider → Sybil (hoặc magpie plugin login sybil)"
  fi
else
  warn "chưa cài provider Sybil — chạy: bash scripts/setup-sybil-provider.sh"
fi

if printf '%s\n' "$freepi_providers" | awk -v id="xingchi" '{ for (i = 1; i <= NF; i++) if ($i == id) { found = 1; exit } } END { exit !found }'; then
  ok "Xingchi đã thêm"
  if grep -q '"PASTE_YOUR_XINGCHI_API_KEY"' "$HOME/.config/magpie/providers.json" 2>/dev/null; then
    warn "Xingchi chưa dán API key — chạy: bash scripts/login.sh xingchi"
  else
    ok "Xingchi đã có API key"
  fi
else
  warn "chưa có provider Xingchi — chạy: bash scripts/setup-xingchi-provider.sh"
fi

# Ba provider Xingchi tách key theo vai (Reviewer / Reviewer Plan / Coder).
for role_pair in \
    "xingchi-reviewer:PASTE_YOUR_XINGCHI_REVIEWER_API_KEY" \
    "xingchi-reviewer-plan:PASTE_YOUR_XINGCHI_REVIEWER_PLAN_API_KEY" \
    "xingchi-coder:PASTE_YOUR_XINGCHI_CODER_API_KEY"; do
  rid="${role_pair%%:*}"
  rph="${role_pair#*:}"
  if printf '%s\n' "$freepi_providers" | awk -v id="$rid" '{ for (i = 1; i <= NF; i++) if ($i == id) { found = 1; exit } } END { exit !found }'; then
    if grep -q "\"$rph\"" "$HOME/.config/magpie/providers.json" 2>/dev/null; then
      warn "$rid đã có record, chưa dán API key (đang off) — chạy: bash scripts/login.sh $rid"
    else
      ok "$rid đã có API key thật"
    fi
  else
    warn "chưa có provider $rid — chạy: bash scripts/setup-xingchi-role-providers.sh"
  fi
done

if printf '%s\n' "$freepi_providers" | awk -v id="omni" '{ for (i = 1; i <= NF; i++) if ($i == id) { found = 1; exit } } END { exit !found }'; then
  ok "Omni đã thêm"
  if grep -q '"PASTE_YOUR_OMNI_API_KEY"' "$HOME/.config/magpie/providers.json" 2>/dev/null; then
    warn "Omni chưa dán API key — chạy: bash scripts/login.sh omni"
  else
    ok "Omni đã có API key"
  fi
else
  warn "chưa có provider Omni — chạy: bash scripts/setup-omni-provider.sh"
fi

if printf '%s\n' "$freepi_providers" | awk -v id="keyruo" '{ for (i = 1; i <= NF; i++) if ($i == id) { found = 1; exit } } END { exit !found }'; then
  ok "KeyRuo đã thêm"
  if grep -q '"PASTE_YOUR_KEYRUO_API_KEY"' "$HOME/.config/magpie/providers.json" 2>/dev/null; then
    warn "KeyRuo chưa dán API key — chạy: bash scripts/login.sh keyruo"
  else
    ok "KeyRuo đã có API key"
  fi
else
  warn "chưa có provider KeyRuo — chạy: bash scripts/setup-keyruo-provider.sh"
fi

head_ "Model settings (giá, context/output)"
prices="$(magpie model prices 2>/dev/null || true)"
if printf '%s\n' "$prices" | grep -q 'deepseek-v4.1-flash'; then
  ok "đã đặt giá input/output cho deepseek-v4.1-flash"
else
  warn "chưa có giá deepseek-v4.1-flash — chạy: bash scripts/setup-model-settings.sh"
fi
for id in freepi freepi2 freepi3 freepi4 freepi5 freepi6 freepi7; do
  m="$id/deepseek-v4.1-flash"
  if printf '%s\n' "$freepi_providers" | awk -v id="$id" '$2 == id { found = 1 } END { exit !found }'; then
    out="$(magpie model output "$m" 2>/dev/null | awk 'NR==1 {print $1}')"
    case "$out" in
      943718|943k) ok "$m: output $out" ;;
      '')          warn "$m: chưa có model (kiểm tra đăng nhập/expose)" ;;
      *)           warn "$m: output $out (nên là 943718) — chạy setup-model-settings.sh" ;;
    esac
  fi
done

head_ "Đăng nhập"
signed="$(magpie accounts 2>/dev/null | grep -c '^●' || true)"
[ "$signed" -gt 0 ] && ok "$signed tài khoản đang dùng" || warn "chưa đăng nhập tài khoản nào (bash scripts/login.sh)"

head_ "Routing group"
groups_now="$(magpie groups 2>/dev/null || true)"
for g in main leader review reviewplan coder tester tester-2 tester-3 compress; do
  if printf '%s\n' "$groups_now" | grep -q "group/$g"; then
    n="$(magpie group "$g" 2>/dev/null | awk '
      /^  models / {inm = 1; c = 1; next}
      /^  [a-z]/   {inm = 0}
      inm && /^ +[0-9]+ / {c++}
      END {print c+0}')"
    ok "group/$g ($n model)"
  else
    bad "chưa có group/$g (bash scripts/finish.sh)"
  fi
done

head_ "Agent"
agents_now="$(magpie ls 2>/dev/null || true)"
for a in opencode openchamber; do
  case "$a" in
    opencode)    want=group/leader ;;
    openchamber) want=group/leader ;;
  esac
  if printf '%s\n' "$agents_now" | grep -qiE "^[[:space:]]*$a[[:space:]]"; then
    line="$(magpie "$a" 2>/dev/null | head -2 | tr -s ' ')"
    case "$line" in
      *"$want"*) ok "$a → $want" ;;
      *) warn "$a chưa trỏ $want (bash scripts/setup-agents.sh)" ;;
    esac
  fi
done
for a in leader review reviewplan coder tester tester2 tester3; do
  f="$HOME/.config/opencode/agents/$a.md"
  [ -f "$f" ] && ok "agent $a" || warn "thiếu $f (bash scripts/setup-opencode.sh)"
done

if [ -n "$OC_CFG" ] && command -v python3 >/dev/null 2>&1; then
  expected_compaction="magpie/group/compress"
  if ! printf '%s\n' "$groups_now" | grep -q "group/compress" && printf '%s\n' "$groups_now" | grep -q "group/free"; then
    expected_compaction="magpie/group/free"
  fi
  oc_compaction="$(python3 - "$OC_CFG" "$expected_compaction" <<'PY' 2>/dev/null
import json, re, sys
try:
    text = open(sys.argv[1], encoding="utf-8").read()
    text = re.sub(r"^\s*//.*$", "", text, flags=re.M)
    text = re.sub(r",(\s*[}\]])", r"\1", text)
    cfg = json.loads(text)
except Exception:
    print("không đọc được config")
    raise SystemExit(0)
expected = sys.argv[2] if len(sys.argv) > 2 else "magpie/group/free"
agents = cfg.get("agents") or {}
agent_comp = agents.get("compaction") or {}
model = agent_comp.get("model") if isinstance(agent_comp, dict) else None
if isinstance(model, dict):
    model = model.get("model")
comp = cfg.get("compaction") or {}
if not isinstance(comp, dict):
    comp = {}
keep = comp.get("keep") or {}
if not isinstance(keep, dict):
    keep = {}
issues = []
if model != expected:
    issues.append(f"agents.compaction.model={model!r} (nên là '{expected}')")
if comp.get("auto") is not True:
    issues.append(f"compaction.auto={comp.get('auto')!r} (nên true)")
if comp.get("background") is not True:
    issues.append(f"compaction.background={comp.get('background')!r} (nên true)")
if comp.get("buffer") != "25%":
    issues.append(f"compaction.buffer={comp.get('buffer')!r} (nên '25%')")
if keep.get("tokens") != 30000:
    issues.append(f"compaction.keep.tokens={keep.get('tokens')!r} (nên 30000)")
print("ok" if not issues else "; ".join(issues))
PY
)"
  case "$oc_compaction" in
    ok) ok "OpenCode compaction: ${expected_compaction#magpie/} · buffer 25% · keep 30000 · background" ;;
    *)  warn "OpenCode compaction lệch mẫu: $oc_compaction — chạy bash scripts/setup-agents.sh" ;;
  esac
fi

if [ -f "$HOME/.config/opencode/plugins/sanitize-inline-data.js" ]; then
  ok "sanitize-inline-data plugin"
else
  warn "thiếu sanitize-inline-data plugin (bash scripts/setup-opencode.sh --no-mcp)"
fi

if [ -f "$HOME/.config/magpie/plugins/node_modules/magpie-freepi-hybrid/lib/relay.mjs" ]; then
  if grep -q "sanitizeChatText" "$HOME/.config/magpie/plugins/node_modules/magpie-freepi-hybrid/lib/relay.mjs"; then
    ok "magpie-freepi-hybrid đã vá sanitize ảnh inline"
  else
    warn "magpie-freepi-hybrid chưa vá sanitize ảnh inline (node scripts/patch-freepi-hybrid.mjs)"
  fi
fi

if [ -f "$REPO_DIR/scripts/patch-freepi-models.mjs" ] && command -v node >/dev/null 2>&1; then
  if node "$REPO_DIR/scripts/patch-freepi-models.mjs" --check >/dev/null 2>&1; then
    ok "FreePi..FreePi7 đã vá alias 1214 / Fetch models / tốc độ"
  else
    warn "FreePi..FreePi7 chưa vá đủ (node scripts/patch-freepi-models.mjs)"
  fi
fi

if [ -f "$HOME/.config/opencode/plugins/jev-builtin.js" ]; then
  ok "jev-builtin plugin (jev.decide + staging/main gate + screen)"
else
  warn "thiếu jev-builtin plugin (bash scripts/setup-opencode.sh --no-mcp)"
fi

if [ -f "$HOME/.config/opencode/plugins/rtk.ts" ] \
  || [ -f "$HOME/.config/opencode/plugins/rtk.js" ] \
  || [ -f "$HOME/.config/opencode/plugin/rtk.ts" ] \
  || [ -f "$HOME/.config/opencode/plugin/rtk.js" ]; then
  bad "RTK plugin vẫn còn — chạy: bash scripts/disable-rtk.sh"
else
  ok "RTK đã tắt (không còn plugin rtk.ts trong OpenCode)"
fi

if [ -f "$HOME/.config/opencode/skills/jev-judge/SKILL.md" ]; then
  ok "skill jev-judge"
else
  warn "thiếu skill jev-judge (bash scripts/setup-opencode.sh --no-mcp)"
fi

if [ -f "$HOME/.config/opencode/skills/leader-ops/SKILL.md" ]; then
  ok "skill leader-ops (vận hành Leader)"
else
  warn "thiếu skill leader-ops (bash scripts/setup-opencode.sh --no-mcp)"
fi

if [ -f "$HOME/.config/opencode/jev-phase3-design.md" ]; then
  ok "jev-phase3-design.md"
else
  warn "thiếu jev-phase3-design.md (bash scripts/setup-opencode.sh --no-mcp)"
fi

if [ -f "$HOME/.config/opencode/AGENTS.md" ]; then
  ok "AGENTS.md toàn cục (instructions OpenCode)"
  if grep -qF "## Lớp trọng tài Jev" "$HOME/.config/opencode/AGENTS.md"; then
    ok "AGENTS.md có phần Jev"
  else
    warn "AGENTS.md thiếu phần Jev (bash scripts/setup-opencode.sh --no-mcp)"
  fi
else
  warn "thiếu ~/.config/opencode/AGENTS.md (bash scripts/setup-opencode.sh)"
fi

OC_SETTINGS="$HOME/.config/openchamber/settings.json"
if [ -f "$OC_SETTINGS" ] && command -v python3 >/dev/null 2>&1; then
  oc_agent="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("defaultAgent",""))' "$OC_SETTINGS" 2>/dev/null || true)"
  oc_variant="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("defaultVariant",""))' "$OC_SETTINGS" 2>/dev/null || true)"
  oc_small="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("smallModelOverride",""))' "$OC_SETTINGS" 2>/dev/null || true)"
  oc_prompt="$(python3 -c 'import json,sys; print("yes" if json.load(open(sys.argv[1])).get("globalBehaviorPrompt") else "no")' "$OC_SETTINGS" 2>/dev/null || true)"
  [ "$oc_agent" = "leader" ] && ok "OpenChamber defaultAgent=leader" \
    || warn "OpenChamber defaultAgent='$oc_agent' (nên là leader)"
  [ "$oc_variant" = "max" ] && ok "OpenChamber defaultVariant=max" \
    || warn "OpenChamber defaultVariant='$oc_variant' (nên là max)"
  if printf '%s\n' "$groups_now" | grep -q "group/free"; then
    [ "$oc_small" = "magpie/group/free" ] && ok "OpenChamber small=group/free" \
      || warn "OpenChamber small='$oc_small' (nên là magpie/group/free)"
  fi
  [ "$oc_prompt" = "yes" ] && ok "OpenChamber globalBehaviorPrompt có nội dung" \
    || warn "OpenChamber globalBehaviorPrompt trống (bash scripts/setup-openchamber.sh)"
else
  warn "chưa có $OC_SETTINGS (mở OpenChamber một lần rồi chạy setup-openchamber.sh)"
fi

if command -v python3 >/dev/null 2>&1 && [ -f "$REPO_DIR/scripts/check-agents.py" ] && [ -d "$REPO_DIR/config/agents" ]; then
  if python3 "$REPO_DIR/scripts/check-agents.py" --source "$REPO_DIR/config/agents" >/dev/null 2>&1; then
    ok "7 agent profiles hợp lệ (contract/permissions)"
  else
    bad "agent profiles lỗi contract/permissions — chạy: python3 scripts/check-agents.py"
  fi
  if [ -f "$REPO_DIR/scripts/sync-agents.py" ]; then
    if python3 "$REPO_DIR/scripts/sync-agents.py" --source "$REPO_DIR/config/agents" --target "$HOME/.config/opencode/agents" --check >/dev/null 2>&1; then
      ok "agent profiles khớp source"
    else
      warn "agent profiles lệch source — chạy: bash scripts/setup-opencode.sh --sync --no-mcp"
    fi
  fi
fi

head_ "Cổng"
if curl -fsS -o /dev/null -m 2 "http://127.0.0.1:$OC_PORT/" 2>/dev/null; then
  ok "OpenChamber cổng $OC_PORT đang chạy"
else
  warn "OpenChamber cổng $OC_PORT chưa chạy (openchamber)"
fi

head_ "Dung lượng"
avail="$(df -h "$HOME" | awk 'NR==2{print $4}')"
use="$(df -h "$HOME" | awk 'NR==2{print $5}')"
case "$use" in
  9[0-9]%|100%) bad "còn $avail trống ($use đã dùng)" ;;
  *)            ok "còn $avail trống ($use đã dùng)" ;;
esac

head_ "Link"
KEY="$(cat "$KEY_FILE" 2>/dev/null)"
if [ -n "${WEB_HOST:-}" ]; then
  printf '  magpie     : https://%s-%s/?k=%s\n' "$MP_PORT" "$WEB_HOST" "$KEY"
  printf '  openchamber: https://%s-%s/\n' "$OC_PORT" "$WEB_HOST"
else
  printf '  magpie     : http://127.0.0.1:%s/?k=%s\n' "$MP_PORT" "$KEY"
  printf '  openchamber: http://127.0.0.1:%s/\n' "$OC_PORT"
fi

printf '\n  %s ok · %s cảnh báo · %s lỗi\n' "$ok_n" "$warn_n" "$bad_n"
[ "$bad_n" -eq 0 ]
