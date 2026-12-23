# Provider Sybil (API key, sybil.com)

Provider `sybil` dùng API OpenAI-compatible của Sybil
(`https://api.hub.sybil.com/v1`), xác thực bằng **API key** tạo tại
<https://sybil.com/keys>. Plugin nằm trong repo tại `providers/sybil/`;
repo không chứa API key.

| Mục | Giá trị |
|---|---|
| Tên hiển thị | Sybil |
| Provider id | `sybil` |
| Model id | `deepseek-ai/DeepSeek-V4.1-Flash-1214`, `deepseek-ai/DeepSeek-V4.1-Flash-1017` |
| Model đầy đủ trong magpie | `sybil/deepseek-ai/DeepSeek-V4.1-Flash-1214`, `sybil/deepseek-ai/DeepSeek-V4.1-Flash-1017` |
| Base URL | `https://api.hub.sybil.com/v1` |
| Context / output | 262.144 / 32.768 token |
| Reasoning | `low`, `medium`, `high` |
| Ảnh | không (model card chỉ ghi Reasoning, Coding, Tools) |
| Giá | miễn phí trong preview đến 1/1/2027 |

## Cài đặt

`scripts/plugins.sh` (được `bootstrap.sh` gọi) tự gọi
`scripts/setup-sybil-provider.sh`. Chạy riêng:

```sh
bash scripts/setup-sybil-provider.sh
# hoặc nạp lại plugin đã cài sau khi sửa mã:
bash scripts/setup-sybil-provider.sh --sync
```

Script copy plugin vào `~/.local/src/Sybil` rồi chạy
`magpie plugin add ~/.local/src/Sybil`. Plugin không chứa API key; sau khi cài,
provider ở trạng thái `not signed in`.

## Dán API key

Trên web UI:

```sh
openmagpie
```

→ **Settings → Providers → Add provider → From plugins** → **Sybil** → dán API key.

Hoặc CLI:

```sh
magpie plugin login sybil
```

Kiểm tra:

```sh
magpie providers | grep -i sybil
magpie models | grep -i 'sybil/'
magpie provider test sybil deepseek-ai/DeepSeek-V4.1-Flash-1214
magpie provider test sybil deepseek-ai/DeepSeek-V4.1-Flash-1017
```

Thêm vào group (ví dụ):

```sh
magpie group set main models+=sybil/deepseek-ai/DeepSeek-V4.1-Flash-1214
magpie group set main models+=sybil/deepseek-ai/DeepSeek-V4.1-Flash-1017
```

## Ghi chú

- `GET /v1/models` của Sybil công khai (không cần key) và trả 98 model kèm
  `context_length`; plugin chỉ expose hai model DeepSeek V4.1 Flash (1214 và 1017)
  và dùng danh sách live để xác nhận chúng còn được phục vụ.
- Key sai/thiếu trả `401` với body dạng OpenRouter
  (`invalid_api_key`) ở lần gọi chat.
- `reasoning_effort` theo tài liệu Sybil là `low`, `medium`, `high`.
- API key được magpie lưu trên từng máy tại `~/.config/magpie/plugin-auth.json`
  (khoá `sybil`); không nằm trong repo.
- Sybil miễn phí đến 1/1/2027; sau đó tính phí theo bảng giá của Sybil.
