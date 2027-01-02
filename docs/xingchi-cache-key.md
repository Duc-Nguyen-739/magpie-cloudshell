# Middleware Xingchi Session Cache Key (`magpie-xingchi-cache-key`)

Middleware gateway thuần của magpie (hook `onProvider`, chạy bằng engine **moejs**
ngay trong tiến trình magpie) giúp giảm lỗi **HTTP 400 `session history turn
regression / prefix sliding-window rewrite`** (mã nội bộ `session_turn_limit_exceeded`)
cỦa relay **Xingchi** khi chạy nhiều subagent song song. Áp dụng mặc định cho 4
provider Xingchi: `xingchi` chính và 3 provider tách key theo vai
(`reviewer`, `reviewer-plan`, `coder` — xem
[`docs/xingchi-role-providers.md`](xingchi-role-providers.md)).

## Nguyên nhân và cách xử lý

OpenCode tính session affinity `gt = parentID ?? id` và dùng `gt` cho
`prompt_cache_key` lẫn header phiên chung của request. Vì vậy mọi **subagent**
(`review`, `reviewplan`, …) được sinh từ **cùng một session cha** đều gửi lên relay
**cùng một `prompt_cache_key`**, dù lịch sử hội thoại của mỗi subagent khác nhau.
Bộ chống "viết lại lịch sử" của Xingchi thấy cùng khóa mà tiền tố/số lượt hội thoại
khác đi trên tài khoản upstream sẽ chặn 400; magpie đổi key khác thường cứu được
phần lớn, nhưng đôi khi các key cùng nằm trong cooldown ngắn nên trả 400 về OpenCode
làm subagent kết thúc với `state="error"`.

Middleware này can thiệp đúng một trường **`body.prompt_cache_key`** khi magpie sắp
gửi request tới provider **`xingchi`**:

```
prompt_cache_key mới = prompt_cache_key gốc (đã lọc tag cũ) + "-k" + hash16(mở đầu hội thoại)
```

Trong đó `mở đầu hội thoại` = `body.instructions` (tối đa 16 KB đầu) + các item user
ở đầu `body.input` (dừng trước item assistant/function_call đầu tiên, tối đa 16 item
hoặc 32 KB).

- **Mỗi subagent một khóa:** các subagent có brief/task mở đầu khác nhau (hoặc khác
  instructions) có hash khác nhau nên không còn đạp lên trạng thái phiên của nhau.
- **Cache trong từng session vẫn nóng:** các lượt gọi tool tiếp theo của cùng một
  subagent có phần mở đầu không đổi nên `prompt_cache_key` giữ nguyên suốt phiên.
- **Tương thích nén ngữ cảnh:** khi lịch sử bị nén/gấp làm thay đổi phần mở đầu,
  hash đổi theo -> Xingchi nhìn thấy khóa mới thay vì báo viết lại lịch sử trên
  khóa cũ. Đuôi epoch `-epN` nếu có sẵn trong khóa cũ vẫn được giữ nguyên.
- **An toàn với contract của magpie:** luôn trả object mới (không bao giờ trả `null`),
  idempotent (chạy lại nhiều lần không nối đuôi chồng nhau), tối đa **64 ký tự**,
  fail-open (mọi ngoại lệ -> trả `undefined` để magpie gửi nguyên body cũ), không
  `console.log` ồn ào, bỏ qua endpoint `/compact`.
- **Không đụng gì khác:** không sửa `input`/`instructions`/`model`, không đổi API key
  hay header xác thực, không đổi quota/RPM/concurrency của tài khoản. Mặc định chỉ áp
  dụng cho 4 provider ID `xingchi`, `reviewer`, `reviewer-plan`,
  `coder` — **không** chạy lên `omni`, `keyruo` hay provider khác.

### Trường hợp chạy 3 session cùng provider

- **3 session chat độc lập (3 tab chat, không có session cha):** OpenCode vốn đã cho
  mỗi session một `prompt_cache_key` khác nhau. Middleware chỉ gắn thêm hash của phần
  mở đầu của chính nó — khóa vẫn khác nhau giữa 3 session và ổn định trong từng
  session, không ảnh hưởng cache hữu ích, quota hay tốc độ.
- **3 subagent cùng do 1 Leader sinh:** được tách khỏi khóa chung của Leader thành 3
  khóa riêng. Cache trong mỗi subagent vẫn dùng bình thường; chỉ không còn lẫn trạng
  thái phiên giữa 3 hội thoại vốn khác nội dung.

### Giới hạn biết trước

- Middleware `onProvider` của magpie chạy trong moejs và **không nhận HTTP header**
  của client (`ctx` chỉ có `protocol`, `model`, `stream`, `path`, `agent`, `caller`,
  `options`, `state` và `ctx.provider` ở `onProvider`), nên plugin không đọc trực tiếp
  `x-opencode-session-id` được. Nếu hai request có `prompt_cache_key` gốc, `instructions`
  và toàn bộ các lượt user mở đầu **giống hệt từng byte**, chúng sẽ có cùng khóa sau
  biến đổi (thực tế hiếm vì brief của mỗi subagent chứa nhiệm vụ/`decision_id` riêng).
- Đây không phải cách xử lý lỗi HTTP 200 đứt stream của **Omni** hay lỗi WebSocket
  `1012` của **KeyRuo**. Cấu hình Omni/KeyRuo và ladder group không bị script này đổi.
- Khi chạy `magpie plugin add` với tên/đường dẫn chứa chữ `xingchi`, CLI của magpie có
  thể in thêm dòng cảnh báo chung của hãng về việc dùng local gateway; script đã chạy
  câu lệnh này qua CLI chính thức của magpie và chỉ đăng ký middleware cục bộ.

## Cài đặt trên máy đã có sẵn magpie (khuyến nghị cho agent)

Không cần chạy cả `scripts/plugins.sh` (vốn còn cài/cập nhật các provider plugin
khác). Chỉ cần chạy đúng script đơn lẻ, idempotent này:

```sh
cd <thư-mục-repo-magpie-cloudshell>
git pull --ff-only        # nếu đang ở checkout dùng chung thì kiểm tra trạng thái repo trước
bash scripts/setup-xingchi-cache-key.sh
bash scripts/setup-xingchi-cache-key.sh --check
```

Script làm 4 việc:

1. Copy `package.json` và `xingchi-cache-key.middleware.js` từ
   `middlewares/xingchi-cache-key/` trong repo sang
   `~/.local/share/magpie/middlewares/xingchi-cache-key/` (nguyên tử qua file tạm +
   `mv`, chỉ ghi khi nội dung thay đổi).
2. Gọi `magpie plugin add --yes <thư-mục-đích>` nếu đường dẫn đích chưa có trong
   `plugins.json` (chỉ đọc `plugins.json` để kiểm tra, không bao giờ ghi tay file
   cấu hình của magpie).
3. Đặt `options.enabled=true` và bảo đảm `options.providers` chứa đủ 4 ID
   `["xingchi", "reviewer", "reviewer-plan", "coder"]`
   qua `magpie plugin options` nếu đang lệch (giữ nguyên các key phụ và provider
   bổ sung khác nếu bạn tự thêm; tự thay các ID cũ `xingchi-reviewer`,
   `xingchi-reviewer-plan`, `xingchi-coder` còn sót sau khi rename provider
   bằng 3 ID mới tương ứng).
4. Gọi `magpie plugin on` nếu plugin đang tắt.

**Không cần restart gateway, OpenCode hay OpenChamber:** magpie tự kiểm tra file
plugin mỗi giây và nạp lại module mới; các request mới đi
qua middleware mới ngay, request đang chạy dở tiếp tục hoàn tất trên bản cũ trong
bộ nhớ. Vì plugin thuần middleware (`package.json` không có `main`/`exports`) nó
không chạy trong Bun plugin host và không đụng tới OpenCode plugin nào.

Với máy cài mới từ đầu, `bootstrap.sh` → `scripts/plugins.sh` đã gọi sẵn
`setup-xingchi-cache-key.sh`, nên plugin được cài tự động cùng bộ plugin khác.

## Kiểm tra và gỡ

```sh
# Kiểm tra (chỉ đọc)
bash scripts/setup-xingchi-cache-key.sh --check
magpie plugin list | grep -A1 'xingchi-cache-key'
magpie plugin options "$HOME/.local/share/magpie/middlewares/xingchi-cache-key"
```

Thay đổi tùy chọn (nếu muốn mở rộng sang provider relay khác tự chịu trách nhiệm):

```sh
magpie plugin options "$HOME/.local/share/magpie/middlewares/xingchi-cache-key" \
  '{"enabled":true,"providers":["xingchi","reviewer","reviewer-plan","coder"]}'
```

Gỡ hẳn (hot-reload trong ~1 giây, không cần restart gateway):

```sh
magpie plugin rm "$HOME/.local/share/magpie/middlewares/xingchi-cache-key"
rm -rf "$HOME/.local/share/magpie/middlewares/xingchi-cache-key"
```

## Kiểm thử trong repo

```sh
python3 -m unittest tests.test_xingchi_cache_key -v
```

Test bao gồm:
- Hợp đồng cấu hình `package.json` (thuần middleware cho magpie, không host entry)
  và việc `scripts/plugins.sh` gọi script.
- Chạy thật code JS bằng `node` trên nhiều kịch bản: tách khóa subagent, ổn định
  qua nhiều lượt tool call, giữ đuôi `-epN` legacy, mặc định áp cho cả 4 provider
  Xingchi (`xingchi` + 3 provider vai), trần 64 ký tự, idempotent,
  không đụng `omni`/`keyruo`, tôn trọng `enabled:false`/`providers`/`/compact`,
  fail-open trên input lạ.
- Chạy script cài đặt bằng `magpie` CLI thật trong **thư mục `HOME` tạm cô lập**
  (không đụng `~/.config/magpie` thật): cài lần đầu, idempotent lần hai, `--check`,
  phục hồi khi plugin bị tắt hoặc file bị lệch.
