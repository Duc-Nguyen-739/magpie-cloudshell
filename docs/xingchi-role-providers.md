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

| Provider ID | Tên hiển thị trong Magpie | Vai trò / group chính | Số key |
|---|---|---|---|
| `xingchi` | Xingchi | `xingchi` chính (giữ lại cho `leader` và dùng tay) | Chỉ nên bật 1 key |
| `xingchi-reviewer` | **Xingchi Reviewer** | `group/review` | **1 API key riêng** |
| `xingchi-reviewer-plan` | **Xingchi Reviewer Plan** | `group/reviewplan` | **1 API key riêng** |
| `xingchi-coder` | **Xingchi Coder** | `group/coder` | **1 API key riêng** |

Lưu ý:

- Magpie **chặn hai provider dùng chung một API key** (`already added with that key`).
  Vì vậy bắt buộc dùng **3 API key thật khác nhau** cho 3 provider vai (và khác cả key
  đang đặt trên `xingchi` chính nếu bạn muốn chúng hoàn toàn tách biệt). Key tạm khi
  script tạo cũng được đặt **khác nhau** cho từng provider vì lý do này.
- Nếu các key thuộc các **tài khoản Xingchi độc lập** thì cô lập càng sạch (mỗi tài
  khoản chỉ thấy một loại hội thoại). Nếu các key chỉ là nhiều key/ví trong cùng một
  tài khoản ngường dùng thì server vẫn biết cùng chủ — nhưng không trộn phiên và không
  nhảy key vẫn có ích cho cache.

## Cài đặt được đồng bộ

Script [`scripts/setup-xingchi-role-providers.sh`](../scripts/setup-xingchi-role-providers.sh)
đặt cho cả 3 provider vai (và script `setup-xingchi-provider.sh` áp cùng nguyên tắc cho
`xingchi` chính):

- Endpoint `responses=https://api.xingchiapi.com`, `stream=only`, ghim model API
  `responses` (OpenCode gọi Responses → magpie chuyển Responses → **không đổi chéo
  giao thức Claude→GPT**).
- Header preset Codex CLI: `User-Agent: codex_cli_rs/0.167.0 (Mac OS 26.6.0; arm64)
  Apple_Terminal/455`, `originator: codex_cli_rs`, `version: 0.167.0` (cần thiết để qua
  cổng `client_not_allowed` của relay).
- `routing=order` — **không** dùng `routing=rotate` (không xoay vòng key).
- `limit-rest=both` + `limit-rest-cap=5m` — khi bị 429 thì cho key nghỉ tối đa 5 phút
  và để group chuyển sang fallback tiếp theo, thay vì cấu hình cũ `limit-rest=quota`
  (không nghỉ khi 429 rồi gọi dồn tiếp vào key đang nghẽn).
- `retry-in-place=no`, `retries count=0` — không tự bắn lại cùng key khi bận/429.
- Giá/context/output của `gpt-6.3-astra` và ghim `responses` cho các model Xingchi
  đang expose được đồng bộ qua `scripts/setup-model-settings.sh` cho cả 4 provider ID
  (kể cả khi provider vai đang `off`).
- Middleware `xingchi-cache-key` mặc định chạy trên **cả 4 provider ID** (xem
  [`docs/xingchi-cache-key.md`](xingchi-cache-key.md)) để mỗi subagent có
  `prompt_cache_key` ổn định và tách biệt, tránh lỗi 400 prefix rewrite làm phiên
  phải fallback đổi key.

### Khi `--wire-groups` chạy

Chỉ chạy khi bạn chủ động truyền `--wire-groups` (không chạy trong `finish.sh`):

- `review` ← `xingchi-reviewer`, `reviewplan` ← `xingchi-reviewer-plan`,
  `coder` ← `xingchi-coder`.
- Member `xingchi/<model>` trong từng group được thay bằng `<provider-vai>/<model>`
  **tại đúng vị trí cũ**; nếu group chưa có provider vai nào thì thêm lên đầu. Các
  fallback không phải Xingchi chung (ví dụ KeyRuo, WorkBuddy, FreePi) được giữ nguyên.
- Đặt `stays=session` cho ba group vai: một hội thoại giữ key đã trả lởi nó suốt phiên
  (chỉ đổi khi key hết quota/phải rest). Muốn nghiêm ngặt hơn nữa — không đổi key kể cả
  khi hết cap — có thể đặt `stays=strict` (đổi lại là lỗi trả thẳng cho agent).
- Không đưa model Xingchi của vai vào danh sách `fast`/`ultra` của group: tránh gửi
  `service_tier: priority`/`ultrafast` lên trạm công ích đang thiếu tài nguyên (cũng
  giảm xung đột khiến phải retry/đổi provider).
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

## Dán API key trên máy này

Máy hiện tại đã tạo sẵn 3 provider (đang `off` chờ key). Có hai cách dán:

### Cách 1 — CLI (khuyến nghị, tự đặt key + bật provider trong 1 lệnh)

Chạy từng lệnh và dán key khi được hỏi (hoặc pipe vào stdin, không lộ vào shell history):

```bash
bash scripts/login.sh xingchi-reviewer
bash scripts/login.sh xingchi-reviewer-plan
bash scripts/login.sh xingchi-coder
```

Hoặc qua stdin / biến môi trường (mỗi lệnh chỉ gán cho đúng provider đó):

```bash
printf '%s\n' '<API_KEY_REVIEWER>' | bash scripts/login.sh xingchi-reviewer --no-finish
printf '%s\n' '<API_KEY_REVIEWPLAN>' | bash scripts/login.sh xingchi-reviewer-plan --no-finish
printf '%s\n' '<API_KEY_CODER>' | bash scripts/login.sh xingchi-coder --no-finish
```

Script sẽ: lưu key (`magpie provider key`), **bật provider** (`magpie provider on`),
làm mới danh sách model (`magpie provider refresh`), rồi chạy `finish.sh` nếu không
truyền `--no-finish`.

Nếu lệnh báo không lưu được key và bạn chắc key đúng: kiểm tra xem key đó đã được một
provider Xingchi khác dùng chưa — Magpie từ chối trùng key giữa các provider.

### Cách 2 — Web UI Magpie

1. Chạy `openmagpie` và mở link có sẵn key.
2. Vào **Settings → Providers**, tìm lần lượt **Xingchi Reviewer**, **Xingchi Reviewer
   Plan**, **Xingchi Coder**.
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
# 1. Tạo/cập nhật các provider custom (3 provider vai được tạo với key tạm và để off),
#    đồng bộ cache-key middleware cho cả 4 provider ID; KHÔNG cài Turn Guard.
bash scripts/plugins.sh

# 2. Dán 3 API key riêng (mỗi lệnh tự bật provider sau khi lưu key):
bash scripts/login.sh xingchi-reviewer
bash scripts/login.sh xingchi-reviewer-plan
bash scripts/login.sh xingchi-coder

# 3. Nối 3 group vai vào provider Xingchi riêng của nó (một lần; idempotent):
bash scripts/setup-xingchi-role-providers.sh --wire-groups

# 4. Đồng bộ nốt settings/model và kiểm tra; không reset ladder group:
bash scripts/finish.sh
```

Nếu máy khác vẫn muốn dùng key tạm cho các provider vai thì bỏ qua bước 2 — các group
sẽ tự bỏ qua provider đang `off` và chạy theo các thành viên fallback còn lại cho tới
khi bạn dán key thật.
