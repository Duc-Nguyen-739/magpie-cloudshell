# Pi - Reviewer Plan — provider Inference API chính thức của FreePi cho magpie

`Pi - Reviewer Plan` là provider riêng dùng **Inference API chính thức** của FreePi
(`https://inference.freepi.ai/v1`), xác thực bằng API key tạo tại
<https://freepi.ai/dashboard/api>. Không dùng OAuth device-flow, không báo
quảng cáo — API key là toàn bộ cổng vào.

## Cài đặt

Từ repo `magpie-cloudshell`:

```sh
bash scripts/setup-pi-providers.sh
```

Hoặc cài riêng plugin đã copy về `~/.local/src/PiReviewerPlan`:

```sh
magpie plugin add ~/.local/src/PiReviewerPlan
```

Hoặc trên web UI: `openmagpie` → Settings → Providers → Add provider →
**From plugins** → **Pi - Reviewer Plan** → dán API key.

## Dùng

```sh
magpie plugin login pi-reviewer-plan
magpie provider test pi-reviewer-plan
magpie provider models pi-reviewer-plan
magpie group set main models+=pi-reviewer-plan/deepseek-v4.1-flash
```

Model hiện tại: `deepseek-v4.1-flash` (lấy từ `GET /v1/models`).

## Ghi chú

- Base URL: `https://inference.freepi.ai/v1`
- Header nhận diện client: `x-freepi-client: magpie-inference`
- Context: 420.000 token (chừa biên dưới trần server 2.000.000 ký tự ≈ 500k token;
  đo thực tế 451.458 token vẫn nhận); output: 32.768 token.
- Reasoning: `low`, `medium`, `high`, `max` (API chấp nhận `max`).
- API key được magpie lưu trên từng máy tại `~/.config/magpie/plugin-auth.json`
  (khoá `pi-reviewer-plan`); repo không chứa API key.
- Server có thể chèn system prompt ~1.3k token và gợi ý sponsored; Terms và
  Privacy của FreePi áp dụng.
