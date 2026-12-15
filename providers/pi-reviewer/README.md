# Pi - Reviewer — provider Inference API chính thức của FreePi cho magpie

`Pi - Reviewer` là provider riêng dùng **Inference API chính thức** của FreePi
(`https://inference.freepi.ai/v1`), xác thực bằng API key tạo tại
<https://freepi.ai/dashboard/api>. Không dùng OAuth device-flow, không báo
quảng cáo — API key là toàn bộ cổng vào.

## Cài đặt

Từ repo `magpie-cloudshell`:

```sh
bash scripts/setup-pi-providers.sh
```

Hoặc cài riêng plugin đã copy về `~/.local/src/PiReviewer`:

```sh
magpie plugin add ~/.local/src/PiReviewer
```

Hoặc trên web UI: `openmagpie` → Settings → Providers → Add provider →
**From plugins** → **Pi - Reviewer** → dán API key.

## Dùng

```sh
magpie plugin login pi-reviewer
magpie provider test pi-reviewer
magpie provider models pi-reviewer
magpie group set main models+=pi-reviewer/deepseek-v4.1-flash
```

Model hiện tại: `deepseek-v4.1-flash` (lấy từ `GET /v1/models`).

## Ghi chú

- Base URL: `https://inference.freepi.ai/v1`
- Header nhận diện client: `x-freepi-client: magpie-inference`
- Context: 420.000 token (chừa biên dưới trần server 2.000.000 ký tự ≈ 500k token;
  đo thực tế 451.458 token vẫn nhận); output: 32.768 token.
- Reasoning: `low`, `medium`, `high`, `max` (API chấp nhận `max`).
- API key được magpie lưu trên từng máy tại `~/.config/magpie/plugin-auth.json`
  (khoá `pi-reviewer`); repo không chứa API key.
- Server có thể chèn system prompt ~1.3k token và gợi ý sponsored; Terms và
  Privacy của FreePi áp dụng.
