# 7 provider Pi - * (FreePi Inference API, API key)

Bảy provider dùng **Inference API chính thức** của FreePi:
`https://inference.freepi.ai/v1`, xác thực bằng **API key** tạo tại
<https://freepi.ai/dashboard/api>. Không dùng OAuth device-flow, không báo
quảng cáo; API key là toàn bộ cổng vào.

## Danh sách provider

| Tên hiển thị | Provider id | Model id | Thư mục trong repo |
|---|---|---|---|
| Pi - Leader | `freepi8` | `freepi8/deepseek-v4.1-flash` | `providers/pi-leader/` |
| Pi - Reviewer | `pi-reviewer` | `pi-reviewer/deepseek-v4.1-flash` | `providers/pi-reviewer/` |
| Pi - Reviewer Plan | `pi-reviewer-plan` | `pi-reviewer-plan/deepseek-v4.1-flash` | `providers/pi-reviewer-plan/` |
| Pi - Coder | `pi-coder` | `pi-coder/deepseek-v4.1-flash` | `providers/pi-coder/` |
| Pi - Tester | `pi-tester` | `pi-tester/deepseek-v4.1-flash` | `providers/pi-tester/` |
| Pi - Tester 2 | `pi-tester2` | `pi-tester2/deepseek-v4.1-flash` | `providers/pi-tester2/` |
| Pi - Tester 3 | `pi-tester3` | `pi-tester3/deepseek-v4.1-flash` | `providers/pi-tester3/` |

Mỗi provider có model `deepseek-v4.1-flash` (lấy từ `GET /v1/models`),
context **420.000 token**, output **32.768 token**, vision bật, reasoning
`low/medium/high/max`.

## Cài trên máy mới

`bootstrap.sh` gọi `scripts/plugins.sh`, script này tự gọi
`scripts/setup-pi-providers.sh` để cài 7 provider từ `providers/` trong repo:

```sh
# trong bootstrap.sh tự chạy; muốn chạy riêng:
bash scripts/setup-pi-providers.sh
# hoặc nạp lại cả 7 plugin đã cài:
bash scripts/setup-pi-providers.sh --sync
```

Script copy plugin vào `~/.local/src/`:

| Provider | Thư mục cài |
|---|---|
| Pi - Leader | `~/.local/src/FreePiLogin8` |
| Pi - Reviewer | `~/.local/src/PiReviewer` |
| Pi - Reviewer Plan | `~/.local/src/PiReviewerPlan` |
| Pi - Coder | `~/.local/src/PiCoder` |
| Pi - Tester | `~/.local/src/PiTester` |
| Pi - Tester 2 | `~/.local/src/PiTester2` |
| Pi - Tester 3 | `~/.local/src/PiTester3` |

rồi chạy `magpie plugin add <thư mục>`. Plugin **không chứa API key**; sau khi
cài, provider ở trạng thái `not signed in`.

## Dán API key

Trên web UI:

```sh
openmagpie
```

→ **Settings → Providers → Add provider → From plugins** → chọn lần lượt
**Pi - Leader**, **Pi - Reviewer**, **Pi - Reviewer Plan**, **Pi - Coder**,
**Pi - Tester**, **Pi - Tester 2**, **Pi - Tester 3** → dán API key tương ứng.

Hoặc CLI:

```sh
magpie plugin login pi-reviewer
magpie plugin login pi-reviewer-plan
magpie plugin login pi-coder
magpie plugin login pi-tester
magpie plugin login pi-tester2
magpie plugin login pi-tester3
```

(Pi - Leader dùng provider id `freepi8`; nếu cần đăng nhập lại:
`magpie plugin login freepi8`.)

API key được magpie lưu riêng trên từng máy tại
`~/.config/magpie/plugin-auth.json` (khoá theo provider id); **không nằm trong
repo** và không được đồng bộ giữa các máy.

Kiểm tra:

```sh
magpie providers | grep -E 'Pi - |freepi8'
magpie models | grep -E 'pi-(reviewer|coder|tester)|freepi8'
magpie provider test pi-reviewer
```

## Giới hạn đã đo (2026-12-15)

- Chỉ có 1 model: `deepseek-v4.1-flash`; model khác trả
  `400 model_not_supported: Only deepseek-v4.1-flash is supported in the MVP`.
- Context: plugin khai báo 420k; server chặn ở **2.000.000 ký tự (~500k token)**
  — đã thử 451k token OK, 520k token bị `413 context_too_large`.
- Ảnh: tối đa **64 ảnh/request**; từ 65 ảnh bị `400 image_unscreenable`; từ
  ~56 ảnh model có thể trả fallback chung dù HTTP 200.
- Tool calling, streaming, Anthropic format (`/v1/messages`) và tải đồng thời
  64 request đều đã test OK.
- Mỗi request có baseline ~1.4k prompt token do server chèn system prompt.
- Có thể dùng nhiều API key trong cùng một provider; `magpie provider set
  freepi8 routing=rotate` chia request giữa các key (mới conversation/đồng thời
  chia đều; cùng conversation có thể giữ key để tận dụng prompt cache).
