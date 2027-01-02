#!/usr/bin/env bash
# setup-xingchi-role-providers.sh — tạo/đồng bộ 3 custom provider Xingchi theo vai:
#   - xingchi-reviewer       (Xingchi Reviewer)       → dùng cho group/review
#   - xingchi-reviewer-plan  (Xingchi Reviewer Plan)  → dùng cho group/reviewplan
#   - xingchi-coder          (Xingchi Coder)          → dùng cho group/coder
#
# Mục đích: tách 1 API key riêng cho mỗi vai thay vì nhiều key xoay/fallback chéo
# trong một provider Xingchi chung (theo cảnh báo của Xingchi về multi-key rotation
# và bẻ gãy context cache).
#
# Nguyên tắc an toàn:
#   - KHÔNG BAO GIỜ ghi đè API key (`key`/`keys`) của provider đã tồn tại.
#   - Mỗi provider mới có key tạm RIÊNG (magpie chặn trùng key giữa các provider)
#     và bị đặt `off` khi còn key tạm, nên magpie bỏ qua nó trong mọi group —
#     không gửi request 401 giả lên Xingchi trước khi ngường dùng dán key thật.
#   - Cài đặt giống Xingchi chính: Responses API, stream=only, header preset Codex CLI,
#     nhưng `routing=order` (không rotate) và `limit-rest=both` (429 được nghỉ tối đa 5m
#     để group chuyển sang fallback khác thay vì gọi dồn vào key đang bị rate limit).
#   - Mặc định KHÔNG đụng ladder group. Chỉ sửa group khi truyền `--wire-groups`:
#     thay member `xingchi/…` của group vai tương ứng bằng `<provider-vai>/…` (giữ
#     nguyên vị trí và các fallback khác), đặt `stays=session`, và không đưa model
#     Xingchi của vai vào `fast`/`ultra` (tránh xin service_tier priority/ultrafast
#     lên trạm công ích).
#   - Mọi thay đổi cấu hình đều đi qua lệnh `magpie`; python chỉ đọc JSON.
#
#   bash scripts/setup-xingchi-role-providers.sh                # tạo/đồng bộ 3 provider
#   bash scripts/setup-xingchi-role-providers.sh --wire-groups   # + nối 3 group vai vào provider riêng
#   bash scripts/setup-xingchi-role-providers.sh --check         # chỉ kiểm tra, không ghi gì
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"

CHECK=0
WIRE=0
for a in "$@"; do
  case "$a" in
    --check)       CHECK=1 ;;
    --wire-groups) WIRE=1 ;;
    -h|--help)     sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf 'tham số lạ: %s\n' "$a" >&2; exit 2 ;;
  esac
done

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }

command -v magpie >/dev/null 2>&1 || { warn "chưa có magpie trên PATH — chạy bootstrap.sh trước"; exit 1; }
command -v python3 >/dev/null 2>&1 || { warn "chưa có python3 trên PATH"; exit 1; }

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}/magpie/providers.json"
BASE="https://api.xingchiapi.com"
CODEX_UA='codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455'
DEFAULT_MODEL="${XINGCHI_ROLE_MODEL:-gpt-6.1-sol}"

# id | tên hiển thị | key tạm riêng | group id | tên group (tạo mới nếu thiếu)
ROLES=(
  "xingchi-reviewer|Xingchi Reviewer|PASTE_YOUR_XINGCHI_REVIEWER_API_KEY|review|Review"
  "xingchi-reviewer-plan|Xingchi Reviewer Plan|PASTE_YOUR_XINGCHI_REVIEWER_PLAN_API_KEY|reviewplan|Reviewplan"
  "xingchi-coder|Xingchi Coder|PASTE_YOUR_XINGCHI_CODER_API_KEY|coder|Coder"
)

# provider_has_placeholder <id>: exit 0 nếu chưa có key thật (chỉ đọc JSON).
provider_has_placeholder() {
  python3 - "$CONF" "$1" <<'PY'
import json, sys
conf, pid = sys.argv[1], sys.argv[2]
try:
    d = json.load(open(conf, encoding="utf-8"))
except Exception:
    sys.exit(0)
for p in d.get("providers", []):
    if p.get("id") != pid:
        continue
    ks = []
    if isinstance(p.get("key"), str):
        ks.append(p["key"])
    for item in p.get("keys") or []:
        if isinstance(item, str):
            ks.append(item)
        elif isinstance(item, dict) and not item.get("off") and isinstance(item.get("key"), str):
            ks.append(item["key"])
    real = [k for k in ks if k and not k.startswith("PASTE_YOUR_XINGCHI_")]
    sys.exit(0 if not real else 1)
sys.exit(0)
PY
}

# provider_cfg_ok <id>: kiểm tra các cài đặt không phải bí mật đã đúng.
provider_cfg_ok() {
  python3 - "$CONF" "$1" <<'PY'
import json, sys
conf, pid = sys.argv[1], sys.argv[2]
try:
    d = json.load(open(conf, encoding="utf-8"))
except Exception:
    sys.exit(1)
for p in d.get("providers", []):
    if p.get("id") != pid:
        continue
    h = {str(k).lower(): str(v) for k, v in (p.get("headers") or {}).items()}
    ok = (
        p.get("responses") == "https://api.xingchiapi.com"
        and p.get("streamOnly") is True
        and p.get("routing") == "order"
        and h.get("originator") == "codex_cli_rs"
        and h.get("version") == "0.167.0"
        and h.get("user-agent", "").startswith("codex_cli_rs/")
        and not p.get("limitRestOff", False)
        and not p.get("rateRestOff", False)
    )
    sys.exit(0 if ok else 1)
sys.exit(1)
PY
}

sync_one() { # <id> <name> <placeholder>
  local id=$1 name=$2 placeholder=$3
  if ! magpie provider show "$id" >/dev/null 2>&1; then
    say "tạo provider $id ($name)…"
    if magpie provider add "$id" url="$BASE" responses="$BASE" \
        "models=$DEFAULT_MODEL" "name=$name" icon=openai key="$placeholder" >/dev/null 2>&1; then
      ok "đã tạo $id (chưa có key thật)"
    else
      warn "không tạo được provider $id"
      return 1
    fi
  fi

  local rc=0
  if magpie provider set "$id" responses="$BASE" stream=only routing=order \
      header.User-Agent="$CODEX_UA" header.originator=codex_cli_rs \
      header.version=0.167.0 >/dev/null 2>&1; then
    ok "$id: Responses + stream=only + header Codex CLI + routing=order"
  else
    warn "$id: không đặt được endpoint/stream/header/routing"
    rc=1
  fi

  magpie provider limit-rest "$id" both >/dev/null 2>&1 || warn "$id: không đặt được limit-rest=both"
  magpie provider limit-rest-cap "$id" 5m >/dev/null 2>&1 || warn "$id: không đặt được limit-rest-cap=5m"
  magpie provider retry-in-place "$id" no >/dev/null 2>&1 || warn "$id: không đặt được retry-in-place=no"
  magpie provider retries "$id" count=0 >/dev/null 2>&1 || warn "$id: không đặt được retries count=0"
  magpie model api "$id/$DEFAULT_MODEL" responses >/dev/null 2>&1 \
    || warn "$id: chưa đặt được model api responses cho $DEFAULT_MODEL"

  if provider_has_placeholder "$id"; then
    # Còn key tạm: giữ off để group bỏ qua (không phát request 401 lên Xingchi).
    if magpie provider off "$id" >/dev/null 2>&1; then
      say "$id: còn key tạm → đang off (dán key bằng: bash scripts/login.sh $id)"
    else
      warn "$id: không đặt được trạng thái off khi còn key tạm"
      rc=1
    fi
  else
    say "$id: đã có API key thật — giữ nguyên key và trạng thái bật/tắt hiện tại"
  fi
  return "$rc"
}

if [ "$CHECK" = 1 ]; then
  bad=0
  for entry in "${ROLES[@]}"; do
    IFS='|' read -r id name placeholder gid gname <<< "$entry"
    if magpie provider show "$id" >/dev/null 2>&1; then
      if provider_cfg_ok "$id"; then
        ok "$id ($name): cấu hình đúng (Responses, stream=only, Codex header, routing=order)"
      else
        warn "$id: cấu hình lệch — chạy: bash scripts/setup-xingchi-role-providers.sh"
        bad=1
      fi
      if provider_has_placeholder "$id"; then
        say "$id: chưa dán API key thật (đang off, chờ ngường dùng thêm key)"
      else
        ok "$id: đã có API key thật"
      fi
    else
      warn "thiếu provider $id — chạy: bash scripts/setup-xingchi-role-providers.sh"
      bad=1
    fi
  done
  [ "$bad" = 0 ] && exit 0 || exit 1
fi

rc=0
for entry in "${ROLES[@]}"; do
  IFS='|' read -r id name placeholder gid gname <<< "$entry"
  sync_one "$id" "$name" "$placeholder" || rc=1
done

if [ "$WIRE" = 1 ]; then
  say ""
  say "nối group review/reviewplan/coder vào provider Xingchi riêng (stays=session)…"
  # group set từ chối model của provider đang off: bật tạm cả 3 trong lúc wire,
  # xong trả các provider còn key tạm về off.
  for entry in "${ROLES[@]}"; do
    IFS='|' read -r id name placeholder gid gname <<< "$entry"
    magpie provider on "$id" >/dev/null 2>&1 || warn "không bật tạm được $id để wire group"
  done

  if ! DEFAULT_MODEL="$DEFAULT_MODEL" python3 - "$CONF" "${ROLES[@]}" <<'PY'
import json, os, subprocess, sys

conf = sys.argv[1]
roles = [r.split("|") for r in sys.argv[2:]]
default_model = os.environ.get("DEFAULT_MODEL", "gpt-6.1-sol")

def load_groups():
    try:
        d = json.load(open(conf, encoding="utf-8"))
    except Exception:
        return {}
    return {g.get("id"): g for g in d.get("groups", []) if isinstance(g, dict)}

def dedup(seq):
    out = []
    for x in seq:
        if x and x not in out:
            out.append(x)
    return out

rc = 0
for pid, pname, ph, gid, gname in roles:
    groups = load_groups()
    if gid not in groups:
        r = subprocess.run(
            ["magpie", "group", "add", gname, f"models={pid}/{default_model}", "routing=order", "stays=session"],
            capture_output=True, text=True,
        )
        if r.returncode != 0 or gid not in load_groups():
            print(f"  ! không tạo được group/{gid}: {r.stderr.strip()}", file=sys.stderr)
            rc = 1
            continue
        groups = load_groups()

    g = groups[gid]
    members = list(g.get("members") or [])
    prefix = "xingchi/"
    role_prefix = pid + "/"

    replaced = []
    saw_xingchi = False
    for m in members:
        if m.startswith(prefix):
            saw_xingchi = True
            replaced.append(role_prefix + m[len(prefix):])
        else:
            replaced.append(m)
    new_members = dedup(replaced)
    if not saw_xingchi and not any(m.startswith(role_prefix) for m in new_members):
        new_members = [role_prefix + default_model] + new_members

    # Bỏ tham chiếu tới xingchi cũ trong fast/ultra và KHÔNG đưa model Xingchi của
    # vai vào fast/ultra (không xin service_tier priority/ultrafast trên trạm công ích).
    new_fast = [m for m in (g.get("fast") or []) if m in new_members and not m.startswith(role_prefix) and not m.startswith("xingchi/")]
    new_ultra = [m for m in (g.get("ultra") or []) if m in new_members and not m.startswith(role_prefix) and not m.startswith("xingchi/")]

    args = [
        "magpie", "group", "set", gid,
        "models=" + ",".join(new_members),
        "stays=session",
        "fast=" + ",".join(new_fast),
        "ultra=" + ",".join(new_ultra),
    ]
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"  ! không sửa được group/{gid}: {r.stderr.strip()}", file=sys.stderr)
        rc = 1
    else:
        role_first = next((m for m in new_members if m.startswith(role_prefix)), "-")
        print(f"  ✓ group/{gid}: stays=session · provider vai={role_first} · ladder={new_members}")
sys.exit(rc)
PY
  then
    rc=1
  fi

  for entry in "${ROLES[@]}"; do
    IFS='|' read -r id name placeholder gid gname <<< "$entry"
    if provider_has_placeholder "$id"; then
      magpie provider off "$id" >/dev/null 2>&1 || warn "không đưa $id về off sau khi wire"
    else
      # Provider đã có key thật: đảm bảo bật để group dùng được ngay.
      magpie provider on "$id" >/dev/null 2>&1 || warn "không bật được $id"
    fi
  done
fi

exit "$rc"
