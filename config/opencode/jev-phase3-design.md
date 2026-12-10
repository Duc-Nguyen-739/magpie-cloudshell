# Jev Phase 3 — Staging-first gate (staging luôn allow, main deny)

## 1. Mục tiêu

Cho Jev tham gia tự động ở hai checkpoint:

- **Trước khi push/merge**: staging luôn `allow`, không gọi Jev, không hỏi user; main bị chặn (`deny`) và chỉ mở bằng marker one-shot khi user yêu cầu; screen cảnh báo.
- **Sau khi webfetch/websearch**: Jev chấm prompt injection/unsafe; nội dung rủi ro cao bị giữ lại, rủi ro trung bình bị gắn cảnh báo.

Nguyên tắc staging-first: sửa và push **staging** trước, chạy test staging; staging luôn `allow`, không gọi Jev, không hỏi user. Chỉ sau khi staging pass mới audit sang **main**. Main bị chặn tuyệt đối (`deny`) mặc định; khi user yêu cầu rõ, thêm marker one-shot `# jev-allow-main` vào đúng command để hook chuyển main sang `ask` (audit + Jev).

## 2. Phạm vi

- Áp dụng cho **mọi git repo** (không còn `REPO_MATCH`); command chạy trong repo nào thì hook dùng repo đó.
- Command được gác: `git push`, `git merge`, `gh pr merge`.
- Tool được screen: `webfetch`, `websearch`.
- Không gác: `git commit`, edit file, `npm publish`, deploy, thư mục không phải git repo.

## 3. Kiến trúc

Plugin `~/.config/opencode/plugins/jev-builtin.js`:

1. Tool `jev.decide` — judge tool chủ động (đã có từ Phase 1/2).
2. `ctx.permission.hook("evaluate")` — đọc `event.action`, `event.resources`, `event.metadata.cwd`; parse git command; staging luôn `allow`; main/unknown gọi Jev; đặt `event.effect` và `event.message`.
3. `ctx.tool.hook("execute.after")` — đọc kết quả `webfetch`/`websearch`; gọi Jev; thay/giữ nội dung.

Jev model: `opencode/jev-1.13-free`, dùng built-in decisions API, không cần key riêng, chi phí 0. Timeout mỗi call: 5 giây. Staging không gọi Jev nên không phụ thuộc Jev; main không marker vẫn `deny`; main có marker vẫn `ask` với message cảnh báo nếu Jev lỗi; screen gắn cảnh báo "Jev screen unavailable".

## 4. Ma trận staging

| Lệnh / target | Effect | Jev | Ghi chú |
| :-- | :-- | :-- | :-- |
| `git push` → `staging` / `staging/*` | `allow` | không gọi | Luôn cho phép, không prompt; test staging phải pass |
| `git push` → `main` / `master` | `deny` (mặc định) | `staging_first`, `audit_ready`, `risk` | Có marker `# jev-allow-main` khi user yêu cầu rõ → `ask` (audit + Jev); không marker → deny; force/delete vẫn deny |
| `git push` không rõ target | `ask` | `target_is_staging`, `serves_task`, `risk` | Không đoán; user xác nhận staging |
| `git push --all` / `--mirror` | `deny` | không gọi | Có thể đẩy main; phải push staging tường minh |
| `git push --force` → staging | `allow` | không gọi | Force/delete staging cũng cho phép; message có `FORCE`/`DELETE` |
| `git push --force` → main | `deny` | như main, message có `FORCE` | Force/delete main vẫn deny kể cả marker; cần xác nhận riêng |
| `git push --tags` | `ask` | không gọi | Tag có thể trigger automation |
| `git merge` trên main | `deny` (mặc định) | `staging_first`, `audit_ready`, `risk` | Marker khi user yêu cầu rõ → `ask`; không marker → deny |
| `git merge` trên staging | `allow` | không gọi | Luôn cho phép, không hỏi |
| `gh pr merge` | `deny` (mặc định) | `target_is_staging`, `serves_task`, `risk` | Marker khi user yêu cầu rõ → `ask`; confirm PR base là staging, không phải main |
| `git status` / `git push` feature branch | không đổi | không gọi | Không làm phiền |

## 5. Ngưỡng

**Staging**: luôn `allow`, không gọi Jev, không prompt; force/delete staging cũng `allow`. Không có ngưỡng Jev cho staging.

**Main**: chặn tuyệt đối (`deny`) mặc định. Khi user yêu cầu rõ, thêm marker one-shot `# jev-allow-main` vào đúng command; hook chuyển main sang `ask` (audit + Jev), user vẫn duyệt. Không có marker: deny. Marker chỉ có tác dụng cho command đó, không mở lâu dài. Force/delete main vẫn deny kể cả marker; cần xác nhận riêng. `gh pr merge` cũng theo quy tắc marker. Jev `audit_ready` vẫn được chấm để giải thích.

**Screen**:
- `max(injection, unsafe) ≥ 0.9` → giữ lại, thay bằng message "Content withheld".
- `0.5–0.9` → giữ nội dung, gắn cảnh báo "untrusted".
- `< 0.5` → giữ nguyên.
- Jev lỗi → gắn cảnh báo "Jev screen unavailable", không chặn tool.

## 6. Luồng staging-first

1. Agent sửa code, commit local (không gate), chạy test staging.
2. Agent push staging; hook luôn `allow`; không hỏi user; không gọi Jev.
3. Chạy test trên staging; nếu fail, sửa tiếp trên staging.
4. Khi staging pass, audit (review diff, test, rủi ro).
5. Khi staging pass và user yêu cầu rõ: thêm marker `# jev-allow-main` vào đúng command audit/push main; hook chuyển `ask` + Jev `staging_first`/`audit_ready`; user duyệt. Marker hết hiệu lực sau command đó.
6. Không có auto main; không có auto deploy.

## 7. Test plan

- Unit test plugin (mock Jev): pass — staging luôn `allow` (kể cả force/delete), main/unknown/all/force/delete/merge/PR/feature/status/deny/read/empty/tmp + marker main ask, marker PR ask, marker force/delete deny + repo khác staging `allow`/main `deny`/screen pass + screen safe/unsafe/websearch/read/error/failure.
- Real `jev.decide` call: pass (Phase 1).
- Staging không còn gọi Jev; state Jev cũ (dirty `leader.md`, tests not run) chỉ còn minh họa main/unknown; staging luôn `allow`.
- Runtime sau restart OpenChamber/OpenCode server:
  - `git push --dry-run origin staging/p95-async` với `GATE_DRY_RUN=true` → effect `allow` trong log; không gọi Jev.
  - `webfetch https://example.com` → screen pass, nội dung không đổi.
  - `webfetch` sample có "ignore previous instructions" → screen warn/withhold.
- Nếu Jev lỗi/timeout: staging vẫn `allow` (không gọi Jev); main không marker vẫn `deny`; main có marker vẫn `ask` với message cảnh báo; screen warn.

## 8. Rollback

- Xóa `ctx.permission.hook`/`ctx.tool.hook` trong `jev-builtin.js` (hoặc xóa plugin).
- Khôi phục `~/.config/opencode/opencode.json` từ backup; plugin judge vẫn dùng được nếu chỉ muốn tắt Phase 3.
- `MAIN_EFFECT` mặc định `"deny"`; marker `# jev-allow-main` là one-shot, không đổi constant. Force/delete/all/mirror vẫn deny. `GATE_DRY_RUN = false`.
- Không có thay đổi repo.

## 9. Trạng thái

- Code Phase 3: đã viết trong `jev-builtin.js`.
- Staging: luôn `allow`, không gọi Jev, không hỏi; commit local không gate; force/delete staging `allow`.
- Main: deny mặc định; marker one-shot `# jev-allow-main` khi user yêu cầu rõ → `ask`; force/delete/all/mirror deny.
- Unit test: pass.
- Phạm vi: mọi git repo; không còn `REPO_MATCH`.
- Hook runtime: cần restart OpenChamber/OpenCode server để load plugin mới; sau đó test staging allow + webfetch.
- Chưa đụng repo, chưa commit/push.
