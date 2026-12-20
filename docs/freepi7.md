# FreePi7 — plugin riêng cho một tài khoản FreePi thứ bảy

`FreePi7` là một provider **riêng** của magpie, dùng để đăng nhập một tài khoản
FreePi **khác** với các tài khoản còn lại. Nó không phải bản sao của `freepi`
hay các FreePi khác: mã nguồn plugin nằm trong repo private
<https://github.com/Duc-Nguyen-739/FreePiLogin7>, có icon riêng, mô tả tiếng Việt,
và lưu trạng thái trong thư mục `~/.freepi7`. Plugin dùng nền
`magpie-freepi-hybrid` 0.2.0 (đăng nhập bằng trình duyệt hoặc dán Bearer token,
lease `x-session-id` bền, quota, fallback 32 model, retry 429 `concurrent`), giữ
nguyên tên **FreePi7**, icon riêng, kho riêng và tiếng Việt; riêng bản này còn
giữ guard 1 giây sau mỗi reply và retry 429 `concurrent` backoff tối đa 5 lần.

Repo đó chứa hai thứ:

| Thư mục | Nội dung |
|---|---|
| `index.mjs`, `lib/`, `package.json` | plugin magpie `magpie-freepi7-auth` → provider `freepi7` |
| `upstream/FreePi2API/` | bản sao đầy đủ mã nguồn [FreePi2API](https://github.com/ErfanBagheri404/FreePi2API) (proxy Python stdlib, **không phải** plugin magpie) |

## Cài trên máy khác

Repo là **private**. Máy mới cần đọc được repo bằng `gh` (hoặc clone sẵn), rồi cài
từ thư mục local:

```sh
gh auth login                      # tài khoản có quyền đọc Duc-Nguyen-739/FreePiLogin7
gh repo clone Duc-Nguyen-739/FreePiLogin7 ~/.local/src/FreePiLogin7
magpie plugin add ~/.local/src/FreePiLogin7
```

Nếu đã có bản clone:

```sh
git -C ~/.local/src/FreePiLogin7 pull --ff-only
magpie plugin add ~/.local/src/FreePiLogin7
```

`magpie plugin add` với cùng đường dẫn sẽ nạp lại mã plugin tại chỗ; không cần
gỡ plugin, không mất token đăng nhập.

Kiểm tra:

```sh
magpie plugin list | grep -A1 FreePi7
# /home/<bạn>/.local/src/FreePiLogin7  on
#   freepi7 (FreePi7, 28 models)  not signed in · magpie plugin login freepi7
```

`magpie providers` **chưa** hiện FreePi7 trước khi đăng nhập — xem mục
“Vì sao `magpie providers` không thấy FreePi7” bên dưới.

## Đăng nhập

Trên máy có trình duyệt:

```sh
magpie plugin login freepi7
```

Trên Cloud Shell / máy headless, dùng web UI:

1. `openmagpie`
2. Settings → Providers → Add provider → **From plugins** → **FreePi7**
3. Chọn **Đăng nhập bằng trình duyệt** (làm theo trang FreePi mở ra) hoặc
   **Dán Bearer token** (dán token `eyJ…`).

Token nằm trong `~/.config/magpie/plugin-auth.json` ở khoá `freepi7`; không đụng
token của `freepi` / `freepi2` / `freepi3` / `freepi4` / `freepi5` / `freepi6`.

## Dùng

```sh
magpie provider test freepi7 deepseek-v4.1-flash
magpie provider models freepi7 deepseek-v4.1-flash deepseek-v4.1-flash-1214
magpie group set main models+=freepi7/deepseek-v4.1-flash
```

Model hiện ra dưới dạng `freepi7/<model-id>`, ví dụ
`freepi7/deepseek-v4.1-flash`.

### Cấu hình đang dùng (sau khi đăng nhập 21/11)

Cùng kiểu sáu provider kia:

```sh
magpie provider models freepi7 deepseek-v4.1-flash deepseek-v4.1-flash-1214
magpie model spec freepi7/deepseek-v4.1-flash-1214 --reasoning-override low,medium,high,max
magpie model spec freepi7/deepseek-v4.1-flash-1214 --context 1048576 --output 943718 --vision on --reasoning low,high,max
magpie provider account-concurrency freepi7 thuylinh-coder 1
magpie provider queue freepi7 32
```

Gateway trả `freepi7/deepseek-v4.1-flash-1214` (alias model mới; id cũ
`deepseek-v4.1-flash` vẫn dùng được và cùng trỏ bản 1214) với `1048576` input /
`943718` output theo trang model FreePi và cùng ba mức reasoning `low,high,max`.
Alias 1214 do `scripts/patch-freepi-models.mjs` thêm; khi bấm **Fetch models**
plugin luôn gọi lại catalog mới (`force: true`). Đã test `magpie provider test` ✓.
Máy tham chiếu đang dùng FreePi7 ở `group/tester-2`; `setup-model-settings.sh`
đặt lại context/output/efforts và queue/slot mỗi lần chạy `finish.sh`.

## Lưu trữ tách biệt

| Thứ | Nơi lưu |
|---|---|
| Token | `~/.config/magpie/plugin-auth.json`, khoá `freepi7` |
| Session id thiết bị | `~/.freepi7/session-id` — UUID ngẫu nhiên, file `0600`, thư mục `0700` |
| Đổi chỗ lưu | `FREEPI7_HOME=/đường/dẫn/khác` |

`~/.freepi7` khác hoàn toàn `~/.freepi2`, `~/.freepi3`, `~/.freepi4`, `~/.freepi5` và `~/.freepi6`, và không
dùng chung hằng số `magpie-freepi` của plugin `freepi`. Mỗi máy cài sinh một UUID
riêng, nên hai máy không gửi cùng `x-session-id`.

magpie không cho plugin tự chọn file credential: token luôn nằm trong
`plugin-auth.json` theo provider id. Vì vậy “hai kho khác nhau” ở đây là **hai
khoá credential độc lập** cộng với **hai thư mục trạng thái độc lập**, không phải
hai file token rời.

## Vì sao `magpie providers` không thấy FreePi7

`magpie providers` chỉ liệt kê provider đã có cấu hình hoặc đã đăng nhập. Một
provider mới từ plugin, chưa có auth, chỉ hiện ở:

- `magpie plugin list` (dòng `freepi7 (FreePi7, …)`), và
- web UI `/api/providers`, mục `plugins`.

Sau khi đăng nhập thành công, `freepi7` xuất hiện trong `magpie providers` và
`magpie models`. Gateway đang chạy đọc `providers.json` động, nên route
`freepi7/*` dùng được ngay, không phải restart `magpie serve`.

## Vướng mắc đã gặp và cách xử lý

### 1. `magpie plugin add github:…` trả 404 với repo private

Đây là vướng mắc lớn nhất. Các cách sau **đều không chạy** với repo private:

```sh
magpie plugin add github:Duc-Nguyen-739/FreePiLogin7
magpie plugin add git+https://github.com/Duc-Nguyen-739/FreePiLogin7.git
GITHUB_TOKEN="$(gh auth token)" magpie plugin add github:Duc-Nguyen-739/FreePiLogin7
```

Lý do: magpie gọi bun 1.4.4 đi kèm (`~/.cache/magpie/bun/1.4.4/magpie-bun`), và
bun đổi mọi spec GitHub thành một lần tải:

```
GET https://api.github.com/repos/Duc-Nguyen-739/FreePiLogin7/tarball/
```

Lần tải đó **không gửi header `Authorization`**. Với repo public, GitHub trả
tarball; với repo private, GitHub trả `404` (cố tình không tiết lộ repo có tồn
tại hay không). Đã thử `GITHUB_TOKEN` và `GITHUB_ACCESS_TOKEN`; bun vẫn không
gửi token. `curl` cùng URL **có** token trả `302`, nên token không phải vấn đề —
vấn đề là bun không dùng token cho endpoint tarball.

Cách chạy được:

```sh
gh repo clone Duc-Nguyen-739/FreePiLogin7 ~/.local/src/FreePiLogin7
magpie plugin add ~/.local/src/FreePiLogin7
```

`gh` dùng credential helper của chính nó, nên chỉ cần `gh auth login` một lần.
`scripts/plugins.sh` của repo shell-cloud làm đúng chuỗi này và chỉ cảnh báo
(nếu thiếu quyền) thay vì làm hỏng cả bộ cài.

### 2. `git+ssh` chạy được nhưng không tiện cho máy mới

Đã thử tạo deploy key riêng, thêm vào repo, chạy `ssh-agent` rồi:

```sh
magpie plugin add git+ssh://git@github.com/Duc-Nguyen-739/FreePiLogin7.git
```

Cách này cài được, nhưng mỗi máy phải có khoá SSH riêng và phải cấu hình
`~/.ssh/config` hoặc agent. Vì vậy nó chỉ là phương án dự phòng, không phải cách
chính. Nếu dùng, đừng commit khoá; thêm public key vào repo bằng
`gh repo deploy-key add`.

### 3. Plugin đã cài nhưng chưa thấy provider

Ban đầu `magpie plugin list` thấy `freepi7`, nhưng `magpie providers` và
`magpie models` không thấy. Nguyên nhân: provider chưa có auth. Sau khi đăng
nhập, mọi thứ hiện ra. Không cần restart gateway.

### 4. Ad gate `403 {"code":"ads_required"}`

free-pi trả 403 cho completion nếu tài khoản chưa báo banner impression gần đây.
`magpie-freepi-hybrid` đã làm việc này; `magpie-free-pi` thì không, nên phải vá
bằng `scripts/patch-free-pi-ads.mjs`. FreePi7 **đã tích hợp sẵn** luồng:

```
GET /ads/next?slot=banner  →  POST /ads/impression
```

Không cần patch. Nếu completion trả 403 `ads_required`, kiểm tra log plugin và
chạy `magpie provider test freepi7 deepseek-v4.1-flash`.

### 5. Client version 426

Upstream có thể nâng `min` client version và trả `426 your free-pi-cli is below
the required minimum`. FreePi7 đọc `/client-version` và tự canh
`x-client-version` theo `latest`, không ghim số như bản `free-pi` cũ. Nếu vẫn
426, chạy `magpie plugin add ~/.local/src/FreePiLogin7` để nạp bản mới.

### 6. Bảy tài khoản trên cùng một upstream

`freepi`, `freepi2`, `freepi3`, `freepi4`, `freepi5`, `freepi6` và `freepi7` cùng gọi `api.freepi.ai`, nhưng là bảy tài khoản
khác nhau:

| Provider | Tài khoản trên máy này |
|---|---|
| `freepi` | `Duc-Nguyen-739` (Reviewer Plan) |
| `freepi2` | `huenguyen-code` |
| `freepi3` | `hoangphat-coder` |
| `freepi4` | `phucth2002-spec` |
| `freepi5` | `ngocson-coder` |
| `freepi6` | `dangtrung-coder` |
| `freepi7` | `thuylinh-coder` (Pi7 - Tester 2) |

FreePi7 tách `x-session-id`, token, thư mục trạng thái và budget. **Không tách
được IP**: nếu cả bảy đi ra cùng một địa chỉ mạng, upstream vẫn thấy chúng sau
cùng một IP, và mỗi JWT đều định danh tài khoản. Plugin không thể bảo đảm server
không phát hiện. Nếu cần khác IP, đặt proxy riêng cho FreePi7:

```sh
magpie plugin options ~/.local/src/FreePiLogin7 '{"proxy":"http://proxy-host:8080"}'
magpie plugin options ~/.local/src/FreePiLogin7 '{"direct":true}'   # bỏ proxy chain của magpie
magpie plugin options ~/.local/src/FreePiLogin7 off   # bỏ tuỳ chọn
```

Đây là biện pháp giảm khả năng bị gộp, không phải bảo đảm tuyệt đối.

### 7. Icon và mô tả

- Icon FreePi7 là SVG riêng: nền xanh lá → vàng chanh, tia chớp trắng,
  huy hiệu số **7** màu vàng. Không dùng icon của freepi.ai.
- `magpie.name` = `FreePi7`; `magpie.summary.vi` và `description` viết tiếng Việt.
- Nhãn phương thức đăng nhập chỉ có `vi`; không có bản tiếng Anh để tránh UI
  tiếng Anh hiển thị mô tả khác.
- Tên model vẫn là id gốc của upstream (`deepseek-v4.1-flash`, …) — đó là id
  kỹ thuật, không phải mô tả.

### 8. Token và bảo mật

- Token không nằm trong repo. `plugin-auth.json` và `~/.freepi7/session-id` chỉ
  nằm trên máy.
- `.gitignore` của repo chặn `node_modules/`, `auth.json`, `__pycache__/`, log.
- Không chạy `magpie` bằng `sudo`; không sửa tay `plugin-auth.json`.
- Repo private: chỉ tài khoản được mời mới đọc được. Khi chia sẻ máy, đăng xuất
  `gh` nếu không muốn người khác clone được.

## Kiểm tra nhanh

```sh
magpie plugin list | grep -A1 FreePi7
magpie providers | grep FreePi7
magpie models | grep '^freepi7/'
magpie provider test freepi7 deepseek-v4.1-flash
bash scripts/doctor.sh | grep FreePi7
```

Kỳ vọng:

```
freepi7 (FreePi7, 28 models)  signed in as <tài khoản bạn đăng nhập>
✓ FreePi7: session id riêng (~/.freepi7, quyền 600)
✓ FreePi7 đã đăng nhập
```

## Cập nhật và gỡ

```sh
git -C ~/.local/src/FreePiLogin7 pull --ff-only
magpie plugin add ~/.local/src/FreePiLogin7
```

Gỡ plugin:

```sh
magpie plugin logout freepi7     # tuỳ chọn: xoá token khỏi plugin-auth.json
magpie plugin rm ~/.local/src/FreePiLogin7
```

## Giới hạn

Đây là plugin cộng đồng **không chính thức**, dịch ngược từ `free-pi-cli`.
Upstream đổi giao thức là plugin có thể hỏng. Nó không được FreePi bảo trợ, và
việc dùng nhiều tài khoản có thể vi phạm điều khoản của FreePi; tự cân nhắc rủi
ro bị khoá tài khoản. Mã nguồn FreePi2API trong `upstream/` giữ nguyên bản quyền
của tác giả gốc.
