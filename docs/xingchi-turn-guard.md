# xingchi-turn-guard — chống lỗi 100 lượt của 星驰 Xingchi

Plugin [`xingchi-turn-guard`](https://github.com/q80480305/xingchi-turn-guard)
(`github:q80480305/xingchi-turn-guard`) là **middleware gateway magpie** (hook
`onProvider`). 星驰 đếm số lượt model trả lời trong một hội thoại; chạm 100 lượt thì trả
`HTTP 400 当前会话模型已回复 100 轮…`. Plugin tự tóm tắt/giữ lại phần gần nhất trước
ngưỡng đó để session chạy tiếp không lỗi.

Repo cấu hình plugin **chỉ cho Xingchi** — các provider khác (OpenMinds, Pirten, …)
không bị middleware đụng tới.

## Cài đặt

Tự động (idempotent, `scripts/plugins.sh` gọi khi bootstrap):

```sh
bash scripts/setup-xingchi-turn-guard.sh
bash scripts/setup-xingchi-turn-guard.sh --check   # kiểm tra không đổi gì
```

Script làm 3 việc:

1. `magpie plugin add github:q80480305/xingchi-turn-guard` nếu chưa có;
2. đặt options qua `magpie plugin options xingchi-turn-guard '<json>'`;
3. xác nhận plugin đang bật (`on`).

Cài tay (tương đương):

```sh
magpie plugin add github:q80480305/xingchi-turn-guard
magpie plugin options xingchi-turn-guard '{"enabled":true,"turnGuardEnabled":true,"mode":"checkpoint","maxTurns":85,"keepRecentTurns":30,"handoffKeepTurns":12,"providers":["xingchi","xingchi-plugin"],"hostPatterns":["xingchiapi.com"],"tokenProviders":[],"callProviders":[],"openMindsTokenBudget":260000,"openMindsFoldStep":50000,"callGuardEnabled":true,"callPolicyVersion":3,"callRotateMinutes":0,"callRotateTurns":75,"pirtenQualityAssistEnabled":true,"callFoldEnabled":true,"callFoldMaxTurns":80,"callFoldKeepTurns":20,"callFoldTokenBudget":240000,"openMindsEnabled":true,"rotateCacheKey":true,"maxDigestChars":18000,"logCompactions":true}'
```

## Cấu hình đang dùng

| Option | Giá trị | Ý nghĩa |
|---|---|---|
| `enabled` / `turnGuardEnabled` | `true` | bật middleware, bật chiến lược theo số lượt |
| `providers` | `["xingchi", "xingchi-plugin"]` | chỉ khớp custom provider `xingchi` và plugin provider `xingchi-plugin` |
| `hostPatterns` | `["xingchiapi.com"]` | khớp thêm theo domain upstream `api.xingchiapi.com` |
| `tokenProviders` | `[]` | **không** áp dụng nén theo token (OpenMinds) cho provider nào |
| `callProviders` | `[]` | **không** áp dụng xoay session theo số lần gọi (Pirten) cho provider nào |
| `mode` | `checkpoint` | vượt ngưỡng thì tóm tắt phần đầu, giữ nguyên system + task + gần nhất |
| `maxTurns` | `85` | ngưỡng kích hoạt (Xingchi chặn ở 100) |
| `keepRecentTurns` | `30` | số lượt gần nhất giữ nguyên trong `checkpoint` |
| `handoffKeepTurns` | `12` | số lượt giữ khi dùng `mode: handoff` (nhẹ hơn, đổi `prompt_cache_key`) |

Quy tắc chọn chiến lược trong plugin: provider nằm trong `tokenProviders` → token;
trong `callProviders` → call; còn lại (và khớp `providers`/`hostPatterns`) → **turn**.
Vì `tokenProviders`/`callProviders` để trống, OpenMinds và Pirten không bị ảnh hưởng.

## Kiểm tra / vận hành

```sh
magpie plugin list | grep -A2 xingchi-turn-guard     # gateway middleware  onProvider  on
magpie plugin options xingchi-turn-guard              # xem options hiện tại
cd ~/.config/magpie/plugins/node_modules/xingchi-turn-guard && ./ctl.sh status
```

- Options có hiệu lực ngay cho request kế tiếp (không cần restart gateway).
- Session nào đang kẹt lỗi 100 lượt: bấm thử lại hoặc gửi “tiếp tục”, plugin sẽ tự
  tóm tắt và cho chạy tiếp.
- Muốn đổi sang chế độ nhẹ (giữ 12 lượt, đổi session cache key): đặt
  `mode: "handoff"` (và `handoffKeepTurns`) qua `magpie plugin options`.
- **Không** chạy `ctl.sh sync-headers` cho Xingchi: phần đồng bộ header chỉ dành cho
  provider dùng chiến lược `call` (Pirten); Xingchi dùng chiến lược `turn`, chỉ sửa
  request body trong bộ nhớ.
- Chi tiết plugin (giao diện Turn Guard trong magpie, log, các chế độ): xem README
  trong thư mục plugin hoặc <https://github.com/q80480305/xingchi-turn-guard>.

## Liên quan

- Đăng nhập plugin Xingchi (`xingchi-plugin`) trên Cloud Shell / iPhone Safari:
  [`docs/xingchi-login.md`](xingchi-login.md)
- Provider Xingchi custom (`xingchi`) và cấu hình model: [`docs/providers.md`](providers.md)
