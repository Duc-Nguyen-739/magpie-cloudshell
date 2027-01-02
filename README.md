# magpie trên Cloud Shell — cài một lần, chỉ còn đăng nhập

Dựng lại **đúng** cấu hình magpie đang chạy trên một máy Cloud Shell thật: 27 provider
(22 bật), 9 routing group mẫu, OpenCode + OpenChamber → `group/leader`, chạy
headless không cần systemd, và hai lệnh `openchamber` / `openmagpie` in ra **link web đã
kèm key** — bấm là vào, không phải dán gì. Model trong group do bạn tự chọn; repo không
đồng bộ ladder từ máy tham chiếu.

Mục tiêu: clone repo → `bash bootstrap.sh` → **bạn chỉ cần đăng nhập tài khoản** vào các
provider (phần lớn là bấm link, không phải dán key).

> **Phần quan trọng nhất là đăng nhập AutoClaw** (OAuth trình duyệt, không phải API key):
> [`docs/autoclaw-login.md`](docs/autoclaw-login.md). Trên Cloud Shell, trình duyệt của
> bạn không ở cùng máy với magpie nên phải chuyển tiếp cổng — tài liệu đó có 3 cách.

**magpie là dự án của yetone — repo chính thức: <https://github.com/yetone/magpie>.**
Repo này chỉ là bộ script cài đặt + cấu hình mẫu; mọi hành vi của magpie lấy tài liệu
chính thức làm chuẩn:

| | |
|---|---|
| Repo | <https://github.com/yetone/magpie> |
| Bắt đầu | <https://usemagpie.ai/docs/start> |
| Tham chiếu đầy đủ (mọi lệnh, mọi field) | <https://github.com/yetone/magpie/blob/main/docs/reference.md> |
| Plugin cộng đồng | <https://github.com/magpie-community/plugins> |
| Intent routing | <https://usemagpie.ai/docs/intent> |
| Docker / server / NAS | <https://usemagpie.ai/docs/docker> |
| Discord | <https://discord.gg/vGSnD3ZKQF> |
| OpenCode V2 docs | <https://opencode.ai/v2/docs/> |
| OpenChamber | <https://www.npmjs.com/package/@openchamber/web> |

---

## TL;DR (English)

A reproducible, headless magpie setup for Google Cloud Shell / VPS / WSL / container.
Step 1 is the official magpie repo; everything after that is this repo's setup, and the
only manual step left is signing in to providers.

```sh
# 1) magpie, from the official repo (or let bootstrap.sh do it — see below)
git clone https://github.com/yetone/magpie.git ~/.local/src/magpie
cd ~/.local/src/magpie && make cli && install -m755 magpie ~/.local/bin/magpie

# 2) this repo's setup: one line — clone + plugins + wrappers + OpenCode/OpenChamber
bash <(curl -fsSL https://raw.githubusercontent.com/Duc-Nguyen-739/magpie-cloudshell/master/install.sh)

# 3) sign in — the only manual step; groups are created right after each sign-in
bash scripts/login.sh autoclaw
bash scripts/login.sh workbuddy
bash scripts/login.sh qoder        # tuỳ chọn — cài plugin qoder trước
bash scripts/login.sh keys

openchamber                # both UIs up, links printed with the key already in them
```

Nothing else to install after the sign-ins. An AI agent can do steps 1–2 —
see [`AGENTS.md`](AGENTS.md). The exact setup reproduced: [`docs/inventory.md`](docs/inventory.md).

---

## Cài gì, ở đâu

| Thành phần | Vị trí | Vai trò |
|---|---|---|
| magpie 0.1.x (terminal build) | `~/.local/bin/magpie` | gateway + web UI + CLI quản lý |
| 14 plugin provider | `~/.config/magpie/plugins/` | AutoClaw, WorkBuddy, OpenCode Zen Free (+ `opencode-zen-freex`), Kiro, Cline, agnes, FreePi, FreePi2, FreePi3, FreePi4, FreePi5, FreePi6, FreePi7 |
| OpenCode v2 | `~/.opencode/bin/opencode` | agent code trong terminal |
| OpenChamber | `~/.npm-global/bin/openchamber` | web UI cho OpenCode (cổng 3000) |
| 7 agent | `~/.config/opencode/agents/` (toàn máy) hoặc `<repo>/.opencode/agents/` (riêng repo) | `leader` + `review`, `reviewplan`, `coder`, `tester`, `tester2`, `tester3` |
| OpenCode plugin | `~/.config/opencode/plugins/` | `sanitize-inline-data` (chặn data URI base64 bị cắt → FreePi `image_unscreenable`) + `jev-builtin` (tool `jev.decide`, gate staging/main, screen); `leader-gate` (GATE) đi kèm repo dự án tại `<repo>/.opencode/plugins/` |
| skill thư viện | `~/.config/magpie/library/skills/` | 13 skill; agent **không** nạp, chỉ hai ngoại lệ `magpie-sessions`/`magpie-quota` |
| skill Jev | `~/.config/opencode/skills/jev-judge/` | protocol gọi `jev.decide`; design doc `~/.config/opencode/jev-phase3-design.md` |
| skill vận hành Leader | `~/.config/opencode/skills/leader-ops/` | `leader` tự nạp từ lúc chốt phạm vi: điều phối quyền ghi, kiểm rủi ro phát hành, đổi yêu cầu, bảo vệ tệp, gỡ điểm chặn chung, đo thời gian và xử lý sự cố subagent |
| wrapper | `~/.local/bin/openchamber`, `openmagpie`, `magpie-headless-*` | bật + in link kèm key |
| dữ liệu magpie | `~/.config/magpie/` (600) | provider, group, auth, web-key |
| log | `~/.local/state/magpie/headless.log` | log supervisor |

Cổng: **3425** gateway · **3430** magpie web UI · **3000** OpenChamber.
Kiểm kê chi tiết (phiên bản, tài khoản, model, rule): [`docs/inventory.md`](docs/inventory.md).

## Jev 1.13 — lớp trọng tài (tự động)

Repo cài kèm plugin `jev-builtin` + skill `jev-judge`:

- `jev.decide`: tool gọi Jev 1.13 free qua OpenCode built-in decisions API; không cần key riêng.
- Hook permission: staging push/merge luôn `allow`, không gọi Jev, không hỏi; force/delete staging cũng `allow`; main ở repo thường `allow` (agent tự commit/push); riêng `spx-exception-handling` main `deny` mặc định, chỉ mở bằng marker one-shot `# jev-allow-main` khi user yêu cầu; `--all`/`--mirror` deny; `gh pr merge` repo thường allow, protected deny/marker.
- Hook screen: `webfetch`/`websearch` được Jev chấm prompt injection/unsafe; ≥0.9 giữ lại, 0.5–0.9 cảnh báo.
- Phạm vi: mọi git repo; bỏ qua thư mục không phải git.
- Prerequisite: OpenCode 2.5+ và model `opencode/jev-1.13-free` có trong provider OpenCode Zen. Không cần API key riêng.
- Cài: `bootstrap.sh` tự cài; máy đã cài thì `bash scripts/setup-opencode.sh --sync` (AGENTS.md có backup) rồi restart OpenChamber/OpenCode.
- Test: `bash scripts/test-jev.sh` (mock; không gọi mạng).
- Design/rollback: `config/opencode/jev-phase3-design.md`.

## Skill vận hành Leader (`leader-ops`)

`leader-ops` (`config/skills/leader-ops/SKILL.md`) là skill vận hành dành **riêng cho Leader tự nạp**
(không giao cho 6 subagent). Leader được mở đúng `skill` `leader-ops` `allow` (mọi skill khác vẫn giữ
luật cũ: bản global `skill` mặc định `deny`, `execute` global vẫn `deny` — khi `execute` bị `deny` skill
dùng đường shell `curl` read-only và không tự hủy bằng `interrupt`).

Các mục §9–14 trong [hướng dẫn điều phối](config/skills/leader-ops/SKILL.md) dùng ngay từ B0.
Leader chuyển cùng bằng chứng về quyền ghi cho BRIEF và PREP, yêu cầu kiểm sớm rủi ro
phát hành, phân loại tệp phải giữ khi đổi yêu cầu và ghi thời gian theo từng giai đoạn.
Các vai vẫn kết luận độc lập. Các phiên con tự báo kết quả, không cần đặt hẹn giờ.

- **Chỉ cập nhật nội dung skill** khi Leader đã có quyền: kiểm tra bản cài có sửa riêng
  hay không rồi đồng bộ duy nhất `config/skills/leader-ops/SKILL.md` sang
  `~/.config/opencode/skills/leader-ops/SKILL.md`. Các profile dùng chung tệp này.
  Kiểm tra hai bản bằng `cmp` và nạp lại skill trong phiên cần dùng. Tránh chạy bộ cài
  đầy đủ giữa lúc các phiên khác đang làm việc.
- **Máy mới cài lần đầu** bằng `install.sh`/`bootstrap.sh`: tự có `~/.config/opencode/skills/leader-ops/SKILL.md`
  và `~/.config/opencode/agents/leader.md` đã mở quyền (không cần thêm bước).
- **Máy đã cài trước đó** (đã có `~/.config/opencode/agents/leader.md`): `bootstrap.sh`/`setup-opencode.sh`
  luôn cài skill nhưng mặc định không ghi đè `leader.md` đã có. Để cập nhật đủ cả quyền lẫn prompt trong
  `leader.md`, chạy sau khi `git pull` (hoặc `bootstrap.sh`):
  `bash scripts/setup-opencode.sh --sync --no-mcp` (có backup vào `~/.config/opencode/agents-backups/`,
  giữ dòng `model:` cục bộ). Chạy lúc các pipeline đang dừng vì script ghi lại plugin global gây reload
  (`plugin.loaded` làm mất cache `childGates` trong bộ nhớ của `leader-gate.js` cho session đang mở).
  Mở phiên Leader mới (hoặc bảo phiên đang mở gọi `skill` id `leader-ops`) để dùng ngay.
- **Repo dùng profile agent riêng** (ví dụ `spx-exception-handling`): Leader của repo đó đọc
  `<repo>/.opencode/agents/leader.md`, không phải bản global. Sau `--sync` ở trên, đồng bộ profile vào repo:
  `bash scripts/setup-project-agents.sh <đường-dẫn-repo> --profile spx-exception-handling --sync` (chỉ khi
  pipeline dừng sạch, vì file này git-tracked), và thêm ngoại lệ rõ cho `leader-ops` vào Luật 16 (Nhóm C)
  + `Vai & quyền` + `§6.4` của `AGENTS.md` trong repo đó (Leader global thì không cần bước này).

## Bạn cần gì

| | |
|---|---|
| Máy | Linux x86_64/arm64: Google Cloud Shell, VPS, WSL, container — không cần desktop |
| Phần mềm | `curl`, `git`, `node` ≥ 20 (Cloud Shell có qua nvm) |
| Dung lượng | ~800 MB (magpie 55 + bun 180 + OpenChamber 290 + OpenCode 300) |
| Tài khoản | AutoClaw (Zhipu), WorkBuddy, Qoder — đăng nhập bằng trình duyệt; OpenCode Zen / Kilo — API key (tuỳ chọn) |

## Cài

**Một lệnh cho máy mới** (đã có `git`, `curl`, `node` ≥ 20):

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/Duc-Nguyen-739/magpie-cloudshell/master/install.sh)
```

Lệnh này clone repo về `~/.local/src/magpie-cloudshell` rồi chạy `bootstrap.sh`;
chạy lại vẫn an toàn (repo đã có thì `git pull`). Thêm `--from-source` để build
magpie từ repo chính chủ, `--minimal` để chỉ cài magpie. Nếu đang đứng trong repo:
`bash install.sh` tương đương `bash bootstrap.sh`.

Phần dưới là cách làm thủ công từng bước, dùng khi muốn kiểm soát từng công đoạn.

**Bước 1 — magpie từ repo chính chủ.** Chọn một trong hai:

```sh
# a) build từ source (cần git + Go ≥ 1.26; Cloud Shell có sẵn Go)
git clone https://github.com/yetone/magpie.git ~/.local/src/magpie
cd ~/.local/src/magpie && make cli
install -m755 magpie ~/.local/bin/magpie

# b) để bootstrap tự làm: nó clone repo chính chủ và build hộ
bash bootstrap.sh --from-source
```

Hoặc dùng bản dựng sẵn chính thức (nhanh nhất, không cần Go):
`curl -fsSL https://usemagpie.ai/install.sh | MAGPIE_CLI=1 sh`
— `bootstrap.sh` không có `--from-source` sẽ gọi đúng lệnh này.

**Bước 2 — setup của repo này:**

```sh
git clone https://github.com/Duc-Nguyen-739/magpie-cloudshell.git
cd magpie-cloudshell
bash bootstrap.sh
```

FreePi chính dùng plugin **`github:van90bg/magpie-freepi-hybrid`** (provider `freepi`).
FreePi2/FreePi3/FreePi4/FreePi5/FreePi6/FreePi7 là sáu plugin **cùng nền hybrid** nằm
trong **repo private** `Duc-Nguyen-739/FreePiLogin2`, `FreePiLogin3`, `FreePiLogin4`,
`FreePiLogin5`, `FreePiLogin6`, `FreePiLogin7` (giữ tên, icon và thư mục trạng thái
riêng `~/.freepi2` … `~/.freepi7`): trước khi chạy `bootstrap.sh`, máy cần `gh auth login`
bằng tài khoản đọc được các repo đó (hoặc clone sẵn vào `~/.local/src/FreePiLogin2` …
`~/.local/src/FreePiLogin7`). `scripts/plugins.sh` clone/pull các repo đó và nạp lại
plugin khi commit đổi; thiếu quyền thì chỉ cảnh báo và bỏ qua các plugin đó, provider
còn lại vẫn cài bình thường.

Bảy provider **Pi - Leader, Pi - Reviewer, Pi - Reviewer Plan, Pi - Coder, Pi - Tester,
Pi - Tester 2, Pi - Tester 3** dùng FreePi Inference API (`https://inference.freepi.ai/v1`,
API key) nằm sẵn trong `providers/` của repo; `scripts/plugins.sh` tự gọi
`scripts/setup-pi-providers.sh` để cài chúng. Repo **không chứa API key** — sau khi cài,
dán key trong web UI (`openmagpie` → Settings → Providers → Add provider → From plugins).
Chi tiết: [`docs/pi-providers.md`](docs/pi-providers.md).

Provider **Sybil** (`sybil`) dùng API OpenAI-compatible của Sybil
(`https://api.hub.sybil.com/v1`, API key tạo tại sybil.com/keys), model
`deepseek-ai/DeepSeek-V4.1-Flash-1214` và `deepseek-ai/DeepSeek-V4.1-Flash-1017`
(miễn phí trong preview). Plugin nằm trong
`providers/sybil/`; `scripts/plugins.sh` gọi `scripts/setup-sybil-provider.sh` để cài.
Sau khi cài, dán API key trong web UI → Add provider → From plugins → **Sybil**.
Chi tiết: [`docs/sybil-provider.md`](docs/sybil-provider.md).

`bootstrap.sh` chạy 9 bước, **chạy lại nhiều lần vẫn an toàn**:

1. Cài magpie — bỏ qua nếu đã có (dùng `--from-source` để build từ repo chính chủ).
2. Cài 14 plugin provider (lần đầu tải bun ~180 MB).
3. Copy `openchamber`, `openmagpie`, `magpie-headless-*`, `magpie-finish` vào `~/.local/bin`
   (kèm bản sao scripts/config ở `~/.local/share/magpie-cloudshell`).
4. Thêm khối PATH + tự bật vào `~/.bashrc` (đánh dấu `# >>> magpie-cloudshell >>>`).
5. Cài OpenCode (script curl chính thức) và OpenChamber (`npm -g @openchamber/web`),
   kèm plugin OpenCode `sanitize-inline-data` + `jev-builtin`; cài
   instructions toàn cục `~/.config/opencode/AGENTS.md`, hai skill `jev-judge` +
   `leader-ops` và design doc Jev.
6. Bật gateway + web UI, in link đã kèm key.
7. Cấu hình magpie giống máy tham chiếu: `settings.json` (theme dark, vision +
   `visionEffort=max`, image gen, redaction, check-in AutoClaw/WorkBuddy, `checkinAt=00:10`,
   `compactAt=200000`, cỡ chữ…), bật `opencode-zen` nhưng chỉ expose `jev-1.13-free`,
   bật `opencode-zen-free` (free tier hoạt động lại 2026-11-25) và `agnes`; tắt
   `copilot`/`kilo`/`cline`/`autoclaw`; **giá model (input/output/cache)**
   của WorkBuddy/Xingchi, context/output/reasoning của FreePi qua
   `scripts/setup-model-settings.sh`; settings giao diện OpenChamber qua
   `scripts/setup-openchamber.sh` (seed `config/openchamber-settings.json`, chỉ thêm
   khoá thiếu; OpenChamber 2.12 tách hồ sơ sang `preferences.json` nên script ghi cả
   hai file khi preferences đã có).
8. Tạo group còn thiếu + trỏ agent (chưa có model thì đăng nhập xong sẽ tự tạo).
   `finish.sh` không reset ladder đã có — model trong group do bạn chọn.
9. In việc còn lại: đăng nhập.

Tuỳ chọn: `--from-source`, `--minimal` (chỉ magpie, không OpenCode/OpenChamber),
`--no-autostart`.

**Bước 3 — đăng nhập provider.** Xong, không phải cài gì nữa.

## Đăng nhập provider — phần duy nhất phải làm tay

```sh
bash scripts/login.sh              # trạng thái từng provider
bash scripts/login.sh autoclaw     # AutoClaw (Zhipu) — quan trọng nhất
bash scripts/login.sh workbuddy    # WorkBuddy AI
bash scripts/login.sh freepi       # FreePi chính (plugin hybrid github:van90bg/magpie-freepi-hybrid)
bash scripts/login.sh freepi2      # FreePi2 … freepi7 (plugin private nền hybrid, mỗi cái một tài khoản)
bash scripts/login.sh qoder        # Qoder (tuỳ chọn — cần plugin qoder)
bash scripts/login.sh zcode        # ZCode (tuỳ chọn — cần plugin zcode)
bash scripts/login.sh keys         # OpenCode Zen + Kilo (dán API key)
```

Trên máy tham chiếu, plugin `qoder`/`zcode` **không** được cài nên `magpie providers`
không liệt kê hai provider này (chỉ còn record trong `providers.json`).

Hoặc mở link web UI → **Settings → Providers → Add / Sign in**. Hai cách gọi cùng một
gateway nên kết quả như nhau.

> **Trên Cloud Shell, đây là cách đã dùng ở máy tham chiếu**: chạy
> `magpie plugin login autoclaw` (chọn `2` = z.ai) trước, hoặc bấm **Sign in** cho AutoClaw
> trong web UI → chạy `bash scripts/autoclaw-link.sh --relay` → mở link
> `https://<random>.trycloudflare.com/` vừa in ra trên điện thoại → slider Aliyun → z.ai →
> đồng ý uỷ quyền → trình duyệt dừng ở `http://localhost:<cổng>/auth/callback-…` và trang
> đó không load được → **copy nguyên URL** rồi chạy
> `bash scripts/autoclaw-link.sh --callback '<url>'`.
> Lý do cần relay (preview trả `403 forbidden origin`) + từng bước + cách xử lý khi cổng
> bận: [`docs/autoclaw-login.md`](docs/autoclaw-login.md) (Cách A2).
> Cách cũ — mở preview `https://<cổng>-<WEB_HOST>/` rồi dán `Callback URL` vào hộp đăng
> nhập — vẫn là phương án thay thế khi `/captcha` không trả 403 (Cách A).

**Mỗi lần đăng nhập xong, `login.sh` tự chạy `finish.sh`** — tạo/cập nhật group và trỏ
agent, nên bạn không phải làm gì thêm. Thêm `--no-finish` nếu muốn tự chạy sau.

Nếu bạn đăng nhập **trong web UI** (cách dùng trên Cloud Shell), lần mở kế tiếp
`openmagpie` / `openchamber` sẽ tự tạo group một lần khi thấy đã có model. Muốn làm ngay:
`magpie-finish`.

| Provider | Cách đăng nhập | Chi tiết |
|---|---|---|
| AutoClaw (Zhipu) | OAuth Google/z.ai; trên Cloud Shell dùng **relay + cloudflared, gọi callback local** | [`docs/autoclaw-login.md`](docs/autoclaw-login.md) |
| WorkBuddy AI | OAuth web (hoặc desktop sign-in / API key) | [`docs/providers.md`](docs/providers.md) |
| Qoder | OAuth web | [`docs/providers.md`](docs/providers.md) |
| OpenCode Zen | API key `oc_…` — **bật**, chỉ expose `jev-1.13-free` (classifier) | [`docs/zen-free.md`](docs/zen-free.md) |
| Kilo | API key `eyJ…` | [`docs/providers.md`](docs/providers.md) |
| OpenCode Zen Free | plugin, key công khai — **bật** (free tier hoạt động lại 2026-11-25; hạn mức theo IP dùng chung) | [`docs/providers.md`](docs/providers.md) |
| FreePi2 | Plugin hybrid (trình duyệt / dán Bearer token) — tài khoản thứ hai, **repo private** `Duc-Nguyen-739/FreePiLogin2`; `scripts/plugins.sh` clone/pull về `~/.local/src/FreePiLogin2` rồi cài; kho riêng `~/.freepi2` | [`docs/freepi2.md`](docs/freepi2.md) |
| FreePi3 | Plugin hybrid (trình duyệt / dán Bearer token) — tài khoản thứ ba, **repo private** `Duc-Nguyen-739/FreePiLogin3`; clone/pull `~/.local/src/FreePiLogin3`; kho riêng `~/.freepi3` | [`docs/freepi3.md`](docs/freepi3.md) |
| FreePi4 | Plugin hybrid (trình duyệt / dán Bearer token) — tài khoản thứ tư, **repo private** `Duc-Nguyen-739/FreePiLogin4`; clone/pull `~/.local/src/FreePiLogin4`; kho riêng `~/.freepi4` | [`docs/freepi4.md`](docs/freepi4.md) |
| FreePi5 | Plugin hybrid (trình duyệt / dán Bearer token) — tài khoản thứ năm, **repo private** `Duc-Nguyen-739/FreePiLogin5`; clone/pull `~/.local/src/FreePiLogin5`; kho riêng `~/.freepi5` | [`docs/freepi5.md`](docs/freepi5.md) |
| FreePi6 | Plugin hybrid (trình duyệt / dán Bearer token) — một tài khoản riêng, **repo private** `Duc-Nguyen-739/FreePiLogin6`; clone/pull `~/.local/src/FreePiLogin6`; kho riêng `~/.freepi6` | [`docs/freepi6.md`](docs/freepi6.md) |
| FreePi7 | Plugin hybrid (trình duyệt / dán Bearer token) — một tài khoản riêng, **repo private** `Duc-Nguyen-739/FreePiLogin7`; clone/pull `~/.local/src/FreePiLogin7`; kho riêng `~/.freepi7` | [`docs/freepi7.md`](docs/freepi7.md) |
| Pi - Leader | API key — FreePi Inference API, `providers/pi-leader` (`freepi8`); dán key qua web UI | [`docs/pi-providers.md`](docs/pi-providers.md) |
| Pi - Reviewer | API key — FreePi Inference API, `providers/pi-reviewer` (`pi-reviewer`); dán key qua web UI | [`docs/pi-providers.md`](docs/pi-providers.md) |
| Pi - Reviewer Plan | API key — FreePi Inference API, `providers/pi-reviewer-plan` (`pi-reviewer-plan`); dán key qua web UI | [`docs/pi-providers.md`](docs/pi-providers.md) |
| Pi - Coder | API key — FreePi Inference API, `providers/pi-coder` (`pi-coder`); dán key qua web UI | [`docs/pi-providers.md`](docs/pi-providers.md) |
| Pi - Tester | API key — FreePi Inference API, `providers/pi-tester` (`pi-tester`); dán key qua web UI | [`docs/pi-providers.md`](docs/pi-providers.md) |
| Pi - Tester 2 | API key — FreePi Inference API, `providers/pi-tester2` (`pi-tester2`); dán key qua web UI | [`docs/pi-providers.md`](docs/pi-providers.md) |
| Pi - Tester 3 | API key — FreePi Inference API, `providers/pi-tester3` (`pi-tester3`); dán key qua web UI | [`docs/pi-providers.md`](docs/pi-providers.md) |
| Sybil | API key — `providers/sybil` (`sybil`), models `deepseek-ai/DeepSeek-V4.1-Flash-1214`, `deepseek-ai/DeepSeek-V4.1-Flash-1017`; dán key qua web UI | [`docs/sybil-provider.md`](docs/sybil-provider.md) |

## Group + agent (tự động sau khi đăng nhập)

`login.sh` đã chạy `finish.sh` cho bạn sau mỗi lần đăng nhập. Nếu bạn đăng nhập bằng
**web UI** thay vì `login.sh`, chạy một lần:

```sh
bash scripts/finish.sh
```

Nó tạo **group còn thiếu**, rồi trỏ OpenCode và OpenChamber → `group/leader`. Model
trong group là **ví dụ**; repo không đồng bộ ladder từ máy tham chiếu, và `finish.sh`
không reset group đã có. Bạn tự chọn model bằng
`magpie group set <id> models=…` / `models+=…` / `models-=…`:

| Group | Dùng cho | Model hiện tại (2026-12-23) |
|---|---|---|
| `main` | chat thường ngày, `stays=session` | `freepi/deepseek-v4.1-flash` → `workbuddy-ai/hy4flash-free` → `autoclaw/zai_glm-5.3-flash` |
| `leader` | OpenCode + OpenChamber: quyết định + điều phối, `stays=turn` | `workbuddy-ai/minimax-m4:max` → `workbuddy-ai/deepseek-v4.1-flash:max` |
| `review` | khảo sát + brief hướng + viết plan | `freepi3/deepseek-v4.1-flash-1214` → `freepi7/deepseek-v4.1-flash-1214` → `pi-reviewer/deepseek-v4.1-flash` → `freepi8/deepseek-v4.1-flash` → `tokenharbor/deepseek-v4.1-flash:free` → `workbuddy-ai/deepseek-v4.1-flash` |
| `reviewplan` | gác hướng + kiểm chứng/sửa plan + audit cuối | `freepi2/deepseek-v4.1-flash-1214` → `pi-reviewer-plan/deepseek-v4.1-flash` → `tokenharbor/deepseek-v4.1-flash:free` → `workbuddy-ai/deepseek-v4.1-flash` |
| `coder` | viết code theo plan | `freepi4/deepseek-v4.1-flash-1214` → `pi-coder/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |
| `tester` | chạy test, báo lỗi | `freepi/deepseek-v4.1-flash-1214` → `pi-tester/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |
| `tester-2` | tester độc lập | `freepi6/deepseek-v4.1-flash-1214` → `pi-tester2/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |
| `tester-3` | tester thứ ba | `freepi5/deepseek-v4.1-flash-1214` → `pi-tester3/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |
| `compress` | nén hội thoại OpenCode V2, `routing=order`, `levels=low` | `workbuddy-ai/deepseek-v4.1-flash` → `opencode-zen-free/deepseek-v4.1-flash-free` → `freepi7/deepseek-v4.1-flash-1214` |
| `free` | tác vụ phụ (title, tóm tắt, docs), `routing=order`, `levels=none` | `nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` → `opencode-zen-free/deepseek-v4.1-flash-free` → `freepi7/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |

Chín group mẫu: sáu group subagent (`review`, `reviewplan`, `coder`, `tester`,
`tester-2`, `tester-3`) dùng `routing=order`, `effort=auto`, classifier
`opencode-zen/jev-1.13-free`; `leader` chỉ có `levels=max` (không classifier/effort);
`main` có classifier/effort + `context=131000`; `group/compress` dùng
`routing=order`, `levels=low`, không classifier/effort; không group nào có rule.
Levels hiện tại: `main` `low,high,max`; `leader` `max`;
`review`/`reviewplan`/`coder`/ba tester `low,high,max`. `group/free` do bạn tự tạo và
tự quản ladder.

OpenCode V2 nén hội thoại bằng `agents.compaction.model = magpie/group/compress` kèm
`compaction.auto/background: true`, `buffer: "25%"`, `keep.tokens: 30000`;
`scripts/setup-agents.sh` + `scripts/set-opencode-compaction.py` đặt các khoá này khi
thiếu (chỉ thêm, không ghi đè lựa chọn khác). Chi tiết:
[`docs/opencode.md`](docs/opencode.md) và [`docs/groups.md`](docs/groups.md).

Sau khi đăng nhập thêm provider, `finish.sh` chỉ áp lại giá/context/output và tạo group
còn thiếu; muốn thêm model vào group đã có thì chạy
`magpie group set <id> models+=<provider/model>`.

### Cài 7 agent riêng cho một repo

`bootstrap.sh` cài 7 agent **toàn máy** vào `~/.config/opencode/agents/`. Muốn repo tự
mang agent (commit theo repo, máy khác clone về là có), cài vào `.opencode/agents/` của
chính repo đó:

```sh
cd /đường/dẫn/repo-cua-ban
bash /đường/dẫn/magpie-cloudshell/scripts/setup-project-agents.sh .
```

- Mặc định chỉ thêm file còn thiếu; `--sync` mới ghi đè file đã có (backup trong
  `.opencode/agents/backups/`), `--dry-run` chỉ in việc sẽ làm.
- **Model do bạn chọn**: sửa dòng `model:` trong `.opencode/agents/*.md` theo group/model
  máy đang có. Khi máy chưa có group/model đó, script tự lùi về `magpie/group/leader`;
  bỏ bước kiểm tra bằng `--no-model-check`.
- Không cần biết repo tên gì — chạy trong bất kỳ repo nào, đường dẫn do bạn truyền.
- `.opencode/agents/` nằm trong repo: thêm `backups/` vào `.gitignore` nếu commit.
- Mở OpenCode/OpenChamber **trong repo đó** để nhận agent.

## Profile agent riêng cho một repo

Ngoài bộ agent toàn máy ở `config/agents/`, repo giữ **profile theo project** cho ba
repo dùng pipeline 7 agent. Các repo còn lại (`attendance`, `spx-diem-danh`) **không
dùng 7 agent** (đã tắt trong `opencode.json` của repo đó, xem bên dưới).

> Bộ toàn máy ở `config/agents/` đang viết theo quy ước repo GAS (gate `npm test`, `test:py`,
> `check:drift`, `build:local`, `test:chrome`, `test:app`; `clasp push`; luật hai kho;
> `DESIGN.md` theo Luật 13/19). Repo khác loại nên dùng profile riêng, hoặc sửa bộ toàn máy
> cho phù hợp trước khi dùng.

| Profile | Dùng cho | Gồm |
|---|---|---|
| `spx-exception-handling` | repo `spx-exception-handling` | 7 agent cấp project (leader, review, reviewplan, coder, tester, tester2, tester3) với luật GAS/hai kho, `PROMOTE` phát hành `staging` → `main`, MCP và gate của repo đó |
| `gas-project-spx-trips` | repo `gas-project-spx-trips` | 7 agent cấp project theo `AGENTS.md`/`skills/` của trips, shell/shebang read-only và quyền probe của Leader trips |
| `gas-project-spx-trips2` | repo `gas-project-spx-trips2` | 7 agent cấp project theo `AGENTS.md`/`skills/` của trips2, leader đọc/probe/deploy Worker theo scope repo |

Ba profile đều có **Review** và **Reviewplan** là kênh thu thập thông tin tối đa cho
Leader: đọc repo + repo lân cận, chạy test/lint/build/probe, `webfetch`/`websearch`,
MCP `magpie-web-search`/`magpie-sessions`/`cloudflare-docs`, `chrome-devtools`
**read-only** (một browser tại một thời điểm, nhường `tester3`), Code Mode cho tool
đọc; vẫn chỉ ghi `.opencode/plans/**` (và artifact Spec Kit được phép), không sửa
source/test. Với **plan lớn**, Leader chia plan thành các part rời trong
`.opencode/plans/<slug>/parts/`, giao `review` (`GIAI ĐOẠN: PLAN PART`) và
`reviewplan` (`MODE: COWRITE`) cùng viết song song; `review` merge thành `plan.md`
+ freeze `artifact_hash`; sau đó `reviewplan` **vẫn bắt buộc** kiểm tra lại toàn bộ
plan ở session `MODE: GATE`/`MODE: PLAN` mới (không miễn trừ phần nó đã viết).

Cài vào một bản clone:

```sh
bash scripts/setup-project-agents.sh ~/spx-exception-handling \
     --profile spx-exception-handling --sync
bash scripts/setup-project-agents.sh ~/gas-project-spx-trips \
     --profile gas-project-spx-trips --sync
bash scripts/setup-project-agents.sh ~/gas-project-spx-trips2 \
     --profile gas-project-spx-trips2 --sync
bash scripts/setup-project-agents.sh ~/spx-exception-handling \
     --profile spx-exception-handling --dry-run   # chỉ xem
```

Agent nằm ở `<repo>/.opencode/agents/` (cấp project, thắng agent toàn cục) và được
commit cùng repo. Profile chỉ là **nguồn cài**; sau khi cài, bản trong repo là bản chạy.
Cập nhật profile: copy lại 7 file từ repo nguồn vào `config/profiles/<tên>/agents/`,
chạy `python3 scripts/check-agents.py --source config/profiles/<tên>/agents` và
`python3 -m unittest discover -s tests`.

## Giá và input/output của model

`scripts/setup-model-settings.sh` chạy tự động trong `finish.sh` (và `bootstrap.sh`),
áp lại sau mỗi lần đăng nhập:

- **Giá**: `*/deepseek-v4.1-flash` = `1,4,0.1,1.25` (input/output/cache read/cache
  write, USD mỗi 1M token), `*/jev-1.13-free` = `0,0,0,0`, hai model WorkBuddy
  đang expose = `1,4,0.1,1.25`; riêng **cả 7 FreePi** đặt giá `0,0,0,0` cho
  `deepseek-v4.1-flash` và alias `deepseek-v4.1-flash-1214` (Free Unlimited).
- **FreePi input/output**: cả bảy provider đặt cho `deepseek-v4.1-flash` +
  `deepseek-v4.1-flash-1214`: `--context 1048576 --output 943718 --vision on
  --reasoning low,high,max` (đúng thông số FreePi công bố cho bản 1214);
  `--reasoning-override low,medium,high,max` giữ mức `max` mà catalog FreePi không khai.
  `glm-5.3-flash` và `particle` giữ output `32768`.
- **FreePi provider**: FreePi2–7 expose `deepseek-v4.1-flash`,
  `deepseek-v4.1-flash-1214`, `glm-5.3-flash`, `particle`; queue 32,
  account-concurrency 1, RPM off. `freepi` chính đặt `routing=drain` + 1 slot/tài
  khoản, thêm alias `deepseek-v4.1-flash-1214` kiểu `+model` và giữ danh sách model
  người dùng đã chọn.
- **Plugin FreePi**: `scripts/patch-freepi-models.mjs` vá đồng bộ cả 7 plugin
  (alias 1214 → id free `deepseek-v4.1-flash`, Fetch models luôn `force: true`,
  báo ad `/ads/next` không chặn chat quá 250ms, timeout catalog 2s).
- **Xingchi**: model đang có dùng Responses API; `scripts/setup-xingchi-provider.sh`
  (bootstrap/`plugins.sh` gọi) tạo provider custom nếu chưa có với key tạm, ngường dùng
  dán key thật bằng `bash scripts/login.sh xingchi` hoặc web UI; `setup-model-settings.sh`
  đặt endpoint Responses, `stream=only`, header Codex CLI `codex_cli_rs/0.167.0`
  (`User-Agent`, `originator`, `version`), giá/context/output/efforts. Để tránh bị
  Xingchi chặn do xoay nhiều key: `routing=order` (không rotate) và `limit-rest=both`.
  Ba provider vai `reviewer` (Reviewer), `reviewer-plan`
  (Reviewer Plan), `coder` (Coder) do
  `scripts/setup-xingchi-role-providers.sh` tạo (mỗi provider 1 key riêng tự dán qua
  `login.sh reviewer` / `reviewer-plan` / `coder`, model `gpt-6.1-sol` Responses API
  tier `ultrafast`; tự migrate từ id cũ `xingchi-reviewer`/`xingchi-reviewer-plan`/
  `xingchi-coder` nếu máy còn id cũ),
  dùng chung middleware `xingchi-cache-key` — xem
  [`docs/xingchi-role-providers.md`](docs/xingchi-role-providers.md). Turn Guard
  đã gỡ khỏi bộ cài, không tự cài lại.
- **Omni / KeyRuo**: relay kiểu Codex CLI; `scripts/setup-omni-provider.sh` và
  `scripts/setup-keyruo-provider.sh` tạo provider custom với key tạm (người dùng dán key
  thật qua `bash scripts/login.sh omni` / `login.sh keyruo` hoặc web UI);
  `setup-model-settings.sh` đặt Responses-only + header Codex CLI
  `codex_cli_rs/0.167.0` (`originator`, `version`) cho cả hai, model `gpt-6.3-astra`.

Kiểm tra:

```sh
magpie model prices
magpie model spec freepi7/deepseek-v4.1-flash-1214
magpie provider queue freepi7
magpie provider account-concurrency freepi7
```

## Dùng hằng ngày

| Lệnh | Việc |
|---|---|
| **`openchamber`** | bật **cả magpie + OpenChamber**, in 2 link đã kèm key |
| **`openmagpie`** | chỉ magpie, in link đã kèm key |
| `magpie-headless-status` | đang chạy?, link, health |
| `magpie-headless-stop` | tắt gateway |
| `magpie providers` / `accounts` / `groups` | xem provider, tài khoản, group |
| `magpie quota` | còn bao nhiêu credit |
| `magpie usage 7d` | agent/model/tài khoản đã dùng gì |
| `magpie-finish` | tạo/cập nhật group + trỏ agent (bản cài; giống `bash scripts/finish.sh`) |
| `bash scripts/autoclaw-link.sh` | in **link localhost/preview** để mở trang đăng nhập AutoClaw từ laptop (`--watch`, `--port`, `--tunnel`) |
| `autoclaw-link` | như trên, bản cài trong `~/.local/bin` |
| `bash scripts/agnes-link.sh` | trang local để đăng nhập **Agnes**: mở link, dán API key `cpk-…`; tự lưu + kiểm tra (`--watch`, `--cancel`) |
| `bash scripts/doctor.sh` | kiểm tra toàn bộ (binary, gateway, provider, group, agent, cổng, key, dung lượng) |
| `openchamber <lệnh>` | chuyển nguyên cho CLI thật (`status`, `models`, `session`…) |

Agent đọc model lúc khởi động → sau khi đổi group/model, mở phiên mới.

## Cấu trúc repo

```
install.sh                  một lệnh cho máy mới (clone repo + bootstrap.sh)
bootstrap.sh                cài đặt một lần
AGENTS.md                   playbook cho AI agent (đọc là cài được hết)
config/agents/              leader.md + review, reviewplan, coder, tester, tester2, tester3 (OpenCode)
config/profiles/            bộ agent riêng theo project (vd spx-exception-handling)
config/agent-contract.json  contract cho validator/test của 7 agent
config/opencode/AGENTS.md   instructions toàn cục (ngôn ngữ, phong cách) cho OpenCode
config/openchamber-settings.json  seed settings giao diện OpenChamber
config/plugins/sanitize-inline-data.js  chặn data URI base64 bị cắt → FreePi image_unscreenable
providers/                  8 plugin provider: 7 Pi - * + Sybil (API key; không chứa key)
tests/                      regression offline cho profile + installer
scripts/
  install.sh                magpie CLI từ installer chính thức (MAGPIE_CLI=1)
  install-from-source.sh    clone repo chính chủ + make cli (cần Go)
  plugins.sh                14 plugin provider (FreePi hybrid + clone/cập nhật FreePi2…7)
  setup-pi-providers.sh     cài 7 provider Pi - * (FreePi Inference API, API key) từ providers/
  setup-sybil-provider.sh   cài provider Sybil (API key, sybil.com) từ providers/sybil/
  patch-free-pi.mjs         vá free-pi: client version lấy từ /client-version, không ghim
  setup-freepi-pair.mjs     tách riêng 2 provider freepi.ai: một entry cho mỗi user_id
  install-opencode.sh       OpenCode (opencode.ai/install)
  install-openchamber.sh    @openchamber/web vào ~/.npm-global
  setup-opencode.sh         agent leader + 6 subagent + AGENTS.md toàn máy (không cài skill thư viện magpie, luôn cài `jev-judge` + `leader-ops`; --sync để cập nhật agent có backup)
  setup-project-agents.sh   cài 7 agent vào .opencode/agents/ của MỘT repo (--sync/--dry-run/--profile)
  check-agents.py           lint contract/permissions của 7 agent profile
  plan-hash.py              hash plan quy ước SELF cho GATE artifact_hash (cài vào ~/.config/opencode/scripts/)
  sync-agents.py            đồng bộ profile an toàn (check/dry-run/apply/install-missing)
  install-chrome.sh         Chrome thật + Xvfb cho chrome-devtools headful (Google không cho đăng nhập headless)
  setup-mcp.sh              MCP: magpie-sessions/vision/search/settings, Cloudflare docs, Chrome DevTools headful dưới xvfb-run (magpie-browser tắt)
  setup-settings.sh         settings.json + trạng thái provider (chỉ thêm khoá thiếu)
  setup-openchamber.sh      settings giao diện OpenChamber — settings.json + preferences.json (chỉ thêm khoá thiếu)
  setup-model-settings.sh   giá input/output/cache, context/output, efforts, API, FreePi
  autoclaw-link.sh          in link localhost/preview để đăng nhập AutoClaw
  agnes-link.sh             trang local để đăng nhập Agnes (dán API key)
  agnes-login.mjs           server của trang đó
  login.sh                  trạng thái + đăng nhập từng provider
  setup-groups.sh           chín group mẫu: main, leader, review, reviewplan, coder, tester, tester-2, tester-3, compress
  setup-agents.sh           OpenCode + OpenChamber → group/leader; small/title → group/free; compaction → group/compress (buffer 25%/keep 30000)
  finish.sh                 settings + model-settings + groups + agents + doctor
  doctor.sh                 kiểm tra sức khoẻ toàn bộ
  magpie-headless*          supervisor không cần systemd
  openmagpie                magpie + link kèm key
  openchamber               magpie + OpenChamber + 2 link kèm key
docs/
  inventory.md              kiểm kê chính xác máy tham chiếu
  autoclaw-login.md         AutoClaw: 3 cách đăng nhập, lỗi thường gặp
  providers.md              từng provider: id, xác thực, kiểm tra
  groups.md                 chín group mẫu: model, level, classifier, cách sửa
  zen-free.md               OpenCode Zen Free bật/tắt thế nào; vì sao chỉ giữ jev làm classifier
  opencode.md               OpenCode nối magpie thế nào, subagent, skill
  cloudshell.md             headless: cổng, key, preview, PATH, autostart
```

`bootstrap.sh` còn cài `magpie-finish` (bản sao scripts trong
`~/.local/share/magpie-cloudshell`, chạy được cả khi đã xoá repo) và hai wrapper tự gọi
nó một lần khi thấy có model mà chưa có `group/leader`.

## Gỡ

```sh
bash scripts/magpie-headless-stop
rm -f ~/.local/bin/{openchamber,openmagpie,magpie-headless,magpie-headless-start,magpie-headless-stop,magpie-headless-status}
rm -f ~/.local/bin/magpie
rm -rf ~/.config/magpie ~/.local/state/magpie
# xoá khối "# >>> magpie-cloudshell >>>" trong ~/.bashrc
```

Trả agent về như trước: `magpie opencode default`, `magpie openchamber default`.
Gỡ OpenCode: `opencode uninstall`. Gỡ OpenChamber: `npm rm -g --prefix ~/.npm-global @openchamber/web`.

## Ghi chú

- Repo **không chứa key, token hay thông tin tài khoản**. Mọi thứ nằm trong
  `~/.config/magpie` (600) trên máy bạn; `web-key` và `plugin-auth.json` bị `.gitignore` chặn.
- Plugin AutoClaw/WorkBuddy/Qoder/ZCode là **cộng đồng, không chính thức** — dùng có thể
  bị khoá tài khoản, tự chịu rủi ro. Chúng không liên quan tới yetone hay Zhipu/Tencent.
- Cloud Shell là máy tạm: `$HOME` giữ được, `/usr/local` thì không — vì vậy mọi thứ ở đây
  nằm trong `$HOME` và được bật lại bằng hook `.bashrc`.
- Muốn dùng nhiều máy: `magpie github on github://<owner>/<repo>` hoặc `magpie webdav on <address>`
  (file mã hoá) — xem [`docs/cloudshell.md`](docs/cloudshell.md).
