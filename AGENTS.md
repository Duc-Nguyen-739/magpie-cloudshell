# AGENTS.md — cài đặt này cho người dùng

Bạn đang cài một bộ magpie hoàn chỉnh trên máy Linux headless (Google Cloud Shell, VPS,
WSL, container). Việc của con người chỉ là **đăng nhập provider**; mọi thứ khác bạn làm.

Đọc hết file này trước khi chạy. Lệnh nằm trong `scripts/`.

## Phạm vi: settings, không cài model mới

Khi đồng bộ/cập nhật repo, **không** thêm cài đặt model/provider hay ladder model mới.
Người dùng tự đăng nhập provider và tự thêm model vào group.
Repo chỉ đồng bộ **settings**: agent prompt, OpenCode
config, script cài đặt. Các model/group đã có trong repo chỉ là tham chiếu, không phải
yêu cầu cài đặt. Ngoại lệ: 7 provider **Pi - Leader … Pi - Tester 3** (FreePi Inference
API, xác thực API key) và provider **Sybil** (`sybil`, API key, hai model
`deepseek-ai/DeepSeek-V4.1-Flash-1214` và `deepseek-ai/DeepSeek-V4.1-Flash-1017`)
được đóng gói trong `providers/` và cài bởi
`scripts/setup-pi-providers.sh` / `scripts/setup-sybil-provider.sh` (gọi từ
`scripts/plugins.sh`); repo không chứa API key, người dùng tự dán key trong web UI sau
khi cài. Chi tiết: `docs/pi-providers.md`, `docs/sybil-provider.md`.

## Nguồn chính thức — khi cần tra thêm

| | |
|---|---|
| magpie (repo) | <https://github.com/yetone/magpie> |
| Bắt đầu | <https://usemagpie.ai/docs/start> |
| Tham chiếu đầy đủ: mọi agent, provider option, endpoint, lệnh CLI, file | <https://github.com/yetone/magpie/blob/main/docs/reference.md> |
| Plugin cộng đồng (nguồn của AutoClaw/WorkBuddy/Qoder/ZCode) | <https://github.com/magpie-community/plugins> |
| Intent routing (rule `intent=`) | <https://usemagpie.ai/docs/intent> |
| OpenCode V2 | <https://opencode.ai/v2/docs/> |
| OpenChamber | <https://www.npmjs.com/package/@openchamber/web> |

Quy tắc: repo này mô tả **cách cài**, không định nghĩa lại magpie. Nếu tài liệu chính thức
mâu thuẫn với file này, tài liệu chính thức thắng — và hãy nói cho người dùng biết chỗ lệch.

## Bạn đang dựng gì

- magpie bản terminal trong `~/.local/bin` (không desktop, không systemd).
- Repo chỉ đồng bộ **settings** (magpie, OpenCode, OpenChamber, agent, plugin, script).
  Tài khoản provider và model/ladder do người dùng tự đăng nhập/chọn; không đưa vào repo.
- **7 provider Pi - *** (`Pi - Leader`, `Pi - Reviewer`, `Pi - Reviewer Plan`, `Pi - Coder`,
  `Pi - Tester`, `Pi - Tester 2`, `Pi - Tester 3`): plugin nằm trong `providers/`, dùng
  `https://inference.freepi.ai/v1` với API key; provider id lần lượt `freepi8`,
  `pi-reviewer`, `pi-reviewer-plan`, `pi-coder`, `pi-tester`, `pi-tester2`, `pi-tester3`.
  `scripts/plugins.sh` gọi `scripts/setup-pi-providers.sh`; key không nằm trong repo.
- **Provider Sybil** (`sybil`): plugin trong `providers/sybil/`, API OpenAI-compatible
  `https://api.hub.sybil.com/v1` với API key tạo tại sybil.com/keys, hai model
  `deepseek-ai/DeepSeek-V4.1-Flash-1214` và `deepseek-ai/DeepSeek-V4.1-Flash-1017`
  (miễn phí đến 1/1/2027). `scripts/plugins.sh`
  gọi `scripts/setup-sybil-provider.sh`; key không nằm trong repo. Chi tiết:
  `docs/sybil-provider.md`.
- **Jev 1.13**: plugin `jev-builtin` + skill `jev-judge` + section Jev trong global
  `AGENTS.md`. Tool `jev.decide` dùng `opencode/jev-1.13-free` (không key riêng); hook
  staging/main/screen chạy cho mọi git repo. Main chỉ bị chặn ở repo
  `spx-exception-handling` (deny + marker `# jev-allow-main` khi user yêu cầu rõ); mọi
  repo khác agent được tự commit/push main. `bootstrap.sh` cài và chạy self-test;
  restart OpenChamber/OpenCode để plugin nạp. Design/rollback:
  `config/opencode/jev-phase3-design.md`.
- **Skill `leader-ops`** (`config/skills/leader-ops/SKILL.md`): skill vận hành nội bộ
  dành riêng cho agent **Leader** tự nạp (`skill` `id: "leader-ops"`), cài bởi
  `setup-opencode.sh` (luôn đồng bộ, như `jev-judge`) vào
  `~/.config/opencode/skills/leader-ops/` — không phải skill repo giao cho subagent.
  Chứa quy trình điều phối chống nghẽn tài khoản/tài nguyên, nhận diện text lỗi hạ tầng
  ngụy trang `state="completed"` (quảng cáo FreePi HTTP 200 `Requests stay paused...`,
  session gắn tài khoản FreePi khác, hết 105 turn Xingchi, `ECONNRESET`...), phân biệt
  `<background-result state="running">` (còn job nền), xử lý mất báo cáo sau Cloud
  Shell restart, và quy trình xử lý subagent treo. Hai luật điều phối lõi (đã đồng bộ
  vào cả `config/agents/leader.md` lẫn mọi `config/profiles/*/agents/leader.md`):
  (1) **ưu tiên mở session mới** khi gọi `subagent` (không `sessionID`), chỉ dùng
  `sessionID` cho 3 ngoại lệ hẹp: nhắc phiên treo, `GATE_STEER` hợp lệ của plugin
  `leader-gate`, hoặc user yêu cầu rõ sessionID; (2) **subagent bị treo thì nhắc tiếp
  tục vào chính session bị treo đó đúng 2 lần, nếu lỗi/vẫn treo thì mở session mới**
  (`tools.opencode.session.interrupt` qua `execute` khi profile có `execute: allow`
  chỉ để dứt lượt kẹt giữ nguyên `sessionID` trước khi nhắc, hoặc dừng hẳn phiên cũ
  trước khi mở session mới; lỗi cứng của session như 105 turn/413/quảng cáo FreePi
  thì mở session mới ngay). Các `leader.md` chỉ thêm `skill leader-ops allow` sau
  `skill * deny` (6 subagent không allow skill này). Ngoài bản toàn máy, `leader-ops`
  còn được giữ bản git-tracked **đồng bộ nguyên byte** tại `skills/leader-ops/SKILL.md`
  trong repo `spx-exception-handling` (được đưa vào nhánh/PR của repo đó để mang theo
  repo). Mọi thay đổi vào `.opencode/agents/*.md` hay `AGENTS.md` của
  `spx-exception-handling` phải tránh lúc pipeline release đang chạy kiểm snapshot
  (`.opencode/agents/leader.md` là file git-tracked bị pin hash; luật ngoại lệ
  `leader-ops` đã được ghi rõ tại `AGENTS.md` §6.4 và Luật 16 của repo đó). Không
  chạy `setup-opencode.sh` ghi đè `~/.config/opencode/plugins/*.js` giữa lúc pipeline
  đang chạy: OpenCode reload plugin (`plugin.loaded`) làm mất cache `childGates` trong
  bộ nhớ của `leader-gate.js` cho các session `review`/`reviewplan` đã mở trước đó.
- Một lệnh cho máy mới: `bash install.sh` (hoặc
  `bash <(curl -fsSL https://raw.githubusercontent.com/Duc-Nguyen-739/magpie-cloudshell/master/install.sh)`).
  Script clone repo về `~/.local/src/magpie-cloudshell` rồi chạy `bootstrap.sh`; chạy
  lại vẫn an toàn.
- **27 provider** hiện trong `magpie providers`, **23 bật / 4 tắt** (`copilot`,
  `kilo`, `cline`, `autoclaw`); `agnes`, `aihubmix`, `openrouter`,
  `nvidia`, `tokenharbor`, `xingchi`, `omni`, `keyruo` bật. `providers.json` còn record `qoder` và `antigravity`
  nhưng không hiện vì thiếu plugin; `kiro`/`sybil` có plugin nhưng chưa đăng nhập.
  Mười bốn entry plugin nền tảng đang cài: AutoClaw (Zhipu) 0.2.9, WorkBuddy,
  OpenCode Zen Free + `opencode-zen-freex`, Kiro, Cline, agnes, FreePi, FreePi2,
  FreePi3, FreePi4, FreePi5, FreePi6, FreePi7 (cộng 7 Pi - * và Sybil trong
  `providers/`). `scripts/plugins.sh` cài đúng bộ này; máy tham chiếu còn plugin
  thử nghiệm TokenHarbor (`github:m0eak/magpie-plugin-tokenharbor`) không đưa vào
  repo. `agy-cli`/`qoder`/`zcode` không cài trên máy tham chiếu — muốn dùng
  thì `magpie plugin add @magpie-community/opencode-<tên>-auth`.
  `free-pi` đã được gỡ khỏi máy này ngày 2026-11-18 theo yêu cầu; các script
  `patch-free-pi.mjs`, `patch-free-pi-ads.mjs`, `setup-freepi-pair.mjs` vẫn còn trong
  repo nếu cài lại. `freepi` chính dùng plugin **`github:van90bg/magpie-freepi-hybrid`**
  (đăng nhập bằng trình duyệt hoặc dán Bearer token, lease bền trong `~/.magpie-freepi`).
  `freepi2` là tài khoản thứ hai, plugin **private** `Duc-Nguyen-739/FreePiLogin2` cùng
  nền hybrid, clone về `~/.local/src/FreePiLogin2` rồi `magpie plugin add` (không cài
  được bằng spec `github:` — bun tải tarball không kèm token nên 404); giữ tên FreePi2,
  icon riêng, kho riêng `~/.freepi2`/session-id riêng, mô tả tiếng Việt, thêm guard 1s +
  retry 429 concurrent backoff như bản cũ. Chi tiết cài/đăng nhập/vướng mắc:
  [`docs/freepi2.md`](docs/freepi2.md). `scripts/plugins.sh` clone/pull các repo private
  và chỉ `magpie plugin add` lại khi commit đổi (không mất token).
  `freepi3`, `freepi4`, `freepi5`, `freepi6` và `freepi7` làm y hệt (`FreePiLogin3`,
  `FreePiLogin4`, `FreePiLogin5`, `FreePiLogin6`, `FreePiLogin7`; kho `~/.freepi3`,
  `~/.freepi4`, `~/.freepi5`, `~/.freepi6`, `~/.freepi7`), tài khoản thứ ba, thứ tư,
  thứ năm, thứ sáu và thứ bảy; tài liệu
  [`docs/freepi3.md`](docs/freepi3.md), [`docs/freepi4.md`](docs/freepi4.md),
  [`docs/freepi5.md`](docs/freepi5.md), [`docs/freepi6.md`](docs/freepi6.md),
  [`docs/freepi7.md`](docs/freepi7.md).
- `settings.json` giống máy tham chiếu (theme dark, `vision=workbuddy-ai/hy4flash-free`
  · `visionEffort=max`, `imageGen=workbuddy-ai/hy-image-3.5`,
  `redact=astrlink-guard`, `redactKinds` bật `home/ip/serial` (birthday/iban/ssn/
  userhost tắt), `usageOrder`, `quotaLeft`, `textSize=110`, `checkinAt=00:10`
  (`Asia/Saigon`), `compactAt=200000`, `useForHintOff=true`, check-in AutoClaw + Qoder
  + WorkBuddy AI — qoder đang tắt nên chỉ còn AutoClaw/WorkBuddy có tác dụng);
  `opencode-zen` (API key) **bật nhưng chỉ mở `jev-1.13-free`** làm classifier;
  `opencode-zen-free` **bật** (free tier hoạt động lại 2026-11-25); agnes bật;
  xem [`docs/zen-free.md`](docs/zen-free.md).
- Settings giao diện OpenChamber nằm ở `config/openchamber-settings.json`, cài bằng
  `scripts/setup-openchamber.sh` (chỉ thêm khoá thiếu; OpenChamber 2.12 tách settings
  hồ sơ sang `preferences.json`, script ghi cả hai file khi preferences đã có): theme
  One Dark Pro (`onedarkpro-dark`), cỡ chữ 110, notification (gồm
  `notifyOnSubagentErrors`), `agentWorkflowAutoApprove=false` /
  `agentWorkflowAutoApproveLeads=true`, `chatsDefaultAgent=build`,
  `chatsDefaultVariant=max`, `showTurnChangedFiles=true`, `inputHistoryLimit=40`,
  `terminalLoginShells=["auto"]`, `tunnelMode=quick` / `tunnelProvider=cloudflare`,
  small/title/walkthrough model `group/free`, `permissionDefaultMode=auto`; `defaultModel` vẫn
  `magpie/group/leader`. `globalBehaviorPrompt` lấy từ `config/opencode/AGENTS.md`.
- `openchamber-https-bridge` (script `scripts/openchamber-https-bridge`, cài bởi `setup-openchamber.sh` vào `~/.local/bin`, hook `.bashrc` + wrapper `openchamber` tự chạy `ensure`): sửa triệt để lỗi proxy preview HTTPS của Google Cloud Shell gửi `X-Forwarded-Host` mà thiếu `X-Forwarded-Proto` khiến thẻ `openchamber_secret` bị khoá (`Use HTTPS or the relay to send`, `canSendValues=false`). Bridge loopback `127.0.0.1:13000` + rule `iptables` nat OUTPUT redirect cổng `3000` (có loại trừ UID tiến trình bridge `42731` và bridge dùng IP nguồn `127.0.0.1` để không lặp vòng cũng không làm lệch kiểm tra `isSameMachineAddress` của agent-tool) chỉ bổ sung `X-Forwarded-Proto: https` cho tên miền `.cloudshell.dev`; **không restart OpenChamber, không đổi URL cổng 3000**. Tắt/gỡ nếu cần: `openchamber-https-bridge stop` (script tự nâng `sudo -n`).
- Giá model (**input/output/cache**) và context/output/reasoning nằm ở
  `scripts/setup-model-settings.sh`: `*/deepseek-v4.1-flash` = `1,4,0.1,1.25`,
  `*/jev-1.13-free` = `0,0,0,0`, hai model WorkBuddy đang expose = `1,4,0.1,1.25`; FreePi
  (cả bảy tài khoản) cho `deepseek-v4.1-flash` + alias `deepseek-v4.1-flash-1214` =
  context `1048576`, output `943718` (FreePi công bố cho bản 1214), vision on,
  efforts `low,high,max` (override `low,medium,high,max` để giữ `max`), giá
  `0,0,0,0` (Free Unlimited); model phụ `glm-5.3-flash`/`particle` giữ output
  `32768`. Script cũng expose alias 1214 cho FreePi2–7, thêm alias kiểu `+model`
  cho `freepi` chính (giữ nguyên danh sách model người dùng đã chọn), đặt queue 32,
  account-concurrency 1, RPM off cho FreePi2–7 và `routing=drain` + 1 slot/tài
  khoản cho `freepi`. Chạy lại sau mỗi lần đăng nhập (`finish.sh` gọi).
- `scripts/patch-freepi-models.mjs` vá đồng bộ 7 plugin FreePi (hybrid + FreePiLogin2..7):
  thêm alias `deepseek-v4.1-flash-1214` → gửi upstream id free `deepseek-v4.1-flash`,
  `provider.models()` luôn `loadCatalog(..., { force: true })` để **Fetch models**
  lấy danh sách/tên mới, báo ad `/ads/next` không chặn chat quá 250ms và timeout
  catalog 2s. `plugins.sh` tự chạy lại; `doctor.sh` kiểm tra.
- Các routing group **mẫu** (model trong group do người dùng tự chọn; repo không
  đồng bộ ladder từ máy tham chiếu): `group/main` (chat thường ngày, `stays=session`),
  `group/leader` (OpenChamber + OpenCode: quyết định + điều phối), `group/review`
  (khảo sát + brief hướng + viết plan), `group/reviewplan` (gác hướng + kiểm chứng/
  sửa plan + audit cuối), `group/coder`, `group/tester`, `group/tester-2`,
  `group/tester-3`, `group/compress` (nén hội thoại OpenCode V2: `routing=order`,
  `levels=low`, không classifier/effort). `setup-groups.sh` chỉ tạo group còn thiếu;
  `finish.sh` và `bootstrap.sh` **không** dùng `--force`, nên không reset ladder người
  dùng đã sửa. Muốn reset: `magpie group rm <id>` rồi chạy lại script.
- `group/free` là group cho **tác vụ phụ** (title/tên session, tóm tắt, docs) của
  OpenCode/OpenChamber, người dùng tự quản; trên máy này:
  `nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` →
  `opencode-zen-free/deepseek-v4.1-flash-free` → `freepi7/deepseek-v4.1-flash` →
  `workbuddy-ai/deepseek-v4.1-flash` (`routing=order`, `stays=off`, `levels=none`).
- Ladder dưới đây là **ví dụ** (repo không đồng bộ ladder; xem `magpie groups` trên
  máy đang dùng); model trong group do người dùng tự chọn. OpenCode và OpenChamber
  đều trỏ `group/leader`; `group/main` vẫn bật nhưng không agent nào dùng mặc định.
  `leader` chỉ có `levels=max` (không classifier/effort); `main` có classifier/effort
  + `context=131000`; sáu group subagent (`review`, `reviewplan`, `coder`, `tester`,
  `tester-2`, `tester-3`) có classifier/effort + levels `low,high,xhigh,max` cho
  review/reviewplan (Jev nâng `#high` lên `xhigh`/`max`; model 6.3 astra có
  `high,xhigh,max`) (không đặt context); `compress` có `routing=order`, `levels=low`.
- `group/main` (`stays=session`): `freepi/deepseek-v4.1-flash` →
  `workbuddy-ai/hy4flash-free` → `autoclaw/zai_glm-5.3-flash`.
- `group/leader` (`stays=turn`, levels `max`): `workbuddy-ai/minimax-m4:max` →
  `workbuddy-ai/deepseek-v4.1-flash:max`.
- `group/review` (`stays=turn`, levels `low,high,max`):
  `freepi3/deepseek-v4.1-flash-1214` → `freepi7/deepseek-v4.1-flash-1214` →
  `pi-reviewer/deepseek-v4.1-flash` → `freepi8/deepseek-v4.1-flash` →
  `tokenharbor/deepseek-v4.1-flash:free` → `workbuddy-ai/deepseek-v4.1-flash`.
- `group/reviewplan` (`stays=turn`, levels `low,high,max`):
  `freepi2/deepseek-v4.1-flash-1214` → `pi-reviewer-plan/deepseek-v4.1-flash` →
  `tokenharbor/deepseek-v4.1-flash:free` → `workbuddy-ai/deepseek-v4.1-flash`.
- `group/coder` (`stays=turn`, levels `low,high,max`):
  `freepi4/deepseek-v4.1-flash-1214` → `pi-coder/deepseek-v4.1-flash` →
  `workbuddy-ai/deepseek-v4.1-flash`.
- `group/tester` (`stays=turn`, levels `low,high,max`):
  `freepi/deepseek-v4.1-flash-1214` → `pi-tester/deepseek-v4.1-flash` →
  `workbuddy-ai/deepseek-v4.1-flash`.
- `group/tester-2` (`stays=turn`, levels `low,high,max`):
  `freepi6/deepseek-v4.1-flash-1214` → `pi-tester2/deepseek-v4.1-flash` →
  `workbuddy-ai/deepseek-v4.1-flash`.
- `group/tester-3` (`stays=turn`, levels `low,high,max`):
  `freepi5/deepseek-v4.1-flash-1214` → `pi-tester3/deepseek-v4.1-flash` →
  `workbuddy-ai/deepseek-v4.1-flash`.
- `group/compress` (`routing=order`, `levels=low`, không classifier):
  `workbuddy-ai/deepseek-v4.1-flash` → `opencode-zen-free/deepseek-v4.1-flash-free` →
  `freepi7/deepseek-v4.1-flash-1214`.
- `group/free` (`routing=order`, `stays=off`, `levels=none`, không classifier; small
  model + title/tóm tắt/docs):
  `nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` →
  `opencode-zen-free/deepseek-v4.1-flash-free` → `freepi7/deepseek-v4.1-flash` →
  `workbuddy-ai/deepseek-v4.1-flash`.
- Các tài khoản FreePi chia cho các group để các lượt chạy song song không giành slot
  "one request at a time" của cùng tài khoản. Trên máy tham chiếu: `review` FreePi4,
  `reviewplan` FreePi, `coder` FreePi3, `tester` FreePi2, `tester-2` FreePi7,
  `tester-3` FreePi5; `main` dùng FreePi chính; `leader` dùng WorkBuddy.
- Provider đang tắt: `copilot`, `kilo`, `cline`, `autoclaw`. `xingchi` bật
  (Responses API + `stream=only` + header preset Codex CLI `codex_cli_rs/0.167.0`
  gồm `User-Agent`/`originator`/`version`; `routing=order` không xoay key,
  `limit-rest=both` + `limit-rest-cap=5m`; máy mới được
  `scripts/setup-xingchi-provider.sh` tạo record, key tự dán qua `login.sh xingchi`).
  Ba provider Xingchi tách key theo vai `reviewer` (`name=Reviewer`),
  `reviewer-plan` (`name=Reviewer Plan`), `coder` (`name=Coder`)
  do `scripts/setup-xingchi-role-providers.sh` tạo/đồng bộ (mỗi provider 1 API key
  riêng, icon `openai`, model `gpt-6.1-sol` ghim Responses API + tier `ultrafast`,
  key tạm riêng và `off` tới khi dán key thật bằng `login.sh reviewer` /
  `login.sh reviewer-plan` / `login.sh coder` — `login.sh` cũng nhận alias id cũ;
  máy còn id cũ `xingchi-reviewer`/`xingchi-reviewer-plan`/`xingchi-coder` được tự
  migrate bằng `magpie provider set <id-cũ> id=<id-mới>` giữ key và tham chiếu group;
  chỉ nối vào ladder của `review`/`reviewplan`/`coder` — provider vai đứng đầu
  `members` + nằm trong `fast`, không nằm `ultra`, `stays=session` — khi chạy
  `--wire-groups`, còn `finish.sh`/`plugins.sh` không reset ladder). Middleware
  `xingchi-cache-key` mặc định áp cho `xingchi` + 3 provider vai mới
  (`reviewer`, `reviewer-plan`, `coder`) và script cài tự migrate `options.providers`
  khỏi 3 id cũ. Chi tiết:
  [`docs/xingchi-role-providers.md`](docs/xingchi-role-providers.md).
  `omni` và `keyruo` cũng bật: relay kiểu Codex CLI, chỉ Responses API + header
  `codex_cli_rs/0.167.0` (`originator`, `version`), model `gpt-6.3-astra`; máy mới được
  `scripts/setup-omni-provider.sh` / `scripts/setup-keyruo-provider.sh` tạo record, key
  tự dán qua `login.sh omni` / `login.sh keyruo`.
  Turn Guard (百轮守护, middleware checkpoint lượt) đã được ngường dùng gỡ khỏi
  máy và loại hẳn khỏi bộ cài của repo (`plugins.sh`/`finish.sh` không cài, script/
  tài liệu riêng đã xoá): đừng tự cài lại. Trần 105 lượt model của Xingchi/KeyRuo
  (`session_turn_limit_exceeded`) xử lý bằng mở session mới kèm handoff rút gọn
  (theo skill `leader-ops`), không STEER `"tiếp tục"` vào phiên đã chạm trần.
  Middleware `xingchi-cache-key` vẫn dùng và mặc định áp cho cả 4 provider ID
  `xingchi` + 3 provider vai — xem `docs/xingchi-cache-key.md`. WorkBuddy
  expose 3 model: `deepseek-v4.1-flash`, `kimi-k3.2-flash`, `kimi-k3.2-flash-paid`;
  `aihubmix`, `agnes`, `tokenharbor`, `openrouter`, `nvidia`, `opencode-zen`,
  `opencode-zen-free` **bật**; `agy-cli` **không cài**. `aihubmix` chỉ còn 1 model
  `-free` đang expose; model `-free` cũ trả câu từ chối khi tài khoản chưa nạp
  tiền — xem mục lỗi thường gặp.
- OpenCode thấy **9 `group/*` + các model lẻ** của provider `magpie` (trong đó có
  `freepi/…` … `freepi7/…`, `opencode-zen-free/…`, `nvidia/…`): OpenCode V2 hỏi
  thẳng `/v1/models` của gateway nên danh sách luôn khớp, không cần map tĩnh trong
  `opencode.jsonc`. `model: magpie/group/leader`, small model trỏ
  `magpie/group/free` (tác vụ phụ: title/tên session, tóm tắt, docs — người dùng tự quản ladder ở
  đó), compaction model trỏ `magpie/group/compress` (nén hội thoại; lùi
  `magpie/group/free` khi máy chưa có `group/compress`), kèm
  `compaction.auto/background: true`, `buffer: "25%"`, `keep.tokens: 30000` do
  `setup-agents.sh` + `set-opencode-compaction.py` đặt khi thiếu. OpenChamber đặt
  `defaultModel: magpie/group/leader`, `defaultVariant: max`, `defaultAgent: leader`,
  `smallModelOverride` / `titleModelOverride` / `walkthroughModelOverride`:
  `magpie/group/free` trong `~/.config/openchamber/settings.json`;
  settings giao diện khác lấy từ `config/openchamber-settings.json`; agent `leader` +
  6 subagent `review`,
  `reviewplan`, `coder`, `tester`, `tester2`, `tester3`; mỗi agent có mục `## Skill`,
  Leader gửi `Skill: <id> (required|optional)` trong prompt. `config/agents/leader.md`
  mở đầu bằng luật Session: mỗi `group/*` chỉ chạy **một lượt thực thi tại một thời
  điểm** — hai lượt Review, Coder, Tester… cùng lúc đều có thể lỗi tài khoản. **Mỗi
  lần gọi (mỗi turn/vòng) = session mới**: sau khi agent trả báo cáo, lượt thực thi
  kết thúc và agent về idle — không phải session bị xóa; theo chính sách pipeline,
  lần giao việc tiếp theo mở session mới, không truyền `sessionID`, không dùng lại
  session cũ. Group đang chạy thì chờ hoặc giao group khác; nếu việc mới ưu tiên hơn,
  chỉ dừng bằng công cụ hủy có thật, chờ trạng thái dừng được xác nhận rồi mở session
  mới — không mở session thứ hai và không tự đoán là đã dừng.
- Cập nhật profile: `bash scripts/setup-opencode.sh --sync --no-mcp` (backup vào
  `~/.config/opencode/agents-backups/<timestamp>/`, giữ dòng `model:` cục bộ, ghi
  atomic từng file, không đụng group/MCP). Kiểm trước/sau bằng
  `python3 scripts/check-agents.py --source config/profiles/<tên>/agents` và
  `python3 -m unittest discover -s tests -p 'test_*.py'`; không nhúng `--sync` vào `finish.sh`. Script cũng cài helper
  `scripts/plan-hash.py` vào `~/.config/opencode/scripts/`; dự án dùng GATE
  `artifact_hash` cần có helper này trong `scripts/` của project (hoặc gọi thẳng
  đường dẫn đã cài).
- Agent riêng cho từng repo: bảy profile cũng cài được vào `<repo>/.opencode/agents/`
  bằng `bash scripts/setup-project-agents.sh <repo>` (thêm `--sync` để cập nhật file
  đã có, `--dry-run` để xem trước, `--no-model-check` để giữ nguyên model). Model
  **do người dùng chọn** trong dòng `model:` của từng file; script chỉ lùi về
  `magpie/group/leader` khi máy thiếu group/model đã ghi. Không cần biết trước repo
  tên gì — chạy trong bất kỳ repo nào. Đừng commit `.opencode/agents-backups/`.
  Ba repo dùng pipeline 7 agent có profile riêng trong `config/profiles/`:
  `spx-exception-handling`, `gas-project-spx-trips`, `gas-project-spx-trips2` — cài
  bằng `--profile <tên> --sync`. Hai repo còn lại (`gas-project-spx-attendance`,
  `spx-diem-danh`) **không dùng 7 agent**: tắt bằng
  `"agents": { "<tên>": { "disabled": true } }` trong `opencode.json` của repo đó.
  Review/Reviewplan là kênh thu thập thông tin tối đa cho Leader (đọc rộng, web/MCP,
  browser read-only, Code Mode tool đọc; vẫn chỉ ghi plan/artifact, không sửa
  source). Plan lớn được Leader chia part rời cho Review (`GIAI ĐOẠN: PLAN PART`) và
  Reviewplan (`MODE: COWRITE`) cùng viết song song; Review merge + freeze
  `artifact_hash`; Reviewplan **vẫn bắt buộc** kiểm tra lại toàn bộ plan ở session
  `MODE: GATE`/`MODE: PLAN` mới (kể cả phần chính mình đã viết).
- Skill: agent **chỉ** nạp skill của repo đang làm (các thư mục trong `skills/` khai
  báo ở `opencode.json`) cộng hai skill môi trường `opencode`, `report`. **Cấm** nạp
  skill từ thư viện magpie (`magpie-skills`, `banner-design`, `brand`, `design`,
  `slides`, `ui-styling`, `find-skills`, `magpie-setup`, …) — thư viện chỉ là nguồn
  để cập nhật bản mới về repo. Hai ngoại lệ của magpie được nạp khi giao đích danh
  **và có trong catalog**: `magpie-sessions`, `magpie-quota`. Mỗi vai có danh sách
  riêng cho `Skill: tự chọn` (coder: `impeccable`, `ui-ux-pro-max`, `design-system`,
  `hallmark`, `gas-webapp-review`, `security-review`, `systematic-debugging`,
  `seatalk-bot`; review: các skill repo thực sự có + `opencode`, `report`; reviewplan:
  `codebase-explorer`, `writing-plans`, `impeccable`, `design-system`, `hallmark`,
  `gas-webapp-review`, `security-review`, `systematic-debugging`,
  `webapp-ui-ux-audit`; tester/tester2: `systematic-debugging`, `gas-webapp-review`,
  `security-review`; tester3: `webapp-ui-ux-audit`, `hallmark` + ba skill tester).
  Leader ghi `required`/`optional`: required thiếu → `BLOCKED`, optional thiếu → cảnh
  báo và làm tiếp. Id ngoài danh sách thì không nạp, ghi lý do.
- Permission agent (OpenCode V2, rule cuối thắng): Leader bản global deny
  read/glob/grep/edit/webfetch/websearch/execute; `skill` deny `*` nhưng allow đúng
  `leader-ops` (profile `spx-exception-handling`/`gas-project-spx-trips2` có
  `execute: allow`); shell allowlist chỉ đọc (git read, sha1sum,
  sha256sum, grep, jq, python3 scripts/plan-hash.py, magpie tool analyze_image, cat,
  gh run view…); `openchamber` chỉ đọc session con, MCP `magpie-sessions` cho phép,
  `magpie-web-search`/`cloudflare-docs`/`chrome-devtools` deny; và một ngoại lệ vận
  hành `cloudshell-keepalive-ssh` (giữ Cloud Shell, không đọc/ghi file; sau mỗi lần
  giao việc cho subagent thì chạy `--ensure` im lặng; xem `docs/cloudshell.md`);
  Review có shell allowlist chỉ đọc; Reviewplan/
  Coder/tester có deny-list lệnh phá huỷ; tester chỉ ghi file test ownership `testerN`;
  `tester`/`tester2` deny `chrome-devtools_*` (giữ dấu gạch ngang; underscore
  **không** khớp), `tester3` giữ browser. Đây là best-effort, **không phải sandbox** —
  shell vẫn chạy bằng quyền user host. `ask` bị OpenChamber auto-accept trên máy này,
  nên ranh giới cứng dùng `deny`, không dựa vào `ask`.
- Năm MCP đang bật trong library magpie (`magpie-sessions`, `magpie-vision`,
  `magpie-web-search`, `cloudflare-docs`, `chrome-devtools`) ghi vào gemini, agy,
  opencode; `magpie-settings` ghi **riêng opencode**; OpenChamber dùng chung config
  OpenCode nên cũng thấy. `chrome-launcher` có entry nhưng không gán agent;
  `chrome-live` là entry tay trong `opencode.jsonc`, không sync. **Danh sách là
  động**: chỉ dùng server/tool thật sự có trong phiên; thiếu server cho một cổng thì
  ghi `BLOCKED`, không bịa. Cả bảy prompt agent có mục `## MCP có sẵn` nói rõ vai nào
  dùng server nào. `chrome-devtools` chạy **Chrome thật (headful) dưới
  `xvfb-run`** trên profile `~/.cache/chrome-devtools-mcp/chrome-profile`, entry
  **direct** (rule `chrome-devtools_*` khớp); `openchamber`/`openmagpie` gọi
  `scripts/ensure-chrome-devtools.sh` để cài lại Chrome/Xvfb + ghi lại entry sau
  Cloud Shell restart. Máy không cài được Chrome thật mới lùi về
  `chrome-headless-shell` (`--headless --isolated`);
  `magpie-web-search` dùng You.com miễn phí không key (`magpie search add you`).
  `magpie-browser` **tắt** (`magpie library mcp off`): nó cần Chrome/Edge thật +
  extension Magpie Browser, thứ Cloud Shell không có; bật lại bằng
  `magpie library mcp on magpie-browser` rồi cài extension từ web UI (Library →
  Magpie Browser → Set up the extension…). MCP chỉ nạp khi mở phiên mới; chi tiết ở
  [`docs/opencode.md`](docs/opencode.md) mục MCP server.
- Supervisor bash giữ gateway + web UI sống; hai lệnh `openchamber` / `openmagpie` in
  link web **đã kèm key**.
- Đích chính xác của cấu hình: [`docs/inventory.md`](docs/inventory.md).

## Thứ tự làm

### 0. Kiểm tra môi trường

```sh
uname -s -m                 # Linux x86_64 hoặc aarch64
command -v curl git         # phải có
command -v node && node -v  # cần ≥ 20 cho OpenChamber
df -h "$HOME" | tail -1     # cần ≥ 1.5 GB trống
```

Thiếu node trên Cloud Shell: nó có nvm ở `/usr/local/nvm`; `scripts/install-openchamber.sh`
tự tìm. Đừng cài node bằng sudo nếu không cần.

### 1. Cài (không cần con người)

Cách nhanh — một lệnh, tự clone repo nếu chưa có:

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/Duc-Nguyen-739/magpie-cloudshell/master/install.sh)
```

Hoặc đang đứng trong repo:

```sh
bash install.sh        # = clone/pull + bootstrap.sh
bash bootstrap.sh      # nếu repo đã có sẵn
```

Muốn magpie build từ **repo chính chủ** (<https://github.com/yetone/magpie>) thay vì bản
dựng sẵn — người dùng yêu cầu, hoặc cần bản mới nhất từ source:

```sh
bash bootstrap.sh --from-source     # clone + make cli + install vào ~/.local/bin
# tương đương:
#   git clone https://github.com/yetone/magpie.git ~/.local/src/magpie
#   cd ~/.local/src/magpie && make cli && install -m755 magpie ~/.local/bin/magpie
#   cd - && bash bootstrap.sh        # bootstrap thấy magpie rồi thì bỏ qua bước cài
```

Nếu người dùng chỉ muốn gateway (không OpenCode/OpenChamber): `bash bootstrap.sh --minimal`.

Jev 1.13 được cài trong bước 5 (cùng OpenCode): plugin `jev-builtin`, skill `jev-judge`,
section Jev trong `~/.config/opencode/AGENTS.md`, design doc. `bootstrap.sh` tự chạy
`scripts/test-jev.sh` (mock). Nếu AGENTS.md đã có từ trước, script append
section Jev (có backup); muốn đồng bộ cả file: `bash scripts/setup-opencode.sh --sync`.
Sau khi cài, restart OpenChamber/OpenCode để plugin nạp. Kiểm tra Jev:

```sh
test -f ~/.config/opencode/plugins/jev-builtin.js
test -f ~/.config/opencode/skills/jev-judge/SKILL.md
bash scripts/test-jev.sh
```

Kiểm tra chung:

```sh
magpie --version                  # có số phiên bản
magpie healthcheck && echo ok     # exit 0
magpie plugin list                # 14 entry nền tảng, "on"
command -v openchamber openmagpie magpie-headless-start
```

`bootstrap.sh` chạy lại được nhiều lần; bước nào có rồi thì bỏ qua.

### 2. Nhờ con người đăng nhập (bạn không làm được)

Nói rõ, bằng ngôn ngữ của họ, rồi chờ:

> Cần đăng nhập provider — đây là phần duy nhất phải làm tay. **Trên Cloud Shell, làm
> qua web UI của magpie, không phải qua CLI** (trình duyệt của bạn không ở cùng máy):
>
> - `openmagpie` → mở link (đã kèm key) → Settings → Providers → Add provider →
>   **AutoClaw (Zhipu)** → Sign in → chọn Google/z.ai.
> - Trang đăng nhập chạy trên `127.0.0.1:<cổng>` của Cloud Shell. Lấy link mở được từ
>   laptop bằng `bash scripts/autoclaw-link.sh --watch` rồi mở link đó.
> - Làm slider Aliyun và uỷ quyền. Trình duyệt sẽ dừng ở
>   `http://localhost:<cổng>/auth/callback-…`; trang đó không load được — **copy nguyên
>   địa chỉ, dán vào ô `Callback URL`** trong hộp đăng nhập của magpie, Enter.
> - Tương tự cho WorkBuddy AI và Qoder (cũng trong web UI).
> - **Agnes** không có callback URL (token nằm trong `localStorage`, không vào URL) và
>   plugin cần Chrome trên chính máy này — dùng `bash scripts/agnes-link.sh`, mở link,
>   đăng nhập rồi dán API key `cpk-…`; trang tự lưu và kiểm tra, không phải gửi gì vào chat.
> - Hoặc dán API key OpenCode Zen / Kilo: `bash scripts/login.sh keys`.
> - Muốn dùng CLI thật thì cần SSH tunnel trước — `docs/autoclaw-login.md` Cách B.
>
> Xong thì báo tôi.

`login.sh` tự chạy `finish.sh` sau mỗi lần đăng nhập thành công, nên không cần bước nào thêm.
Thêm `--no-finish` nếu muốn tách ra. Trên máy headless, `login.sh autoclaw` chỉ in hướng dẫn
rồi thoát (không treo chờ callback); thêm `--cli` nếu bạn đã mở tunnel.

Không hỏi mật khẩu. Không ghi key vào file trong repo. Key người dùng đưa thì chỉ dùng
trên dòng lệnh: `magpie provider add opencode-zen <key>`. Đường API key này hiện **bị chặn
ở upstream** cho mọi model free (429, không có cửa sổ reset) — chỉ dùng lại khi Zen mở lại
free tier cho key; xem [`docs/zen-free.md`](docs/zen-free.md).

### 3. Xem cái gì đã về

```sh
magpie providers        # từng provider: đã đăng nhập / key, số model
magpie accounts         # subscription + quota còn lại
magpie models | head -40
```

Provider còn "not signed in" thì bỏ qua — group chỉ dựng từ model thật sự có.

### 4. Group + agent (đã tự chạy — chỉ kiểm tra)

`login.sh` đã gọi `finish.sh` (= `setup-settings.sh` + `setup-model-settings.sh` +
`setup-groups.sh` + `setup-agents.sh` + `setup-openchamber.sh` + `doctor.sh`) sau mỗi
lần đăng nhập. Nếu người
dùng đăng nhập qua **web UI** (cách dùng trên Cloud Shell), `openmagpie` /
`openchamber` tự gọi `magpie-finish` một lần khi thấy có model mà chưa có
`group/leader`. Chạy tay khi cần:

```sh
magpie-finish          # bản cài
bash scripts/finish.sh # từ repo
```

Kiểm tra:

```sh
magpie groups           # 9 group mẫu + group/free (người dùng tạo)
magpie group main       # ladder hiện tại; model do người dùng chọn
magpie group leader     # ladder hiện tại; OpenCode + OpenChamber dùng
magpie group review     # classifier jev, levels high/max
magpie group reviewplan # classifier jev, levels high/max
magpie group free       # tác vụ phụ (title/tóm tắt/docs): order, levels none
magpie group compress   # nén hội thoại: order, levels low
magpie opencode         # model: magpie/group/leader · small magpie/group/free
magpie openchamber      # model: magpie/group/leader · small group/free · variant max
```

`setup-groups.sh` chỉ đưa vào group model đang có, nên cấu hình một phần vẫn chạy.
`finish.sh` **không** reset ladder đã có; muốn thêm model sau khi đăng nhập provider:
`magpie group set <id> models+=<provider/model>`. Giá/context/output của model mới do
`setup-model-settings.sh` áp lại khi chạy `finish.sh`.

### 5. Bàn giao

```sh
openchamber
```

in 2 link đã kèm key. Nói cho người dùng:

- `openchamber` → magpie + OpenChamber (UI code), in cả hai link.
- `openmagpie` → chỉ magpie.
- `magpie-headless-status` → link + key nếu lạc mất.
- Agent đang chạy phải mở phiên mới mới nhận model mới.

### 6. (Tuỳ chọn) kiểm tra sâu

```sh
bash scripts/doctor.sh          # bảng ✓/!/✗ toàn bộ
magpie quota                    # credit từng tài khoản
magpie provider test autoclaw zai_auto
```

## Quy tắc

- Không chạy `magpie` bằng `sudo`.
- Không sửa tay file trong `~/.config/magpie` (provider, group, library…): dùng lệnh
  `magpie` — nó khoá file và ghi lại cấu hình agent cho khớp.
- Không đăng nhập/huỷ đăng nhập thay người dùng, không đổi tài khoản của họ.
- `magpie group add <tên đã dùng>` **thay** group đó. `setup-groups.sh` chỉ thay khi có
  `--force`; chỉ dùng `--force` khi người dùng muốn reset group.
- Không chạy `magpie daemon install` (không có user bus) và không dùng `magpie web` trực
  tiếp cho link bookmark (key đổi mỗi lần) — dùng `openmagpie`/`openchamber`.
- Không commit `~/.config/magpie/plugin-auth.json`, `web-key`, hay bất kỳ key nào.

## Lỗi thường gặp và cách sửa

| Triệu chứng | Nguyên nhân | Sửa |
|---|---|---|
| `magpie: command not found` | `~/.local/bin` không có trên PATH | `export PATH="$HOME/.local/bin:$PATH"`, mở shell mới, hoặc chạy lại `bootstrap.sh` |
| `systemctl --user … No medium found` | Cloud Shell không có user bus | đúng như dự kiến: repo dùng supervisor, không systemd |
| `plugin add` treo/lỗi | bun chưa tải xong | `magpie plugin update`, `magpie plugin list`; kiểm tra dung lượng (~200 MB) |
| `magpie plugin login autoclaw` in URL `127.0.0.1` mà không mở được | trình duyệt không ở cùng máy | forward cổng, `docs/autoclaw-login.md` cách A |
| `本地端口 … 均被占用` | AutoClaw desktop/TokenServer giữ cổng | tắt app đó |
| AutoClaw `406 Not Acceptable` | shape request | plugin tự vá; `magpie plugin update` |
| AutoClaw bị "kicked" | cùng tài khoản đăng nhập ở desktop | chỉ dùng một nơi |
| AutoClaw hỏng sau khi update plugin | bản mới lỗi | quay về `@magpie-community/opencode-autoclaw-auth@0.2.9` — mục dưới |
| Web hỏi key | mở link không có `?k=` | dùng link đã in, hoặc `magpie-headless-status` |
| Gateway chết theo terminal | chạy foreground | `magpie-headless-start` (setsid + supervisor) |
| Cloud Shell restart, không có gì chạy | thiếu hook `.bashrc` | `bash bootstrap.sh` thêm lại |
| `openchamber` không in link | PATH: binary npm che wrapper | `command -v openchamber` phải là `~/.local/bin/openchamber` |
| Model list rỗng trong OpenCode | gateway chưa chạy | `openmagpie` rồi `magpie healthcheck` |
| `free-pi` báo **426** `your free-pi-cli is below the required minimum`, "9 of 9 models didn't answer" | plugin npm ghim `x-client-version`; server đã nâng `min` | `node scripts/patch-free-pi.mjs` rồi `kill $(pgrep -f "magpie serve --web=0.0.0.0:3430")` — `docs/providers.md` |
| `free-pi` báo **403** "Ads aren't showing for this account…" | plugin không báo banner impression; `magpie-freepi-hybrid` có, `magpie-free-pi` không | `node scripts/patch-free-pi-ads.mjs` rồi `magpie provider test free-pi` — `docs/providers.md` |
| `freepi` và `free-pi` lẫn tài khoản / "one request at a time" dù đang rảnh | pool `~/.free-pi/agent/accounts.json` có nhiều entry cùng `user_id` (đăng nhập lặp), bộ đếm slot tưởng có nhiều tài khoản | `node scripts/setup-freepi-pair.mjs` — giữ entry mới nhất mỗi `user_id`, backup `.bak-…` |
| OpenChamber báo **502** hoặc Xingchi **503** `Service temporarily unavailable` | model đó (`gpt-6-astra`) mất channel ở pool upstream; stream thì keepalive 34 s rồi mới lỗi | dùng `xingchi/gpt-6.1-sol:high`; chi tiết trong [`docs/providers.md`](docs/providers.md) |
| `the routing group Main is switched off … not served` | group bị tắt (`disabled` trong `providers.json`) | `magpie group on main`, hoặc trỏ agent sang group đang bật |
| AiHubMix/`aihubmix` trả "Sorry, to prevent abuse of free resources…" | tài khoản chưa nạp tiền; cả 36 model `-free` trả cùng câu này | nạp tiền hoặc `magpie provider off aihubmix` — `magpie provider test` vẫn tick xanh vì chỉ kiểm HTTP 200 |
| Subagent `coder` lỗi model | thiếu `group/coder` hoặc model chưa expose | `setup-opencode.sh` đã lùi về `group/leader`; hoặc sửa dòng `model:` |
| Model WorkBuddy tự tắt sau khi chạy script | `magpie provider models <id> a b` **thay** danh sách, không phải thêm | bật lại bằng `magpie provider models workbuddy-ai +<model>`; `setup-settings.sh` đã bỏ đoạn thay thế |

## Plugin AutoClaw — bản đang chạy (2026-11-25: 0.2.9)

Máy tham chiếu đang chạy **`@magpie-community/opencode-autoclaw-auth@0.2.9`**
(magpie `0.1.6293`). Bản **0.2.11** đã kiểm tra `magpie provider test autoclaw zai_auto`
→ `✓ chat 1180 ms` ngày 2026-11-22 (magpie `0.1.4625`); dùng 0.2.11 khi muốn nâng,
và quay về 0.2.9 nếu bản mới trả 401/`invalid_request_error`/
`exports no OpenCode plugin function`.

Kết quả test 0.2.9 lúc **2026-10-29 02:54 UTC** (tài khoản đang hoạt động:
`Đức Nguyễn Văn (9m00x9)`), `magpie provider test autoclaw <model>`:

| Model | Kết quả |
|---|---|
| `zai_auto` | ✓ chat 694 ms |
| `zai_auto-fast` | ✓ chat 706 ms |
| `zai_glm-5.3-flash` | ✓ chat 685 ms |
| `zaicoding_glm-5.3` | ✗ 429 — `GLM-5.3 free quota used up. Subscribe to a membership` |

`zaicoding_glm-5.3` hỏng **không phải do plugin**: đó là quota miễn phí của gói
coding đã hết ở tài khoản này, upstream trả 429. Group vẫn chạy vì rơi xuống model
kế tiếp. Gọi qua gateway cùng lúc đó: `group/leader` → trả lời, `group/main` →
`deepseek-v4.1-flash`, `group/coder` → `deepseek-v4.1-flash`, cả ba đều `ok`.

Khi thử bản plugin mới, chạy lại đúng bốn dòng `provider test` trên để so: 0.2.9
cho 3 ✓ và một 429 quota; bản mới phải tương đương hoặc tốt hơn, còn nếu ra 401,
`invalid_request_error` hay `exports no OpenCode plugin function` thì đó là bản
hỏng — hạ về 0.2.9.

Kiểm tra đang chạy bản nào:

```sh
magpie plugin list | head -3            # @magpie-community/opencode-autoclaw-auth@0.2.9  on
magpie plugin list --json | grep autoclaw
magpie provider test autoclaw zai_auto  # ✓ chat  (gọi thật, tốn 1 request nhỏ)
```

Lên bản mới (khi muốn thử):

```sh
magpie plugin update
# hoặc ghim một số cụ thể:
magpie plugin add @magpie-community/opencode-autoclaw-auth@<số>
```

Quay về 0.2.9 khi bản mới lỗi:

```sh
magpie plugin add @magpie-community/opencode-autoclaw-auth@0.2.9
magpie-headless-stop && magpie-headless-start    # plugin chỉ nạp lại khi gateway khởi động
magpie plugin list | head -3                     # phải thấy @0.2.9  on
magpie provider test autoclaw zai_auto           # phải có ✓ chat
```

Đăng nhập **không** mất khi nâng/hạ cấp: token nằm ở
`~/.config/magpie/plugin-auth.json`, tách khỏi mã plugin. Nếu sau khi hạ bản mà
provider báo chưa đăng nhập thì đăng nhập lại bằng
`bash scripts/autoclaw-link.sh --relay` (xem `docs/autoclaw-login.md`, Cách A2).

Đừng dùng file `.tgz` trong `~/.config/magpie/plugins/dist/` để cài lại: bản
`…-0.2.9.tgz` ở đó **không** export hàm plugin, `magpie plugin add <file>.tgz`
báo `exports no OpenCode plugin function` và còn để lại một entry hỏng trong
`plugins.json` (dọn bằng `magpie plugin rm <đường-dẫn>.tgz`). Chỉ cài theo spec
`@magpie-community/opencode-autoclaw-auth@<số>` như trên.

## Cái gì vẫn thuộc về con người

- Tài khoản provider (đăng nhập, quota, điểm danh hằng ngày).
- API key OpenCode Zen / Kilo.
- Quyết định dùng plugin cộng đồng — không chính thức, có thể hỏng hoặc bị ban tài khoản.
  Nói một lần, thẳng, rồi thôi.
- Dữ liệu của họ: repo này không chứa gì bí mật.
