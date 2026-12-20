# RTK trên máy này — nghiên cứu, đồng bộ và trạng thái đã tắt

> **Trạng thái hiện tại: RTK ĐÃ TẮT.** `scripts/disable-rtk.sh` (được
> `scripts/setup-opencode.sh`, `scripts/finish.sh` và `bootstrap.sh` gọi) chuyển
> plugin `~/.config/opencode/plugins/rtk.ts` sang
> `~/.config/opencode/plugins-disabled/` và gỡ hook `rtk hook` khỏi
> `~/.claude/settings.json` nếu có; `scripts/doctor.sh` báo lỗi nếu plugin còn.
> Nhờ vậy mọi lệnh `shell` chạy raw, không còn output bị nén hay rewrite. Các rule
> `rtk*` deny / `rtk recall*` allow trong 7 agent và `unwrapRtk` của Jev vẫn được
> giữ như lớp phòng vệ nếu máy còn binary/plugin cũ. Sau khi chạy, mở phiên
> OpenCode/OpenChamber mới (hoặc restart) để plugin đã nạp trong tiến trình cũ
> không còn hiệu lực. Binary `~/.local/bin/rtk`, `~/.config/rtk` và lịch sử/recall
> DB không bị xoá; muốn gỡ hẳn thì xoá tay sau. Phần dưới là bản ghi nghiên cứu và
> cấu hình trước khi tắt, giữ lại để tham khảo nếu cần bật lại.

RTK (`rtk` 1.4.0, `~/.local/bin/rtk`, plugin OpenCode
`~/.config/opencode/plugins/rtk.ts`) là CLI proxy nén output lệnh shell trước khi
vào context model. Repo magpie-cloudshell **không cài** RTK; máy đã cài riêng. Tài
liệu này ghi lại kết quả kiểm tra và các chỉnh sửa để RTK không phá quyền, không
làm mất bằng chứng, và đồng bộ với 7 agent + Jev.

## Cách RTK chạy

- Plugin OpenCode `rtk.ts` chỉ đăng ký hook `tool.execute.before` /
  `execute.before` cho tool `shell`/`bash`; tool `read`, `grep`, `glob` không bị
  rewrite.
- Plugin gọi `rtk hook opencode [--agent <tên>] <lệnh>`; nếu hook trả JSON có
  `command` thì OpenCode chạy lệnh đã đổi thành `rtk <…>`, còn `{}` thì giữ nguyên.
- Hook tự trả `{}` nếu rewrite sẽ làm đổi kết quả permission. Với cả 7 agent
  (file `~/.config/opencode/agents/<vai>.md` có block `permissions`), hook trả
  `{}` cho **mọi** lệnh — kể cả agent giả chỉ có permission `read` — nên RTK hiện
  **không rewrite lệnh của 7 agent** (0 token saving ở 7 vai, đổi lại output raw và
  shell allow/deny-list giữ nguyên).
- Với phiên khác (agent mặc định), cấu hình mặc định của RTK rewrite khá rộng:
  `git status/diff/log`, `git push --force/--all/--delete`, `git commit/add`,
  `gh pr merge`, `grep`, `cat`, `rg`, `find`, `ls`, `wc`, `npm run`, `pytest`, `tsc`,
  `eslint`, `prettier`, `curl`, `make`, `cargo`, `go`…; không rewrite `rm -rf`,
  `git reset/rebase`, `bash -c`. Các lệnh git/gh ghi được loại khỏi rewrite bằng
  `exclude_commands` bên dưới.
- Output nén có thể ẩn phần dư kèm hint `[+N hidden: rtk recall <hash>]`. Recall
  mode mặc định là `sqlite`; `rtk recall <hash> [--full|--grep|--lines]` đọc lại
  phần bị ẩn (chỉ đọc, nhưng ghi event recall vào `~/.local/share/rtk/recall.db`).
- Số liệu máy này trước khi chỉnh: 15.764 lệnh, tiết kiệm 1,6M token (36,9%),
  105 output quá lớn bị loại khỏi thống kê (ngưỡng ~30k ký tự). `grep` mặc định
  tối đa 200 kết quả / 25 dòng mỗi file.

## Rủi ro đã phát hiện

1. **Bypass deny-list của 7 agent qua RTK**: `rtk bypass`, `rtk proxy`, `rtk run`,
   `rtk err`, `rtk test`, `rtk summary`, `rtk git push --force`… đều thực thi lệnh
   con. Deny-list hiện có (`rm *`, `git push*`, `tee *`…) không khớp chuỗi bắt đầu
   `rtk`, nên review/coder/tester/tester2/tester3/reviewplan (có nhánh allow `*`
   hoặc default allow) có thể lách bằng `rtk …`. Leader thì bị allowlist chặn `rtk`
   nhưng cũng không gọi được `rtk recall`.
2. **Jev không thấy `rtk git push` / `rtk gh pr merge`**: `parseGitCommand` chỉ khớp
   đầu segment `git …` / `gh pr merge`; plugin `rtk.ts` có thể đổi `git push` →
   `rtk git push` trước khi permission được chấm. Test hook: `git push --force origin
   main` → `{"command":"rtk git push --force origin main"}`.
3. **Mất thông tin nếu agent không biết recall**: 7 agent chưa có hướng dẫn RTK;
   global `AGENTS.md` chưa có mục RTK; file `RTK.md` của RTK chỉ nằm ở `~/.claude/`
   nên OpenCode không đọc. Agent yêu cầu "dán output thô", `file:line`, số đếm, hash
   — nếu chỉ dùng bản nén thì mất bằng chứng.
4. **Plugin `rtk.ts` cũ hơn binary**: bản cài 2026-11-16 thiếu fallback `RTK_BIN`
   và thư mục cài chuẩn của RTK; binary 1.4.0 sinh plugin mới hơn.

## Đã đồng bộ (repo + máy)

### 1. Bảy agent (cả `config/agents` và profile `spx-exception-handling`)

Mỗi file thêm vào cuối danh sách permission shell:

```yaml
  - action: shell
    resource: "rtk*"
    effect: deny
  - action: shell
    resource: "rtk recall*"
    effect: allow
```

Nhờ "rule cuối thắng": mọi lệnh `rtk …` bị chặn, chỉ `rtk recall …` được phép
(đọc sqlite recall, không chạy lệnh nào). Không thêm allow `rtk *` và không bỏ
block `permissions`, nên RTK vẫn trả `{}` — 7 agent tiếp tục chạy lệnh raw và không
mất output. Mỗi file cũng có bullet trong `## Kỷ luật công cụ` dặn: không đoán phần
`rtk recall <hash>` bị ẩn, phải `rtk recall <hash> --full`/`--grep`/`--lines` trước
khi dùng làm bằng chứng; output thô/gate/test/diff/plan phải lấy nguyên văn.

`scripts/check-agents.py` bắt buộc 2 rule trên và kiểm tra thứ tự bằng evaluator
last-match; `tests/test_agents.py` kiểm tra cả 7 vai allow recall, deny bypass/run/
err/git push, và lệnh thường `git status --short` vẫn allow.

### 2. Instructions toàn cục

`config/opencode/AGENTS.md` thêm mục **RTK — output shell có thể được nén** (trước
mục Jev): giải thích recall/bypass, cấm dùng RTK để lách quyền, 7 agent chỉ được
`rtk recall*`. `scripts/setup-opencode.sh --sync` ghi vào
`~/.config/opencode/AGENTS.md`.

### 3. Cấu hình RTK trên máy

`~/.config/rtk/config.toml` tạo từ mặc định của `rtk config --create`, sửa
`[hooks] exclude_commands` để không rewrite các lệnh ghi/đổi trạng thái (nơi policy
Jev và quyền agent quan trọng hơn tiết kiệm vài token):

```toml
[hooks]
exclude_commands = [
    "^git\\s+(?:add|commit|checkout|push|pull|stash|worktree|branch|fetch)\\b",
    "^gh\\s+pr\\s+(?:merge|create|close|edit|comment|review)\\b",
]
```

Các lệnh đọc (`git status/log/diff/show`, `grep`, `cat`, `ls`, …) vẫn được nén bình
thường. Đã kiểm bằng hook: `git push origin main` → `{}`, `git status` → rewrite.

### 4. Plugin Jev nhận diện tiền tố RTK

`config/plugins/jev-builtin.js` thêm `unwrapRtk()` trước `parseGitCommand`: bóc
`rtk `, `rtk git/gh …`, `rtk bypass|proxy …`, `rtk run|err|test|summary|smart …`
(giữ `# jev-allow-main`). Nhờ đó `rtk git push origin main`,
`rtk gh pr merge`, `rtk bypass git push origin main`, `rtk run -c 'git push origin
main'` vẫn bị cổng Jev bắt đúng (deny main ở repo bảo vệ, deny force/delete/all/
mirror mọi repo). `tests/jev-phase3.test.mjs` có test cho các dạng trên.

### 5. Plugin RTK

Cập nhật `~/.config/opencode/plugins/rtk.ts` bằng
`rtk init -g --opencode --hook-only --no-patch` (bản binary 1.4.0 sinh; không tạo
`~/.claude/RTK.md` hay hook Claude Code). Plugin mới hỗ trợ thêm `RTK_BIN` và tìm
binary ở thư mục chuẩn khi OpenCode/OpenChamber không thừa hưởng PATH shell.

## Kiểm tra / rollback

- `python3 scripts/check-agents.py` và `python3 scripts/check-agents.py --source
  config/profiles/spx-exception-handling/agents` → `ok: 7 profiles checked`.
- `python3 -m unittest discover -s tests -p 'test_*.py'` và
  `bash scripts/test-jev.sh` (mock, không gọi mạng).
- `rtk hook opencode --agent leader "git status"` → `{}` (không rewrite agent).
- `rtk hook opencode "git status"` → `{"command":"rtk git status"}`;
  `rtk hook opencode "git push origin main"` → `{}` (exclude).
- `rtk gain` xem tiết kiệm; `rtk recall --list` xem entry recall.
- Rollback: gỡ `rtk*`/`rtk recall*` khỏi 7 agent (hoặc `git revert` commit này);
  xoá `[hooks] exclude_commands` trong `~/.config/rtk/config.toml`; khôi phục plugin
  `rtk.ts` cũ nếu cần; nếu muốn tắt hẳn RTK cho OpenCode: chuyển
  `~/.config/opencode/plugins/rtk.ts` ra ngoài rồi mở phiên mới.

## Ghi chú

- RTK không thuộc magpie/OpenChamber; repo chỉ đồng bộ phần agent/plugin/instruction
  của nó. Máy khác chưa cài RTK vẫn chạy bình thường: các rule `rtk*` vô hại, không
  cần binary `rtk`.
- Existing project-local `.opencode/agents/` copy (nếu có) cần
  `bash scripts/setup-project-agents.sh <repo> --sync` (hoặc
  `--profile spx-exception-handling --sync`) để nhận rule/bullet RTK mới.
