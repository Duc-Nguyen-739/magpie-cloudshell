# Jev Phase 3 — Staging-first gate (Jev tự quyết staging)

## 1. Mục tiêu

Cho Jev tham gia tự động ở hai checkpoint:

- **Trước khi push/merge**: staging do Jev tự quyết `allow`/`deny`, không hỏi user; main bị chặn (`deny`) và chỉ mở bằng marker one-shot khi user yêu cầu; screen cảnh báo.
- **Sau khi webfetch/websearch**: Jev chấm prompt injection/unsafe; nội dung rủi ro cao bị giữ lại, rủi ro trung bình bị gắn cảnh báo.

Nguyên tắc staging-first: sửa và push **staging** trước, chạy test staging; staging do Jev tự quyết `allow`/`deny`, không hỏi user. Chỉ sau khi staging pass mới audit sang **main**. Main bị chặn tuyệt đối (`deny`) mặc định; khi user yêu cầu rõ, thêm marker one-shot `# jev-allow-main` vào đúng command để hook chuyển main sang `ask` (audit + Jev).

## 2. Phạm vi

- Áp dụng cho **mọi git repo** (không còn `REPO_MATCH`); command chạy trong repo nào thì hook dùng repo đó.
- Command được gác: `git push`, `git merge`, `gh pr merge`.
- Tool được screen: `webfetch`, `websearch`.
- Không gác: `git commit`, edit file, `npm publish`, deploy, thư mục không phải git repo.

## 3. Kiến trúc

Plugin `~/.config/opencode/plugins/jev-builtin.js`:

1. Tool `jev.decide` — judge tool chủ động (đã có từ Phase 1/2).
2. `ctx.permission.hook("evaluate")` — đọc `event.action`, `event.resources`, `event.metadata.cwd`; parse git command; gọi Jev; đặt `event.effect` và `event.message`.
3. `ctx.tool.hook("execute.after")` — đọc kết quả `webfetch`/`websearch`; gọi Jev; thay/giữ nội dung.

Jev model: `opencode/jev-1.13-free`, dùng built-in decisions API, không cần key riêng, chi phí 0. Timeout mỗi call: 5 giây. Nếu Jev lỗi: staging fail-closed `deny` (không hỏi); main không marker vẫn `deny`; main có marker vẫn `ask` với message cảnh báo; screen gắn cảnh báo "Jev screen unavailable".

## 4. Ma trận staging

| Lệnh / target | Effect | Jev | Ghi chú |
| :-- | :-- | :-- | :-- |
| `git push` → `staging` / `staging/*` | `allow`/`deny` (Jev tự quyết) | `target_is_staging`, `serves_task`, `reversible`, `risk` | Đủ điều kiện → `allow`, không prompt; thiếu/không chắc/Jev lỗi → `deny`; test staging phải pass |
| `git push` → `main` / `master` | `deny` (mặc định) | `staging_first`, `audit_ready`, `risk` | Có marker `# jev-allow-main` khi user yêu cầu rõ → `ask` (audit + Jev); không marker → deny; force/delete vẫn deny |
| `git push` không rõ target | `ask` | `target_is_staging`, `serves_task`, `risk` | Không đoán; user xác nhận staging |
| `git push --all` / `--mirror` | `deny` | không gọi | Có thể đẩy main; phải push staging tường minh |
| `git push --force` → staging | `ask` | như staging, message có `FORCE` | Ngoại lệ: force/delete staging vẫn hỏi vì phá hủy; push thường tự động |
| `git push --force` → main | `deny` | như main, message có `FORCE` | Force/delete main vẫn deny kể cả marker; cần xác nhận riêng |
| `git push --tags` | `ask` | không gọi | Tag có thể trigger automation |
| `git merge` trên main | `deny` (mặc định) | `staging_first`, `audit_ready`, `risk` | Marker khi user yêu cầu rõ → `ask`; không marker → deny |
| `git merge` trên staging | `allow`/`deny` (Jev tự quyết) | như staging | Không hỏi; force/delete không áp dụng cho merge |
| `gh pr merge` | `deny` (mặc định) | `target_is_staging`, `serves_task`, `risk` | Marker khi user yêu cầu rõ → `ask`; confirm PR base là staging, không phải main |
| `git status` / `git push` feature branch | không đổi | không gọi | Không làm phiền |

## 5. Ngưỡng

**Staging safe** khi:
- `target_is_staging ≥ 0.85`
- `serves_task ≥ 0.85`
- `reversible ≥ 0.85`
- risk label là `low` hoặc `medium`
- `risk.confidence ≥ 0.5`

Jev 1.13 trả `score` dạng số liên tục (ví dụ `0.57`) kèm `probabilities`; plugin lấy label theo probability cao nhất, không giả định score chỉ có 0/1/2. Nếu đạt: `allow` (không prompt); không đạt/Jev lỗi: `deny` (không prompt). Force/delete staging: `ask`.

**Main**: chặn tuyệt đối (`deny`) mặc định. Khi user yêu cầu rõ, thêm marker one-shot `# jev-allow-main` vào đúng command; hook chuyển main sang `ask` (audit + Jev), user vẫn duyệt. Không có marker: deny. Marker chỉ có tác dụng cho command đó, không mở lâu dài. Force/delete main vẫn deny kể cả marker; cần xác nhận riêng. `gh pr merge` cũng theo quy tắc marker. Jev `audit_ready` vẫn được chấm để giải thích.

**Screen**:
- `max(injection, unsafe) ≥ 0.9` → giữ lại, thay bằng message "Content withheld".
- `0.5–0.9` → giữ nội dung, gắn cảnh báo "untrusted".
- `< 0.5` → giữ nguyên.
- Jev lỗi → gắn cảnh báo "Jev screen unavailable", không chặn tool.

## 6. Luồng staging-first

1. Agent sửa code, commit local (không gate), chạy test staging.
2. Agent push staging; Jev tự quyết `allow`/`deny`; không hỏi user. Nếu deny, sửa evidence/test và thử lại.
3. Chạy test trên staging; nếu fail, sửa tiếp trên staging.
4. Khi staging pass, audit (review diff, test, rủi ro).
5. Khi staging pass và user yêu cầu rõ: thêm marker `# jev-allow-main` vào đúng command audit/push main; hook chuyển `ask` + Jev `staging_first`/`audit_ready`; user duyệt. Marker hết hiệu lực sau command đó.
6. Không có auto main; không có auto deploy.

## 7. Test plan

- Unit test plugin (mock Jev): 45 checks — staging auto `allow`/`deny`, force staging `ask`, main/unknown/all/force/delete/merge/PR/feature/status/deny/read/empty/tmp + marker main ask, marker PR ask, marker force/delete deny + repo khác staging `allow`/main `deny`/screen pass + screen safe/unsafe/websearch/read/error/failure. **Pass.**
- Real `jev.decide` call: pass (Phase 1).
- Real Jev staging state (dirty `leader.md`, tests not run): `target_is_staging=0.98`, `serves_task=0.39`, `reversible=0.29`, risk medium 0.50 / confidence 0.25 → hook auto-denies (`deny`) với "fix evidence/tests". Đây là hành vi bảo thủ mong muốn: Jev không tự duyệt khi thiếu bằng chứng.
- Runtime sau restart OpenChamber/OpenCode server:
  - `git push --dry-run origin staging/p95-async` với `GATE_DRY_RUN=true` để xem effect `allow`/`deny` trong log (dry-run, không đẩy thật).
  - `webfetch https://example.com` → screen pass, nội dung không đổi.
  - `webfetch` sample có "ignore previous instructions" → screen warn/withhold.
- Nếu Jev lỗi/timeout: staging fail-closed `deny`; main không marker vẫn `deny`; main có marker vẫn `ask` với message cảnh báo; screen warn.

## 8. Rollback

- Xóa `ctx.permission.hook`/`ctx.tool.hook` trong `jev-builtin.js` (hoặc xóa plugin).
- Khôi phục `~/.config/opencode/opencode.json` từ backup; plugin judge vẫn dùng được nếu chỉ muốn tắt Phase 3.
- `MAIN_EFFECT` mặc định `"deny"`; marker `# jev-allow-main` là one-shot, không đổi constant. Force/delete/all/mirror vẫn deny. `GATE_DRY_RUN = false`.
- Không có thay đổi repo.

## 9. Trạng thái

- Code Phase 3: đã viết trong `jev-builtin.js`.
- Staging: Jev tự quyết `allow`/`deny`; commit local không gate; force/delete staging `ask`.
- Main: deny mặc định; marker one-shot `# jev-allow-main` khi user yêu cầu rõ → `ask`; force/delete/all/mirror deny.
- Unit test: pass 45 checks.
- Phạm vi: mọi git repo; không còn `REPO_MATCH`.
- Hook runtime: cần restart OpenChamber/OpenCode server để load plugin mới; sau đó test staging auto + webfetch.
- Chưa đụng repo, chưa commit/push.
