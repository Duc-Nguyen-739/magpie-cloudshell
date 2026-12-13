---
name: jev-judge
description: "Dùng Jev 1.13 làm lớp trọng tài khi cần chọn giữa nhiều hướng, đánh giá rủi ro, kiểm tra đủ bằng chứng trước khi sửa/commit, hoặc khi test đỏ khó hiểu. Gọi jev.decide với state bằng chứng và 2-3 câu hỏi typed; đọc probabilities/confidence; Jev chỉ cố vấn, không thay test hay quyền host."
---

# Jev judge — lớp trọng tài xác suất

Jev 1.13 là model quyết định (System One), không phải model viết code. Nó chỉ đánh giá `state` bạn gửi và trả xác suất/điểm; không thấy chain-of-thought, không tự gọi tool, không tự sửa file. Tool đang dùng: `jev.decide` (Code Mode: `tools.jev.decide`), model `opencode/jev-1.13-free`, chi phí 0.

## 1. Khi nào gọi

Gọi trước khi:
- chọn giữa ≥2 hướng/approach, library hoặc cách refactor;
- sửa lớn/khó đảo ngược: schema, API, xoá dữ liệu, migration, push;
- commit/push khi diff có rủi ro hoặc chưa chắc đủ bằng chứng;
- test đỏ khó hiểu, có nhiều giả thuyết;
- review diff: scope, risk, đủ bằng chứng;
- yêu cầu/ưu tiên mâu thuẫn.

Không gọi cho kiểm tra deterministic (grep, compile, test pass), format, hoặc khi không có tiêu chí/bằng chứng.

## 2. Chuẩn bị `state`

`state` là một string. Đưa bằng chứng thật, không tóm tắt mất chi tiết, không secret/PII:

```text
Task: <yêu cầu nguyên văn>
Constraints: <AGENTS.md, quyền, scope, thời gian>
Evidence:
- <file:line> <hành vi hiện tại>
- <test/lệnh> <output thật>
- <diff/lỗi/số đo>
Options:
A: <mô tả> — <rủi ro>
B: <mô tả> — <rủi ro>
Uncertainty: <điều chưa biết>
```

## 3. Câu hỏi

Hỏi 2–3 câu, không hỏi điều đã biết:

- `choice` cho approach. `criteria` là map value → mô tả đầy đủ; thêm option "other/không đủ thông tin" nếu có thể.
- `noul` cho "đủ bằng chứng?", "đúng scope?", "có rủi ro chặn?".
- `score` cho risk/confidence/rubric. `criteria` là array có thứ tự.

## 4. Gọi tool

```js
const result = await tools.jev.decide({
  state: `Task: ...
Constraints: ...
Evidence: ...
Options:
A: ...
B: ...`,
  questions: {
    approach: {
      type: "choice",
      instructions: "Hướng nào phù hợp nhất với task và bằng chứng?",
      criteria: {
        A: "Sửa tối thiểu, đúng scope.",
        B: "Refactor rộng hơn, rủi ro regression."
      }
    },
    enough_evidence: {
      type: "noul",
      instructions: "Đã đủ bằng chứng để chọn an toàn chưa?"
    },
    risk: {
      type: "score",
      instructions: "Rủi ro của hướng đã chọn là bao nhiêu?",
      criteria: ["low: nhỏ, đảo ngược được", "medium: vừa", "high: khó đảo ngược"]
    }
  }
});
```

## 5. Đọc kết quả

- `choice`: `choice`, `confidence`, `probabilities`; xem margin giữa top 1 và top 2.
- `predicate`: `probability` 0–1.
- `score`: `score` (0-based), `label`, `probabilities`, `confidence`.

Ngưỡng:
- ≥0.85 và margin rõ → hành động, nhưng vẫn chạy test/kiểm tra.
- 0.5–0.85 → nêu uncertainty, hỏi user hoặc thu thêm bằng chứng.
- <0.5 → không dựa vào, hỏi user.
- Thiếu answer/malformed → fail closed, không coi là quyết định.

Jev chỉ cố vấn. Test, quyền host, `deny`/`permissions` và quyết định của user vẫn thắng.

## 6. Trình bày cho user

Báo ngắn gọn:
- câu hỏi đã hỏi;
- answer + probability/confidence;
- bằng chứng đã gửi (file:line, test, diff);
- chi phí (free tier);
- nếu Jev khuyên khác agent: nêu lý do và để user quyết.

## 7. Ví dụ

Trước khi commit:

```text
Task: sửa lỗi hiển thị nhãn trong tab Trạng thái cuối.
Constraints: chỉ sửa index.html; không đổi API; phải qua npm test.
Evidence:
- index.html:4120 nhãn "Đã xử lý" hardcode.
- npm test pass 42/42.
- diff: 1 dòng, không đổi logic.
Options:
A: sửa nhãn + test guard.
B: đổi cả STATUS_LABEL ở 3 nơi.
```

Hỏi `choice` (A/B), `noul` (đủ bằng chứng?), `score` (risk). Nếu A confidence 0.95, enough 0.9, risk low → làm A; nếu enough 0.6 → kiểm thêm trước khi commit.

## 8. Bảo trì

- Plugin: `~/.config/opencode/plugins/jev-builtin.js`, dùng built-in `ctx.experimental.generate.decisions`.
- Model: `opencode/jev-1.13-free`; nếu free tier đổi, thử `opencode/jev-1.13`.
- Jev 1.14 sẽ thay 1.13; khi nâng cấp, đổi model trong plugin và test lại một call.
- Không đưa secret/PII vào `state`; Jev là lớp cố vấn, không phải security boundary.

## 9. Staging-first + Phase 3 hook

Mọi git repo có nhánh staging: sửa/push **staging** trước; push staging luôn `allow`, không gọi Jev, không hỏi; chạy test staging; chỉ audit sang **main** sau khi staging pass. Main chỉ bị chặn ở repo nằm trong danh sách bảo vệ (`spx-exception-handling`); repo khác được tự do.

Hook Phase 3 trong `jev-builtin.js` tự chấm:
- `git push` / `git merge` / `gh pr merge`:
  - staging → luôn `allow`, không gọi Jev, không hỏi; force/delete staging cũng `allow`.
  - main ở repo thường (mặc định mọi repo trừ `spx-exception-handling`) → `allow`, không gọi Jev; agent tự commit/push main.
  - main ở `spx-exception-handling` → `deny` mặc định; khi user yêu cầu rõ, thêm marker one-shot `# jev-allow-main` vào đúng command → `ask` + Jev `staging_first`, `audit_ready`, `risk`; force/delete main vẫn deny.
  - `gh pr merge` ở repo thường → `allow`; ở `spx-exception-handling` → `deny`, marker one-shot khi user yêu cầu rõ → `ask`; confirm PR base là staging.
  - `--all` / `--mirror` → `deny` ở mọi repo.
  - target không rõ → `allow` ở repo thường, `ask` ở `spx-exception-handling`.
- `webfetch` / `websearch`: Jev screen prompt injection/unsafe; ≥0.9 giữ lại, 0.5–0.9 cảnh báo, <0.5 giữ nguyên.

Commit local không đi qua hook; push/merge staging luôn allow. Staging không gọi Jev; screen cố vấn; main ở `spx-exception-handling` deny mặc định, chỉ mở bằng marker one-shot khi user yêu cầu rõ; repo khác main tự do. Không tự thêm marker. Design chi tiết: `~/.config/opencode/jev-phase3-design.md`. Sau khi sửa plugin, restart OpenChamber/OpenCode server để hook được đăng ký.
