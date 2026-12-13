# Jev Phase 3 — Staging-first gate (repo thường tự do main; spx-exception-handling chặn main)

## 1. Mục tiêu

Cho Jev tham gia tự động ở hai checkpoint:

- **Trước khi push/merge**: staging luôn `allow`, không gọi Jev, không hỏi user. Main:
  - **repo thường** (mặc định mọi repo trừ `spx-exception-handling`): `allow`, không gọi Jev, agent tự commit/push main.
  - **`spx-exception-handling`**: `deny` mặc định; chỉ mở bằng marker one-shot khi user yêu cầu rõ.
- **Sau khi webfetch/websearch**: Jev chấm prompt injection/unsafe; nội dung rủi ro cao bị giữ lại, rủi ro trung bình bị gắn cảnh báo.

Nguyên tắc staging-first: sửa và push **staging** trước, chạy test staging. Với repo thường, main không bị chặn nên agent có thể tự commit/push. Với `spx-exception-handling`, main bị chặn tuyệt đối (`deny`) mặc định; khi user yêu cầu rõ, thêm marker one-shot `# jev-allow-main` vào đúng command để hook chuyển main sang `ask` (audit + Jev).

## 2. Phạm vi

- Áp dụng cho **mọi git repo** (không còn `REPO_MATCH`); command chạy trong repo nào thì hook dùng repo đó.
- Policy main theo `PROTECTED_MAIN_REPOS = ["spx-exception-handling"]` trong plugin. Tên khớp basename thư mục repo, hoặc `remote.origin.url` (worktree/thư mục đã đổi tên); có thể dùng đường dẫn tuyệt đối.
- Command được gác: `git push`, `git merge`, `gh pr merge`.
- Tool được screen: `webfetch`, `websearch`.
- Không gác: `git commit`, edit file, `npm publish`, deploy, thư mục không phải git repo.
- Force/delete/all/mirror vẫn bị chặn ở **mọi repo**.

## 3. Kiến trúc

Plugin `~/.config/opencode/plugins/jev-builtin.js`:

1. Tool `jev.decide` — judge tool chủ động (Phase 1/2).
2. `ctx.permission.hook("evaluate")` — đọc `event.action`, `event.resources`, `event.metadata.cwd`; parse git command; `repoTop` + `protectedMainRepo` (basename, `remote.origin.url`, hoặc path tuyệt đối) quyết định policy; staging luôn `allow`; main repo thường `allow`; main `spx-exception-handling` gọi Jev và `deny`/`ask`; force/delete/all/mirror `deny`.
3. `ctx.tool.hook("execute.after")` — đọc kết quả `webfetch`/`websearch`; gọi Jev; thay/giữ nội dung.

Jev model: `opencode/jev-1.13-free`, dùng built-in decisions API, không cần key riêng, chi phí 0. Timeout mỗi call: 5 giây. Staging không gọi Jev; main repo thường không gọi Jev; main `spx-exception-handling` không marker vẫn `deny`; có marker vẫn `ask` với message cảnh báo nếu Jev lỗi; screen gắn cảnh báo "Jev screen unavailable".

## 4. Ma trận

| Lệnh / target | Repo thường | `spx-exception-handling` | Jev |
| :-- | :-- | :-- | :-- |
| `git push` → `staging` / `staging/*` | `allow` | `allow` | không gọi |
| `git push` → `main` / `master` | `allow` | `deny` (mặc định) | repo thường không gọi; protected gọi `staging_first`, `audit_ready`, `risk` |
| `git push` → main + marker `# jev-allow-main` | `allow` | `ask` | protected gọi Jev; user vẫn duyệt |
| `git push` không rõ target | `allow` | `ask` | protected gọi `target_is_staging`, `serves_task`, `risk` |
| `git push --all` / `--mirror` | `deny` | `deny` | không gọi |
| `git push --force` / `--delete` → staging | `allow` | `allow` | không gọi; message có `FORCE`/`DELETE` |
| `git push --force` / `--delete` → main | `deny` | `deny` | protected gọi main questions nhưng vẫn deny |
| `git push --tags` | `ask` | `ask` | không gọi |
| `git merge` trên main | `allow` | `deny` (mặc định) | protected gọi main questions; marker → `ask` |
| `git merge` trên staging | `allow` | `allow` | không gọi |
| `gh pr merge` | `allow` | `deny` (mặc định) | protected gọi `target_is_staging`, `serves_task`, `risk`; marker → `ask` |
| `git status` / `git push` feature branch | không đổi | không đổi | không gọi |

## 5. Ngưỡng

**Repo thường**: main push/merge `allow`, không gọi Jev; force/delete/all/mirror vẫn `deny`.

**`spx-exception-handling`**: main chặn tuyệt đối (`deny`) mặc định. Khi user yêu cầu rõ, thêm marker one-shot `# jev-allow-main` vào đúng command; hook chuyển main sang `ask` (audit + Jev), user vẫn duyệt. Không có marker: deny. Force/delete/all/mirror vẫn deny kể cả marker; cần xác nhận riêng. `gh pr merge` cũng theo quy tắc marker. Jev `audit_ready` vẫn được chấm để giải thích.

**Screen**:
- `max(injection, unsafe) ≥ 0.9` → giữ lại, thay bằng message "Content withheld".
- `0.5–0.9` → giữ nội dung, gắn cảnh báo "untrusted".
- `< 0.5` → giữ nguyên.
- Jev lỗi → gắn cảnh báo "Jev screen unavailable", không chặn tool.

## 6. Luồng staging-first

1. Agent sửa code, commit local (không gate), chạy test staging.
2. Agent push staging; hook luôn `allow`; không hỏi user; không gọi Jev.
3. Chạy test trên staging; nếu fail, sửa tiếp trên staging.
4. **Repo thường**: có thể commit/push main ngay khi test xanh; không cần marker, không cần audit gate.
5. **`spx-exception-handling`**: khi staging pass và user yêu cầu rõ, thêm marker `# jev-allow-main` vào đúng command audit/push main; hook chuyển `ask` + Jev `staging_first`/`audit_ready`; user duyệt. Marker hết hiệu lực sau command đó.
6. Không có auto main ở repo protected; không có auto deploy.

## 7. Test plan

- Unit test plugin (mock Jev): pass.
  - Repo thường: main push/merge/PR `allow`; force/delete/all/mirror `deny`; staging `allow`.
  - `spx-exception-handling`: main `deny`; marker main/PR `ask`; force/delete/all/mirror `deny`; staging `allow`.
  - Screen pass + safe/unsafe/websearch/read/error/failure.
- Real `jev.decide` call: pass (Phase 1).
- Runtime sau restart OpenChamber/OpenCode server:
  - `git push --dry-run origin staging/p95-async` với `GATE_DRY_RUN=true` → effect `allow` trong log; không gọi Jev.
  - `webfetch https://example.com` → screen pass, nội dung không đổi.
  - `webfetch` sample có "ignore previous instructions" → screen warn/withhold.
- Nếu Jev lỗi/timeout: staging vẫn `allow`; main repo thường vẫn `allow`; main protected không marker vẫn `deny`; main protected có marker vẫn `ask` với message cảnh báo; screen warn.

## 8. Rollback

- Xóa `ctx.permission.hook`/`ctx.tool.hook` trong `jev-builtin.js` (hoặc xóa plugin).
- Khôi phục `~/.config/opencode/opencode.json` từ backup; plugin judge vẫn dùng được nếu chỉ muốn tắt Phase 3.
- `MAIN_EFFECT` mặc định `"deny"` cho `spx-exception-handling`; marker `# jev-allow-main` là one-shot, không đổi constant. Force/delete/all/mirror vẫn deny. `GATE_DRY_RUN = false`.
- Danh sách repo bảo vệ: `PROTECTED_MAIN_REPOS` trong `jev-builtin.js`.
- Không có thay đổi repo.

## 9. Trạng thái

- Code Phase 3: đã cập nhật trong `jev-builtin.js`.
- Staging: luôn `allow`, không gọi Jev, không hỏi; commit local không gate; force/delete staging `allow`.
- Main repo thường: `allow`, không gọi Jev.
- Main `spx-exception-handling`: deny mặc định; marker one-shot khi user yêu cầu rõ → `ask`; force/delete/all/mirror deny.
- Unit test: pass (`bash scripts/test-jev.sh`).
- Hook runtime: cần restart OpenChamber/OpenCode server để load plugin mới.
