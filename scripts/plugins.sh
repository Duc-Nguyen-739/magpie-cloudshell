#!/usr/bin/env bash
# plugins.sh — cài các plugin provider của magpie-community + 7 provider Pi - *
# (Inference API chính thức của FreePi, API key tự dán sau khi cài).
# Lần đầu sẽ tải bun (~180 MB) về ~/.cache/magpie/bun; sau đó mới nhanh.
set -uo pipefail

export PATH="$HOME/.local/bin:$PATH"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PLUGINS=(
  "@magpie-community/opencode-autoclaw-auth@0.2.9"  # AutoClaw (Zhipu) — OAuth Google/z.ai
  "@magpie-community/opencode-workbuddy-auth"   # WorkBuddy / WorkBuddy AI
  "@magpie-community/opencode-zen-free-auth"    # OpenCode Zen Free — classifier jev
  "opencode-zen-freex@latest"                   # cùng provider, plugin thứ hai đang cài
  "@magpie-community/opencode-kiro-auth"        # Kiro
  "@magpie-community/opencode-cline-auth"       # Cline
  "@magpie-community/opencode-agnes-auth"       # Agnes — cài nhưng provider đang tắt
  "github:van90bg/magpie-freepi-hybrid"        # FreePi — nền hybrid cho provider chính
  # FreePi2…FreePi7: plugin private, cùng nền hybrid (xem install_private_plugin)
  # Tuỳ chọn, không cài trên máy tham chiếu (thêm bằng `magpie plugin add`):
  #   @magpie-community/opencode-agy-cli-auth   agy-cli (Antigravity)
  #   @magpie-community/opencode-qoder-auth     Qoder
  #   @magpie-community/opencode-zcode-auth     ZCode
)

say()  { printf '  %s\n' "$*"; }
warn() { printf '  ! %s\n' "$*" >&2; }

installed="$(magpie plugin list 2>/dev/null || true)"
rc=0

for spec in "${PLUGINS[@]}"; do
  if [[ "$installed" == *"$spec"* ]]; then
    say "đã có $spec"
    continue
  fi
  say "cài $spec…"
  if magpie plugin add "$spec" >/dev/null 2>&1; then
    say "  ✓ $spec"
  else
    warn "không cài được $spec (mạng? dung lượng?) — chạy lại sau: magpie plugin add $spec"
    rc=1
  fi
done

say ""
say "Đã cài $(magpie plugin list 2>/dev/null | grep -c '  on$' || true) plugin. Xem: magpie plugin list"

# Fix lỗi ảnh cho FreePi chính (hybrid cài từ GitHub): vá bản đã cài bằng script
# idempotent, chạy lại mỗi lần cài/cập nhật để không mất fix.
if [ -f "$REPO_DIR/scripts/patch-freepi-hybrid.mjs" ] && command -v node >/dev/null 2>&1; then
  if node "$REPO_DIR/scripts/patch-freepi-hybrid.mjs" >/dev/null 2>&1; then
    say "  ✓ magpie-freepi-hybrid: sanitize ảnh inline"
  else
    warn "không vá được sanitize ảnh cho magpie-freepi-hybrid — chạy tay: node scripts/patch-freepi-hybrid.mjs"
    rc=1
  fi
fi

# Nếu máy còn plugin cũ magpie-freepi-auth cùng phục vụ freepi, ưu tiên hybrid.
plugin_now="$(magpie plugin list 2>/dev/null || true)"
if [[ "$plugin_now" == *"magpie-freepi-auth"* && "$plugin_now" == *"magpie-freepi-hybrid"* ]]; then
  if magpie plugin use github:van90bg/magpie-freepi-hybrid freepi >/dev/null 2>&1; then
    say "ưu tiên github:van90bg/magpie-freepi-hybrid cho provider freepi"
  else
    warn "không đặt được plugin hybrid phục vụ freepi — chạy tay: magpie plugin use github:van90bg/magpie-freepi-hybrid freepi"
  fi
fi

# FreePi2…FreePi7 — plugin trong repo private. Không dùng spec `github:` được: bun
# tải tarball qua api.github.com mà không gửi token nên GitHub trả 404 với repo
# private. Cách chạy được: clone bằng gh rồi cài từ thư mục local. Mỗi lần chạy
# lại sẽ pull bản mới; chỉ `magpie plugin add` lại khi commit đổi (hoặc provider
# chưa có) để nạp mã mới mà không mất token đăng nhập.
install_private_plugin() {
  local label="$1" repo="$2" provider="$3" dir="$4"
  local had_provider=0 before="" after="" current=""
  current="$(magpie plugin list 2>/dev/null || true)"
  if [[ "$current" == *"$provider"* ]]; then
    had_provider=1
  fi
  if [ ! -d "$dir/.git" ]; then
    if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
      say "clone $label (repo private)…"
      if gh repo clone "Duc-Nguyen-739/$repo" "$dir" >/dev/null 2>&1; then
        say "  ✓ clone"
      else
        warn "không clone được $repo — kiểm tra quyền đọc repo (gh auth login)"
      fi
    else
      warn "$label là repo private: cần 'gh auth login' hoặc clone sẵn vào $dir"
    fi
  else
    before="$(git -C "$dir" rev-parse HEAD 2>/dev/null || true)"
    say "cập nhật $label (git pull)…"
    if git -C "$dir" pull --ff-only >/dev/null 2>&1; then
      after="$(git -C "$dir" rev-parse HEAD 2>/dev/null || true)"
    else
      warn "không pull được $label — dùng bản đang có ở $dir"
      after="$before"
    fi
  fi
  if [ -f "$dir/package.json" ]; then
    if [ "$had_provider" = 1 ] && [ -n "$before" ] && [ "$before" = "$after" ]; then
      say "đã có $label (mới nhất)"
      return 0
    fi
    say "cài $label từ $dir…"
    if magpie plugin add "$dir" >/dev/null 2>&1; then
      say "  ✓ $label"
    else
      warn "không cài được $label — chạy tay: magpie plugin add $dir"
      rc=1
    fi
  fi
}

install_private_plugin "FreePi2" "FreePiLogin2" "freepi2" "${FREEPI2_DIR:-$HOME/.local/src/FreePiLogin2}"
install_private_plugin "FreePi3" "FreePiLogin3" "freepi3" "${FREEPI3_DIR:-$HOME/.local/src/FreePiLogin3}"
install_private_plugin "FreePi4" "FreePiLogin4" "freepi4" "${FREEPI4_DIR:-$HOME/.local/src/FreePiLogin4}"
install_private_plugin "FreePi5" "FreePiLogin5" "freepi5" "${FREEPI5_DIR:-$HOME/.local/src/FreePiLogin5}"
install_private_plugin "FreePi6" "FreePiLogin6" "freepi6" "${FREEPI6_DIR:-$HOME/.local/src/FreePiLogin6}"
install_private_plugin "FreePi7" "FreePiLogin7" "freepi7" "${FREEPI7_DIR:-$HOME/.local/src/FreePiLogin7}"

# Đồng bộ bản vá model 1214 / Fetch models / tốc độ cho cả 7 plugin FreePi
# (hybrid cài từ GitHub + FreePiLogin2..7). Idempotent; chạy lại sau mỗi lần cập nhật.
if [ -f "$REPO_DIR/scripts/patch-freepi-models.mjs" ] && command -v node >/dev/null 2>&1; then
  if node "$REPO_DIR/scripts/patch-freepi-models.mjs" >/dev/null 2>&1; then
    say "  ✓ FreePi..FreePi7: alias 1214, Fetch models tươi, báo ad không chặn chat"
  else
    warn "không vá được FreePi..FreePi7 — chạy tay: node scripts/patch-freepi-models.mjs"
    rc=1
  fi
fi

# 7 provider Pi - * (Inference API chính thức, API key). Plugin nằm ngay trong
# repo tại providers/; key không nằm trong repo, người dùng tự dán sau.
bash "$REPO_DIR/scripts/setup-pi-providers.sh" || rc=1

# Provider Sybil (API key, sybil.com). Plugin nằm trong providers/sybil/.
bash "$REPO_DIR/scripts/setup-sybil-provider.sh" || rc=1

# Provider custom Xingchi (API key, api.xingchiapi.com). Không phải plugin;
# tạo record custom provider nếu chưa có, key người dùng tự dán sau.
bash "$REPO_DIR/scripts/setup-xingchi-provider.sh" || rc=1

# Provider custom Omni (API key, sub.omniai.cc). Không phải plugin; tạo record
# custom provider nếu chưa có, key người dùng tự dán sau.
bash "$REPO_DIR/scripts/setup-omni-provider.sh" || rc=1

# Provider custom KeyRuo (API key, api.keyruo.com). Không phải plugin; tạo record
# custom provider kiểu Codex CLI (responses-only) nếu chưa có, key tự dán sau.
bash "$REPO_DIR/scripts/setup-keyruo-provider.sh" || rc=1

# Turn Guard đã được ngường dùng gỡ và loại khỏi bộ cài: không cài lại middleware
# checkpoint lượt. Trần 105 lượt model của Xingchi xử lý
# bằng mở session mới kèm handoff (xem skill leader-ops).

# Ba provider Xingchi tách key theo vai (Reviewer / Reviewer Plan / Coder):
# tạo record + đồng bộ endpoint/header/routing=order, không đụng ladder và không
# ghi đè key đã có. Key ngường dùng tự dán bằng login.sh reviewer / reviewer-plan / coder.
if [ -f "$REPO_DIR/scripts/setup-xingchi-role-providers.sh" ]; then
  bash "$REPO_DIR/scripts/setup-xingchi-role-providers.sh" || rc=1
fi

# Middleware tách prompt_cache_key theo hội thoại cho Xingchi và 3 provider vai
# (tránh các subagent song song dùng chung khóa phiên gốc bị Xingchi chặn 400 nhầm).
if [ -f "$REPO_DIR/scripts/setup-xingchi-cache-key.sh" ]; then
  bash "$REPO_DIR/scripts/setup-xingchi-cache-key.sh" || rc=1
fi

exit "$rc"
