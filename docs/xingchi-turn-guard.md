# 百轮守护 (magpie-turn-guard) v1.4.2 — chống lỗi 100 lượt cho Xingchi/Omni/KeyRuo

Plugin [百轮守护 (`magpie-turn-guard`)](https://github.com/q80480305/magpie-turn-guard)
(tên cũ `xingchi-turn-guard`, repo `github:q80480305/magpie-turn-guard`) là **middleware
gateway magpie** (hook `onProvider`). Upstream đếm số lượt model trả lời trong một hội
thoại; chạm 100 lượt thì trả `HTTP 400 当前会话模型已回复 100 轮…`. Plugin tự
tóm tắt/giữ lại phần gần nhất trước ngưỡng đó để session chạy tiếp không lỗi.

Repo ghim đúng bản **v1.4.2** đang dùng trên máy tham chiếu:
`github:q80480305/magpie-turn-guard#v1.4.2`. Cấu hình plugin áp dụng cho ba relay
**`xingchi`, `omni`, `keyruo`** — các provider khác không bị middleware đụng tới.

## Cài đặt

Tự động (idempotent, `scripts/plugins.sh` gọi khi bootstrap):

```sh
bash scripts/setup-xingchi-turn-guard.sh
bash scripts/setup-xingchi-turn-guard.sh --check   # kiểm tra không đổi gì
```

Script làm 4 việc:

1. cài `github:q80480305/magpie-turn-guard#v1.4.2` nếu chưa có (hoặc cài lại đúng
   v1.4.2 nếu bản đang cài lệch phiên bản; máy cũ còn entry `xingchi-turn-guard` được
   gỡ rồi cài theo tên mới);
2. đặt options qua `magpie plugin options <tên-plugin> '<json>'`;
3. bật plugin (`magpie plugin on`) nếu đang tắt;
4. xác nhận plugin đang bật (`on`, middleware `onProvider`).

Cài tay (tương đương):

```sh
magpie plugin add github:q80480305/magpie-turn-guard#v1.4.2
magpie plugin options magpie-turn-guard '{"enabled":true,"handoffKeepTurns":12,"hostPatterns":["xingchiapi.com"],"keepRecentTurns":30,"logCompactions":true,"maxDigestChars":18000,"maxTurns":85,"mode":"checkpoint","openMindsEnabled":true,"openMindsFoldStep":50000,"openMindsTokenBudget":260000,"pirtenAutoEnabled":false,"pirtenAutoProject":"","pirtenGuardEnabled":true,"pirtenOutputLimitEnabled":true,"pirtenRedactionEnabled":true,"providers":["xingchi","omni","keyruo"],"rotateCacheKey":true,"tokenProviders":[],"turnGuardEnabled":true}'
```

## Cấu hình đang dùng (v1.4.2)

| Option | Giá trị | Ý nghĩa |
|---|---|---|
| `enabled` / `turnGuardEnabled` | `true` | bật middleware, bật chiến lược theo số lượt |
| `providers` | `["xingchi","omni","keyruo"]` | áp dụng cho ba relay custom: `xingchi`, `omni`, `keyruo` |
| `hostPatterns` | `["xingchiapi.com"]` | khớp thêm theo domain upstream `api.xingchiapi.com` |
| `tokenProviders` | `[]` | **không** áp dụng nén theo token cho provider nào |
| `mode` | `checkpoint` | vượt ngưỡng thì tóm tắt phần đầu, giữ nguyên system + task + gần nhất |
| `maxTurns` | `85` | ngưỡng kích hoạt (upstream chặn ở 100) |
| `keepRecentTurns` | `30` | số lượt gần nhất giữ nguyên trong `checkpoint` |
| `handoffKeepTurns` | `12` | số lượt giữ khi dùng `mode: handoff` (nhẹ hơn, đổi `prompt_cache_key`) |
| `rotateCacheKey` | `true` | xoay `prompt_cache_key` theo epoch/checkpoint |
| `openMindsEnabled` | `true` | bật phần nén theo token (chỉ chạy cho provider trong `tokenProviders`) |
| `openMindsTokenBudget` / `openMindsFoldStep` | `260000` / `50000` | ngưỡng token và bước gấp khi nén theo token |
| `pirtenGuardEnabled` | `true` | bật Pirten 合规保护 (không đụng provider không phải `pirten`) |
| `pirtenRedactionEnabled` | `true` | che bí mật/`pirten_ref:` khi gửi Pirten |
| `pirtenOutputLimitEnabled` | `true` | giới hạn `max_output_tokens` 65.535 cho Pirten |
| `pirtenAutoEnabled` / `pirtenAutoProject` | `false` / `""` | không tự chạy Codex CLI tiếp tục cho Pirten |
| `maxDigestChars` | `18000` | giới hạn độ dài bản tóm tắt checkpoint |
| `logCompactions` | `true` | ghi log khi nén |

Quy tắc chọn chiến lược trong plugin v1.4.2: provider trong `tokenProviders` → nén
theo token; `pirten` → Pirten 合规保护; còn lại (và khớp `providers`/`hostPatterns`)
→ **turn**. Vì `tokenProviders` để trống và `providers` chỉ gồm `xingchi`/`omni`/
`keyruo`, các provider khác không bị ảnh hưởng.

## Kiểm tra / vận hành

```sh
bash scripts/setup-xingchi-turn-guard.sh --check
magpie plugin list | grep -i turn-guard     # gateway middleware  onProvider  on
magpie plugin options magpie-turn-guard      # máy cũ có thể là xingchi-turn-guard
cd ~/.config/magpie/plugins/node_modules/magpie-turn-guard && ./ctl.sh status
```

- Options có hiệu lực ngay cho request kế tiếp (không cần restart gateway).
- Session nào đang kẹt lỗi 100 lượt: bấm thử lại hoặc gửi “tiếp tục”, plugin sẽ tự
  tóm tắt và cho chạy tiếp.
- Muốn đổi sang chế độ nhẹ (giữ 12 lượt, đổi session cache key): đặt
  `mode: "handoff"` (và `handoffKeepTurns`) qua `magpie plugin options`.
- **Không** chạy `ctl.sh sync-headers` cho Xingchi: phần đồng bộ header chỉ dành cho
  provider dùng chiến lược `call` (Pirten); Xingchi dùng chiến lược `turn`, chỉ sửa
  request body trong bộ nhớ.
- Bản cài mới dùng tên plugin `magpie-turn-guard` (repo đã đổi tên từ
  `xingchi-turn-guard`); máy cài từ trước có thể còn entry `xingchi-turn-guard` —
  script tự nhận cả hai tên. Bản ghim tag `v1.4.2` không tự nhảy lên bản mới hơn.
- Chi tiết plugin (giao diện Turn Guard trong magpie, log, các chế độ): xem README
  trong thư mục plugin hoặc <https://github.com/q80480305/magpie-turn-guard>.

## Liên quan

- Provider Xingchi custom (`xingchi`) và cấu hình model: [`docs/providers.md`](providers.md)
- Provider Omni (`omni`) và KeyRuo (`keyruo`): [`docs/providers.md`](providers.md)
