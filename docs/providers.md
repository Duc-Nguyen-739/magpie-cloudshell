# Provider — từng cái một

magpie gom mọi provider về một gateway `127.0.0.1:3425`. Agent chỉ thấy một provider
tên `magpie`; provider thật nằm sau gateway. Vì vậy thêm/bớt provider **không cần
sửa cấu hình agent** — magpie tự ghi lại danh sách model.

## Bảng tổng hợp

| id | Tên | Xác thực | Cần gì từ bạn | Kiểm tra |
|---|---|---|---|---|
| `autoclaw` | AutoClaw (Zhipu) | OAuth Google/z.ai (plugin) | tài khoản Google hoặc z.ai | `magpie accounts` |
| `workbuddy-ai` | WorkBuddy AI | OAuth web (plugin) | tài khoản WorkBuddy | `magpie accounts` |
| `agy-cli` | agy-cli | OAuth Google (plugin) | tài khoản Google (Antigravity) | **không cài**; thêm bằng `magpie plugin add @magpie-community/opencode-agy-cli-auth` |
| `freepi` | FreePi | OAuth (plugin) | tài khoản FreePi | `magpie provider test freepi deepseek-v4.1-flash` |
| `freepi2` | FreePi2 | OAuth (plugin riêng, repo private) | tài khoản FreePi thứ hai | `magpie provider test freepi2 deepseek-v4.1-flash` |
| `freepi3` | FreePi3 | OAuth (plugin riêng, repo private) | tài khoản FreePi thứ ba | `magpie provider test freepi3 deepseek-v4.1-flash` |
| `freepi4` | FreePi4 | OAuth (plugin riêng, repo private) | tài khoản FreePi thứ tư | `magpie provider test freepi4 deepseek-v4.1-flash` |
| `freepi5` | FreePi5 | OAuth (plugin riêng, repo private) | tài khoản FreePi thứ năm | `magpie provider test freepi5 deepseek-v4.1-flash` |
| `freepi6` | FreePi6 | OAuth (plugin riêng, repo private) | tài khoản FreePi thứ sáu | `magpie provider test freepi6 deepseek-v4.1-flash` |
| `freepi7` | FreePi7 | OAuth (plugin riêng, repo private) | tài khoản FreePi thứ bảy | `magpie provider test freepi7 deepseek-v4.1-flash` |
| `cline` | Cline | OAuth (plugin) | tài khoản Cline | **tắt** (plugin đã cài, hiện không dùng) |
| `kiro` | Kiro | OAuth Google (plugin) | tài khoản Kiro | **bật** (plugin đã cài) |
| `agnes` | Agnes | plugin + API key `cpk-…` | key từ `platform.agnes-ai.com` | **tắt** (`magpie provider on agnes`) |
| `kilo` | Kilo Gateway | API key `eyJ…` | key từ kilo.ai | `magpie provider test kilo` |
| `openrouter` | OpenRouter | API key `sk-or-…` | key từ openrouter.ai | `magpie provider test openrouter` |
| `groq` | Groq | API key `gsk_…` | key từ console.groq.com | `magpie provider test groq openai/gpt-oss-20b` |
| `nvidia` | NVIDIA NIM | API key `nvapi-…` | key từ build.nvidia.com | `magpie provider test nvidia nvidia/nemotron-3.5-super-vl-120b-a12b` |
| `xingchi` | Xingchi custom | API key + `baseAPI` riêng | key + endpoint `api.xingchiapi.com` | `bash scripts/setup-xingchi-provider.sh` rồi `bash scripts/login.sh xingchi`; test: `magpie provider test xingchi gpt-6.3-astra` |
| `omni` | Omni custom | API key + `baseAPI` riêng | key + endpoint `sub.omniai.cc/v1` | `bash scripts/setup-omni-provider.sh` rồi `bash scripts/login.sh omni`; test: `magpie provider test omni gpt-6.3-astra` |
| `keyruo` | KeyRuo custom | API key + `baseAPI` riêng | key + endpoint `api.keyruo.com/v1` | `bash scripts/setup-keyruo-provider.sh` rồi `bash scripts/login.sh keyruo`; test: `magpie provider test keyruo gpt-6.3-astra` |
| `aihubmix` | AiHubMix | API key `sk-e…` | key + **đã nạp tiền** | **tắt**; nếu bật, 36 model `-free` trả câu từ chối khi chưa nạp — xem dưới |
| `opencode-zen` | OpenCode Zen | API key `oc_…` | key từ opencode.ai | đang **bật**, chỉ expose `jev-1.13-free` (classifier) |
| `qoder` | Qoder | OAuth web (plugin) | tài khoản Qoder | record còn, **không hiện** (thiếu plugin) |
| `antigravity` | Antigravity | OAuth (plugin) | tài khoản Google | record còn, **không hiện** (thiếu plugin) |
| `copilot` | Copilot | OAuth GitHub | tài khoản GitHub Copilot | **tắt** |
| `opencode-zen-free` | OpenCode Zen Free | plugin (key công khai) | không | **bật** — free tier hoạt động lại 2026-11-25 |
| `sybil` | Sybil | API key (plugin `providers/sybil`) | key từ sybil.com/keys | `magpie provider test sybil deepseek-ai/DeepSeek-V4.1-Flash-1214` — xem [`sybil-provider.md`](sybil-provider.md) |

### `aihubmix` (AiHubMix) — bẫy "xanh giả"

`magpie provider test aihubmix <model>` báo `✓ chat` chỉ vì gateway thấy **HTTP 200 + có
text**; AiHubMix trả 200 kèm câu *"Sorry, to prevent abuse of free resources, accounts
that have not been recharged can only try 10 times…"* và `completion_tokens: 0`. Cả 36
model `-free` đều như vậy khi tài khoản chưa nạp tiền lần nào. Muốn kiểm thật thì đọc
`choices[0].message.content`, đừng tin mã trạng thái. Đừng đưa provider này vào group nào.

### `xingchi` (Xingchi custom) — pool model và `reasoning_effort`

Cài trên máy mới: `scripts/plugins.sh` (bootstrap gọi) tự chạy
`scripts/setup-xingchi-provider.sh` để tạo custom provider `xingchi` với key tạm
`PASTE_YOUR_XINGCHI_API_KEY` (API key không nằm trong repo). Dán key thật bằng
`bash scripts/login.sh xingchi` (rồi script tự chạy `finish.sh`) hoặc web UI
`openmagpie → Settings → Providers → Xingchi`. `scripts/setup-model-settings.sh` đặt
đầy đủ: Responses endpoint, `stream=only`, bộ header preset **Codex CLI**
(`User-Agent: codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455`,
`originator: codex_cli_rs`, `version: 0.167.0` — giống Omni/KeyRuo), giá
`8/40` (cache `0.4/10`, tier 272K `16/60`), context `922K`, output `128K`, vision on,
reasoning `high,xhigh,max`.

Endpoint `https://api.xingchiapi.com`, bán lại qua các "group" tài khoản: mỗi model do
một nhóm account riêng phục vụ. Khi nhóm đó không còn channel sống, upstream trả **503
`Service temporarily unavailable`** gần như tức thì (0,4–0,6 s) — khác với quá tải thật
(sẽ treo lâu rồi mới lỗi). Nếu client gửi `stream: true`, magpie giữ kết nối, upstream
nhả `: keepalive` khoảng 34 s rồi mới gửi event lỗi, nên client thường hiện thành **502**
dù HTTP header đã là 200.

- `gpt-6.3-astra` (2026-12-26): relay đã tắt `/v1/chat/completions` (400
  `chat_completions_disabled`), chỉ nhận `/v1/responses`; request non-stream trả 400
  `Upstream request failed` nên phải đặt `stream=only`; cổng client trả 403
  `client_not_allowed` nếu User-Agent không phải client lập trình chính thức — preset
  Codex CLI (`codex_cli_rs/0.167.0` + `originator` + `version`) qua được cổng này
  (kiểm 2027-01-01: `magpie provider test xingchi gpt-6.1-sol` ✓ ~2,4 s; trước đó repo
  ghim `header.User-Agent=opencode/2.3.0` cũng ✓ ~2 s). Đo thực tế:
  prompt 20K/60K token xử lý ~5,3 s; 50 request đồng thời đều 200 (không 429/503);
  stream dài ~74–88 tok/s (tổng thể ~56–61 tok/s) ở `high`/`ultra`/`max`; `max` là mức
  cao nhất OpenCode chọn được (`ultra`/`persistent` là level riêng của Codex, magpie
  không đưa vào OpenCode). Cấu hình: `magpie provider set xingchi
  responses=https://api.xingchiapi.com stream=only header.User-Agent="$CODEX_UA"
  header.originator=codex_cli_rs header.version=0.167.0`
  và `magpie model api xingchi/gpt-6.3-astra responses`.
- **429/502 và treo session — cập nhật theo chính sách chống ban của Xingchi
  (2027-01-02):** relay có lúc trả 429 `Upstream rate limit exceeded` hoặc 502/503
  khi pool quá tải. Cấu hình cũ `routing=rotate` + `limit-rest=quota` (xoay nhiều key
  và không nghỉ key khi 429) đã bị thay vì:
  1. Xingchi phát cảnh báo tự động ban với **xoay vòng nhiều key** (multi-key rotation),
     bóc định danh phiên và chuyển đổi giao thức chéo.
  2. Khi 429 mà không rest key, request sau vài giây lại gọi thẳng vào key đang nghẽn.
  Hiện `scripts/setup-xingchi-provider.sh` đặt `provider set xingchi routing=order`
  (không xoay key), `limit-rest xingchi both` + `limit-rest-cap xingchi 5m` (429 được
  nghỉ tối đa 5 phút), `retry-in-place xingchi no`, `retries xingchi count=0`, và
  `group set review/reviewplan levels=low,high,xhigh,max classifier=opencode-zen/jev-1.13-free
  effort=auto` giữ nguyên cho Jev chọn mức. Khi Xingchi nghỉ hoặc lỗi, group fallback
  sang thành viên kế tiếp (ví dụ KeyRuo/WorkBuddy) thay vì gọi dồn vào key Xingchi.
  Ba group vai `review`/`reviewplan`/`coder` sau khi wire còn dùng provider Xingchi
  riêng với `stays=session`.
- `gpt-6-astra` hỏng theo kiểu này từ 2026-11-17 (4/4 lần 503, balance vẫn còn) → đã bỏ
  khỏi `group/leader`. Muốn thử lại: `magpie provider test xingchi gpt-6-astra`.
- `gpt-6.1-sol` sống, nhưng upstream nhồi sẵn ~4.200 `prompt_tokens` system prompt vào
  mọi request, và mặc định (không gửi `reasoning_effort`) chậm ~4,6 s cho một câu hai
  chữ. Ghim level trong tên model — `xingchi/gpt-6.1-sol:high` — thì magpie gửi
  `reasoning_effort`, đo được **~2,0 s**; `:low` ~1,8 s. Vẫn có lúc queue lên 48 s, đó
  là phương sai phía họ, không sửa được từ phía mình.
- Cổng client: request có User-Agent lạ (ví dụ `curl/8`) bị chặn bằng **403
  `client_not_allowed`** kèm danh sách client được phép (Codex, Claude Code, OpenCode…).
  Muốn test bằng `curl` thì đặt `-H "User-Agent: codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455"`
  (hoặc `opencode/2.3.0`).
- Tách key Xingchi theo vai (không xoay key, tránh dính cảnh báo multi-key rotation
  của Xingchi): ba provider riêng `reviewer` (Reviewer), `reviewer-plan`
  (Reviewer Plan), `coder` (Coder), mỗi provider đúng 1 API key
  thật khác nhau do ngường dùng dán qua `bash scripts/login.sh <provider-id>` (`login.sh`
  cũng nhận alias id cũ `xingchi-reviewer…`). Cài bằng
  `bash scripts/setup-xingchi-role-providers.sh` (tự migrate id cũ sang id mới nếu còn;
  `--wire-groups` để nối ladder 1 lần)
  — xem [`docs/xingchi-role-providers.md`](xingchi-role-providers.md). Middleware
  `xingchi-cache-key` tách `prompt_cache_key` theo subagent cho cả 4 provider ID
  (`docs/xingchi-cache-key.md`).
- Trần lượt model của Xingchi/KeyRuo: Turn Guard (百轮守护) **đã gỡ khỏi máy và bộ cài**
  theo yêu cầu của chủ máy, repo không cài lại. Upstream chặn ở **105 lượt model**
  (`HTTP 400 session_turn_limit_exceeded`, thông báo của XingChi bảo client khác
  tạo hội thoại mới thay vì `/compact`); cách xử lý chuẩn là mở session mới với
  handoff rút gọn (xem skill `leader-ops`), không retry vào phiên đã chạm trần.

### `omni` (Omni custom) — relay Sub2API `sub.omniai.cc/v1`

Provider custom thêm bởi `scripts/setup-omni-provider.sh` (key tạm
`PASTE_YOUR_OMNI_API_KEY`, không nằm trong repo); dán key thật bằng
`bash scripts/login.sh omni` hoặc web UI `openmagpie → Settings → Providers → Omni`.
Giống KeyRuo, Omni là relay kiểu Codex CLI: `scripts/setup-model-settings.sh` đặt
Responses-only `https://sub.omniai.cc/v1` (bỏ `chat`), `stream=on`, header Codex CLI
`User-Agent: codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455`,
`originator: codex_cli_rs`, `version: 0.167.0`, model `omni/gpt-6.3-astra`
(Responses API, context 1050000 · output 128000 · vision on · efforts
`low,medium,high,xhigh,max`). Relay tắt `/v1/chat/completions` (400
`chat_completions_disabled`) nên phải dùng `/v1/responses`;
`magpie provider test omni gpt-6.3-astra` kiểm qua Responses.
`/v1/models` của tài khoản hiện trả `gpt-6.3-astra` (các model khác trong hướng dẫn
OpenCode cũ như `gpt-6`, `gpt-6-astra`… trả 404 `model_not_found` với group này).
`scripts/setup-omni-provider.sh` cũng đặt `routing=rotate`, `limit-rest=quota`,
`limit-rest-cap=5m`, `retry-in-place=no`, `retries count=0` để 429 của relay không
làm treo session.

### `keyruo` (KeyRuo custom) — relay Codex `api.keyruo.com/v1`

Provider custom thêm bởi `scripts/setup-keyruo-provider.sh` (key tạm
`PASTE_YOUR_KEYRUO_API_KEY`, không nằm trong repo); dán key thật bằng
`bash scripts/login.sh keyruo` hoặc web UI `openmagpie → Settings → Providers → KeyRuo`.
Chỉ Responses API `https://api.keyruo.com/v1`, header Codex CLI
`User-Agent: codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64) Apple_Terminal/455`,
`originator: codex_cli_rs`, `version: 0.167.0`, model `keyruo/gpt-6.3-astra`
(Responses API; context 922K · output 128K · vision on · reasoning
`low,medium,high,xhigh,max,ultra,persistent`; giá vendor/models.dev `8/40`, cache
`0.4/10`, tier 272K `16/60`). `magpie provider test keyruo gpt-6.3-astra` kiểm qua
Responses.

## Provider dùng OAuth (bấm trình duyệt)

Cả ba đều là plugin cộng đồng, cài bằng `magpie plugin add …` rồi `magpie plugin login …`.
Trên Cloud Shell phải chuyển tiếp cổng (xem `docs/autoclaw-login.md` mục 3).

### AutoClaw (Zhipu) — `autoclaw`

```sh
magpie plugin add @magpie-community/opencode-autoclaw-auth@0.2.9
magpie plugin login autoclaw          # 1 = Google, 2 = z.ai
magpie provider test autoclaw zai_auto
```

Máy này đang chạy **0.2.9**. Bản **0.2.11** đã test `zai_auto` ✓ ngày 2026-11-22;
dùng 0.2.11 khi muốn nâng, và hạ về **0.2.9** nếu bản mới lỗi — xem cuối `AGENTS.md`.

Chi tiết đầy đủ: [`autoclaw-login.md`](autoclaw-login.md).

### WorkBuddy AI — `workbuddy-ai`

```sh
magpie plugin add @magpie-community/opencode-workbuddy-auth
magpie plugin login workbuddy-ai
```

Plugin này đăng ký hai build:

| id | Build | API |
|---|---|---|
| `workbuddy-ai` | WorkBuddy AI (quốc tế) | `https://www.workbuddy.ai/v2` |
| `workbuddy` | WorkBuddy (Trung Quốc, plan CodeBuddy) | `https://copilot.tencent.com/v2` |

Ba cách đăng nhập (plugin hỏi khi chạy `login`):

1. **Account (browser)** — mở trang đăng nhập Tencent, plugin hỏi token mỗi giây tới 5 phút. Không copy gì.
2. **Desktop's sign-in** — đọc tài khoản app WorkBuddy desktop đang dùng (WorkBuddy ≥ 5.6 mã hoá file này nên cách này hỏng; dùng cách 1).
3. **API key** — key tạo ở trang keys của build tương ứng.

Nhiều tài khoản: chạy `magpie plugin login workbuddy-ai` lần nữa. Điểm danh hằng ngày
của WorkBuddy: `magpie accounts checkin` (hoặc bật trong Settings → Usage → Plugins).

### Qoder — `qoder`

```sh
magpie plugin add @magpie-community/opencode-qoder-auth
magpie plugin login qoder
```

Cùng plugin còn đăng ký `qoder-cn`, `qwenwork`, `qwenwork-enterprise` — chỉ cần nếu
bạn có tài khoản tương ứng.

Máy tham chiếu **không cài plugin này**: provider `qoder` đang tắt và không nằm trong
group nào. Cài lại đúng ba dòng trên khi muốn dùng.

### ZCode — `zcode` (tuỳ chọn)

```sh
magpie plugin add @magpie-community/opencode-zcode-auth
magpie plugin login zcode
```

Máy tham chiếu **không cài**; `zcode` không phải provider đang bật và không nằm trong
group nào.

### Agnes — `agnes`

```sh
magpie plugin add @magpie-community/opencode-agnes-auth
bash scripts/agnes-link.sh                 # mở link, đăng nhập, dán API key
magpie provider test agnes agnes-3.0-flash
```

Trên máy có màn hình, `magpie plugin login agnes` tự mở Chrome và đọc token. Trên máy
headless thì không: plugin cần Chrome **trên chính máy chạy magpie**, mà Agnes **không có
OAuth callback** về localhost — token nằm trong `localStorage`, không bao giờ vào URL, nên
không có gì để copy rồi gửi lại như Kiro/AutoClaw.

Vì vậy `agnes-link.sh` dựng một trang local (link `https://<cổng>-<WEB_HOST>/?k=…`): bạn
đăng nhập Agnes bằng trình duyệt của mình, copy API key, dán vào trang. Trang tự chạy
`magpie plugin login agnes "Agnes API key"`, kiểm tra key với `apihub.agnes-ai.com`, rồi
báo xong. Key không đi qua chat và không ghi log.

| Loại key | Dạng | Hạn mức hiện trên `magpie accounts` |
|---|---|---|
| Token/Agent Plan | `cpk-…` | 5 giờ + tuần (request) hoặc credit tháng |
| Personal / Enterprise | `apk-…` | số dư USD |

Console token (`localStorage.getItem("token")` ở `platform.agnes-ai.com`) là tuỳ chọn, chỉ
để đọc hạn mức; không có nó vẫn gọi model bình thường.

### Cụm FreePi — `freepi`, `freepi2`, `freepi3`, `freepi4`, `freepi5`, `freepi6`, `freepi7`

Bảy plugin, cùng một upstream `api.freepi.ai`, **bảy tài khoản khác nhau** — không phải
bản sao của nhau:

| Plugin | Provider id | Tài khoản trên máy này | Model expose |
|---|---|---|---|
| `magpie-freepi-hybrid` | `freepi` | `Duc-Nguyen-739` (Free) | 1 / 32 — `deepseek-v4.1-flash` |
| `magpie-freepi2-auth` (nền hybrid) | `freepi2` | `huenguyen-code` | 1 / 32 — `deepseek-v4.1-flash` |
| `magpie-freepi3-auth` (nền hybrid) | `freepi3` | `hoangphat-coder` | 1 / 32 — `deepseek-v4.1-flash` |
| `magpie-freepi4-auth` (nền hybrid) | `freepi4` | `phucth2002-spec` | 1 / 32 — `deepseek-v4.1-flash` |
| `magpie-freepi5-auth` (nền hybrid) | `freepi5` | `ngocson-coder` | 1 / 32 — `deepseek-v4.1-flash` |
| `magpie-freepi6-auth` (nền hybrid) | `freepi6` | `dangtrung-coder` | 1 / 32 — `deepseek-v4.1-flash` |
| `magpie-freepi7-auth` (nền hybrid) | `freepi7` | `thuylinh-coder` | 1 / 32 — `deepseek-v4.1-flash` |

Mỗi tài khoản có budget riêng (15.000 credits/ngày; riêng FreePi2/FreePi3/FreePi5/
FreePi6/FreePi7 là 6.000 trên tài khoản này) và **một slot đồng thời riêng**. Magpie
đã đặt `account-concurrency 1` + queue cho **cả bảy**, nên request thứ hai trên cùng
provider **xếp hàng** chứ không nhận 429; request chỉ bị 429 nếu queue đầy hoặc retry
đã hết. Bảy tài khoản = bảy slot + bảy budget, không phải "đổi tài khoản" và không bị
server chặn.

Cấu hình đang áp cho cả bảy (đổi `<id>` và `<handle>` theo bảng trên):

```sh
magpie provider account-concurrency <id> <handle> 1
magpie provider queue <id> 32 0
magpie provider rpm <id> off
```

`scripts/setup-model-settings.sh` tự làm bốn việc này cho mọi provider FreePi đang
đăng nhập, cộng expose `deepseek-v4.1-flash` + alias `deepseek-v4.1-flash-1214`
(FreePi2…7; `freepi` chính thêm alias theo kiểu `+model`) và đặt
`magpie model spec` cho cả hai id: `--context 1048576 --output 943718 --vision on
--reasoning low,high,max` (FreePi công bố cho bản 1214), kèm giá `0,0,0,0` vì
FreePi là Free Unlimited.

Từ 2026-12-16 cả bảy provider dùng nền `magpie-freepi-hybrid`: `freepi` là plugin
công khai `github:van90bg/magpie-freepi-hybrid`; FreePi2…FreePi7 là sáu plugin private
cùng nền, giữ tên, icon riêng và kho trạng thái riêng. FreePi2…7 còn giữ guard 1 giây
sau mỗi reply và retry 429 `concurrent` backoff tối đa 5 lần; `freepi` (hybrid công
khai) dùng queue của magpie + retry ngắn theo `Retry-After`.

Cả bảy bản (từ 0.2.1) đều strip promo banner ở response (`stripBanner`, mặc định bật)
và có fix sanitize ảnh inline trước khi gửi upstream. Ngoài ra
`scripts/patch-freepi-models.mjs` vá đồng bộ cả 7 plugin (hybrid cài từ GitHub +
FreePiLogin2…7) các thay đổi: alias `deepseek-v4.1-flash-1214` → gửi upstream id
free `deepseek-v4.1-flash`; báo cáo quảng cáo `/ads/next` không còn chặn chat
(tối đa 250ms, chạy nền) và timeout refresh catalog 2s; `provider.models()` luôn
`loadCatalog(..., { force: true })` để **Fetch models** trả danh sách/tên mới.
`scripts/plugins.sh` tự chạy lại sau mỗi lần cài/cập nhật; `doctor.sh` kiểm tra.
Fix sanitize ảnh của `freepi` chính vẫn do `scripts/patch-freepi-hybrid.mjs` vá.

**Giới hạn output.** Trang model FreePi (`https://freepi.ai/models/deepseek-v4.1-flash`)
công bố cho DeepSeek V4.1 Flash 1214: context/input **1.048.576 token**, max output
**943.718 token**. `setup-model-settings.sh` đặt đúng hai con số này cho
`deepseek-v4.1-flash-1214` và id cũ `deepseek-v4.1-flash` trên cả 7 provider
(plugin vẫn có fallback `OUTPUT_TOKENS=32.768` nếu chưa chạy script). Với prompt lớn,
agent vẫn nên viết plan/báo cáo theo chunk để tránh chạm trần output của upstream.

**Tách rời nhau ở đâu.** Các provider chỉ dùng chung domain; phần đăng nhập, session,
budget và slot là riêng từng cái (bảng dưới là hai provider gốc; FreePi2…FreePi7 có
mục riêng bên dưới). **`free-pi` đã được gỡ khỏi máy này ngày 2026-11-18** — phần
`free-pi` dưới đây giữ làm tham khảo nếu cài lại:

| | `freepi` | `free-pi` |
|---|---|---|
| Plugin | `magpie-freepi-hybrid` | `magpie-free-pi` (đã vá) |
| JWT giữ ở | auth store của magpie (khoá theo provider id) | `~/.free-pi/agent/accounts.json` (0600) |
| `x-session-id` | `~/.magpie-freepi/sessions.json` (theo `${origin}:${tokenHash}`) | `~/.free-pi/agent/session-id` |
| Tài khoản / budget | `Duc-Nguyen-739` — 15.000 credits/ngày | `Duc-Nguyen-739` — 15.000 credits/ngày |
| Slot đồng thời | 1 | 1 |
| Client version | tự canh từ `/client-version` (12h/lần) | bản vá đọc `/client-version` mỗi request |

Pool của `free-pi` chỉ dedupe theo **chuỗi JWT**, nên đăng nhập cùng một tài khoản GitHub
hai lần sinh hai entry cùng `user_id`: server vẫn chỉ cấp một budget, chỉ bộ đếm
slot/rotation bị lệch (và có thể tự đụng `429 one request at a time`). Script gọi `/me`
cho từng entry rồi giữ entry **mới nhất** cho mỗi `user_id`:

```sh
node scripts/setup-freepi-pair.mjs --check   # 0 = sạch, 1 = có entry trùng
node scripts/setup-freepi-pair.mjs           # dọn, backup accounts.json.bak-…
```

`scripts/plugins.sh` chạy script này sau khi vá `free-pi`; `scripts/doctor.sh` báo nếu pool
còn trùng. Đừng sửa tay `accounts.json`: JWT trong đó là credential, và `freepi` không
dùng file này — nó nằm trong auth store của magpie.

**Cái bẫy:** bản `magpie-free-pi@0.1.5` trên npm ghim `FREEPI_CLIENT_VERSION` (lúc phát
hành là `0.6.16`) rồi gửi qua header `x-client-version`. freepi.ai nâng mức tối thiểu
(`GET /client-version` → `min`, `latest`) mà không báo trước; client cũ bị chặn bằng
**HTTP 426 `upgrade_required`** ngay trước bước định tuyến model, nên **mọi** model cùng
chết — UI báo "9 of 9 models didn't answer", còn `magpie provider test` chỉ thấy 426.

```sh
node scripts/patch-free-pi.mjs --check   # 0 = đã vá, 1 = chưa
node scripts/patch-free-pi.mjs           # vá (idempotent)
kill $(pgrep -f "magpie serve --web=0.0.0.0:3430")   # supervisor tự dựng lại
magpie provider test free-pi particle
```

Bản vá đổi hằng số thành biến sống: mỗi request chat đọc `min`/`latest` từ
`GET /client-version` (công khai, không cần auth, cache 10 phút, chính endpoint plugin đã
gọi để lấy catalog), lấy số lớn hơn, và giữ `0.6.22` làm mức dự phòng khi mạng hỏng. Nhờ
vậy server nâng mức nữa thì plugin tự theo, không phải sửa tay.

Vá nằm trong `~/.config/magpie/plugins/node_modules/`, nên **mất khi `magpie plugin update`
hoặc cài lại plugin** — `scripts/plugins.sh` (và `bootstrap.sh`) tự chạy lại bản vá sau khi
cài, `scripts/doctor.sh` báo nếu thiếu. Sửa gốc là việc của upstream
(`github.com/wawaTuna/magpie-free-pi`): đọc `min` từ `/client-version` thay vì ghim — đã mở
issue kèm bằng chứng và bản vá mẫu:
<https://github.com/wawaTuna/magpie-free-pi/issues/1>.

**Ad gate — 403 `ads_required`.** `magpie-free-pi` còn thiếu một phần nữa: nó không báo
banner impression. freepi.ai trả `403 {"code":"ads_required"}` cho completion khi tài khoản
chưa có impression gần đây; UI hiện "Ads aren't showing for this account, so free completions
are paused". `magpie-freepi-hybrid` đã báo (`GET /ads/next?slot=banner` → `POST /ads/impression`),
nên `freepi` chạy bình thường; `free-pi` thì không. Bản vá thêm `reportImpression()` vào
`free-pi-core.mjs`, gọi nó trong `loader.fetch` (fire-and-forget, không click, không đổi
JWT/header), và thêm cửa sổ `广告展示` vào `usage()` để UI đếm số impression đã báo
(giống `magpie-freepi-hybrid`):

```sh
node scripts/patch-free-pi-ads.mjs --check   # 0 = đã vá, 1 = chưa
node scripts/patch-free-pi-ads.mjs           # vá (idempotent)
node scripts/patch-free-pi-ads.mjs --revert  # trả file về bản gốc trước lần vá đầu
magpie provider test free-pi
```

Đây **không phải** "phát hiện đổi tài khoản": hai JWT có `sub` khác nhau, server không bind
`x-session-id` với tài khoản, và một impression thủ công mở lại chat ngay. `scripts/plugins.sh`
chạy cả hai bản vá sau khi cài/update plugin.

### FreePi2 — `freepi2` (plugin riêng, repo private)

Chi tiết đầy đủ (cài, đăng nhập, vướng mắc, giới hạn): [`docs/freepi2.md`](freepi2.md).

Cùng nền hybrid với `freepi` nhưng **cổng đăng nhập và kho dữ liệu hoàn toàn riêng**, để
dùng tài khoản FreePi thứ hai mà không đụng `freepi` / `free-pi`:

| | `freepi2` |
|---|---|
| Repo | <https://github.com/Duc-Nguyen-739/FreePiLogin2> (**private**) |
| Plugin | `magpie-freepi2-auth` |
| Tên hiển thị | **FreePi2** — icon riêng (tia chớp xanh + số 2 cam), mô tả tiếng Việt |
| JWT giữ ở | `~/.config/magpie/plugin-auth.json`, khoá `freepi2` |
| `x-session-id` | `~/.freepi2/session-id` — UUID ngẫu nhiên, file 0600, thư mục 0700 |
| Đổi thư mục | `FREEPI2_HOME=/đường/dẫn/khác` |
| Tài khoản trên máy này | `huenguyen-code` — 6.000 credits/ngày, 1 slot |
| Client version | tự canh từ `/client-version` (như `freepi`) |
| Ad gate | tự báo `GET /ads/next?slot=banner` → `POST /ads/impression` (như `freepi`) |

**Cài (repo private).** `magpie plugin add github:...` **không chạy** với repo private:
bun mà magpie gọi tới tải `api.github.com/repos/.../tarball/` mà không gửi token, nên
GitHub trả `404`. Cài bằng cách clone rồi trỏ vào thư mục:

```sh
gh repo clone Duc-Nguyen-739/FreePiLogin2 ~/.local/src/FreePiLogin2
magpie plugin add ~/.local/src/FreePiLogin2
```

Máy khác cần `gh auth login` bằng tài khoản có quyền đọc repo. Cập nhật:

```sh
git -C ~/.local/src/FreePiLogin2 pull --ff-only
magpie plugin rm ~/.local/src/FreePiLogin2
magpie plugin add ~/.local/src/FreePiLogin2
```

**Đăng nhập.** Web UI → Settings → Providers → Add provider → **From plugins** →
**FreePi2** → “Đăng nhập bằng trình duyệt” hoặc “Dán Bearer token”. Trên Cloud Shell, dùng web UI
(`openmagpie`) thay vì CLI vì trình duyệt không ở cùng máy. `magpie providers` chỉ
hiện FreePi2 **sau khi** đăng nhập; trước đó xem `magpie plugin list`.

**Dùng.**

```sh
magpie provider test freepi2 deepseek-v4.1-flash   # ✓ chat
magpie provider models freepi2                     # chọn thêm model (28 có sẵn)
magpie group set main models+=freepi2/deepseek-v4.1-flash
```

**Giới hạn chống bị gộp tài khoản.** Ba provider tách session id, JWT, client
version và budget, nhưng **không tách được IP**: upstream vẫn thấy mọi request đi
từ cùng một địa chỉ và mỗi JWT đều định danh tài khoản. Plugin không thể bảo đảm
server không phát hiện; nếu cần khác IP, đặt proxy riêng cho provider này:

```sh
magpie plugin options ~/.local/src/FreePiLogin2 '{"proxy":"http://proxy-host:8080"}'
```

Đây là plugin cộng đồng không chính thức, dịch ngược từ `free-pi-cli`; upstream đổi
là hỏng. Mã nguồn FreePi2API gốc nằm trong `upstream/FreePi2API/` của repo.

### FreePi3 — `freepi3` (plugin riêng, repo private)

Chi tiết đầy đủ (cài, đăng nhập, vướng mắc, giới hạn): [`docs/freepi3.md`](freepi3.md).

Cùng nền hybrid với FreePi2 nhưng **cổng đăng nhập và kho dữ liệu hoàn toàn riêng**, để
dùng tài khoản FreePi thứ ba mà không đụng `freepi` / `free-pi` / `freepi2`:

| | `freepi3` |
|---|---|
| Repo | <https://github.com/Duc-Nguyen-739/FreePiLogin3> (**private**) |
| Plugin | `magpie-freepi3-auth` |
| Tên hiển thị | **FreePi3** — icon riêng (tia chớp trên nền cam/đỏ + số 3), mô tả tiếng Việt |
| JWT giữ ở | `~/.config/magpie/plugin-auth.json`, khoá `freepi3` |
| `x-session-id` | `~/.freepi3/session-id` — UUID ngẫu nhiên, file 0600, thư mục 0700 |
| Đổi thư mục | `FREEPI3_HOME=/đường/dẫn/khác` |
| Tài khoản trên máy này | `hoangphat-coder` — 6.000 credits/ngày, 1 slot |
| Client version | tự canh từ `/client-version` (như `freepi`) |
| Ad gate | tự báo `GET /ads/next?slot=banner` → `POST /ads/impression` (như `freepi`) |

**Cài (repo private).** Giống FreePi2, `magpie plugin add github:...` trả `404` vì bun
tải tarball qua API GitHub mà không gửi token. Clone rồi trỏ vào thư mục:

```sh
gh repo clone Duc-Nguyen-739/FreePiLogin3 ~/.local/src/FreePiLogin3
magpie plugin add ~/.local/src/FreePiLogin3
```

Cập nhật:

```sh
git -C ~/.local/src/FreePiLogin3 pull --ff-only
magpie plugin rm ~/.local/src/FreePiLogin3
magpie plugin add ~/.local/src/FreePiLogin3
```

**Đăng nhập.** Web UI → Settings → Providers → Add provider → **From plugins** →
**FreePi3** → “Đăng nhập bằng trình duyệt” hoặc “Dán Bearer token”. Trên Cloud Shell dùng web UI
(`openmagpie`) thay vì CLI. `magpie providers` chỉ hiện FreePi3 **sau khi** đăng nhập;
trước đó xem `magpie plugin list`.

**Dùng.**

```sh
magpie provider test freepi3 deepseek-v4.1-flash   # ✓ chat
magpie provider models freepi3                     # chọn thêm model (28 có sẵn)
magpie group set main models+=freepi3/deepseek-v4.1-flash
```

**Giới hạn chống bị gộp tài khoản.** FreePi3 tách session id, JWT, client version và
budget, nhưng **không tách được IP**: upstream vẫn thấy mọi request đi từ cùng một địa
chỉ và mỗi JWT đều định danh tài khoản. Plugin không thể bảo đảm server không phát hiện;
nếu cần khác IP, đặt proxy riêng:

```sh
magpie plugin options ~/.local/src/FreePiLogin3 '{"proxy":"http://proxy-host:8080"}'
```

Đây là plugin cộng đồng không chính thức, dịch ngược từ `free-pi-cli`; upstream đổi
là hỏng. Mã nguồn FreePi2API gốc nằm trong `upstream/FreePi2API/` của repo.

### FreePi4 — `freepi4` (plugin riêng, repo private)

Chi tiết đầy đủ (cài, đăng nhập, vướng mắc, giới hạn): [`docs/freepi4.md`](freepi4.md).

Cùng nền hybrid với FreePi2 nhưng **cổng đăng nhập và kho dữ liệu hoàn toàn riêng**, để
dùng tài khoản FreePi thứ tư mà không đụng `freepi` / `free-pi` / `freepi2`:

| | `freepi4` |
|---|---|
| Repo | <https://github.com/Duc-Nguyen-739/FreePiLogin4> (**private**) |
| Plugin | `magpie-freepi4-auth` |
| Tên hiển thị | **FreePi4** — icon riêng (tia chớp trên nền tím/hồng + số 4), mô tả tiếng Việt |
| JWT giữ ở | `~/.config/magpie/plugin-auth.json`, khoá `freepi4` |
| `x-session-id` | `~/.freepi4/session-id` — UUID ngẫu nhiên, file 0600, thư mục 0700 |
| Đổi thư mục | `FREEPI4_HOME=/đường/dẫn/khác` |
| Tài khoản trên máy này | `phucth2002-spec` — 15.000 credits/ngày, 1 slot |
| Client version | tự canh từ `/client-version` (như `freepi`) |
| Ad gate | tự báo `GET /ads/next?slot=banner` → `POST /ads/impression` (như `freepi`) |

**Cài (repo private).** Giống FreePi2, `magpie plugin add github:...` trả `404` vì bun
tải tarball qua API GitHub mà không gửi token. Clone rồi trỏ vào thư mục:

```sh
gh repo clone Duc-Nguyen-739/FreePiLogin4 ~/.local/src/FreePiLogin4
magpie plugin add ~/.local/src/FreePiLogin4
```

Cập nhật:

```sh
git -C ~/.local/src/FreePiLogin4 pull --ff-only
magpie plugin rm ~/.local/src/FreePiLogin4
magpie plugin add ~/.local/src/FreePiLogin4
```

**Đăng nhập.** Web UI → Settings → Providers → Add provider → **From plugins** →
**FreePi4** → “Đăng nhập bằng trình duyệt” hoặc “Dán Bearer token”. Trên Cloud Shell dùng web UI
(`openmagpie`) thay vì CLI. `magpie providers` chỉ hiện FreePi4 **sau khi** đăng nhập;
trước đó xem `magpie plugin list`.

**Dùng.**

```sh
magpie provider test freepi4 deepseek-v4.1-flash   # ✓ chat
magpie provider models freepi4                     # chọn thêm model (28 có sẵn)
magpie group set main models+=freepi4/deepseek-v4.1-flash
```

**Giới hạn chống bị gộp tài khoản.** FreePi4 tách session id, JWT, client version và
budget, nhưng **không tách được IP**: upstream vẫn thấy mọi request đi từ cùng một địa
chỉ và mỗi JWT đều định danh tài khoản. Plugin không thể bảo đảm server không phát hiện;
nếu cần khác IP, đặt proxy riêng:

```sh
magpie plugin options ~/.local/src/FreePiLogin4 '{"proxy":"http://proxy-host:8080"}'
```

Đây là plugin cộng đồng không chính thức, dịch ngược từ `free-pi-cli`; upstream đổi
là hỏng. Mã nguồn FreePi2API gốc nằm trong `upstream/FreePi2API/` của repo.

### FreePi5 — `freepi5` (plugin riêng, repo private)

Chi tiết đầy đủ (cài, đăng nhập, vướng mắc, giới hạn): [`docs/freepi5.md`](freepi5.md).

Cùng nền hybrid với FreePi2 nhưng **cổng đăng nhập và kho dữ liệu hoàn toàn riêng**, để
dùng tài khoản FreePi thứ năm mà không đụng `freepi` / `freepi2` / `freepi3` / `freepi4`:

| | `freepi5` |
|---|---|
| Repo | <https://github.com/Duc-Nguyen-739/FreePiLogin5> (**private**) |
| Plugin | `magpie-freepi5-auth` |
| Tên hiển thị | **FreePi5** — icon riêng (tia chớp trên nền xanh dương + số 5 hồng), mô tả tiếng Việt |
| JWT giữ ở | `~/.config/magpie/plugin-auth.json`, khoá `freepi5` |
| `x-session-id` | `~/.freepi5/session-id` — UUID ngẫu nhiên, file 0600, thư mục 0700 |
| Đổi thư mục | `FREEPI5_HOME=/đường/dẫn/khác` |
| Tài khoản trên máy này | `ngocson-coder` — 6.000 credits/ngày, 1 slot |
| Client version | tự canh từ `/client-version` (như `freepi`) |
| Ad gate | tự báo `GET /ads/next?slot=banner` → `POST /ads/impression` (như `freepi`) |

**Cài (repo private).** Giống FreePi2, `magpie plugin add github:...` trả `404` vì bun
tải tarball qua API GitHub mà không gửi token. Clone rồi trỏ vào thư mục:

```sh
gh repo clone Duc-Nguyen-739/FreePiLogin5 ~/.local/src/FreePiLogin5
magpie plugin add ~/.local/src/FreePiLogin5
```

Cập nhật:

```sh
git -C ~/.local/src/FreePiLogin5 pull --ff-only
magpie plugin rm ~/.local/src/FreePiLogin5
magpie plugin add ~/.local/src/FreePiLogin5
```

**Đăng nhập.** Web UI → Settings → Providers → Add provider → **From plugins** →
**FreePi5** → “Đăng nhập bằng trình duyệt” hoặc “Dán Bearer token”. Trên Cloud Shell dùng web UI
(`openmagpie`) thay vì CLI. `magpie providers` chỉ hiện FreePi5 **sau khi** đăng nhập;
trước đó xem `magpie plugin list`.

**Dùng.**

```sh
magpie provider test freepi5 deepseek-v4.1-flash   # ✓ chat
magpie provider models freepi5                     # chọn thêm model (28 có sẵn)
magpie group set main models+=freepi5/deepseek-v4.1-flash
```

**Giới hạn chống bị gộp tài khoản.** FreePi5 tách session id, JWT, client version và
budget, nhưng **không tách được IP**: upstream vẫn thấy mọi request đi từ cùng một địa
chỉ và mỗi JWT đều định danh tài khoản. Plugin không thể bảo đảm server không phát hiện;
nếu cần khác IP, đặt proxy riêng:

```sh
magpie plugin options ~/.local/src/FreePiLogin5 '{"proxy":"http://proxy-host:8080"}'
```

Đây là plugin cộng đồng không chính thức, dịch ngược từ `free-pi-cli`; upstream đổi
là hỏng. Mã nguồn FreePi2API gốc nằm trong `upstream/FreePi2API/` của repo.

### FreePi6 — `freepi6` (plugin riêng, repo private)

Chi tiết đầy đủ (cài, đăng nhập, vướng mắc, giới hạn): [`docs/freepi6.md`](freepi6.md).

Cùng nền hybrid với FreePi2 nhưng **cổng đăng nhập và kho dữ liệu hoàn toàn riêng**, để
dùng một tài khoản FreePi riêng mà không đụng `freepi` / `freepi2` / `freepi3` / `freepi4` / `freepi5`:

| | `freepi6` |
|---|---|
| Repo | <https://github.com/Duc-Nguyen-739/FreePiLogin6> (**private**) |
| Plugin | `magpie-freepi6-auth` |
| Tên hiển thị | **FreePi6** — icon riêng (tia chớp trên nền xanh lá + số 6 vàng), mô tả tiếng Việt |
| JWT giữ ở | `~/.config/magpie/plugin-auth.json`, khoá `freepi6` |
| `x-session-id` | `~/.freepi6/session-id` — UUID ngẫu nhiên, file 0600, thư mục 0700 |
| Đổi thư mục | `FREEPI6_HOME=/đường/dẫn/khác` |
| Tài khoản trên máy này | `dangtrung-coder` — 6.000 credits/ngày, 1 slot |
| Client version | tự canh từ `/client-version` (như `freepi`) |
| Ad gate | tự báo `GET /ads/next?slot=banner` → `POST /ads/impression` (như `freepi`) |

**Cài (repo private).** Giống FreePi2, `magpie plugin add github:...` trả `404` vì bun
tải tarball qua API GitHub mà không gửi token. Clone rồi trỏ vào thư mục:

```sh
gh repo clone Duc-Nguyen-739/FreePiLogin6 ~/.local/src/FreePiLogin6
magpie plugin add ~/.local/src/FreePiLogin6
```

Cập nhật:

```sh
git -C ~/.local/src/FreePiLogin6 pull --ff-only
magpie plugin rm ~/.local/src/FreePiLogin6
magpie plugin add ~/.local/src/FreePiLogin6
```

**Đăng nhập.** Web UI → Settings → Providers → Add provider → **From plugins** →
**FreePi6** → “Đăng nhập bằng trình duyệt” hoặc “Dán Bearer token”. Trên Cloud Shell dùng web UI
(`openmagpie`) thay vì CLI. `magpie providers` chỉ hiện FreePi6 **sau khi** đăng nhập;
trước đó xem `magpie plugin list`.

**Dùng.**

```sh
magpie provider test freepi6 deepseek-v4.1-flash   # ✓ chat
magpie provider models freepi6                     # chọn thêm model (28 có sẵn)
magpie group set main models+=freepi6/deepseek-v4.1-flash
```

**Giới hạn chống bị gộp tài khoản.** FreePi6 tách session id, JWT, client version và
budget, nhưng **không tách được IP**: upstream vẫn thấy mọi request đi từ cùng một địa
chỉ và mỗi JWT đều định danh tài khoản. Plugin không thể bảo đảm server không phát hiện;
nếu cần khác IP, đặt proxy riêng:

```sh
magpie plugin options ~/.local/src/FreePiLogin6 '{"proxy":"http://proxy-host:8080"}'
```

Đây là plugin cộng đồng không chính thức, dịch ngược từ `free-pi-cli`; upstream đổi
là hỏng. Mã nguồn FreePi2API gốc nằm trong `upstream/FreePi2API/` của repo.

### FreePi7 — `freepi7` (plugin riêng, repo private)

Chi tiết đầy đủ (cài, đăng nhập, vướng mắc, giới hạn): [`docs/freepi7.md`](freepi7.md).

Cùng nền hybrid với FreePi2 nhưng **cổng đăng nhập và kho dữ liệu hoàn toàn riêng**, để
dùng tài khoản FreePi thứ bảy mà không đụng sáu tài khoản còn lại:

| | `freepi7` |
|---|---|
| Repo | <https://github.com/Duc-Nguyen-739/FreePiLogin7> (**private**) |
| Plugin | `magpie-freepi7-auth` |
| JWT giữ ở | `~/.config/magpie/plugin-auth.json`, khoá `freepi7` |
| `x-session-id` | `~/.freepi7/session-id` — UUID ngẫu nhiên, file 0600, thư mục 0700 |
| Đổi thư mục | `FREEPI7_HOME=/đường/dẫn/khác` |
| Tài khoản trên máy này | `thuylinh-coder` (Pi7 - Tester 2) — 6.000 credits/ngày, 1 slot |
| Client version | tự canh từ `/client-version` (như `freepi`) |
| Ad gate | tự báo `GET /ads/next?slot=banner` → `POST /ads/impression` (như `freepi`) |

**Cài (repo private).** Giống FreePi2, `magpie plugin add github:...` trả `404` vì bun
tải tarball qua API GitHub mà không gửi token. Clone rồi trỏ vào thư mục:

```sh
gh repo clone Duc-Nguyen-739/FreePiLogin7 ~/.local/src/FreePiLogin7
magpie plugin add ~/.local/src/FreePiLogin7
```

Cập nhật:

```sh
git -C ~/.local/src/FreePiLogin7 pull --ff-only
magpie plugin rm ~/.local/src/FreePiLogin7
magpie plugin add ~/.local/src/FreePiLogin7
```

**Đăng nhập.** Web UI → Settings → Providers → Add provider → **From plugins** →
**FreePi7** → “Đăng nhập bằng trình duyệt” hoặc “Dán Bearer token”. Trên Cloud Shell dùng web UI
(`openmagpie`) thay vì CLI. `magpie providers` chỉ hiện FreePi7 **sau khi** đăng nhập;
trước đó xem `magpie plugin list`.

**Dùng.**

```sh
magpie provider test freepi7 deepseek-v4.1-flash   # ✓ chat
magpie provider models freepi7                     # chọn thêm model (28 có sẵn)
magpie group set main models+=freepi7/deepseek-v4.1-flash
```

**Giới hạn chống bị gộp tài khoản.** FreePi7 tách session id, JWT, client version và
budget, nhưng **không tách được IP**: upstream vẫn thấy mọi request đi từ cùng một địa
chỉ và mỗi JWT đều định danh tài khoản. Plugin không thể bảo đảm server không phát hiện;
nếu cần khác IP, đặt proxy riêng:

```sh
magpie plugin options ~/.local/src/FreePiLogin7 '{"proxy":"http://proxy-host:8080"}'
```

Đây là plugin cộng đồng không chính thức, dịch ngược từ `free-pi-cli`; upstream đổi
là hỏng. Mã nguồn FreePi2API gốc nằm trong `upstream/FreePi2API/` của repo.

## Provider dùng API key

### OpenCode Zen — `opencode-zen`

**Đang bật, nhưng chỉ expose `jev-1.13-free`** (model phân loại nội bộ, không bị chặn free
tier, không hiện cho agent); 7 model free còn lại đã **429** nên bỏ khỏi danh sách expose.
Đầy đủ bằng chứng: [`zen-free.md`](zen-free.md). Muốn xoá hẳn key thì chạy
`magpie provider rm opencode-zen` (không hoàn lại được).

Phần dưới giữ làm tài liệu tham khảo, dùng lại khi Zen mở free tier cho API key:

Key lấy ở <https://opencode.ai/zen> (mục API keys), dạng `oc_…`.

```sh
magpie provider add opencode-zen oc_…
magpie provider test opencode-zen
```

Máy này: 48 model trong catalog, **1 model expose** (`jev-1.13-free`, dùng làm classifier);
47 model còn lại không picked, trong đó các model free bị 429 khi gọi bằng key (xem trên).

### Kilo Gateway — `kilo`

```sh
magpie provider add kilo eyJ…
magpie provider test kilo
```

410 model trong catalog; máy này từng expose **2**: `particle-ai/particle-1:free` và
`reflection/beam-free`. Kilo hiện **tắt** (không còn group nào dùng); bật lại bằng
`magpie provider on kilo` nếu muốn dùng `particle-1:free` trong `group/free`.
Đổi danh sách expose bằng `magpie provider models kilo …`.

### OpenCode Zen Free — `opencode-zen-free`

**Đang bật** (free tier hoạt động lại 2026-11-25). Trước đó provider từng bị tắt vì bể
free của Zen tính theo **IP dùng chung** nên cạn và không hồi lại (429 liên tục sau hơn
40 phút). Xác thực bằng credential công khai dùng chung của client OpenCode (không cần tài
khoản, không cần key riêng). Bằng chứng và cách bật/tắt: [`zen-free.md`](zen-free.md).

```sh
magpie plugin add @magpie-community/opencode-zen-free-auth
magpie provider on opencode-zen-free     # bật — trạng thái hiện tại (setup-settings.sh đặt bật)
magpie provider off opencode-zen-free    # tắt khi bể IP dùng chung cạn quota
```

## Thêm relay OpenAI-compatible của riêng bạn

Máy tham chiếu còn khai báo provider gọi thẳng trong `opencode.jsonc` (`bynara`,
`kiraai`, `kira`, `kiro`, `pendraa`, `amdradeon`, `dsh`, `tokenharbor`, `tokenhabor`);
`disabled_providers` chặn hầu hết các entry đó. Cách gọn hơn là đưa chúng vào magpie,
để mọi agent dùng chung:

```sh
magpie provider add "My Relay" url=https://relay.example.com/v1 key=sk-…
magpie provider add "Own Claude" anthropic=https://gw.example.com key=sk-…   # Anthropic-compatible
magpie provider models my-relay                       # tải danh sách model
magpie provider models my-relay model-a model-b       # hoặc khai báo tay
magpie provider test my-relay
```

Sau đó model hiện ra là `my-relay/model-a`, dùng được trong group và cho mọi agent.

## Kiểm tra chung

```sh
magpie providers          # có những provider nào, model, ai đang dùng
magpie accounts           # tài khoản subscription + quota còn lại
magpie models             # toàn bộ model agent có thể chọn
magpie quota              # số dư từng key/tài khoản
magpie provider off <id>  # tạm tắt, giữ cấu hình
magpie provider rm <id>   # xoá hẳn (hỏi lại)
```
