# Đăng nhập 星驰 Xingchi (plugin) trên Cloud Shell / máy headless

Plugin [`magpie-plugin-xingchi`](https://github.com/2228293026/magpie-plugin-xingchi)
(`github:2228293026/magpie-plugin-xingchi`, provider id **`xingchi-plugin`**) có 3 cách
đăng nhập:

| Cách | Dùng được model | Tự điểm danh / đọc hạn mức |
|---|---|---|
| Chrome trên máy chạy magpie (browser login) | ✅ | ✅ |
| API key (`sk-…`) | chỉ model của key đó (tài khoản nhóm GPT公益: 1 model) | ❌ |
| **Xingchi 网页令牌** (`auth_token` + `refresh_token` của panel) | ✅ (theo nhóm/key panel) | ✅ |

Trên Cloud Shell / máy headless, cách browser login **không dùng được**: plugin mở
Chrome trên máy chạy magpie, mà Cloud Shell không có màn hình; thử dựng Chrome dưới Xvfb
thì Cloudflare Turnstile vẫn trả `Verification failed` (IP datacenter / môi trường
headless). Vì vậy repo dùng **cách 3 — 网页令牌** qua một trang local + tunnel công khai.

Script: `scripts/xingchi-link.sh` + `scripts/xingchi-login.mjs`.

## Vì sao cần cloudflared tunnel

Link Cloud Shell preview (`https://3456-<WEB_HOST>/`) hoạt động khi bạn **mở trang**
(top-level navigation, trình duyệt gửi cookie Google). Nhưng khi userscript / Console
trên `xingchiapi.com` gọi `fetch()` sang preview, đó là cross-origin request:

- `fetch` mặc định không gửi cookie Google (và Safari chặn cookie bên thứ ba), nên
  Cloud Shell preview trả `302` sang trang đăng nhập Google — request **không bao giờ
  tới server local**;
- vì vậy script tự mở một **cloudflared quick tunnel** (`https://<random>.trycloudflare.com`)
  trỏ vào server local (cổng 3456). URL tunnel công khai, không cần cookie, nên POST
  token từ `xingchiapi.com` tới thẳng server.

Script tự tải `cloudflared` vào `~/.local/bin/cloudflared` nếu chưa có (Linux amd64 /
arm64). Tunnel và URL đổi mỗi lần chạy lại script.

## Cài plugin (máy mới)

```sh
magpie plugin add github:2228293026/magpie-plugin-xingchi
```

`scripts/xingchi-link.sh` cũng tự kiểm tra và cài plugin nếu còn thiếu. Sau khi đăng
nhập, provider xuất hiện với id `xingchi-plugin` (tách khỏi custom provider `xingchi`
nếu máy đã có record API key).

## Chạy trang đăng nhập

```sh
bash scripts/xingchi-link.sh            # mở trang, in link tunnel https://…trycloudflare.com/?k=…
bash scripts/xingchi-link.sh --status   # còn sống không, in lại link
bash scripts/xingchi-link.sh --watch    # chờ tới khi đăng nhập xong
bash scripts/xingchi-link.sh --cancel   # tắt trang + tunnel
```

Link sống **30 phút**. Trang có `?k=<token>` bí mật; đừng chia sẻ link công khai.

## Cách 1 — iPhone: Safari + tiện ích Userscripts (khuyên dùng)

> **Chrome trên iPhone không làm được**: Chrome iOS không chạy extension/Console, app
> Phím tắt `Run JavaScript on Web Page` chỉ chạy trên Safari, và CSP của
> `xingchiapi.com` (`script-src` không có `unsafe-inline`) chặn bookmarklet
> `javascript:`. Cần mở **Safari một lần** để gửi token; xong quay lại Chrome bình
> thường.

Cài đặt Safari một lần:

1. App **Userscripts** (App Store, miễn phí) — cài và bật trong
   **Cài đặt → Safari → Phần mở rộng → Userscripts → Cho phép**; vào
   **Cài đặt → Safari → Phần mở rộng → Userscripts**, đặt quyền trang web
   **Cho phép** (hoặc Cho phép trên mọi trang web).
2. Mở link tunnel trên iPhone (Safari hoặc Chrome đều được), bấm **Copy userscript**.
3. Mở app **Userscripts** → **+** (New Script) → dán toàn bộ mã → đặt tên
   `Xingchi magpie` → Save.
4. Mở **Safari** → `https://xingchiapi.com` → đăng nhập tài khoản Xingchi (email/mật
   khẩu + Turnstile, hoặc Continue with Linux.do). Nếu Safari hỏi quyền tiện ích cho
   `xingchiapi.com` thì chọn **Allow**.
5. Vào dashboard / tải lại trang. Userscript đọc `localStorage` (`auth_token`,
   `refresh_token`, `auth_user`, `token_expires_at`) và POST JSON về
   `https://<tunnel>/token?k=…`; server chạy `magpie plugin login xingchi 3` và trang
   local chuyển **✓ Đã đăng nhập** kèm email.

Lưu ý:

- Userscript có **2 dòng `@match`**: `https://xingchiapi.com/*` và
  `https://api.xingchiapi.com/*`. Trang API Keys của panel nằm ở
  `api.xingchiapi.com`; thiếu dòng thứ hai thì script không chạy khi bạn đang ở
  subdomain đó.
- **Mỗi phiên `xingchi-link.sh` có tunnel URL và `k` mới** → phải bấm **Copy
  userscript** và dán lại mã mới vào Userscripts (hoặc chỉ sửa URL trong `fetch`).
  Userscript cũ trỏ URL cũ sẽ không gửi được.
- Nếu Userscripts chưa chạy: kiểm tra quyền trang web trong Cài đặt → Safari → Phần
  mở rộng → Userscripts (phải là **Cho phép**), rồi **tải lại** trang
  `xingchiapi.com/dashboard` (không chỉ chuyển tab). Script có marker `sessionStorage`
  `__magpie_xingchi_sent` để không gửi lặp trong cùng tab; mở tab mới hoặc đóng/mở lại
  tab để gửi lại.
- Xong việc có thể xoá script `Xingchi -> magpie` trong app Userscripts; token đã lưu
  kèm `refresh_token` để plugin tự gia hạn.

## Cách 2 — Máy tính: dán mã vào Console

Trên máy tính (Chrome/Edge/Firefox), mở link tunnel → copy đoạn mã trong mục **Máy
tính — Console** → mở `https://xingchiapi.com/dashboard` (đang đăng nhập) → `F12` →
tab **Console** → dán mã → Enter. (Nếu Console cảnh báo, gõ `allow pasting` rồi Enter
trước.) Đoạn mã đọc `localStorage` và POST về `/token` giống userscript.

Có thể dán JSON token thủ công:
`copy(JSON.stringify({access_token: localStorage.getItem("auth_token"), refresh_token: localStorage.getItem("refresh_token")}))`
rồi dán vào ô **Dán JSON token thủ công** trên trang local.

## Kiểm tra sau khi đăng nhập

```sh
magpie plugin list | grep -i xingchi      # xingchi-plugin (星驰 Xingchi, N models) signed in as <email>
magpie quota | grep -i xingchi            # ví dụ: 钱包余额, 每日签到 今日已签到
magpie models | grep '^xingchi-plugin/'   # model theo nhóm/key panel
```

- Số model của `xingchi-plugin` phụ thuộc **nhóm** tài khoản trong panel: tài khoản chỉ
  có nhóm `GPT公益` + 1 key thì live list chỉ có `gpt-6.3-astra` (danh sách 17 model
  trong plugin là fallback tĩnh, không phải tài khoản nào cũng có đủ). Được thêm nhóm
  khác / tạo key gắn nhóm khác trong panel thì plugin tự list thêm.
- Đăng nhập bằng **API key** (`magpie plugin login xingchi 2`) chỉ ký được model của
  key đó và **không** có panel token → không tự điểm danh/đọc hạn mức. Chỉ dùng khi
  không thể lấy web token.

## Gỡ lỗi thường gặp

| Triệu chứng | Nguyên nhân | Cách sửa |
|---|---|---|
| Trang local vẫn **Chờ đăng nhập** | Userscript chưa chạy / chưa reload / sai URL tunnel | Kiểm tra quyền Userscripts cho trang web; dán lại mã mới từ link hiện tại; tải lại `xingchiapi.com/dashboard` |
| Userscript không chạy khi đang ở trang API Keys | Đang ở `api.xingchiapi.com`, thiếu `@match` thứ hai | Thêm `// @match https://api.xingchiapi.com/*` hoặc copy lại mã mới |
| Script chạy nhưng server không nhận | Userscript cũ trỏ link Cloud Shell preview / tunnel cũ | Copy lại userscript từ link hiện tại (URL `trycloudflare.com` mới) |
| Lỗi `网页令牌无效：Invalid token` | Token hết hạn / đã logout panel | Đăng nhập lại `xingchiapi.com` trong Safari rồi gửi lại |
| Lỗi `没有找到已绑定分组的 API key` | Tài khoản chưa có API key gắn nhóm | Vào `xingchiapi.com/keys` tạo key và gắn nhóm, rồi gửi lại token |
| `cloudflared không mở được tunnel` | Mạng chặn QUIC/Cloudflare | Chạy lại script; kiểm tra `~/.local/state/magpie/xingchi-signin/cf.log` |

## Bảo mật

- Token panel (`auth_token`, `refresh_token`) chỉ đi từ trình duyệt của bạn qua HTTPS
  tới server local (qua tunnel tạm thời), không ghi ra log, không lưu trong repo.
- Tunnel chỉ sống trong phiên `xingchi-link.sh`; xong thì chạy
  `bash scripts/xingchi-link.sh --cancel` để đóng cả trang lẫn tunnel.
- Không commit `~/.config/magpie/plugin-auth.json`, `providers.json`, hay bất kỳ key/token nào.

## Liên quan

- Chống lỗi 100 lượt hội thoại của Xingchi (plugin `xingchi-turn-guard`):
  [`xingchi-turn-guard.md`](xingchi-turn-guard.md)
