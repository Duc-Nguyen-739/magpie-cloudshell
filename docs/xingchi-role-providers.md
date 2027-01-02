# Tách key Xingchi theo vai: Reviewer / Reviewer Plan / Coder (không xoay key)

## Vì sao tách

Xingchi đưa ra thông báo nhắc ngường dùng client bên thứ ba / gateway cục bộ (như Magpie):

- Ưu tiên Codex CLI / Codex Desktop / Claude Code bản mới nhất nối thẳng; không khuyến
  khích proxy/relay cục bộ.
- Tự động ban với các hành vi: **chuyển đổi giao thức chéo** (`跨协议转换`, ví dụ client
  Claude gọi GPT), **xoay vòng nhiều key** (`多密钥轮询`) và **bóc/mất định danh phiên**
  (`剥离会话标识`).
- Lý do chính họ nêu: trạm công ích có hạn tính toán và cần giữ **hiệu quả tái sử dụng
  context cache**. Cùng một hội thoại nhảy qua nhiều key làm cache cũ mất tác dụng,
  buộc upstream prefill lại toàn bộ context dài.

Trước khi tách, provider `xingchi` chứa nhiều key cùng bật và các group `review`,
`reviewplan`, `coder` đều trỏ vào chung provider đó với `stays=turn`: một key vừa chạy
hội thoại Review vừa chạy ReviewPlan/Coder, còn hội thoại của một vai lại nhảy giữa
nhiều key. Đây là pattern dễ bị coi là xoay nhiều key và phá cache affinity.

Cách tách dưới đây **giảm rủi ro rõ rệt trong Magpie**, không phải bảo đảm tuyệt đối
không bị ban: muốn sát điều kiện Xingchi đưa ra nhất thì vẫn phải dùng client chính
thức nối thẳng.

## Mô hình 4 provider Xingchi

| Provider ID | Tên hiển thị trong Magpie (`name`) | Vai trò / group chính | Model chính | Số key |
|---|---|---|---|---|
| `xingchi` | Xingchi | `xingchi` chính (giữ lại cho `leader` và dùng tay) | `gpt-6.1-sol` | Chỉ nên bật 1 key |
| `reviewer` | **Reviewer** (CLI hiện `Reviewer custom`) | `group/review` | `gpt-6.1-sol` | **1 API key riêng** |
| `reviewer-plan` | **Reviewer Plan** (CLI hiện `Reviewer Plan custom`) | `group/reviewplan` | `gpt-6.1-sol` | **1 API key riêng** |
| `coder` | **Coder** (CLI hiện `Coder custom`) | `group/coder` | `gpt-6.1-sol` | **1 API key riêng** |

Lưu ý:

- Magpie **chặn hai provider dùng chung một API key** (`already added with that key`).
  Vì vậy bắt buộc dùng **3 API key thật khác nhau** cho 3 provider vai (và khác cả key
  đang đặt trên `xingchi` chính nếu bạn muốn chúng hoàn toàn tách biệt). Key tạm khi
  script tạo cũng được đặt **khác nhau** cho từng provider vì lý do này.
- Nếu các key thuộc các **tài khoản Xingchi độc lập** thì cô lập càng sạch (mỗi tài
  khoản chỉ thấy một loại hội thoại). Nếu các key chỉ là nhiều key/ví trong cùng một
  tài khoản ngường dùng thì server vẫn biết cùng chủ — nhưng không trộn phiên và không
  nhảy key vẫn có ích cho cache.

### Tên id cũ và tự động migrate

Bản repo trước dùng id `xingchi-reviewer`, `xingchi-reviewer-plan`, `xingchi-coder`
(tên hiển thị `Xingchi Reviewer`…). Máy tham chiếu hiện dùng id gọn
**`reviewer`, `reviewer-plan`, `coder`** với tên hiển thị **Reviewer / Reviewer Plan /
Coder**.

Khi chạy `scripts/setup-xingchi-role-providers.sh` trên máy đã cài bản cũ (còn provider
id `xingchi-reviewer`… mà chưa có `reviewer`…), script **tự đổi id bằng lệnh chính thức**
`magpie provider set <id-cũ> id=<id-mới> name=<tên-mới> icon=openai`:

- **Giữ nguyên API key thật** đã lưu và trạng thái bật/tắt của provider.
- Magpie tự ghi `was: ["<id-cũ>"]` và **tự chuyển** mọi tham chiếu `<id-cũ>/<model>`
  trong `groups[].members`, `groups[].fast` và `settings.json` (`modelAPIs`,
  `modelTiers`, …) sang `<id-mới>/<model>` — **không reset ladder group**.
- Sau bước đổi id, script tiếp tục đồng bộ các cài đặt kỹ thuật bên dưới (không đụng key).

## Cài đặt được đồng bộ

Script [`scripts/setup-xingchi-role-providers.sh`](../scripts/setup-xingchi-role-providers.sh)
đặt cho cả 3 provider vai (và script `setup-xingchi-provider.sh` áp cùng nguyên tắc cho
`xingchi` chính):

- Icon `openai`, `name` lần lượt `Reviewer`, `Reviewer Plan`, `Coder`, expose model
  `gpt-6.1-sol` (đổi model khác lúc chạy bằng biến môi trường `XINGCHI_ROLE_MODEL`).
- Endpoint `responses=https://api.xingchiapi.com`, `stream=only`, ghim model API
  `responses` (`magpie model api <pid>/gpt-6.1-sol responses` — OpenCode gọi Responses
  → magpie chuyển Responses → **không đổi chéo giao thức Claude→GPT**).
- Header preset Codex CLI: `User-Agent: codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64)
  Apple_Terminal/455`, `originator: codex_cli_rs`, `version: 0.167.0` (cần thiết để qua
  cổng `client_not_allowed` của relay).
- `routing=order` — **không** dùng `routing=rotate` (không xoay vòng key).
- `limit-rest=both` + `limit-rest-cap=5m` — khi bị 429 thì cho key nghỉ tối đa 5 phút
  và để group chuyển sang fallback tiếp theo.
- `retry-in-place=no`, `retries count=0` — không tự bắn lại cùng key khi bận/429.
- Model `gpt-6.1-sol` đặt tier `ultrafast` (`magpie model tier <pid>/gpt-6.1-sol ultrafast`,
  khớp `modelTiers` trên máy tham chiếu); giá/context/output/efforts mặc định lấy từ
  catalog/models.dev (context 922k, output 128k, efforts `low,medium,high,xhigh,max`).
- Giá/spec `gpt-6.3-astra` và ghim `responses` + tier `ultrafast` cho `gpt-6.1-sol` được
  đồng bộ qua `scripts/setup-model-settings.sh` cho cả 4 provider ID `xingchi`,
  `reviewer`, `reviewer-plan`, `coder` (kể cả khi provider vai đang `off`).
- Middleware `xingchi-cache-key` mặc định chạy trên **cả 4 provider ID mới** (`xingchi`,
  `reviewer`, `reviewer-plan`, `coder` — xem [`docs/xingchi-cache-key.md`](xingchi-cache-key.md)).
  Script `setup-xingchi-cache-key.sh` cũng tự thay 3 id cũ trong `options.providers`
  đang lưu trong `plugins.json` bằng 3 id mới để middleware không bị sót sau khi rename.

### Khi `--wire-groups` chạy

Chỉ chạy khi bạn chủ động truyền `--wire-groups` (**không** chạy trong `finish.sh` hay
`plugins.sh`, nên các bước cài thường không reset ladder đã sửa):

- `review` ← `reviewer/gpt-6.1-sol`, `reviewplan` ← `reviewer-plan/gpt-6.1-sol`,
  `coder` ← `coder/gpt-6.1-sol`.
- `<provider-vai>/<model>` được đưa lên **đầu tiên** trong `members` (khớp máy tham
  chiếu). Các member cũ của `xingchi/` chung và của id cũ (`xingchi-reviewer/`,
  `xingchi-reviewer-plan/`, `xingchi-coder/`) của vai đó được gỡ khỏi `members` để
  không fallback nhầm về key chung; các fallback ngoài Xingchi chung (WorkBuddy,
  KeyRuo, FreePi, Pi…) được giữ nguyên và giữ nguyên thứ tự tương đối.
- Đặt `stays=session` cho ba group vai: một hội thoại giữ key đã trả lởi nó suốt phiên
  (chỉ đổi khi key hết quota/phải rest). Muốn nghiêm ngặt hơn nữa — không đổi key kể cả
  khi hết cap — có thể đặt `stays=strict` thủ công.
- `fast` của group có `<provider-vai>/<model>` (giống máy tham chiếu, `magpie groups`
  hiển thị `<pid>/gpt-6.1-sol:fast`); `ultra` **không** thêm provider vai.
- Không đụng `levels`, `classifier`, `effort` của group (`setup-groups.sh` vẫn quản
  phần rule/classifier khi chạy `finish.sh`).
- Provider nào còn **key tạm** thì sau khi wire được đưa về **`off`**, nên Magpie ghi
  `not served: … is off` và bỏ qua ngay — **không gửi request 401 giả lên Xingchi**.
  Ngay khi bạn dán key thật và bật provider lên (`on`), member trong group tự có tác
  dụng mà không cần sửa lại ladder.

## Turn Guard đã gỡ — xử lý trần 105 lượt thế nào

Plugin `magpie-turn-guard` (百轮守护, tên cũ `xingchi-turn-guard`) **đã được gỡ khỏi máy
và loại khỏi bộ cài của repo**: `plugins.sh`/`finish.sh` không cài nó, script và tài
liệu cài đặt riêng của nó đã xoá. Đừng chạy `magpie plugin add` cài lại nếu không có
yêu cầu mới từ chủ máy.

Không dùng Turn Guard thì hãy nhớ giới hạn upstream thật đã đo được:

- XingChi và KeyRuo chặn ở **105 lượt model** của phiên upstream:
  `HTTP 400`, code `session_turn_limit_exceeded`
  (`当前会话模型已回复 105 轮，达到上限`).
- Thông báo lỗi của XingChi ghi rõ: Codex thì dùng `/compact`, **client khác hãy tạo
  hội thoại mới**. Trên OpenCode, `/compact` gửi kèm lịch sử đã dài cũng có thể tiếp tục
  bị 400 (đã xảy ra thực tế).
- Vì vậy khi một phiên đã dính `105 model turns`:
  1. **Không** STEER `"tiếp tục"` vào đúng session đó — gửi tiếp chỉ lỗi lại ngay.
  2. **Không** để nó fallback mang nguyên lịch sử quá tải sang key Xingchi khác.
  3. **Mở session mới** với handoff rút gọn (trạng thái đã kiểm chứng, file/artifact +
     hash, phần việc còn lại) — đúng quy trình trong skill `leader-ops`. Chia phase
     lớn thành part nhỏ có handoff để không chạm trần 105 lượt giữa chừng.

## Dán API key trên máy mới / máy chưa có key

Có hai cách dán key (API key **không nằm trong repo**):

### Cách 1 — CLI (khuyến nghị, tự đặt key + bật provider trong 1 lệnh)

Chạy từng lệnh và dán key khi được hỏi (hoặc pipe vào stdin, không lộ vào shell history):

```bash
bash scripts/login.sh reviewer
bash scripts/login.sh reviewer-plan
bash scripts/login.sh coder
```

Hoặc qua stdin / biến môi trường (mỗi lệnh chỉ gán cho đúng provider đó):

```bash
printf '%s\n' '<API_KEY_REVIEWER>' | bash scripts/login.sh reviewer --no-finish
printf '%s\n' '<API_KEY_REVIEWPLAN>' | bash scripts/login.sh reviewer-plan --no-finish
printf '%s\n' '<API_KEY_CODER>' | bash scripts/login.sh coder --no-finish
```

`login.sh` cũng vẫn nhận alias id cũ (`xingchi-reviewer`, `xingchi-reviewer-plan`,
`xingchi-coder`) và tự ánh xạ sang `reviewer`/`reviewer-plan`/`coder`.

Script sẽ: đồng bộ provider (và migrate id cũ nếu còn), lưu key (`magpie provider key`),
**bật provider** (`magpie provider on`), làm mới danh sách model (`magpie provider refresh`),
rồi chạy `finish.sh` nếu không truyền `--no-finish`.

Nếu lệnh báo không lưu được key và bạn chắc key đúng: kiểm tra xem key đó đã được một
provider Xingchi khác dùng chưa — Magpie từ chối trùng key giữa các provider.

### Cách 2 — Web UI Magpie

1. Chạy `openmagpie` và mở link có sẵn key.
2. Vào **Settings → Providers**, tìm lần lượt **Reviewer** (`Reviewer custom`),
   **Reviewer Plan** (`Reviewer Plan custom`), **Coder** (`Coder custom`).
3. Dán API key thật vào ô API key, **đảm bảo chỉ có 1 key** trong provider, rồi **bật
   (switch on)** provider đó lên. Lưu ý: chỉ dán key khi provider đang tắt thì provider
   vẫn ở trạng thái tắt — phải bật lên thì group mới dùng được.

Kiểm tra sau khi dán đủ:

```bash
bash scripts/setup-xingchi-role-providers.sh --check
bash scripts/setup-xingchi-cache-key.sh --check
magpie groups
```

## Máy khác đồng bộ từ repo

Sau khi `git pull` bản repo có script này:

```bash
# 1. Tạo/cập nhật các provider custom (tự migrate id cũ xingchi-reviewer... → reviewer...
#    nếu có; provider mới chưa có key sẽ off chờ key), đồng bộ cache-key middleware cho
#    đúng 4 provider ID mới; KHÔNG cài Turn Guard và KHÔNG reset ladder group.
bash scripts/plugins.sh

# 2. Dán 3 API key riêng (mỗi lệnh tự bật provider sau khi lưu key; bỏ qua nếu provider
#    đã có sẵn key thật từ bản migrate):
bash scripts/login.sh reviewer
bash scripts/login.sh reviewer-plan
bash scripts/login.sh coder

# 3. Nối 3 group vai vào provider Xingchi riêng của nó (một lần; idempotent):
bash scripts/setup-xingchi-role-providers.sh --wire-groups

# 4. Đồng bộ nốt settings/model và kiểm tra; không reset ladder group:
bash scripts/finish.sh
```

Nếu máy khác chưa dán key thật cho các provider vai thì bỏ qua bước 2 — các group
sẽ tự bỏ qua provider đang `off` và chạy theo các thành viên fallback còn lại cho tới
khi bạn dán key thật. Muốn chỉ chạy riêng lẻ từng vai trên provider Xingchi của nó (như
máy tham chiếu đang tắt bớt fallback trong group), bạn tắt các member fallback đó
trong group trên web UI Magpie; repo không tự tắt ladder của bạn.
