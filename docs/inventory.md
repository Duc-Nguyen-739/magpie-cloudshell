# Hiện trạng máy này — bản kiểm kê đầy đủ

Tài liệu này ghi lại **chính xác** những gì đang chạy trên máy đã dựng repo này, để
người/agent cài lại máy khác biết đích cần đạt tới. Số liệu lấy trực tiếp từ máy
(2026-12-25, magpie `0.1.7638`, OpenCode `v2.6.7`, OpenChamber `2.12.0`).

> **Model trong group không thuộc phạm vi đồng bộ.** Máy này đã đổi ladder nhiều lần;
> repo chỉ giữ ladder **mẫu** để tạo group, còn người dùng tự chọn model. Phần cần
> khớp chính xác là **settings, giá input/output, context/output, FreePi provider,
> agent, OpenCode/OpenChamber**.

## Môi trường

| | |
|---|---|
| Máy | Google Cloud Shell, Debian, user thường (không sudo cho magpie) |
| Display | không có (headless) |
| systemd | **không có user bus** → `magpie daemon install` thất bại, phải dùng supervisor riêng |
| node | v26.14.0, qua nvm ở `/usr/local/nvm` (Cloud Shell nạp lazy) |
| npm | 12.2.3; prefix `~/.npm-global` (mọi package global nằm trong `$HOME`) |
| `$HOME` | giữ được qua các lần restart Cloud Shell; `/usr/local` thì không |
| Dung lượng | ~2,0 GB trống (đã dùng 56%) |

## Cổng và tiến trình

| Cổng | Gì | Bind | Ghi chú |
|---|---|---|---|
| 3425 | magpie gateway | `127.0.0.1` | mọi agent trỏ vào đây |
| 3430 | magpie web UI | `0.0.0.0` | cần `?k=<web-key>`; Cloud Shell xem qua `https://3430-$WEB_HOST/` |
| 3000 | OpenChamber | `127.0.0.1` | UI code; gọi OpenCode service |

Tiến trình: một supervisor (`magpie-headless`, vòng lặp bash) chạy `magpie serve
--web=0.0.0.0:3430`; OpenCode service do OpenChamber/CLI tự bật.

## Đã cài

| Thành phần | Phiên bản | Đường dẫn | Ghi chú |
|---|---|---|---|
| magpie | 0.1.7638 | `~/.local/bin/magpie` | bản terminal (`MAGPIE_CLI=1`) |
| OpenCode | v2.6.7 | `~/.opencode/bin/opencode` | cài bằng script curl; config `opencode.jsonc` |
| OpenChamber | 2.12.0 | `~/.npm-global/bin/openchamber` | npm global, `@openchamber/web` |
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

## Provider (27 hiện trong `magpie providers` — 22 bật, 5 tắt)

`providers.json` còn record `qoder` và `antigravity`, nhưng `magpie providers` không
hiện vì thiếu plugin. `kiro` và `sybil` đã cài plugin nhưng chưa đăng nhập nên không
xuất hiện.

| id | Tên | Xác thực | Model expose | Trạng thái |
|---|---|---|---|---|
| `workbuddy-ai` | WorkBuddy AI | OAuth web (plugin) | 3 / 33 | **bật**; `deepseek-v4.1-flash`, `kimi-k3.2-flash`, `kimi-k3.2-flash-paid` |
| `tokenharbor` | TokenHarbor | plugin | 1 / 105 | **bật**; `deepseek-v4.1-flash:free` |
| `autoclaw` | AutoClaw (Zhipu) | OAuth Google/z.ai (plugin 0.2.9) | 1 / 4 | **tắt**; `zai_glm-5.3-flash` |
| `freepi` | FreePi | OAuth (plugin npm) | 2 / 36 | **bật**; `deepseek-v4.1-flash`, `deepseek-v4.1-flash-1214`; `routing=drain` |
| `freepi2` | FreePi2 | OAuth (plugin riêng) | 4 / 36 | **bật**; kho `~/.freepi2` |
| `freepi3` | FreePi3 | OAuth (plugin riêng) | 4 / 36 | **bật**; kho `~/.freepi3` |
| `freepi4` | FreePi4 | OAuth (plugin riêng) | 4 / 36 | **bật**; kho `~/.freepi4` |
| `freepi5` | FreePi5 | OAuth (plugin riêng) | 4 / 36 | **bật**; kho `~/.freepi5` |
| `freepi6` | FreePi6 | OAuth (plugin riêng) | 4 / 36 | **bật**; kho `~/.freepi6` |
| `freepi7` | FreePi7 | OAuth (plugin riêng) | 4 / 36 | **bật**; kho `~/.freepi7` |
| `freepi8` | Pi - Leader | API key (FreePi Inference) | 1 / 1 | **bật**; `deepseek-v4.1-flash` |
| `pi-reviewer` | Pi - Reviewer | API key | 1 / 1 | **bật** |
| `pi-reviewer-plan` | Pi - Reviewer Plan | API key | 1 / 1 | **bật** |
| `pi-coder` | Pi - Coder | API key | 1 / 1 | **bật** |
| `pi-tester` | Pi - Tester | API key | 1 / 1 | **bật** |
| `pi-tester2` | Pi - Tester 2 | API key | 1 / 1 | **bật** |
| `pi-tester3` | Pi - Tester 3 | API key | 1 / 1 | **bật** |
| `opencode-zen` | OpenCode Zen | API key | 1 / 56 | **bật**, chỉ expose `jev-1.13-free` làm classifier |
| `opencode-zen-free` | OpenCode Zen Free | plugin, key công khai | 1 / 9 | **bật**; `deepseek-v4.1-flash-free` |
| `openrouter` | OpenRouter | API key | 1 / 443 | **bật**; `nvidia/nemotron-3.5-lightning:free` |
| `nvidia` | NVIDIA NIM | API key | 1 / 26 | **bật**; `nvidia/nemotron-3.5-lightning-30b-a3b` |
| `cline` | Cline | plugin | 1 / 368 | **tắt**; `scaledown/toolcall:free` |
| `aihubmix` | AiHubMix | API key | 1 / 614 | **bật**; `particle-1-free` |
| `agnes` | Agnes | plugin | 1 / 5 | **bật**; `agnes-3.0-flash` |
| `copilot` | Copilot | OAuth GitHub | 1 / 7 | **tắt** |
| `kilo` | Kilo Gateway | API key | 1 / 413 | **tắt** |
| `xingchi` | Xingchi custom | API key + endpoint riêng | 1 / 1 | **bật**; Responses API, `stream=only`, header Codex CLI `codex_cli_rs/0.167.0`, `routing=order`, `limit-rest=both` |
| `reviewer`, `reviewer-plan`, `coder` | Reviewer / Reviewer Plan / Coder (id cũ `xingchi-reviewer`, `xingchi-reviewer-plan`, `xingchi-coder` được script tự migrate qua `magpie provider set … id=…`) | API key riêng từng provider | `gpt-6.1-sol` (Responses API, tier `ultrafast`) | Tạo bởi `setup-xingchi-role-providers.sh` (Responses, `stream=only`, header Codex CLI `0.167.0`, `routing=order`, `limit-rest=both`); còn key tạm thì `off` chờ user dán key (`login.sh <id>`); khi `--wire-groups` thì đứng đầu `review`/`reviewplan`/`coder` (nằm trong `fast`, không nằm `ultra`) với `stays=session` |
| `omni` | Omni custom | API key + endpoint riêng | 1 / 1 | **bật**; `gpt-6.3-astra` (Responses API, header Codex CLI `codex_cli_rs/0.167.0`, `stream=on`) |
| `keyruo` | KeyRuo custom | API key + endpoint riêng | 1 / 2 | **bật**; `gpt-6.3-astra` (Responses API, header Codex CLI `codex_cli_rs/0.167.0`, responses-only) |

`agy-cli` **không cài** trên máy này. `scripts/plugins.sh` cài bộ plugin nền tảng
(14 entry) + 7 Pi - * + Sybil; máy này còn plugin thử nghiệm TokenHarbor
(`github:m0eak/magpie-plugin-tokenharbor`) không đưa vào repo. `sybil` và `kiro` đã
cài plugin nhưng chưa đăng nhập.

## Plugin (14 entry nền tảng + 7 Pi - * + Sybil)

```
@magpie-community/opencode-autoclaw-auth@0.2.9     autoclaw, autoclaw-cn
@magpie-community/opencode-workbuddy-auth@latest    workbuddy-ai, workbuddy
@magpie-community/opencode-zen-free-auth@latest     opencode-zen-free
opencode-zen-freex@latest                           opencode-zen-free (plugin alias)
@magpie-community/opencode-kiro-auth@latest         kiro
@magpie-community/opencode-cline-auth@latest        cline
@magpie-community/opencode-agnes-auth@latest        agnes
github:van90bg/magpie-freepi-hybrid                freepi
~/.local/src/FreePiLogin2                           freepi2
~/.local/src/FreePiLogin3                           freepi3
~/.local/src/FreePiLogin4                           freepi4
~/.local/src/FreePiLogin5                           freepi5
~/.local/src/FreePiLogin6                           freepi6
~/.local/src/FreePiLogin7                           freepi7
~/.local/src/FreePiLogin8                           freepi8 (Pi - Leader)
~/.local/src/PiReviewer … PiTester3                 pi-reviewer … pi-tester3
~/.local/src/Sybil                                  sybil
```

Máy tham chiếu hiện có thêm plugin thử nghiệm
`github:m0eak/magpie-plugin-tokenharbor` (provider `tokenharbor`), không nằm trong
`scripts/plugins.sh`; chỉ cài khi người dùng tự thêm.

`freepi` chính dùng plugin hybrid công khai `github:van90bg/magpie-freepi-hybrid`.
FreePi2–FreePi7 là sáu plugin **không cài từ npm**: repo private
`Duc-Nguyen-739/FreePiLogin2` … `FreePiLogin7`, cùng nền hybrid, clone về
`~/.local/src/FreePiLoginN` rồi `magpie plugin add` đường dẫn đó (bun không gửi token
khi tải tarball GitHub → 404). Máy khác cần được cấp quyền đọc sáu repo đó, hoặc bỏ
qua và chạy với FreePi chính. AutoClaw đang chạy **0.2.9**.

Máy tham chiếu hiện có thêm vài entry thử nghiệm (không nằm trong `scripts/plugins.sh`):
`tokenharbor` (`github:m0eak/magpie-plugin-tokenharbor`).

## Routing group

Máy này có 9 group tự đặt (8 group vai + `group/compress`) + `group/free` + group
`kimi-k3.2-flash` + group `auto/*`. **Ladder dưới đây chỉ là ví dụ; repo không đồng
bộ ladder** — model do người dùng chọn (xem `magpie groups` để biết ladder hiện tại).
Cấu trúc group cần khớp: `leader` chỉ `levels=max` (không classifier/effort); `main`
có classifier/effort + `context=131000`; sáu group subagent (`review`, `reviewplan`,
`coder`, `tester`, `tester-2`, `tester-3`) có classifier/effort + levels
`low,high,max` (không đặt context); `compress` có `routing=order`, `stays=off`,
`levels=low`, không classifier/effort.

| Group | stays | levels | Model (ví dụ) |
|---|---|---|---|
| `leader` | `turn` | `max` | `workbuddy-ai/kimi-k3.2-flash:max` → `workbuddy-ai/kimi-k3.2-flash-paid` → `workbuddy-ai/minimax-m4:max` → `workbuddy-ai/deepseek-v4.1-flash:max` |
| `main` | `session` | `low,high,max` | `freepi/deepseek-v4.1-flash` → `workbuddy-ai/hy4flash-free` → `autoclaw/zai_glm-5.3-flash` |
| `review` | `turn` | `low,high,max` | `freepi3/deepseek-v4.1-flash-1214` → `freepi7/deepseek-v4.1-flash-1214` → `pi-reviewer/deepseek-v4.1-flash` → `freepi8/deepseek-v4.1-flash` → `tokenharbor/deepseek-v4.1-flash:free` → `workbuddy-ai/deepseek-v4.1-flash` |
| `reviewplan` | `turn` | `low,high,max` | `freepi2/deepseek-v4.1-flash-1214` → `pi-reviewer-plan/deepseek-v4.1-flash` → `tokenharbor/deepseek-v4.1-flash:free` → `workbuddy-ai/deepseek-v4.1-flash` |
| `coder` | `turn` | `low,high,max` | `freepi4/deepseek-v4.1-flash-1214` → `pi-coder/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |
| `tester` | `turn` | `low,high,max` | `freepi/deepseek-v4.1-flash-1214` → `pi-tester/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |
| `tester-2` | `turn` | `low,high,max` | `freepi6/deepseek-v4.1-flash-1214` → `pi-tester2/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |
| `tester-3` | `turn` | `low,high,max` | `freepi5/deepseek-v4.1-flash-1214` → `pi-tester3/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` |
| `compress` | `off` | `low` | `opencode-zen-free/deepseek-v4.1-flash-free` → `aihubmix/particle-1-free` → `nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` → `workbuddy-ai/deepseek-v4.1-flash` (order) |
| `free` | `off` | `none` | `nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` → `opencode-zen-free/deepseek-v4.1-flash-free` → `freepi7/deepseek-v4.1-flash` → `workbuddy-ai/deepseek-v4.1-flash` (order) |

Sáu group subagent dùng `routing=order`, `effort=auto`, classifier
`opencode-zen/jev-1.13-free`; `group/leader` chỉ `routing=order`, `stays=turn`,
`levels=max`; `group/main` dùng classifier/effort + `context=131000`; không group nào
có rule. `group/compress` dùng `routing=order`, `stays=off`, `levels=low`, không
classifier (nén hội thoại OpenCode V2). `group/free`
là group cho tác vụ phụ (title/tên session, tóm tắt, docs) của
OpenCode/OpenChamber, do người dùng tạo và quản ladder. Group
`kimi-k3.2-flash` (`routing=smart`, `stays=auto`) do người dùng tạo; `auto/*` do magpie
tự sinh.

## Agent được magpie quản lý

| Agent | Model | File magpie sửa |
|---|---|---|
| OpenCode | `magpie/group/leader`; small model `magpie/group/free`; compaction `magpie/group/compress` | `~/.config/opencode/opencode.json` |
| OpenChamber | `magpie/group/leader`, `defaultVariant: max`, `defaultAgent: leader`, small/title/walkthrough `magpie/group/free` | `~/.config/openchamber/settings.json` |
| Gemini CLI | (auth google, không đặt model) | `~/.gemini/settings.json` |
| Antigravity CLI | — | `~/.gemini/antigravity-cli/settings.json` |
| DeepSeek Harness | CLI không có trên máy | `~/.dsh/profiles/web/cordis.patch.yml` |

## OpenCode

- File config hiện tại: `~/.config/opencode/opencode.json` (OpenCode V2; bản cũ
  `opencode.jsonc`). Provider `magpie`: `baseURL: http://127.0.0.1:3425/v1`,
  `apiKey: magpie` (chuỗi giả). OpenCode V2 hỏi gateway `GET /v1/models` và thấy
  danh sách hiện tại (9 `group/*` + các model lẻ đang expose); file không có khoá
  `models`.
- `model: magpie/group/leader`; small model `magpie/group/free` (`agents.title.model`).
- `agents.compaction.model = magpie/group/compress` — lượt nén dùng group/compress;
  `scripts/setup-agents.sh` + `scripts/set-opencode-compaction.py` thêm khi thiếu
  (lùi `magpie/group/free` khi máy chưa có `group/compress`).
- `compaction.auto: true`, `compaction.background: true`, `compaction.buffer: "25%"`,
  `compaction.keep.tokens: 30000` — OpenCode tự nén ở nền, kích hoạt ở 25% context và
  giữ 30k token gần nhất.
- Không có khoá `plugins`; plugin một file trong `~/.config/opencode/plugins/` tự nạp.
- `disabled_providers`: các provider gọi thẳng của chủ máy (`pendraa`, `kenari`,
  `kira`, `tokenharbor`, `tokenhabor`, `openrouter`, `kiro`, `amdradeon`, `dsh`,
  `bynara`). Đây là relay/key riêng, repo không kèm.
- MCP: `cloudflare-docs`, `magpie-web-search`, `magpie-sessions`, `magpie-vision`,
  `chrome-devtools` (5 đồng bộ cho gemini/agy/opencode) + `magpie-settings` (chỉ
  `opencode`), cộng `appscript` **local** (Google Workspace MCP, `local: true` trong
  library nên không đi theo repo) và `chrome-live` (entry tay trong `opencode.jsonc`,
  trỏ Chrome debug cổng 9222). Library bật hub `magpie` (`mcpHub: true`).
- Instructions toàn cục: `~/.config/opencode/AGENTS.md` (tiếng Việt + phong cách);
  bản mẫu ở `config/opencode/AGENTS.md`.
- Agent tự viết: `leader.md` (primary, `group/leader#max`), `review.md`,
  `reviewplan.md`, `coder.md`, `tester.md`, `tester2.md`, `tester3.md`.
- Plugin OpenCode: `sanitize-inline-data`, `jev-builtin`; `leader-gate` đi kèm
  repo dự án (`<repo>/.opencode/plugins/`), không cài toàn máy; `magpie-models.js`
  do magpie tự sinh. RTK **đã tắt**: `scripts/disable-rtk.sh` (gọi từ
  `setup-opencode.sh`/`finish.sh`) gỡ `rtk.ts` khỏi `~/.config/opencode/plugins/`;
  7 agent vẫn giữ rule deny `rtk*` + allow `rtk recall*`, Jev vẫn nhận diện tiền tố
  `rtk` như lớp phòng vệ; chi tiết ở [`docs/rtk.md`](rtk.md).
- Skill: agent chỉ nạp skill của repo đang làm + `opencode`, `report`; cấm skill thư
  viện magpie (hai ngoại lệ `magpie-sessions`, `magpie-quota`).

## OpenChamber

`~/.config/openchamber/settings.json` (và `preferences.json` từ OpenChamber 2.12 cho
settings hồ sơ) — phần do repo đặt (seed `config/openchamber-settings.json`,
`scripts/setup-openchamber.sh` chỉ thêm khoá thiếu, ghi cả hai file khi preferences đã
có):

| Khoá | Giá trị |
|---|---|
| `defaultModel` | `magpie/group/leader` |
| `defaultVariant` | `max` |
| `defaultAgent` | `leader` |
| `smallModelOverride` | `magpie/group/free` |
| `smallModelUseDefault` | `false` |
| `titleModelOverride` | `magpie/group/free` |
| `walkthroughModelOverride` | `magpie/group/free` |
| `themeVariant` / `themeId` / `darkThemeId` | `dark` / `onedarkpro-dark` / `onedarkpro-dark` |
| `lightThemeId` / `useSystemTheme` | `onedarkpro-light` / `false` |
| `fontSize` / `editorFontSize` / `terminalFontSize` / `padding` | `110` / `12` / `12` / `100` |
| `permissionDefaultMode` | `auto` |
| `autoDeleteEnabled` / `autoDeleteAfterDays` | `true` / `3` |
| `sessionRetentionAction` / `sessionRetentionOnlyArchived` | `delete` / `false` |
| `sidebarProjectSortOrder` / `sidebarSessionGroupingMode` | `manual` / `by-worktree` |
| `activityRenderMode` | `summary` |
| `chatRenderMode` | `live` |
| `expandAllSteps` / `keepStepNotes` | `true` |
| `showTurnChangedFiles` / `notifyOnSubagentErrors` | `true` / `true` |
| `agentWorkflowAutoApprove` / `agentWorkflowAutoApproveLeads` | `false` / `true` |
| `chatsDefaultAgent` / `chatsDefaultModel` / `chatsDefaultVariant` | `build` / `magpie/workbuddy-ai/deepseek-v4.1-flash` / `max` |
| `inputHistoryLimit` | `40` |
| `terminalLoginShells` | `["auto"]` |
| `tunnelMode` / `tunnelProvider` | `quick` / `cloudflare` |
| `nodeIcon` / `pwaAppName` | `cloud` / `OpenChamber - AI Coding Assistant` |
| `notifyOnCompletion/Error/PullRequests/Question/Subtasks` | `true` |
| `notifyOnWaitingOnYou` / `notifyOnWorkDone` | `false` |
| `globalBehaviorPrompt` | nội dung `config/opencode/AGENTS.md` |

Các khoá theo phiên/dự án (`projects`, `permissionAutoAccept`, `lastSelectedModel`,
`favoriteModels`, `recentModels`, `lastUsedEfforts`…) là dữ liệu máy, **không** đưa
vào seed. OpenChamber 2.12 lưu settings hồ sơ trong `preferences.json` (và giữ bản
legacy trong `settings.json`); `setup-openchamber.sh` ghi cả hai file khi cần.

## Settings của magpie (`settings.json`)

| Khoá | Giá trị | Ý nghĩa |
|---|---|---|
| `theme` | `dark` | giao diện tối |
| `lang` | `system` | theo ngôn ngữ hệ thống |
| `tray` | `panel` | menu bar mở panel |
| `currency` | `usd` | giá hiển thị bằng USD |
| `checkinAt` / `clockZones` | `00:10` / `{"checkinAt": "Asia/Saigon"}` | giờ điểm danh |
| `compactAt` | `200000` | ngưỡng nén mặc định |
| `useForHintOff` | `true` | dùng cho gợi ý khi tắt |
| `updateEvery` | `360` | kiểm tra cập nhật mỗi 360 phút |
| `vision` | `workbuddy-ai/hy4flash-free` | model đọc ảnh cho tool vision |
| `visionEffort` | `max` | mức reasoning khi đọc ảnh |
| `imageGen` | `workbuddy-ai/hy-image-3.5` | model tạo ảnh |
| `redact` | `true` | bật che dữ liệu nhạy cảm |
| `redactModelName` | `astrlink-guard` | tên model làm việc che |
| `redactKinds` | `home, ip, serial` bật; `birthday, iban, ssn, userhost` tắt | những gì bị che |
| `quotaLeft` | `true` | hiện quota còn lại trong UI |
| `trayUsageEvery` | `3` | nhịp cập nhật usage trên tray |
| `textSize` | `110` | cỡ chữ UI (khoá cũ; OpenChamber dùng `fontSize`) |
| `sessionReads` | `{asked: true, all: true}` | đã cho phép đọc lại phiên |
| `pluginCheckins` | `{autoclaw: true, qoder: true, workbuddy-ai: true}` | điểm danh hằng ngày |
| `usageOrder` | `freepi, workbuddy-ai, freepi2…7, opencode-zen-free, openrouter, xingchi, omni, keyruo, opencode-zen, autoclaw` | thứ tự provider trong bảng usage |
| `modelEfforts` | FreePi 1–7: `low,high,max` (cả `particle`, `glm-5.3-flash`) | override `low,medium,high,max` giữ `max` |
| `modelOutputs` | FreePi 1–7 `deepseek-v4.1-flash` + `deepseek-v4.1-flash-1214`: `943718`; `particle`, `glm-5.3-flash`: `32768` | output theo FreePi công bố / cap model phụ |
| `modelImages` | `particle`: `false`; `deepseek-v4.1-flash*`, `glm-5.3-flash` nhận ảnh | model nhận ảnh (vision input) |
| `modelPrices` | xem dưới | giá input/output/cache |
| `modelAPIs` | Các model Xingchi trên `xingchi` + 3 provider vai, `omni/gpt-6.3-astra`, `keyruo/gpt-6.3-astra`: `responses` | API của model |

Giá model đang đặt (`magpie model prices`):

| Model | input | output | cache read | cache write |
|---|---|---|---|---|
| `*/deepseek-v4.1-flash` | 1 | 4 | 0.1 | 1.25 |
| `freepi*/deepseek-v4.1-flash` + `-1214` (cả 7 FreePi) | 0 | 0 | 0 | 0 |
| `*/jev-1.13-free` | 0 | 0 | 0 | 0 |
| `workbuddy-ai/deepseek-v4.1-flash-sg` | 1 | 4 | 0.1 | 1.25 |
| `workbuddy-ai/glm-5.3-flash` | 1 | 4 | 0.1 | 1.25 |

Context/output của FreePi (`magpie model spec`): `1048576` input / `943718` output
(FreePi công bố cho DeepSeek V4.1 Flash 1214), vision on, reasoning `low,high,max`
cho cả bảy provider, áp cho cả `deepseek-v4.1-flash` và alias
`deepseek-v4.1-flash-1214`. Catalog FreePi chỉ khai `low,medium,high`, nên `max`
cần `--reasoning-override low,medium,high,max` mới không bị lọc. Model phụ
`glm-5.3-flash`/`particle` giữ output `32768`.

`scripts/setup-settings.sh` chỉ **thêm khoá còn thiếu**, không ghi đè giá trị đã có và
**không đặt lại danh sách model WorkBuddy** (model do người dùng tự chọn);
`scripts/setup-model-settings.sh` áp giá/context/output/efforts và cấu hình FreePi
(queue 32, account-concurrency 1, RPM off cho FreePi2–7; `freepi` chính
`routing=drain` + 1 slot/tài khoản và thêm alias `deepseek-v4.1-flash-1214` theo
kiểu `+model`, giữ danh sách model người dùng đã chọn).

## Thư viện magpie

| | |
|---|---|
| Instructions | chưa có |
| MCP servers | `magpie-sessions`, `magpie-vision`, `magpie-web-search`, `cloudflare-docs`, `chrome-devtools` → gemini, agy, opencode; `magpie-settings` → **opencode**; `chrome-launcher` có entry nhưng **không gán agent**; `magpie-browser` có entry, không gán agent (cần Chrome/Edge thật + extension); `appscript` là **local** (Google Workspace MCP, không sync); `chrome-live` chỉ nằm trong `opencode.jsonc`, không vào library |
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
~/.config/opencode/opencode.jsonc       OpenCode config (magpie ghi)
~/.config/opencode/AGENTS.md            instructions toàn cục
~/.config/opencode/agents/              leader.md + 6 subagent (toàn máy; bản riêng repo ở <repo>/.opencode/agents/)
~/.config/openchamber/settings.json     OpenChamber (model + UI settings)
~/.npm-global/lib/node_modules/@openchamber/web
~/.opencode/bin/opencode
```

## Repo này tái tạo được gì

| Hạng mục | Repo | Ghi chú |
|---|---|---|
| magpie binary | ✅ | installer chính thức hoặc `--from-source` |
| 14 plugin provider | ✅ | `scripts/plugins.sh` (FreePi2…7 clone từ repo private) |
| 9 group mẫu | ✅ | `scripts/setup-groups.sh`; model do người dùng chọn, `finish.sh` không reset |
| settings.json | ✅ | chỉ thêm khoá thiếu; `vision`, `visionEffort`, `imageGen`, `usageOrder`, `redactKinds`, `textSize` |
| giá input/output/cache + context/output + efforts | ✅ | `scripts/setup-model-settings.sh` |
| FreePi provider (queue, slot, model, routing) | ✅ | cùng script trên; `freepi` chính chỉ drain + slot |
| `opencode-zen` bật, chỉ expose `jev-1.13-free`; `opencode-zen-free` bật | ✅ | `setup-settings.sh` |
| OpenCode + provider `magpie` | ✅ | magpie tự ghi `opencode.jsonc` |
| OpenCode/OpenChamber → `group/leader`; small/title → `group/free` | ✅ | `setup-agents.sh` (lùi `group/main` nếu thiếu) |
| OpenCode compaction → `group/compress`; buffer 25% · keep 30000 · background | ✅ | `setup-agents.sh` + `set-opencode-compaction.py` (chỉ thêm khoá thiếu) |
| Instructions toàn cục `AGENTS.md` | ✅ | `config/opencode/AGENTS.md`, `setup-opencode.sh` |
| Settings giao diện OpenChamber | ✅ | `config/openchamber-settings.json`, `scripts/setup-openchamber.sh` |
| 7 agent | ✅ | `config/agents/`; mỗi agent có mục `## Skill` |
| skill thư viện | ➖ | thêm ở trang Library của magpie; agent **không** nạp |
| OpenChamber + cổng 3000 | ✅ | `install-openchamber.sh` |
| `openchamber` / `openmagpie` + link kèm key | ✅ | wrapper + supervisor |
| Tự bật ở shell đầu tiên | ✅ | khối `.bashrc` |
| Một lệnh cài máy mới | ✅ | `install.sh` (clone repo + `bootstrap.sh`) |
| Provider account/key | ➖ | **bạn đăng nhập** (phần duy nhất) |
| Provider gọi thẳng trong OpenCode (`kiraai`, `takenbarbor`, `dsh`) | ❌ | key/relay riêng của chủ máy, không đưa vào repo |
| Provider custom `xingchi` (+ 3 provider vai) | ✅ | `scripts/setup-xingchi-provider.sh` tạo `xingchi` và `scripts/setup-xingchi-role-providers.sh` tạo `reviewer`, `reviewer-plan`, `coder` (tự migrate từ id cũ `xingchi-reviewer`… nếu có; Responses, `stream=only`, header Codex CLI `codex_cli_rs/0.167.0`, `routing=order`, `limit-rest=both`, model `gpt-6.1-sol` tier `ultrafast`); API key tự dán (`login.sh <id>` / web UI), không nằm trong repo. Turn Guard đã gỡ khỏi bộ cài |
| Provider custom `omni` | ✅ | `scripts/setup-omni-provider.sh` tạo record (Responses-only `https://sub.omniai.cc/v1`, header Codex CLI `codex_cli_rs/0.167.0` gồm `originator`/`version`, `stream=on`, model `gpt-6.3-astra`); API key người dùng tự dán (`login.sh omni` / web UI), không nằm trong repo |
| Provider custom `keyruo` | ✅ | `scripts/setup-keyruo-provider.sh` tạo record (Responses-only `https://api.keyruo.com/v1`, header Codex CLI `codex_cli_rs/0.167.0` gồm `originator`/`version`, model `gpt-6.3-astra`); API key người dùng tự dán (`login.sh keyruo` / web UI), không nằm trong repo |
| MCP `appscript` | ❌ | local-only (`local: true`), Google Workspace MCP cài riêng |
| Gemini CLI / Antigravity CLI | ➖ | tuỳ chọn, repo không cài |
| RTK (`rtk.ts`, `rtk` binary) | ❌ | công cụ riêng, không thuộc magpie/OpenChamber; **đã tắt** bằng `scripts/disable-rtk.sh` (gỡ plugin khỏi OpenCode, gỡ hook Claude nếu có; agent giữ rule chặn `rtk*`/allow `rtk recall*`; Jev hiểu `rtk …`) — xem [`docs/rtk.md`](rtk.md) |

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
OpenCode compaction                 ─→ group/compress

Provider theo group (ví dụ — ladder do người dùng chọn):
  leader      workbuddy-ai
  main        freepi, workbuddy-ai, autoclaw
  review      freepi3, freepi7, pi-reviewer (freepi8), tokenharbor, workbuddy-ai
  reviewplan  freepi2, pi-reviewer-plan, tokenharbor, workbuddy-ai
  coder       freepi4, pi-coder, workbuddy-ai
  tester      freepi, pi-tester, workbuddy-ai
  tester-2    freepi6, pi-tester2, workbuddy-ai
  tester-3    freepi5, pi-tester3, workbuddy-ai
  compress    workbuddy-ai, opencode-zen-free, freepi7
  free        nvidia, opencode-zen-free, freepi7, workbuddy-ai
```

Mỗi group vai tự đặt · classifier ─→ `opencode-zen/jev-1.13-free` (chỉ model này, không
vào ladder); `group/compress` không classifier. `opencode-zen` (API key) **đang bật** nhưng chỉ expose `jev-1.13-free`;
`opencode-zen-free` (plugin) **đang bật** — free tier hoạt động lại 2026-11-25; xem
[`zen-free.md`](zen-free.md).
