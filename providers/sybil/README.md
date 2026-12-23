# Sybil — provider API key cho magpie

`Sybil` là provider OpenAI-compatible dùng API của Sybil
(`https://api.hub.sybil.com/v1`), xác thực bằng API key tạo tại
<https://sybil.com/keys>. Model được expose: `deepseek-ai/DeepSeek-V4.1-Flash-1214`
và `deepseek-ai/DeepSeek-V4.1-Flash-1017` (DeepSeek V4.1 Flash, miễn phí đến 1/1/2027).

## Cài đặt

Từ repo `magpie-cloudshell`:

```sh
bash scripts/setup-sybil-provider.sh
```

Hoặc cài riêng plugin đã copy về `~/.local/src/Sybil`:

```sh
magpie plugin add ~/.local/src/Sybil
```

Hoặc trên web UI: `openmagpie` → Settings → Providers → Add provider →
**From plugins** → **Sybil** → dán API key.

## Dùng

```sh
magpie plugin login sybil
magpie provider test sybil
magpie provider models sybil
magpie group set main models+=sybil/deepseek-ai/DeepSeek-V4.1-Flash-1214
magpie group set main models+=sybil/deepseek-ai/DeepSeek-V4.1-Flash-1017
```

Model hiện tại: `deepseek-ai/DeepSeek-V4.1-Flash-1214` và
`deepseek-ai/DeepSeek-V4.1-Flash-1017` (có trong `GET /v1/models`).

## Ghi chú

- Base URL: `https://api.hub.sybil.com/v1`
- Context: 262.144 token (theo trang model của Sybil); output: 32.768 token.
- Reasoning: `low`, `medium`, `high` (`reasoning_effort` theo tài liệu Sybil).
- Ảnh: không hỗ trợ (model card chỉ ghi Reasoning, Coding, Tools).
- API key được magpie lưu trên từng máy tại `~/.config/magpie/plugin-auth.json`
  (khoá `sybil`); repo không chứa API key.
- `GET /v1/models` của Sybil công khai (không cần key), nên màn hình usage chỉ
  xác nhận model còn được phục vụ; key sai sẽ lộ ra ở lần gọi chat (401
  `invalid_api_key`).
- Sybil miễn phí trong giai đoạn preview đến 1/1/2027; sau đó tính phí theo
  bảng giá của Sybil.
