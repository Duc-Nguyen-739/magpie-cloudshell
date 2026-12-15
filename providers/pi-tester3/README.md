# Pi - Tester 3 — provider Inference API chính thức của FreePi cho magpie

`Pi - Tester 3` là provider riêng dùng **Inference API chính thức** của FreePi
(`https://inference.freepi.ai/v1`), xác thực bằng API key tạo tại
<https://freepi.ai/dashboard/api>. Không dùng OAuth device-flow, không báo
quảng cáo — API key là toàn bộ cổng vào.

## Cài đặt

Từ repo `magpie-cloudshell`:

```sh
bash scripts/setup-pi-providers.sh
```

Hoặc cài riêng plugin đã copy về `~/.local/src/PiTester3`:

```sh
magpie plugin add ~/.local/src/PiTester3
```

Hoặc trên web UI: `openmagpie` → Settings → Providers → Add provider →
**From plugins** → **Pi - Tester 3** → dán API key.

## Dùng

```sh
magpie plugin login pi-tester3
magpie provider test pi-tester3
magpie provider models pi-tester3
magpie group set main models+=pi-tester3/deepseek-v4.1-flash
```

Model hiện tại: `deepseek-v4.1-flash` (lấy từ `GET /v1/models`).

## Ghi chú

- Base URL: `https://inference.freepi.ai/v1`
- Header nhận diện client: `x-freepi-client: magpie-inference`
- Context: 420.000 token (chừa biên dưới trần server 2.000.000 ký tự ≈ 500k token;
  đo thực tế 451.458 token vẫn nhận); output: 32.768 token.
- Reasoning: `low`, `medium`, `high`, `max` (API chấp nhận `max`).
- API key được magpie lưu trên từng máy tại `~/.config/magpie/plugin-auth.json`
  (khoá `pi-tester3`); repo không chứa API key.
- Server có thể chèn system prompt ~1.3k token và gợi ý sponsored; Terms và
  Privacy của FreePi áp dụng.
