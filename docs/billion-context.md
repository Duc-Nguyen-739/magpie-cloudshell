# billion-context — nén hội thoại của OpenCode

`billion-context` **không phải** một phần của magpie: nó là plugin của OpenCode, thay cho
cơ chế compaction gốc. Repo này ghi lại cấu hình đang chạy và lỗi đã gặp để lần sau không
phải chẩn đoán lại.

> **Máy tham chiếu đang tắt billion-context** (2026-12-12): plugin shim đã gỡ,
> `compaction.auto` để `true`. `bootstrap.sh` mặc định bỏ qua; chỉ cài khi chạy
> `--billion-context`. Phần dưới giữ lại để bật lại khi cần.

## Nó nằm ở đâu

| | |
|---|---|
| Plugin OpenCode | `~/.config/opencode/plugins/billion-context/index.js` — chỉ re-export gói npm |
| Gói npm | `~/.local/lib/node_modules/billion-context` (bản đang chạy: **0.1.218**, cập nhật 2026-12-01; `scripts/setup-billion-context.sh` ghim `BILI_VERSION=0.1.218` và chỉ cài khi thiếu gói). Máy tham chiếu đã gỡ gói + shim ngày 2026-12-12 |
| Config | `~/.config/billion-context/billion-context.json` |
| Credential | `~/.config/billion-context/billion-context.json.summary-credentials.json` (key `magpie`) |
| Server | từ 0.1.218 plugin native-client **tự sinh** proxy `node …/dist/index.js start --host 127.0.0.1 --port 18788` cho mỗi lần mở phiên; 18787 chỉ còn là lane chạy tay của bản cũ. Script dò 18788 rồi 18787 (`BILI_PORT`), mặc định 18788. Mọi lệnh health/reload dưới đây dùng **18788** |
| State / log | `~/.local/state/billion-context/` — `bili.log`, `port-zone.json` |

`opencode.jsonc` đặt `"compaction": {"auto": false}` khi bật billion-context là **có
chủ đích**: billion-context tự quyết định khi nào nén. Đừng bật lại compaction gốc, hai
bên sẽ giành nhau. Khi tắt billion-context (mặc định), để `auto: true` và không khai
báo plugin shim.

## Lỗi đã gặp (2026-11-16)

OpenCode hiện liên tục:

```
[COMPRESSION FAILED: all configured external summary candidates failed or exceeded
their budget. Nothing compressed; do not retry unchanged configuration — summaries
longer than the configured cap are rejected whole, so raise compress.maxSummaryLength
or request less via per-range summaryMaxChars.]
[batch=deadline result=failed reason=exhausted attempts=[t0:error,t1:error]]
```

`bili.log` cho thấy nguyên nhân thật **không phải** `maxSummaryLength`:

```
[external-summary] candidate group/main attempt 1/3 failed before response
(target-timeout; elapsed=25013ms, budget target=25000ms total=50000ms,
protocol=openai, stream=false, payload≈417915B, input≈96970tok, outCap=20000ch):
This operation was aborted
```

Budget mặc định là **25 s cho một target, 50 s cho cả batch**. Payload nén của một phiên
dài (60k–500k ký tự) không kịp trả lời trong 25 s, nên request bị huỷ; target thứ hai cũng
hết giờ batch. Gateway vẫn khoẻ — `headless.log` chỉ ghi `499 after 24.975s: the agent
canceled the request`, tức **phía gọi tự huỷ**, không phải magpie treo.

## Lỗi đã gặp (2026-12-01): proxy chết + leader vượt 1,5 MB

Triệu chứng người dùng thấy: OpenChamber báo lỗi khi gửi tin, kiểu
`FreePi7: This conversation is too long … (HTTP 413: the request is 2.2 MB)`. Đây là
hai vấn đề xếp chồng nhau.

**1. Proxy nén chết, không nén gì nữa.** `bili.log` lặp mỗi phút:

```
[storage] REFUSING TO START — the SQLite index (~/.local/share/billion-context/sessions/index.db)
is PROVEN CORRUPT (integrity quick_check failed … Bad ptr map entry …)
[native-client] bili-native-opencode: proxy bootstrap failed — model traffic goes direct (uncompressed)
```

`index.db` (356 MB) hỏng đúng 5 trang, ở bảng `sessions` và `content`; xác nhận lại bằng
`sqlite3 "file:index.db?immutable=1" "pragma quick_check"` (chỉ đọc). Máy có dấu hiệu tắt
không sạch (`bili.log` có đoạn NUL giữa 06:02 và 13:06 UTC, boot lại lúc 15:01 UTC). Từ
0.1.216 chạy tới giờ, gói được nâng lên 0.1.218 lúc 02:00 UTC cùng ngày.

Sửa đúng theo cảnh báo của bili (đã làm 18:23 UTC, proxy sống lại sau ~40 giây):

```sh
cd ~/.local/share/billion-context/sessions
mv -n index.db index.db.corrupt-20261201
mv -n index.db.chk index.db.chk.corrupt-20261201
mv -n index.db.lock index.db.lock.corrupt-20261201
# phiên OpenCode kế tiếp tự sinh proxy, dựng index mới; xoá backup 356 MB khi đã ổn
curl -sS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18788/__bili/   # phải 200
```

`.recover` **không chạy được** trên máy này: `sqlite3` hệ thống (3.45.1) báo
`no such table: sqlite_dbpage` (thiếu extension). May là 0.1.216 vẫn ghi envelope JSON
(565 file, 120 MB, bản mới nhất đúng thời điểm sự cố), nên log sau khi dựng index mới có
`unified FULL mode ENABLED … legacy fallback` và `migrated 565 conversation route(s)`: phiên cũ
được nạp lại từ envelope khi mở lại. Vì 0.1.218 mặc định **tắt** ghi envelope, config nay
đặt `"storage": {"jsonWriter": "on"}` để lần sau hỏng vẫn có bản khôi phục.

**2. Profile leader quá rộng cho giới hạn của FreePi.** FreePi chỉ nhận **1,5 MB** một
request (`headless.log`: `the request is 2.3 MB, over the 1.5 MB it takes in one request`).
Trong khi đó, ngay khi proxy còn chạy (0.1.216, trước 06:02 UTC cùng ngày):

- `group/leader`: **543/585 request (93%)** có outbound ≥ 1,5 MiB; coder, review,
  reviewplan, tester: 0%.
- Lý do không nén: `nudge idle: usage=46% (365862/792576) … max compressible 38465 <
  threshold 100000` — chờ đủ 100k token nén được nhưng chỉ có 38k, nên leader đứng yên ở
  330–365k token (2,0–2,3 MB), ngay dưới ngưỡng ép buộc 48% (~380k).
- Ngay sau một lần nén leader vẫn còn ≥ 307k token, vì vùng bảo vệ là **hợp** của "24 tin
  nhắn gần nhất" và "ít nhất 160k token gần nhất" (code `computeProtectedRefs`), mà mỗi
  tin nhắn leader (brief, báo cáo subagent) ~10k token.
- Tỉ lệ đo được: nội dung leader (tiếng Việt + reasoning) ~7,3 byte/token → 1,5 MB chỉ
  tương đương ~205k token. Phiên leader mới tốn sẵn 57–60k token cho system prompt + tools.

Vì vậy leader hạ xuống 30k/40k/8/18% (xem bảng dưới): sau nén còn ~115–125k token
(0,7–0,9 MB), nén lại khi tăng 30k token. Kèm `"network": {"httpOutboundBytes": 1300000}`:
request cuối vượt 1,3 MB thì bili bỏ ảnh cũ ra khỏi bản gửi đi trước (nguyên gốc vẫn nằm
trong session), để ảnh không ăn hết giới hạn. Đổi lại: nén thường xuyên hơn nên chậm thêm
vài giây mỗi bước và leader nhớ nguyên văn ít hơn — dựa vào tóm tắt và Decision ledger
trong plan.

Lưu ý: entry model thật đi kèm ladder phải mang profile của **vai đó**. Trên máy này
leader = `freepi7/deepseek-v4.1-flash`, nên config chạy mirror profile leader vào entry
`freepi7/…`; mẫu trong repo để nguyên các entry `freepiN` của máy tham chiếu.

## Lỗi đã gặp (2026-12-05): reference quá lớn + cửa sổ 262k

Session `Hiệu năng ghi load` gọi compress 153 lần: 96 thành công, 52 fail, 5 no-op.
Trong 52 fail: 33 `invalid_summary`, 14 `External summary input exceeds the target
context budget`, 3 `response did not complete`, 1 timeout 300 s, 1 `unknown ref`
(`startId=b138`). Từ 08:44 đến 08:47 local là 9 lần fail liên tiếp; circuit breaker
bật sau 3 lần, khoá external summary 10 phút.

Hai nguyên nhân độc lập:

1. **Config ghim cửa sổ 262.144.** `providers.magpie.models["group/compress"]` trong
   `config/billion-context.json` đặt `contextWindow: 262144`, `outputTokens: 32768`.
   Plugin lấy đúng entry này, nên ngân sách input chỉ còn ~229k token
   (262.144 − 32.768 − 256), dù magpie `/v1/models` báo `group/compress` 1M.
2. **Reference phình theo session.** Plugin gửi kèm toàn bộ user message + toàn bộ
   summary của active block. Session có ~1.018.198 raw token, 137 block (10 active),
   ~681 KB user message; chỉ riêng reference đã ~200k token. Vì vậy range
   `m02355–m02366` (12 message, ~2k token) vẫn báo `input exceeds`; thu nhỏ range
   không sửa được.

Lỗi `invalid_summary` (33 lần) là model summary trả dài hơn `summaryMaxChars`:
2.322 > 2.000, 3.217 > 3.000, 9.860 > 6.000, 13.236 > 11.000, 27.007 > 16.000…
Plugin từ chối nguyên khối thay vì cắt. Vì vậy patch đặt sàn **16.000** cho range nhỏ.

**Đã sửa:**

- `config/billion-context.json`: `group/compress.contextWindow` → **1.048.576**.
- `scripts/patch-billion-context.py`: patch **cả hai bundle** 0.1.218 (idempotent) —
  `dist/agent/opencode-native.js` (plugin OpenCode, đường nudge/auto) và
  `dist/index.js` (proxy do plugin sinh ra, đường tool `compress`):
  - reference chỉ còn **20 message cuối** + **8 active block cuối**;
  - range nhỏ dùng tối thiểu **16.000** ký tự; range có content ≥ 10.000 ký tự
    **hoặc** ≥ 20 message dùng `maxSummaryLength`, kể cả khi caller truyền
    `summaryMaxChars` thấp hơn (model hay truyền 2.000–6.000 rồi viết quá).
- `scripts/setup-billion-context.sh` gọi patch script sau khi cài package; script
  tự vá cả hai bundle, không cần truyền đường dẫn.

Kiểm tra:

```sh
python3 scripts/patch-billion-context.py --check
# OK: opencode-native.js: 2/2 patch(es) present
# OK: index.js: 2/2 patch(es) present
```

Sau khi sửa phải **restart OpenCode** (bundle được nạp lúc khởi động; reload config
không nạp lại code). Sau restart, mở phiên mới, nén một range lớn và xem
`bili.log`: không còn `input exceeds`, `attempts=[t0:success]`.

**2026-12-07 — `invalid_summary` trên phiên Leader.** Phiên `Đăng nhập tài khoản test`
(`ses_db08118a3ffeHAZwNLQY0Fd9PV`, `group/leader`) bị từ chối summary hai lần vì dài hơn
cap 30.000 ký tự: **30.699** (08:06) và **32.649** (08:28); lần nén kế tiếp đều thành công
nên không mất dữ liệu, chỉ tốn thêm một lượt. Theo bảng xử lý bên dưới, nâng
`maxSummaryLength` của `group/leader` **và** entry đi cùng
`workbuddy-ai/deepseek-v4.1-flash-sg` lên **60.000**; các vai khác vẫn 30.000. Cảnh báo
`nudge.minContextLimitPct must not exceed nudge.maxContextLimitPct` vẫn xuất hiện mỗi
lượt — tài liệu billion-context (`docs/configuration.md`) xác nhận đây chỉ là log noise,
`maxContextLimit` 18% vẫn hoạt động đúng và không có field cấu hình nào để tắt.

**2026-12-07 (tiếp) — vì sao vẫn còn `invalid_summary` dù đã có patch.** Từ 09:05–09:27
phiên Leader tiếp tục bị từ chối với các cap nhỏ: **2.746 > 2.000**, **4.868 > 4.000**,
**7.073 > 6.000**, **20.533 > 20.000** (`tool compress … outcome=refused`). Nguyên nhân:
plugin sinh ra **hai** bundle cùng chứa bộ dựng summary — `dist/agent/opencode-native.js`
(đường nudge/auto) và `dist/index.js` (proxy, đường tool `compress`) — nhưng patch trước
đây chỉ vá bundle thứ nhất. Đường tool vì thế vẫn dùng `summaryMaxChars` do model truyền
(2.000–6.000) rồi từ chối nguyên khối khi model viết quá vài trăm ký tự. Đã mở rộng
`scripts/patch-billion-context.py` vá **cả hai bundle** và restart proxy:
`--check` nay in `opencode-native.js: 7/7` và `index.js: 7/7`. Bảy patch gồm: reference cap,
sàn range 16.000, `tool-length-gate`, và nhóm **cap sync + chừa 20%** (2026-12-07, sau khi
restart vẫn còn fail 32.901/16.000, 25.783/16.000, 44.098/30.000):
`cap-writeback` (ghi cap sinh vào range để bước chấm dùng đúng cap), `budget-clause` (yêu cầu
model viết ~80% cap), `accept-cap-check`/`accept-cap-detail` (proxy chấp nhận tới 100% cap
qua `maxAcceptedSummaryChars`). Nhờ vậy model viết vượt 2–47% vẫn lọt thay vì bị từ chối
nguyên khối. Kèm lớp bảo hiểm ở prompt: `config/agents/leader.md` thêm luật **bỏ
`summaryMaxChars`** (hoặc đặt ≥ 8000) khi gọi `compress`; đã cài vào agent toàn cục và agent
của repo `spx-exception-handling`.

Lưu ý: `group/compress` hiện có member `nvidia/nemotron-3.5-super-vl-120b-a12b`
output chỉ 8.192 token. Nếu summary dài gần 30k ký tự và rotate trúng member này,
có thể bị cắt; bỏ member đó hoặc đặt routing `order` với `workbuddy`/`tinsel` trước.

## Cài trên máy khác

Template: `config/billion-context.json`. Script: `scripts/setup-billion-context.sh`
(`--force` ghi đè config, `--start` bật proxy). Chạy `bash bootstrap.sh
--billion-context` (hoặc gọi thẳng script) mới cài; mặc định `bootstrap.sh` bỏ qua.
Script cài package, **patch bundle** (`scripts/patch-billion-context.py`), tạo plugin
shim, copy config, đặt `compaction.auto=false`, **thêm plugin shim vào `plugins` của
`opencode.jsonc`** và reload proxy. Credential `magpie` vẫn phải thêm một lần qua web
UI; repo không chứa key. Script **không** tạo group/model: tự tạo `group/compress`
(`routing=rotate`, `stays=off`) và thêm model trước khi nén. Config mẫu đặt
`group/compress.contextWindow` = **1.048.576**; nếu máy đã có config cũ (`262144`),
chạy `--force` hoặc sửa tay rồi restart OpenCode.

## Cấu hình đang dùng (cập nhật 2026-12-12)

`compress` toàn cục: `nudgeGrowthTokens: 100000`, `preserveRecentTokens: 28000`,
`preserveRecentMessages: 8`, `preserveRecentTools: ["read"]`, `maxSummaryLength: 30000`.
`externalSummary`: **tắt** (`enabled: false`) — máy tham chiếu dùng nén cục bộ; khi bật
lại, target `magpie/group/compress`, `targetTimeoutMs: 300000`,
`totalTimeoutMs: 600000`, `maxSummaryBytes: 131072`, `concurrency: 8`.
Provider `group/compress`:
`contextWindow: 1048576`, `outputTokens: 32768`; `hy4flash-free`: `contextWindow: 960000`,
`outputTokens: 32768`.

Per-model (merge global → provider → model):

| Model | nudge | preserve tokens | msgs | max context | summary cap | ghi chú |
|---|---:|---:|---:|---:|---:|---|
| `group/leader` | 30k | 40k | 8 | 18% | 30k | FreePi nhận tối đa 1,5 MB; xem lỗi 2026-12-01 và 2026-12-07 |
| `group/review` | 40k | 32k | 6 | 18% | 30k | `neverPreserveRecentTools: []`, `preserveRecentTools: ["bash"]` |
| `group/reviewplan` | 40k | 32k | 6 | 18% | 30k | như review |
| `group/coder` | 40k | 40k | 6 | 18% | 30k | |
| `group/tester` / `tester-2` / `tester-3` | 40k | 40k | 6 | 18% | 30k | |
| `group/main`, `group/free`, `workbuddy-ai/glm-5.4`, `workbuddy-ai/hy4flash-free` | 30k | 40k | 8 | 18% | 30k | thêm 01/12: phiên mới mở bằng group/model nào cũng có trần 18% |

Các entry model thật đi cùng group được hạ theo cùng tỉ lệ (xem bảng dưới). Ngày
21/11 hạ thêm hai nấc (~20% mỗi lần) sau khi phiên build 1.4 MiB bị FreePi trả 413:
threshold thấp giúp nén trước khi body request vượt giới hạn của provider. Đã thêm
entry `freepi7/deepseek-v4.1-flash` vào nhóm coder/tester. Ngày 22/11 hạ thêm một
nấc nhỏ (~17%, leader 55%→48%, còn lại 25%→20% và 27%→22%) — mức cuối còn giữ được
khoảng đệm cho log/test; xuống nữa thì fold nhỏ liên tục, mất cache hit mà thu hồi
ít. Ngày 01/12 leader hạ hẳn (160k/24/48% → 40k/8/18%, nudge 100k → 30k) sau khi đo
93% request leader vượt giới hạn 1,5 MB của FreePi (xem mục Lỗi 2026-12-01).
Cùng ngày, toàn bộ entry FreePi-facing còn ở 20–22% hạ về 18%, và thêm entry cho
`group/main`, `group/free`, `workbuddy-ai/glm-5.4`, `workbuddy-ai/hy4flash-free`:
phiên mới mở bằng group hay model nào cũng nén ở 18% (≈183k token ≈ 1,19 MB với văn
xuôi 6,5 byte/token), thay vì 22% (≈223k token ≈ 1,45 MB — sát trần 1,5 MB). Cả 21
entry model dưới provider gateway (`http://127.0.0.1:3425/v1`) đều 18%, kể cả
`autoclaw/zai_glm-5.3-flash`, `workbuddy-ai/glm-5.4`, `workbuddy-ai/hy4flash-free` —
trước đó bốn model này không có entry nên rơi về mặc định 75% (≈750k token ≈ 2,5 MB).

### Vì sao các con số này

- **Leader 40k/8/18%** — ràng buộc thật của leader là **byte** (FreePi 1,5 MB ≈ 205k
  token), không phải cửa sổ 1M token. Vùng được giữ nguyên là hợp của "8 message gần
  nhất" và "ít nhất 40k token gần nhất"; cộng system prompt + tools (~60k) và tóm tắt
  thì sau nén còn ~115–125k token, nén ép buộc ở 18% của cửa sổ hiệu dụng (variant `max`
  → 792.576 token → ~143k token ≈ 1,0 MB). Nudge 30k để fold ngay khi có 30k token nén
  được — với 100k cũ, leader chỉ có 38k token nén được nên không bao giờ tự nén.
  Quyết định, gate và `R1..Rn` không còn dựa vào ngữ cảnh nguyên văn mà vào tóm tắt và
  Decision ledger trong plan.
- **Review/reviewplan 32k/6/18%** — thường được Leader mở session mới cho từng việc,
  nên không cần giữ quá rộng; 18% đủ cho một lần khảo sát/plan/audit. `read` được bảo
  vệ trong recent zone (`neverPreserveRecentTools: []`, `preserveRecentTools: ["bash"]`),
  `bash` vẫn nén được để log dài không phình context.
- **Coder/tester 40k/6/18%** — coder cần plan + code đang sửa; tester cần log/test
  gần nhất. Trước là 22% vì tưởng cần thêm chỗ đệm, nhưng 22% của cửa sổ 1M là 223k
  token — văn xuôi tiếng Việt dày (6,5 byte/token) ra ~1,45 MB, sát trần FreePi; 18%
  giữ nguyên vai trò mà body tối đa ~1,19 MB. Các vai này mở session mới cho từng việc
  nên hiếm khi chạm ngưỡng, hạ xuống gần như không tốn thêm lượt nén.
- **`concurrency: 8`** — 0.1.216 pool nén process-wide, tối thiểu 4; 8 đủ cho nhiều
  range song song. Range vượt slot xếp hàng, không fail.
- **`targetTimeoutMs: 300000` / `totalTimeoutMs: 600000`** — fold 150k token có thể
  lâu; target 5 phút, batch 10 phút. Đây là **thời gian chờ xếp hàng**, không phải
  payload quá lớn. Nếu vẫn `target-timeout`, đưa model nhanh lên đầu `group/compress`
  hoặc tăng tiếp.
- **`maxSummaryLength` 30k mọi vai; `maxSummaryBytes: 131072`** — summary
  dài hơn cap bị từ chối nguyên khối; cap rộng để model viết đủ chi tiết. `outputTokens:
  32768` của model nén phải đủ lớn, nếu không summary bị cắt trước cap.

### Model thật vs group id

Bili chọn entry theo **model trong request**. Khi OpenCode/magpie trả về model thật
(`workbuddy-ai/deepseek-v4.1-flash-sg`, `freepi4/deepseek-v4.1-flash`, …), entry
`group/leader`/`group/review` không còn khớp. Vì vậy config có **cả hai**:
entry `group/*` cho lúc request còn là group, và entry model thật cho lúc session
chuyển sang member. Các entry thật đang có:

`workbuddy-ai/deepseek-v4.1-flash-sg`, `xingchi/gpt-6.1-sol`, `freepi4/...`,
`freepi/...`, `freepi6/...`, `freepi7/...`, `freepi2/...`, `freepi3/...`, `freepi5/...`,
`autoclaw/zai_glm-5.3-flash`.

Nếu thêm group/model mới, thêm cả entry thật tương ứng; nếu không, session đó rơi về
global (28k preserve/8/30k) và dễ mất ngữ cảnh hơn dự kiến.

### Decision ledger

Plan phải có `## 14. Decision ledger` (decision_id, phase, scope, R, gate/expected,
status). Khi context bị nén, Leader yêu cầu `review`/`reviewplan` đọc lại ledger trong
plan; summary không còn là nguồn duy nhất cho quyết định.

## `group/compress` — target nén do người dùng tự tạo

Config trỏ `magpie/group/compress`. Repo **không** ghi ladder/model của group này; người
dùng tự tạo group (`routing=rotate`, `stays=off`) và tự thêm model. Chỉ cần group trả lời
được prompt tóm tắt. Trên máy tham chiếu group đang có
`nvidia/nemotron-3.5-super-vl-120b-a12b`, `openrouter/particle-1:free`,
`kilo/particle-1:free`, `workbuddy-ai/hy4flash-free`.

Với `rotate`, lượt nén đi qua nhiều model/acc; nếu một model 429/5xx, group chuyển model
kế tiếp. Đo cũ (Particle-1, 2026-11-17): 6 request song song, p50 6–12 s; giữ để tham
chiếu, **chưa đo lại** ladder hiện tại.

### Khi external-summary lỗi

| Log | Sửa |
|---|---|
| `target-timeout` | tăng `budget.targetTimeoutMs` (đang 300s) hoặc đưa model nhanh lên đầu `group/compress` |
| `batch-deadline` | tăng `budget.totalTimeoutMs` (đang 600s) hoặc giảm số range mỗi batch |
| `attempts=[t0:error]` | lỗi upstream (429/5xx/refusal); group/compress rotate model do bạn cấu hình |
| `External summary input exceeds the target context budget` | kiểm tra `providers.magpie.models["group/compress"].contextWindow` (phải 1.048.576) và reference; chạy `scripts/patch-billion-context.py --check`, restart OpenCode. Xem mục 2026-12-05 |
| `invalid_summary` (summary dài hơn cap) | chạy `scripts/patch-billion-context.py --check` — phải `2/2` ở **cả** `opencode-native.js` lẫn `index.js`; thiếu `index.js` thì cap nhỏ do model truyền (2.000–6.000) vẫn bị từ chối. Xem mục 2026-12-05 và 2026-12-07 |
| `unknown ref` / `startId=bNNN` | chỉ dùng `mNNNNN` hoặc block đã tồn tại; `b138` là block chưa tạo |
| summary bị từ chối vì dài | tăng `compress.maxSummaryLength` (Leader 30k, còn lại 30k) hoặc giảm `summaryMaxChars` từng range |
| `maxSummaryBytes` | tăng (tối đa 1 MiB); hiện 131072 |
| `[storage] REFUSING TO START … PROVEN CORRUPT` + `model traffic goes direct (uncompressed)` | `index.db` hỏng, proxy không chạy, request đi thẳng không nén. Đổi tên `index.db{,.chk,.lock}` thành `*.corrupt-<ngày>` rồi mở phiên mới (mục Lỗi 2026-12-01) |
| `headless.log`: `413 … the request is 2.x MB, over the 1.5 MB` | provider (FreePi) giới hạn body 1,5 MB. Hạ profile của group đó theo **byte**, không theo token; kiểm bằng `request: … outbound=` trong `bili.log` |

## Sau khi sửa config: phải reload

Server đọc config lúc khởi động. Sửa file xong phải reload: từ 0.1.216,
`POST /__bili/config/reload` nạp lại cả `compress` (`opts.compress = reloaded.compress`),
không chỉ routes/provider. Log xác nhận sau reload: `nudge idle ... interval=200000`.

```sh
curl -sS -X POST http://127.0.0.1:18788/__bili/config/reload
# {"ok":true,"count":2,"routes":["magpie","http://127.0.0.1:3425/v1"]}
```

Cổng là **18788** (proxy do native-client sinh). Nếu trả `000`/503 thì proxy đang không
khỏe: xem mục Lỗi 2026-12-01. `storage.jsonWriter` chỉ nhận khi proxy khởi động, không
áp dụng khi reload.

Không cần kill server: nó đang proxy toàn bộ request model của phiên OpenCode, kill sẽ làm
đứt phiên. Reload thay routes, provider và `compress` trong bộ nhớ.

Kiểm tra lần nén kế tiếp:

```sh
tail -5 ~/.local/state/billion-context/bili.log | grep external-summary
# completed 3/3 range(s); batch=finished result=success attempts=[t0:success]
```

Đã xác nhận end-to-end ngày **2026-11-20**: nén lại range 375 tin nhắn (~150k token)
qua `magpie/group/compress` → block `150k → 2,8k token` (summary 11.072 ký tự, dưới cap
60k), context session từ 33% xuống 16%. Trước đó 2026-11-19 đã nén range 55 tin nhắn
(~22.9k token), summary 12.221 ký tự. Nhớ đặt `max_tokens` ≥ 500 khi gọi thử trực tiếp:
model suy luận tiêu hết budget nhỏ vào reasoning token và trả `content` rỗng.

Giới hạn schema 0.1.216 (đọc từ code, không phải docs cũ): `totalTimeoutMs` và
`targetTimeoutMs` ≤ 2147483647; `maxSummaryBytes` 128–1048576; `concurrency` 1–32
(1–3 không thu nhỏ pool dưới 4).
