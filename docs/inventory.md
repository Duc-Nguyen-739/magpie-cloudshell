# Hiện trạng máy này — bản kiểm kê đầy đủ

Tài liệu này ghi lại **chính xác** những gì đang chạy trên máy đã dựng repo này, để
người/agent cài lại máy khác biết đích cần đạt tới. Số liệu lấy trực tiếp từ máy
(2026-12-09, magpie `0.1.6012`, OpenCode `v2.5.0`, OpenChamber `2.9.1`).

> **Model trong group không thuộc phạm vi đồng bộ.** Máy này đã đổi ladder nhiều lần;
> repo chỉ giữ ladder **mẫu** để tạo group, còn người dùng tự chọn model. Phần cần
> khớp chính xác là **settings, giá input/output, context/output, FreePi provider,
> agent, OpenCode/OpenChamber và billion-context**.

## Môi trường

| | |
|---|---|
| Máy | Google Cloud Shell, Debian, user thường (không sudo cho magpie) |
| Display | không có (headless) |
| systemd | **không có user bus** → `magpie daemon install` thất bại, phải dùng supervisor riêng |
| node | v26.14.0, qua nvm ở `/usr/local/nvm` (Cloud Shell nạp lazy) |
| npm | 12.2.3; prefix `~/.npm-global` (mọi package global nằm trong `$HOME`) |
| `$HOME` | giữ được qua các lần restart Cloud Shell; `/usr/local` thì không |
| Dung lượng | ~1,7 GB trống (đã dùng 63%) |

## Cổng và tiến trình

| Cổng | Gì | Bind | Ghi chú |
|---|---|---|---|
| 3425 | magpie gateway | `127.0.0.1` | mọi agent trỏ vào đây |
| 3430 | magpie web UI | `0.0.0.0` | cần `?k=<web-key>`; Cloud Shell xem qua `https://3430-$WEB_HOST/` |
| 3000 | OpenChamber | `127.0.0.1` | UI code; gọi OpenCode service |
| 18788 | billion-context proxy | `127.0.0.1` | 0.1.218 tự sinh khi mở phiên; `/__bili/` để xem config; reload bằng POST (18787 chỉ là lane chạy tay của bản cũ) |

Tiến trình: một supervisor (`magpie-headless`, vòng lặp bash) chạy `magpie serve
--web=0.0.0.0:3430`; OpenCode service do OpenChamber/CLI tự bật.

## Đã cài

| Thành phần | Phiên bản | Đường dẫn | Ghi chú |
|---|---|---|---|
| magpie | 0.1.6012 | `~/.local/bin/magpie` | bản terminal (`MAGPIE_CLI=1`) |
| OpenCode | v2.5.0 | `~/.opencode/bin/opencode` | cài bằng script curl |
| OpenChamber | 2.9.1 | `~/.npm-global/bin/openchamber` | npm global, `@openchamber/web` |
| billion-context | 0.1.218 | `~/.local/lib/node_modules/billion-context` | plugin shim trong `~/.config/opencode/plugins/billion-context` |
| bun (cho plugin) | tự tải | `~/.cache/magpie/bun/` | magpie tự tải khi cần plugin |

Lệnh tiện dụng tự viết trong `~/.local/bin`:

| Lệnh | Việc |
|---|---|
| `openchamber` | bật magpie + OpenChamber, in 2 link **kèm key** |
| `openmagpie` (alias `openmagpei`) | bật magpie, in link kèm key |
| `magpie-headless-start/stop/status` | điều khiển supervisor |
| `magpie-headless` | chính vòng lặp supervisor (không gọi tay) |
| `magpie-finish` | chạy `finish.sh` từ bản sao trong `~/.local/share/magpie-cloudshell` |
| `autoclaw-link` | in link đăng nhập AutoClaw |
| `agnes-link` | trang local đăng nhập Agnes |

## Provider (21 hiện trong `magpie providers` — 14 bật, 7 tắt)

`providers.json` còn record `qoder` và `antigravity`, nhưng `magpie providers` không
hiện vì thiếu plugin.

| id | Tên | Xác thực | Model expose | Trạng thái |
|---|---|---|---|---|
| `workbuddy-ai` | WorkBuddy AI | OAuth web (plugin) | 5 / 30 | **bật**; `deepseek-v4.1-flash-sg`, `deepseek-v4.1-flash`, `minimax-m4`, `glm-5.3-flash`, `hy4flash-free` |
| `autoclaw` | AutoClaw (Zhipu) | OAuth Google/z.ai (plugin 0.2.9) | 1 / 4 | **bật**; `zai_glm-5.3-flash` |
| `freepi` | FreePi | OAuth (plugin npm) | 1 / 32 | **bật**; `deepseek-v4.1-flash`; `routing=drain` |
| `freepi2` | FreePi2 | OAuth (plugin riêng) | 1 / 32 | **bật**; kho `~/.freepi2` |
| `freepi3` | FreePi3 | OAuth (plugin riêng) | 1 / 32 | **bật**; kho `~/.freepi3` |
| `freepi4` | FreePi4 | OAuth (plugin riêng) | 1 / 32 | **bật**; kho `~/.freepi4` |
| `freepi5` | FreePi5 | OAuth (plugin riêng) | 1 / 32 | **bật**; kho `~/.freepi5` |
| `freepi6` | FreePi6 | OAuth (plugin riêng) | 1 / 32 | **bật**; kho `~/.freepi6` |
| `freepi7` | FreePi7 | OAuth (plugin riêng) | 1 / 32 | **bật**; kho `~/.freepi7` |
| `opencode-zen` | OpenCode Zen | API key | 1 / 56 | **bật**, chỉ expose `jev-1.13-free` làm classifier |
| `opencode-zen-free` | OpenCode Zen Free | plugin, key công khai | 1 / 11 | **bật**; free tier hoạt động lại 2026-11-25 |
| `openrouter` | OpenRouter | API key | 1 / 425 | **bật**; `openrouter/free` |
| `nvidia` | NVIDIA NIM | API key | 2 / 25 | **bật**; hai model Nemotron |
| `kiro` | Kiro | plugin | 1 / 8 | **bật**; `claude-haiku-4.5` |
| `aihubmix` | AiHubMix | API key | 36 / 659 | **tắt**; model `-free` trả câu từ chối khi chưa nạp tiền |
| `copilot` | Copilot | OAuth GitHub | 1 / 23 | **tắt** |
| `agnes` | Agnes | plugin | 1 / 4 | **tắt** |
| `kilo` | Kilo Gateway | API key | 3 / 410 | **tắt** |
| `cline` | Cline | plugin | 1 / 464 | **tắt** |
| `xingchi` | Xingchi custom | API key + endpoint riêng | 1 / 1 | **tắt**; `gpt-6.1-sol` (Responses API) |
| `groq` | Groq | API key | 1 / 9 | **tắt** |

`agy-cli` **không cài** trên máy này. `scripts/plugins.sh` cài đúng bộ plugin đang
dùng; muốn thêm thì `magpie plugin add @magpie-community/opencode-<tên>-auth`.

## Plugin (14 entry)

```
@magpie-community/opencode-autoclaw-auth@0.2.9     autoclaw, autoclaw-cn
@magpie-community/opencode-workbuddy-auth@latest    workbuddy-ai, workbuddy
@magpie-community/opencode-zen-free-auth@latest     opencode-zen-free
opencode-zen-freex@latest                           opencode-zen-free (plugin alias)
@magpie-community/opencode-kiro-auth@latest         kiro
@magpie-community/opencode-cline-auth@latest        cline
@magpie-community/opencode-agnes-auth@latest        agnes
magpie-freepi-auth@latest                           freepi
~/.local/src/FreePiLogin2                           freepi2
~/.local/src/FreePiLogin3                           freepi3
~/.local/src/FreePiLogin4                           freepi4
~/.local/src/FreePiLogin5                           freepi5
~/.local/src/FreePiLogin6                           freepi6
~/.local/src/FreePiLogin7                           freepi7
```

FreePi2–FreePi7 là sáu plugin **không cài từ npm**: repo private
`Duc-Nguyen-739/FreePiLogin2` … `FreePiLogin7`, clone về `~/.local/src/FreePiLoginN`
rồi `magpie plugin add` đường dẫn đó (bun không gửi token khi tải tarball GitHub →
404). Máy khác cần được cấp quyền đọc sáu repo đó, hoặc bỏ qua và chạy với FreePi
chính. AutoClaw đang chạy **0.2.9**.

## Routing group

Máy này có 8 group tự đặt + `group/compress` + `group/free` + group `auto/*`.
**Ladder dưới đây là trạng thái hiện tại, không phải yêu cầu cài đặt** — model do
người dùng chọn.

| Group | stays | levels | Model hiện tại |
|---|---|---|---|
| `leader` | `turn` | `high,max` | `workbuddy-ai/minimax-m4:max` → `workbuddy-ai/deepseek-v4.1-flash:max` |
| `main` | `session` | `low,high,max` | `freepi/deepseek-v4.1-flash` → `workbuddy-ai/hy4flash-free` → `autoclaw/zai_glm-5.3-flash` (bậc `agy-cli`/`glm-5.3-flash` đang thiếu) |
| `review` | `turn` | `max` | `freepi/deepseek-v4.1-flash:max` |
| `reviewplan` | `turn` | `max` | `freepi5/deepseek-v4.1-flash:max` |
| `coder` | `turn` | `max` | `freepi6/deepseek-v4.1-flash:max` |
| `tester` | `turn` | `high` | `freepi4/deepseek-v4.1-flash:high` |
| `tester-2` | `turn` | `high` | `freepi2/deepseek-v4.1-flash:high` |
| `tester-3` | `turn` | `high` | `freepi3/deepseek-v4.1-flash:high` |
| `compress` | `auto` | `none,minimal,low,medium` | `workbuddy-ai/deepseek-v4.1-flash` · `freepi7/deepseek-v4.1-flash` (rotate) |
| `free` | `auto` | `low,medium,high,xhigh,max` | `nvidia/...super-vl...` → `nvidia/...lightning...` → `kiro/claude-haiku-4.5` → `openrouter/openrouter/free` (rotate) |

Tám group tự đặt dùng `routing=order`, `effort=auto`, classifier
`opencode-zen/jev-1.13-free`; không group nào có rule. `group/compress` là group riêng
của billion-context; `group/free` là group cho tác vụ phụ (title, tóm tắt, docs) của
OpenCode/OpenChamber. Cả hai do người dùng tạo và quản ladder.

## Agent được magpie quản lý

| Agent | Model | File magpie sửa |
|---|---|---|
| OpenCode | `magpie/group/leader`; small model `magpie/group/free` | `~/.config/opencode/opencode.json` |
| OpenChamber | `magpie/group/leader`, `defaultVariant: max`, `defaultAgent: leader`, small `magpie/group/free` | `~/.config/openchamber/settings.json` |
| Gemini CLI | (auth google, không đặt model) | `~/.gemini/settings.json` |
| Antigravity CLI | — | `~/.gemini/antigravity-cli/settings.json` |
| DeepSeek Harness | CLI không có trên máy | `~/.dsh/profiles/web/cordis.patch.yml` |

## OpenCode

- Provider `magpie`: `baseURL: http://127.0.0.1:3425/v1`, `apiKey: magpie` (chuỗi giả).
  OpenCode V2 hỏi `/v1/models` và thấy **69 model** = 10 `group/*` + 59 model lẻ.
  File hiện tại không có khoá `models`.
- `model: magpie/group/leader`; small model `magpie/group/free` (`agents.title.model`).
- `compaction.auto: false` (billion-context tự nén).
- `plugins`: `~/.config/opencode/plugins/billion-context` (OpenCode V2 chỉ nạp plugin
  khai báo ở đây).
- `disabled_providers`: `kiraai`, `takenbarbor`, `dsh`, `kilo`. Provider gọi thẳng
  còn khai báo: `kiraai`, `takenbarbor`, `dsh`, `xingchi` (relay/key riêng, repo
  không kèm).
- MCP: `cloudflare-docs`, `magpie-web-search`, `magpie-sessions`,
  `chrome-devtools` (4 đồng bộ), cộng `appscript` **local** (Google Workspace MCP,
  `local: true` trong library nên không đi theo repo).
- Instructions toàn cục: `~/.config/opencode/AGENTS.md` (tiếng Việt + phong cách);
  bản mẫu ở `config/opencode/AGENTS.md`.
- Agent tự viết: `leader.md` (primary, `group/leader#max`), `review.md`,
  `reviewplan.md`, `coder.md`, `tester.md`, `tester2.md`, `tester3.md`.
- Plugin OpenCode: `sanitize-inline-data`, `billion-context`; `leader-gate` đi kèm
  repo dự án (`<repo>/.opencode/plugins/`), không cài toàn máy; `magpie-models.js`
  do magpie tự sinh; `rtk.ts` của RTK (không thuộc repo này).
- Skill: agent chỉ nạp skill của repo đang làm + `opencode`, `report`; cấm skill thư
  viện magpie (hai ngoại lệ `magpie-sessions`, `magpie-quota`).

## OpenChamber

`~/.config/openchamber/settings.json` — phần do repo đặt (seed
`config/openchamber-settings.json`, `scripts/setup-openchamber.sh` chỉ thêm khoá thiếu):

| Khoá | Giá trị |
|---|---|
| `defaultModel` | `magpie/group/leader` |
| `defaultVariant` | `max` |
| `defaultAgent` | `leader` |
| `smallModelOverride` | `magpie/group/free` |
| `smallModelUseDefault` | `false` |
| `themeVariant` / `darkThemeId` | `dark` / `openchamber-dark` |
| `responseStyleEnabled` / `responseStylePreset` | `true` / `detailed` |
| `permissionDefaultMode` | `ask` |
| `activityRenderMode` | `summary` |
| `chatRenderMode` | `live` |
| `expandAllSteps` / `keepEarlierReplies` / `keepStepNotes` | `true` |
| `messageSearchEnabled` / `messageSearchReasoningEnabled` | `true` |
| `notifyOnCompletion/Error/PullRequests/Question/Subtasks` | `true` |
| `notifyOnWaitingOnYou` / `notifyOnWorkDone` | `false` |
| `globalBehaviorPrompt` | nội dung `config/opencode/AGENTS.md` |

Các khoá theo phiên/dự án (`projects`, `permissionAutoAccept`, `lastSelectedModel`,
`favoriteModels`, `recentModels`, `lastUsedEfforts`…) là dữ liệu máy, **không** đưa
vào seed. `magpie openchamber` in ra `~/.config/openchamber/preferences.json`, nhưng
file thực tế OpenChamber đọc/ghi là `settings.json`.

## Settings của magpie (`settings.json`)

| Khoá | Giá trị | Ý nghĩa |
|---|---|---|
| `theme` | `dark` | giao diện tối |
| `lang` | `system` | theo ngôn ngữ hệ thống |
| `tray` | `panel` | menu bar mở panel |
| `currency` | `usd` | giá hiển thị bằng USD |
| `updateEvery` | `360` | kiểm tra cập nhật mỗi 360 phút |
| `vision` | `workbuddy-ai/hy4flash-free` | model đọc ảnh cho tool vision |
| `visionEffort` | *(mặc định, rỗng)* | không ghim mức reasoning cho vision |
| `redact` | `true` | bật che dữ liệu nhạy cảm |
| `redactModelName` | `astrlink-guard` | tên model làm việc che |
| `redactKinds` | `bucket, ip, userhost` bật; `home` tắt để agent thấy path thật | những gì bị che |
| `quotaLeft` | `true` | hiện quota còn lại trong UI |
| `trayUsageEvery` | `3` | nhịp cập nhật usage trên tray |
| `textSize` | `110` | cỡ chữ UI (khoá cũ; OpenChamber dùng `fontSize`) |
| `sessionReads` | `{asked: true, all: true}` | đã cho phép đọc lại phiên |
| `pluginCheckins` | `{autoclaw: true, qoder: true}` | điểm danh hằng ngày |
| `modelEfforts` | FreePi 1–7: `low,high,max` | override `low,medium,high,max` giữ `max` |
| `modelOutputs` | FreePi 1–7 `deepseek-v4.1-flash`: `32768` | output cap do người dùng đặt |
| `modelImages` | FreePi 1–7 `deepseek-v4.1-flash`: `true` | model nhận ảnh (vision input) |
| `modelPrices` | xem dưới | giá input/output/cache |
| `modelAPIs` | `xingchi/gpt-6.1-sol`: `responses` | API của model |

Giá model đang đặt (`magpie model prices`):

| Model | input | output | cache read | cache write |
|---|---|---|---|---|
| `*/deepseek-v4.1-flash` | 1 | 4 | 0.1 | 1.25 |
| `*/jev-1.13-free` | 0 | 0 | 0 | 0 |
| `workbuddy-ai/deepseek-v4.1-flash-sg` | 1 | 4 | 0.1 | 1.25 |
| `workbuddy-ai/glm-5.3-flash` | 1 | 4 | 0.1 | 1.25 |

Context/output của FreePi (`magpie model spec`): `1048576` input / `32768` output,
reasoning `low,high,max` cho cả bảy provider. Catalog FreePi chỉ khai
`low,medium,high`, nên `max` cần `--reasoning-override low,medium,high,max` mới
không bị lọc.

`scripts/setup-settings.sh` chỉ **thêm khoá còn thiếu**, không ghi đè giá trị đã có và
**không đặt lại danh sách model WorkBuddy** (model do người dùng tự chọn);
`scripts/setup-model-settings.sh` áp giá/context/output/efforts và cấu hình FreePi
(queue 32, account-concurrency 1, RPM off, `routing=drain` cho `freepi`).

## Thư viện magpie

| | |
|---|---|
| Instructions | chưa có |
| MCP servers | `magpie-sessions`, `magpie-web-search`, `cloudflare-docs`, `chrome-devtools` → gemini, agy, opencode; `magpie-browser` có entry nhưng **không gán agent** (cần Chrome/Edge thật + extension); `appscript` là **local** (Google Workspace MCP, không sync) |
| Skills | 13 skill trong library: `banner-design`, `brand`, `design`, `design-system`, `find-skills`, `hallmark`, `impeccable`, `magpie-quota`, `magpie-sessions`, `magpie-setup`, `slides`, `ui-styling`, `ui-ux-pro-max`; agent **không** nạp các skill này (trừ hai ngoại lệ `magpie-sessions`, `magpie-quota`) |
| Web search | You.com (miễn phí, không key, 100 lượt/ngày) |
| Gateway keys | chưa có |

## Đường dẫn quan trọng

```
~/.local/bin/magpie                     binary
~/.local/bin/{openchamber,openmagpie}   wrapper in link kèm key
~/.local/bin/magpie-headless*           supervisor
~/.config/magpie/                       provider, group, plugin, auth (600), web-key
~/.config/magpie/library/               skill dùng chung
~/.local/state/magpie/headless.log      log supervisor
~/.config/opencode/opencode.json        OpenCode config (magpie ghi)
~/.config/opencode/AGENTS.md            instructions toàn cục
~/.config/opencode/agents/              leader.md + 6 subagent (toàn máy; bản riêng repo ở <repo>/.opencode/agents/)
~/.config/openchamber/settings.json     OpenChamber (model + UI settings)
~/.config/billion-context/billion-context.json  config nén
~/.npm-global/lib/node_modules/@openchamber/web
~/.opencode/bin/opencode
```

## Repo này tái tạo được gì

| Hạng mục | Repo | Ghi chú |
|---|---|---|
| magpie binary | ✅ | installer chính thức hoặc `--from-source` |
| 14 plugin provider | ✅ | `scripts/plugins.sh` (FreePi2…7 clone từ repo private) |
| 8 group mẫu | ✅ | `scripts/setup-groups.sh`; model do người dùng chọn, `finish.sh` không reset |
| settings.json | ✅ | chỉ thêm khoá thiếu; `vision`, `redactKinds`, `textSize` |
| giá input/output/cache + context/output + efforts | ✅ | `scripts/setup-model-settings.sh` |
| FreePi provider (queue, slot, model, routing) | ✅ | cùng script trên |
| `opencode-zen` bật, chỉ expose `jev-1.13-free`; `opencode-zen-free` bật | ✅ | `setup-settings.sh` |
| OpenCode + provider `magpie` | ✅ | magpie tự ghi `opencode.json` |
| OpenCode/OpenChamber → `group/leader`; small → `group/free` | ✅ | `setup-agents.sh` (lùi `group/main` nếu thiếu) |
| Instructions toàn cục `AGENTS.md` | ✅ | `config/opencode/AGENTS.md`, `setup-opencode.sh` |
| Settings giao diện OpenChamber | ✅ | `config/openchamber-settings.json`, `scripts/setup-openchamber.sh` |
| `billion-context` plugin + config + đăng ký `plugins` | ✅ | `scripts/setup-billion-context.sh` + `config/billion-context.json`; `group/compress` do user tạo |
| 7 agent | ✅ | `config/agents/`; mỗi agent có mục `## Skill` |
| skill thư viện | ➖ | thêm ở trang Library của magpie; agent **không** nạp |
| OpenChamber + cổng 3000 | ✅ | `install-openchamber.sh` |
| `openchamber` / `openmagpie` + link kèm key | ✅ | wrapper + supervisor |
| Tự bật ở shell đầu tiên | ✅ | khối `.bashrc` |
| Một lệnh cài máy mới | ✅ | `install.sh` (clone repo + `bootstrap.sh`) |
| Provider account/key | ➖ | **bạn đăng nhập** (phần duy nhất) |
| Provider gọi thẳng trong OpenCode (`kiraai`, `takenbarbor`, `dsh`, `xingchi`) | ❌ | key/relay riêng của chủ máy, không đưa vào repo |
| MCP `appscript` | ❌ | local-only (`local: true`), Google Workspace MCP cài riêng |
| Gemini CLI / Antigravity CLI | ➖ | tuỳ chọn, repo không cài |
| RTK (`rtk.ts`, `rtk` binary) | ❌ | công cụ riêng, không thuộc magpie/OpenChamber |

## Bản đồ kết nối

```
OpenCode    ─→ group/leader          ─┐
OpenChamber ─→ group/leader          ─┤
Leader      ─→ group/leader          ─┼─→ gateway 127.0.0.1:3425
Review      ─→ group/review          ─┤
Reviewplan  ─→ group/reviewplan      ─┤
Coder       ─→ group/coder           ─┤
Tester      ─→ group/tester          ─┤
Tester 2    ─→ group/tester-2        ─┤
Tester 3    ─→ group/tester-3        ─┤
OpenCode small / OpenChamber small ─→ group/free
billion-context ─→ group/compress    ─┘

Provider theo group (hiện tại):
  leader      workbuddy-ai
  main        freepi, workbuddy-ai, autoclaw
  review      freepi
  reviewplan  freepi5
  coder       freepi6
  tester      freepi4
  tester-2    freepi2
  tester-3    freepi3
  compress    workbuddy-ai, freepi7
  free        nvidia, kiro, openrouter
```

Mỗi group tự đặt · classifier ─→ `opencode-zen/jev-1.13-free` (chỉ model này, không
vào ladder). `opencode-zen` (API key) **đang bật** nhưng chỉ expose `jev-1.13-free`;
`opencode-zen-free` (plugin) **đang bật** — free tier hoạt động lại 2026-11-25; xem
[`zen-free.md`](zen-free.md).
