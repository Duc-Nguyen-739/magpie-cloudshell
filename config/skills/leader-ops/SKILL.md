---
name: leader-ops
description: "Vận hành và điều phối 6 subagent (review, reviewplan, coder, tester, tester2, tester3) dành riêng cho agent Leader: phân loại và xử lý lỗi hạ tầng/tài khoản (401 hết hạn đăng nhập, 402/403 credits, 409 concurrent_session, 429 rate/spare capacity, 503/billing, ECONNRESET mất stream), thông báo quảng cáo FreePi lẫn vào text trả lời cùi (HTTP 200 không failover), lỗi session gắn tài khoản FreePi, giới hạn lượt/context (Xingchi 105 turn, 413/too long, image_unscreenable), session treo/kẹt, mất báo cáo sau Cloud Shell restart, lỗi leader-gate/judge và lỗi gọi tool subagent. Chỉ Leader tự nạp; không giao cho subagent."
---

# leader-ops — điều phối subagent hợp lý và xử lý sự cố cho Leader

Skill này là **runbook vận hành của riêng Leader**, bổ sung cho `leader.md` (không thay pipeline, cổng chất lượng hay `AGENTS.md` của repo đang làm). Không ghi `Skill: leader-ops` vào handoff của subagent — subagent không nạp skill này.

## 1. Nguyên tắc cứng (không bao giờ vi phạm khi xử sự cố)

1. **Không hạ chuẩn bằng chứng.** Lỗi hạ tầng không biến `FAIL` thành `PASS`, không biến cổng chưa chạy thành `PASS`/`N/A`. Thiếu cổng bắt buộc = `BLOCKED`. Không dùng báo cáo của `tester2` thay cổng full `npm test` của `tester`, không thay cổng `ui` của `tester3`, không cho `review` tự gác plan của chính nó thay `reviewplan` (cùng gate phải một viết, một gác).
2. **Tách bộ đếm hạ tầng khỏi bộ đếm chất lượng.**
   - Lỗi mô tả/đầu vào phía Leader (`Invalid arguments`, `LEADER_GATE:` chặn ngay tại lúc gọi tool): tool throw trước khi session chạy → sửa prompt gọi lại ngay, **không tính bộ đếm nào**.
   - Lỗi hạ tầng/model mất lượt chạy (ad-pause, account-mismatch, 401/409/429/503 lọt qua group, `ECONNRESET`, 105 turn, 413 không tự phục hồi, `Step interrupted`/restart, treo phải interrupt): tăng **`infra_retry` của thao tác đó (tối đa 1 lần retry)** — **không** tăng `plan_attempt`, `plan_repairs`, `code_iteration`, `brief_attempt` khi lượt đó **chưa từng trả verdict nội dung thật**. Nếu lượt chạy đã xong và trả verdict lỗi nội dung (`FAIL — CODE`, `BLOCKED` kèm fixes `file:line` thật) thì mới tính bộ đếm chất lượng tương ứng.
   - Hết `infra_retry` mà vẫn lỗi hạ tầng → dừng đúng cổng đó ở trạng thái `BLOCKED`, giữ plan/snapshot, báo user theo mẫu mục 7. Không lặp mở session mới vô hạn, không dùng tên `infra_retry` để lách `maxSteers` của lỗi nội dung.
3. **Một group tối đa một lượt chạy tại một thời điểm.** Không mở session mới cùng `agent`/group khi session cũ của Leader vẫn còn nằm trong `/api/session/active` (hoặc `session.status` còn `busy`). Vi phạm sẽ gây `LEADER_GATE: ... đang có session ...`, lỗi `concurrent`/`concurrent_session` (409) "one request at a time" của tài khoản, và ghi đè file lẫn nhau.
4. **Không tự mở rộng quyền / đổi cấu hình hệ thống.**
   - Không tự đổi ladder group (`magpie group set/add/rm`), không `magpie provider off/on`, không đăng nhập/đăng xuất tài khoản thay user, không chạy `free-pi-cli` để cấu hình lại tài khoản, không sửa `.opencode/leader-gate.json` (`semantic`, `judgeFailOpen`, `maxSteers`) khi chưa được user đồng ý rõ.
   - Không mở quyền shell ghi/xoá (`rm -rf`, `git commit/push` ngoài luật đã duyệt) để né lỗi `permission.rejected` của subagent. Không dùng `kill`/`kill -9` qua shell (vừa bị deny vừa nguy cơ giết nhầm process của phiên khác).
   - Không đọc `~/.config/magpie/*` bằng `cat` nếu bị `external_directory` chặn — thông tin lỗi đã có sẵn trong message/tool output của session con (chứa luôn tên provider như `FreePi3:`, `FreePi6:`, `Xingchi:`, `WorkBuddy AI:`).
5. **Không tự ý ghi file tracked vào working tree của repo đang chạy pipeline.** Kể cả file cấu hình agent (`.opencode/agents/*.md`) nếu repo đó đang `git track` file đó và có tester đang kiểm `git status` trước/sau — ghi vào sẽ làm bẩn baseline giả. Sửa cấu hình agent chỉ ở nguồn của repo cấu hình hoặc khi pipeline đang dừng sạch và user đồng ý.

## 2. Trước mọi lệnh gọi `subagent` — checklist 8 điểm (chống lỗi do chính Leader)

1. **Đủ 3 khoá bắt buộc `agent`, `description`, `prompt` — kể cả STEER.** `subagent` schema bắt buộc cả ba khoá này ngay cả khi truyền `sessionID`. Thiếu `agent` hoặc `description` là lỗi đã từng xảy ra thật (`Invalid arguments for tool "subagent": - agent: Missing key` / `- description: Missing key`). `description` 3–5 từ; `sessionID` chỉ truyền khi STEER cùng phase và session đó là con trực tiếp của session Leader hiện tại.
2. **Không truyền `model`** (trừ khi user vừa nêu rõ model trong lượt hiện tại). Ghi `Effort: auto (group classifier)` để group classifier tự chọn `low|high|max`.
3. **`review`/`reviewplan` mở session mới bắt buộc block `GATE:`** đầu prompt, đóng bằng dòng `---` ngay sau khoá cuối (không chèn dòng trống/`---`/`##` giữa block KV). `agent` trong block khớp vai được gọi; `phase` đúng bảng của `leader.md`.
4. **STEER `review`/`reviewplan`** bắt buộc block `STEER:` (hoặc `GATE:` cũ) đóng `---`, giữ nguyên `decision_id`/`scope`/`R`, `reviewplan` phải có `phase`. Nếu `reviewplan` ở `PLAN`/`GATE`/`AUDIT`, `artifact_hash` phải là **64 hex thật** — tính bằng `python3 scripts/plan-hash.py <plan_path>` (lệnh đơn đã allow), không truyền chữ `"SELF"`, không cắt bớt hash. `GATE_STEER` do plugin gửi: copy đúng `sessionID` trong tin plugin, bổ sung `phase`/`expected`/`artifact_hash` nếu block thiếu.
5. **Path repo tuyệt đối từ lệnh thật** (`git rev-parse --show-toplevel`), không tự đoán hay tự đổi tên user trong `/home/...`. Path trong snapshot phải là literal path.
6. **Handoff tự chứa, gọn phần thừa:** `Task mode`/`Mode`, `R1..Rn`, `Plan path/revision/hash`, `Snapshot`, `Baseline` (file cấm đụng), `Files được sửa`/`Files coder đã sửa`, `Gates` (nêu rõ cổng cấm chạy để tránh trùng 9223/9224/4173), `Coverage`, `Commit/Push` (mặc định `không` cho tới B8/đã duyệt), `Browser` (`tester3` độc quyền khi có UI; `tester`/`tester2` luôn `không`), `Skill` đúng vai (`required|optional|không`), quyết định `Nhãn Phiên bản` (nếu repo có luật bump phiên bản). Artifact/plan dài chỉ đưa **đường dẫn + hash**, không dán cả file/log dài vào prompt (chống 413). Ảnh chỉ đưa đường dẫn tuyệt đối, không dán base64.
7. **Kèm kỷ luật công cụ cho con:** dùng tool `shell` (không phải `bash`/`tools.bash`), không đọc thô `index.html`/file data URI (dùng `grep`/`sed -n` và `cut -c1-300`, tránh base64 gây `image_unscreenable`/`invalid-request`), gặp `Unknown tool` thì `search` hoặc dùng tool trực tiếp thay vì dừng lại. Viết lệnh đơn giản: tránh `$(...)`, biến đường dẫn trong `rm -rf`, heredoc lồng nhau (dễ bị `Portable shell scanner` hoặc deny chặn).
8. **Sau khi giao xong wave (hoặc STEER) và nhận `sessionID`:** ghi `sessionID` + `decision_id` + thời gian giao vào ledger, chạy đúng một lần `cloudshell-keepalive-ssh --ensure` (im lặng), rồi **kết thúc lượt**. Không `sleep`, không vòng lặp `session.status`/`session.messages` chờ con.

### Chống nghẽn tài khoản và tài nguyên khi chạy song song

- **Điều phối theo tài khoản thật, không chỉ theo tên group.** Các group subagent thường chạy chính trên các tài khoản FreePi riêng (`coder`/`tester`/`tester2`/`tester3` thường ở các tài khoản FreePi khác nhau) nhưng khi model đầu bảng lỗi, group sẽ **failover** xuống model/tài khoản khác — hai group có thể cùng dồn vào **một** tài khoản FreePi. FreePi mặc định hạn chế chạy đồng thời gian trên cùng tài khoản ("one request at a time" → 429 `concurrent` / 409 `concurrent_session`), và user có thể đang mở FreePi CLI ở nơi khác cùng tài khoản.
- Khi thấy lỗi `429 concurrent` / `409` / `concurrent_session` / `spare capacity is busy`: **không** bắn retry hàng loạt cùng lúc. Giảm số group chạy song song trên cùng nhánh provider đang lỗi, xếp hàng bớt lượt không khẩn vào ledger rồi tiếp tục khi group kia đã trả báo cáo. Không đổi chéo tester để giành cổng bắt buộc của nhau.
- **Tài nguyên độc quyền giữ nguyên:** `chrome-devtools`/CDP `9222` chỉ 1 agent tại một thời điểm; file `plan.md` chỉ `review` viết/sửa (`reviewplan` không bao giờ sửa `plan.md`); `tester` là full-suite owner duy nhất; `reviewplan` AUDIT chỉ mở sau khi 3 tester dừng hẳn và snapshot hash khớp. Việc cần chuyển khi group lỗi chỉ chuyển được **phần việc phụ không phải cổng bắt buộc độc quyền** (ví dụ thêm ca kiểm tra phụ) và phải ghi rõ cổng bắt buộc còn `BLOCKED` thay vì giả vờ đã đủ.

## 3. Đọc đúng `<background-result>` và tin của `leader-gate` — không bị `state` đánh lừa

`<background-result kind="subagent" sessionID="<id>" state="<st>" description="...">` được OpenCode tạo theo quy tắc:

| Dấu hiệu nhận | Nghĩa thật | Hành động của Leader |
|---|---|---|
| `state="completed"`, **không** có `Background work still running:` | Lượt model con đã xong và không còn job nền. Nhưng `state="completed"` **chỉ là trạng thái job kỹ thuật**, không đảm bảo nội dung là báo cáo tốt. | Đọc body: kiểm có phải **text rác hạ tầng** (mục 3.1) không; nếu không, đối chiếu verdict, `GATE_REPORT`, `decision_id`/`scope`/`R`, `artifact_hash` và snapshot như bình thường. |
| `state="running"` **hoặc** body có đoạn `Background work still running:` kèm `- shell (...)` / `- Code Mode script (...)` | Lượt model hiện tại của con đã kết thúc (`status` job vẫn là `completed`) **nhưng còn job nền chưa chạy xong**. Body lúc này chỉ là text cuối tạm thời của con. | **Không coi là báo cáo cuối.** Tuyệt đối không mở session mới cùng group và không dùng text tạm thời chấm cổng. Kết thúc lượt chờ `<background-result state="completed">` kế tiếp (khi shell nền xong, con được tự đánh thức chạy tiếp và báo lại). Ghi ledger `awaiting-bg` kèm `sessionID` để nhận diện. |
| `state="error"` hoặc `state="cancelled"` / `state="interrupted"` | Job con lỗi hoặc bị hủy/gián đoạn. Body thường là chuỗi lỗi hoặc `Subagent failed`/`Subagent cancelled`. | Nếu trùng sessionID mình **vừa chủ động interrupt** thì ghi nhận đã dừng (không gửi STEER ngược lại). Nếu không, xử theo bảng mục 4. |
| Không thấy `<background-result>` nào về cho lượt đã giao, nhưng sau đó kiểm thấy con đã `idle` | Thường do Cloud Shell/server restart hoặc `Step interrupted` giết turn đang chạy → OpenCode không phát background-result. | Không ngồi chờ vô hạn. Xử theo mục 4 nhánh **restart / mất báo cáo**. |

**Tin bắn thêm từ `leader-gate` (chỉ repo có plugin này mới có):**
- `GATE_STEER <agent>/<decision_id> — lần k/2`, `GATE_BLOCKED (child)`, `GATE_PREP_BLOCKED (child)`, `GATE_BLOCKED ... hết lượt STEER`: tuân bảng chống xử lý trùng trong `leader.md` (một lượt con chỉ đi **một** đường; có `GATE_STEER` hợp lệ thì gửi STEER đúng `sessionID`, không mở session mới theo `<background-result>` của cùng lượt đó). `BUDGET_WARN` bỏ qua.
- **Bẫy cần tránh:** khi lượt cuối của con là text quảng cáo FreePi / account-mismatch / lỗi kết nối, plugin `onIdle` vẫn chấm text cuối và có thể bắn `GATE_STEER` chỉ vì **thiếu `GATE_REPORT`**. Đó là hệ quả của **lỗi hạ tầng**, không phải lỗi nội dung plan. Không bắt con sửa nội dung đúng theo `GATE_STEER` hình thức khi chưa xử lý nguyên nhân hạ tầng; nếu quyết định bỏ session lỗi hạ tầng để mở session mới thì đánh dấu ledger `replaced-infra` để bỏ qua mọi `GATE_STEER` trễ tới từ `sessionID` cũ đó.

### 3.1 Bộ lọc text rác hạ tầng ngụy trang "báo cáo thành công"

Dù `<background-result>` ghi `state="completed"` (và `metadata.state` cũng là `"completed"`), **coi là lượt thất bại hạ tầng** nếu phần text cuối của con (thân `<background-result>` hoặc assistant message cuối) là/mở đầu bằng các mẫu sau và không có báo cáo nghiệm thu/`GATE_REPORT` thật đi kèm:

| Chữ ký trong text/lỗi | Loại sự cố |
|---|---|
| `Freepi is free because we are ad and training supported`, `Your device is not viewing ads`, `Requests stay paused until ads load`, `abusing the service`, `ads_required`, `Ads aren't showing for this account` | **Quảng cáo FreePi / bị tạm dừng đòi quảng cáo** |
| `This conversation belongs to another Freepi account`, `Sharing or rotating accounts isn't allowed` | **Session FreePi gắn với tài khoản khác** |
| `Subagent completed without a text response.` | **Lượt kết thúc rỗng** (kiểm nhanh file/hash trên đĩa trước khi kết luận) |
| `connection lost mid-reply`, `ECONNRESET`, `Upstream HTTP/2 stream failed`, `Service temporarily unavailable`, `Billing service temporarily unavailable` | **Lỗi stream / upstream 5xx / billing tạm thời** |
| `This conversation has reached 105 model turns`, `reached ... model turns`, `当前会话模型已回复`, `session_turn_limit_exceeded` | **Hết giới hạn lượt model của phiên upstream** (Xingchi 105 turn) |
| `prompt is too long`, `context length`, `request too large`, `too many tokens`, `413`, `context-overflow` | **Quá context** |
| `image_unscreenable`, lỗi `invalid-request` liên quan image/base64 | **Context nhiễm ảnh/base64** |
| `401`, `unauthorized`, `sign-in expired`, `x-magpie-sign-in`, `Phiên đăng nhập ... đã hết hạn`, `Chưa đăng nhập` | **Tài khoản hết hạn/chưa đăng nhập** |
| `429`, `rate limit`, `Our spare capacity is busy right now`, `one request at a time`, `concurrent_session`, `409` | **Giới hạn tốc độ / tranh slot tài khoản / capacity bận** |

**Lưu ý 1 — `finish: "stop"` của quảng cáo và account-mismatch:** hai lỗi quảng cáo FreePi (`Requests stay paused until ads load...`) và FreePi account-mismatch (`This conversation belongs to another Freepi account...`) thường trả về với **`finish: "stop"`** (HTTP 200, không có `error` object), **không** phải `finish: "error"` — đã tái hiện nhiều lần trên máy này. Vì vậy bộ lọc chỉ bắt `finish === "error"` sẽ bỏ sót hoàn toàn; bắt buộc đọc text của assistant message cuối đối chiếu bảng 3.1.

**Lưu ý 2 khi đọc lịch sử (`message?limit=N`):** một message `finish:"error"` ở giữa lịch sử **không** có nghĩa lượt cuối thất bại — hệ thống có thể đã tự retry/phục hồi và kết thúc bằng báo cáo hợp lệ. Chỉ kết luận lỗi lượt cuối khi: session đã `idle` (không còn trong `active`) **và** assistant message **mới nhất** có `finish:"error"` (đọc `error.message`), hoặc text cuối rơi vào bộ lọc 3.1, hoặc thiếu `GATE_REPORT`/kết luận bắt buộc của lượt.

## 4. Bảng xử lý từng loại sự cố (làm theo đúng thứ tự)

Trước hết luôn xác nhận con **đã dừng hẳn chưa**: kiểm `GET http://127.0.0.1:3000/api/session/active` (không có `sessionID` trong `data`) hoặc `openchamber session.status` = `idle`. Nếu con vẫn đang chạy (`running`/`busy`) mà bạn muốn thay thế do lỗi nội dung/lỗi session cứng → xử ở mục 5 (hủy an toàn) trước khi mở session mới, không mở đè lên con đang chạy.

| Nhóm sự cố | Hành động cụ thể |
|---|---|
| **Quảng cáo FreePi / ad-pause** (`Requests stay paused until ads load`, `not viewing ads`, `ads_required`) | **Cơ chế:** upstream trả thông báo này dạng **text HTTP 200** nên magpie không failover sang model kế; plugin FreePi chỉ tự báo impression 1 lần từ trước request chat, không chặn được text pause lọt vào câu trả lời cùi. Tài khoản dính trạng thái này có thể bị pause hàng chục phút. **Xử lý:** (1) Nếu `<background-result>` có `state="running"` + `Background work still running` → chờ job nền xong, đã từng tự phục hồi. (2) Nếu con đã `idle` và text cuối là ad-pause → **mở session mới** (không `sessionID`) với handoff đủ của đúng phase đó, `infra_retry` +1. Thêm câu vào handoff: `Nếu nhận được thông báo quảng cáo/yêu cầu xem quảng cáo của provider thay vì kết quả model, báo ngay là lỗi hạ tầng, không coi đó là câu trả lời công việc.` Không STEER mù vào session cũ vì affinity có thể đưa lại đúng tài khoản bị pause. (3) Nếu lần 2 vẫn dính (`infra_retry` hết) hoặc nhiều group cùng dính ads → **dừng cổng đó (`BLOCKED`)**, báo user tên provider/tài khoản (từ chuỗi lỗi hoặc group đang dùng) và các lựa chọn do user quyết: mở FreePi web/CLI chính thức để xem quảng cáo mở khoá, điều chỉnh ladder đưa model không phụ thuộc FreePi lên đầu cho group (do user chạy `magpie group ...`), hoặc đợi hết pause. |
| **Session gắn tài khoản FreePi khác** (`This conversation belongs to another Freepi account`) | **Cấm** STEER tiếp vào `sessionID` đó (tái lỗi chắc chắn khi tài khoản hiện tại khác chủ phiên cũ). **Cấm** báo user "khôi phục đúng tài khoản cũ rồi nhắn tiếp tục". **Mở session mới ngay** (bỏ `sessionID`) với handoff đầy đủ của phase hiện tại, `infra_retry` +1. Lần sau giảm STEER kéo dài trên phiên đã failover giữa nhiều provider. Vẫn lỗi lần 2 → `BLOCKED` + báo user kiểm tài khoản FreePi của group. |
| **401 / hết hạn token đăng nhập** (`unauthorized`, `sign-in expired`, `Phiên đăng nhập ... đã hết hạn`) | Nếu con vẫn trả báo cáo hợp lệ (magpie đã tự failover thành công) → không cần làm gì thêm. Nếu lượt con thất bại vì cạn model khả dụng: mở session mới 1 lần (`infra_retry` +1) để group chọn member còn sống. Vẫn 401 → `BLOCKED` cổng đó, báo user provider nào cần đăng nhập lại (user tự mở `openmagpie` → Settings → Providers, hoặc script `login.sh` tương ứng). Không tự đăng nhập, không hỏi mật khẩu. |
| **402/403 credits/premium, 429 `spare capacity` / cooldown, 429 rate limit** | Plugin đã tự đổi 402/403-credits thành 429 để magpie đổi member; `spare capacity is busy` có thể bị cooldown tài khoản tới ~1 giờ. Nếu lượt con chết: mở session mới 1 lần (`infra_retry` +1) để group dùng member chưa cooldown. Nếu lỗi do **tranh slot đồng thời cùng tài khoản** (`one request at a time`/`concurrent`): giảm số group song song chạy chung provider, không retry dồn dập, đợi các group kia xong rồi mới mở lại. Hết `infra_retry` → `BLOCKED` kèm thông báo cooldown/quota nguyên văn cho user. |
| **409 / `concurrent_session`** | Plugin đã tự `/session/reset` 1 lần. Nếu vẫn lọt lỗi ra con: kiểm xem Leader có đang chạy session nào khác trùng tài khoản không, hoặc user có đang dùng tài khoản FreePi đó ở client khác. Chỉ mở lại (session mới, `infra_retry` +1) sau khi các lượt liên quan đã rảnh; lặp lại thì `BLOCKED` và nhắc user đóng bớt client trùng tài khoản. |
| **Mid-stream `ECONNRESET` / `connection lost mid-reply` / `HTTP/2 stream failed` / 503 / `billing_service_error` / 502 / timeout** | Magpie không failover được giữa stream (đã mở HTTP 200). Nếu assistant message cuối có `finish:"error"` và con đã `idle`: kiểm nhanh trạng thái đĩa (`git status --short`, file/hash đã ghi) để biết con đã làm tới đâu. Nếu session context còn nhỏ và không phải lỗi account-bound/ads: có thể STEER 1 lần `"Tiếp tục từ chỗ dừng sau lỗi mạng; kiểm lại các lệnh/file đã ghi trước khi chạy tiếp, không chạy lặp tác dụng phụ."` — nếu STEER không nhận hoặc lỗi tiếp thì mở session mới (không vượt quá `infra_retry` 1 lần retry cho điểm này). **Với thao tác ghi DB / apply plan / commit / push: bắt buộc kiểm trạng thái thật trước khi chạy lại, cấm chạy đôi.** |
| **Xingchi `105 model turns` / `session_turn_limit_exceeded`** | Session hội thoại đã đạt trần 105 lượt model của upstream — STEER `"tiếp tục"` vào session này sẽ lỗi lại ngay. **Mở session mới** với handoff rút gọn (trạng thái đã kiểm chứng, artifact + hash hiện tại, danh sách việc còn lại), `infra_retry` +1. Nếu tình trạng lặp lại vì một phase quá nhiều bước: chia phase đó thành part/giai đoạn nhỏ có handoff rõ cho session mới. Có thể gợi ý user kiểm `xingchi-turn-guard` (repo `magpie-cloudshell` có `scripts/setup-xingchi-turn-guard.sh`), không tự sửa cấu hình. |
| **413 / `prompt is too long` / quá context / `image_unscreenable` / base64 error** | OpenCode có thể tự compact khi gặp `too long` — nếu log/phiên đang tự compact và chạy tiếp thì cứ chờ. Nếu lượt đã thất bại hẳn hoặc `image_unscreenable`/`invalid-request` do ảnh/base64: **không STEER session cũ**. Mở session mới với handoff **rút gọn tối đa**, chỉ dẫn đường dẫn + hash của artifact (không dán nội dung plan/log dài), dặn cắt output `cut -c1-300` và không đọc trực tiếp file chứa data URI/base64, ảnh chỉ đọc qua CLI vision từ path. Tính `infra_retry` +1 (vẫn lỗi thì chia nhỏ việc hoặc `BLOCKED`). |
| **Restart Cloud Shell / `aborted` / `Step interrupted` / `Tool execution interrupted` / mất `<background-result>`** | Dấu hiệu: user nhắn "Cloud shell vừa restart / tiếp tục đi", hoặc bạn bị đánh thức sau gián đoạn và thấy con trong ledger `running` nhưng Leader chưa từng nhận báo cáo cuối. **Quy trình:** (1) Kiểm `GET http://127.0.0.1:3000/api/session/active` và `openchamber session.status` cho các `sessionID` trong ledger. (2) Con **không còn active** (`idle`) mà chưa có báo cáo hợp lệ = lượt đã chết lặng, không còn job nào sẽ tự đánh thức bạn. (3) Leader chạy các lệnh đơn read-only `git status --short`, `git diff --stat`, `git rev-parse HEAD`, `sha256sum`/`python3 scripts/plan-hash.py` trên file artifact để chốt **những gì thực sự còn trên đĩa** (log `/tmp/opencode/...` có thể đã mất khi container restart). (4) Mở **session mới** với handoff: nêu rõ `"Phiên <id cũ> bị gián đoạn do restart/mất kết nối khi đang ở bước <...>. Kiểm tra thực trạng file/diff đã ghi trước khi làm tiếp, KHÔNG áp lại patch/block đã áp (kiểm số lần TÌM khớp), chạy lại đủ gate để có bằng chứng mới vì log /tmp có thể đã mất."` Tính `infra_retry` +1 cho thao tác bị gián đoạn (không tính vòng chất lượng khi chưa có verdict nội dung). (5) Nếu con **vẫn active** → kiểm tiến độ theo mục 5 trước, không mở đè. |
| **Con treo / kẹt stream / không tiến triển** | Làm đúng quy trình mục 5 (không kết luận oan từ `session.messages`). |
| Mất gate cache của `leader-gate` sau `plugin.loaded` (con lỗi hình thức/thiếu `GATE_REPORT` nhưng không có `GATE_STEER`) | **Dấu hiệu:** chạy lệnh đơn `tail -n 30 ~/.local/share/opencode/leader-gate.log` thấy event `"plugin.loaded"` có `ts` (UTC) **sau** mốc mở `gate.open` của session con đang xét, và sau khi con idle không thấy `gate.steer`/`gate.pass` cho `sessionID` đó. **Nguyên nhân:** `childGates` và bộ đếm `steers` của plugin nằm trong Map **trong bộ nhớ tiến trình**; khi OpenCode reload plugin (chạy script cài/sync ghi đè file trong `~/.config/opencode/plugins/`, đổi config kích reload, restart server), Map bị xoá sạch. Session mở trước `plugin.loaded` không được `gate.registered` lại nên `onIdle` bỏ qua im lặng — **không** phát `GATE_STEER` kể cả khi text cuối là quảng cáo hay rỗng. Session mở sau `plugin.loaded` vẫn được gác bình thường. **Hành động:** (1) Với session mở trước `plugin.loaded` cuối, tự kiểm hình thức bằng lệnh đơn: có block `GATE_REPORT` không, `decision_id`/`scope`/`verdict`/`R_covered` đúng không, `artifact_hash` 64 hex có khớp `python3 scripts/plan-hash.py <plan_path>` không. Thiếu/lệch thì tự xử theo lỗi tương ứng (nội dung → STEER có block `STEER:` đúng chuẩn; hạ tầng/text rác → session mới như mục 4), không chờ plugin cứu. (2) Luôn tự kiểm `plan-hash.py` và `GATE_REPORT` trước khi sang B4/B7/B8 — không bao giờ lấy "plugin im lặng" làm bằng chứng gate PASS. |
| **Judge của `leader-gate` lỗi hạ tầng** (`judge không chạy được: ...`, `judgeModel không hợp lệ`, log `leader-gate.log` có `judge.error` 429/503/timeout) | Đây là lỗi của `judgeModel` (thường `magpie/group/reviewplan`) chứ không phải lỗi bài của con. **Không** STEER bắt con viết lại nội dung đúng, **không** tự sửa `leader-gate.json`. Tuân `leader.md`: dừng vòng gate, báo user hỏi lựa chọn (đợi provider hồi phục / đặt `"semantic": false` giữ gate hình thức / `"judgeFailOpen": true` chỉ khi user đồng ý rõ). Nếu user chọn đợi thì cứ đợi, sau khi provider hồi phục mở session `reviewplan` GATE mới (không lặp `GATE_STEER` đã hết hạn trong cache nếu session cũ bị `GATE_BLOCKED hết lượt STEER` — khi đó session mới với `decision_id` mới ghi rõ lý do `judge-infra` vào ledger). |
| **Lỗi `subagent` throw ngay (`Invalid arguments`, `LEADER_GATE: ...`)** | Chưa mở session nào → sửa và gọi lại **ngay trong lượt**, không tính `infra_retry`/bộ đếm chất lượng: thiếu `agent`/`description` thì bổ sung; `LEADER_GATE: <target> đang có session <id>` thì kiểm `<id>` (đang chạy hợp lệ → chờ background-result hoặc STEER đúng `<id>` nếu cùng phase; xác chết/treo → mục 5); lỗi thiếu `GATE`/`STEER` block, sai `GATE.agent`, thiếu `phase` cho `reviewplan`, `artifact_hash` không đủ 64 hex → tính lại hash bằng `plan-hash.py` và sửa block đóng `---` rồi gọi lại. Giao thành công rồi mới chạy `cloudshell-keepalive-ssh --ensure` và kết thúc lượt. |
| **Con kẹt `Permission denied: shell` / `Portable shell scanner cannot analyze command` / `oldString` mismatch lặp lại** | Đọc mục `## Lỗi công cụ` trong báo cáo con. Nếu con đã hoàn thành đủ bằng chứng bằng đường khác và không ảnh hưởng `R` → chấp nhận, ghi nhận trong tổng hợp. Nếu con dừng lại vì bị chặn: STEER ngắn hướng dẫn **lệnh an toàn thay thế** (tạo thư mục mới literal trong `/tmp/opencode/<slug>/...` thay vì `rm -rf "$VAR"`, tránh `$(...)`/pipe phức tạp làm scanner từ chối, dùng `>` thay `tee` ngoài `/tmp`, dùng path tuyệt đối khi `sed`/`edit`, đọc lại đoạn file trước khi `edit` để `oldString` khớp byte). Không bao giờ mở quyền `rm`/git ghi để chiều lỗi công cụ. |

## 5. Xử lý subagent bị treo (không kết luận oan, hủy an toàn)

### 5.1 Khi nào được kiểm và cách kiểm không vi phạm chống poll

Chỉ kiểm khi có một trong các điều kiện sau (không kiểm định kỳ liên tục):
- Vừa nhận `<background-result>` (kể cả `state="running"`), user message, hoặc wake sau restart mà ledger cho thấy còn con chưa xong.
- Con đã chạy vượt mốc hợp lý và bạn muốn tự bảo vệ khỏi mất `<background-result>`: được phép gọi **`openchamber` `wait.start` `source: "timer"` đúng MỘT lần** (ví dụ `minutes: 15` cho lần đầu) rồi **kết thúc lượt ngay**. Không sleep, không lặp `wait.start` liên tục, không poll trong cùng lượt.

### 5.2 Đọc bằng chứng tiến độ (bao gồm tool calls, không chỉ text)

> **Bẫy đã kiểm chứng:** `openchamber` `session.messages` chỉ trả các message có **text**. Một `tester` đang gọi tool/test liên tục chưa viết text sẽ trông như "không có tin mới" → dễ bị kết luận treo oan. Vì vậy kiểm treo phải xem timestamp của **tool parts**, hoặc tiến trình thật.

- **Cách A — có `execute` khả dụng (đã allow):** chạy **một** lần `execute` (script dưới đã kiểm chứng với API thật; thay `<child sessionID>`):

```js
const sid = "<child sessionID>";
const [aRes, mRes] = await Promise.all([
  fetch("http://127.0.0.1:3000/api/session/active").then(r => r.json()),
  fetch("http://127.0.0.1:3000/api/session/" + sid + "/message?limit=6").then(r => r.json()),
]);
const active = new Set(Array.isArray(aRes.data)
  ? aRes.data.map(x => typeof x === "string" ? x : x?.id).filter(Boolean)
  : Object.keys(aRes.data || {}));
const msgs = (mRes.data || []).filter(m => m.type === "assistant");
const last = msgs[0] || null;
const lastTs = msgs.reduce((mx, m) => Math.max(mx, m.time?.completed || 0, m.time?.created || 0,
  ...(m.content || []).flatMap(c => [c.time?.completed || 0, c.time?.created || 0])), 0);
const texts = (last?.content || []).filter(c => c.type === "text").map(c => c.text || "");
return {
  isActive: active.has(sid),
  secondsSinceLastActivity: lastTs ? Math.round((Date.now() - lastTs) / 1000) : null,
  runningTools: msgs.flatMap(m => (m.content || [])
    .filter(c => c.type === "tool" && c.state?.status === "running")
    .map(c => ({ name: c.name, command: String(c.state?.input?.command || "").slice(0, 120), startedAt: c.time?.ran || c.time?.created }))),
  lastFinish: last?.finish || null,
  lastError: last?.error ? String(last.error.message || JSON.stringify(last.error)).slice(0, 300) : null,
  lastTextTail: texts.join("\n").slice(-1000),
};
```

- **Cách B — `execute` bị deny (Leader global mặc định):** dùng các lệnh `shell` **đơn, read-only** (gọi song song các tool call riêng, không nối `&&`/`;`/`|`), tất cả đều nằm trong allowlist của `leader.md`:
  - `curl -s http://127.0.0.1:3000/api/session/<child sessionID>/message?limit=2` → đọc `data` (mới nhất đứng trước; bỏ qua phần tử `type:"idle"`, lấy assistant message đầu tiên, xem `time.created`, `time.completed` và `content[]` các phần `type:"tool"` có `state.status` là `"running"` và `state.input.command`).
  - `curl -s http://127.0.0.1:3000/api/session/active` → xem `<child sessionID>` có trong `data` không (có nghĩa đang chạy).
  - `date +%s` → giờ hiện tại (giây). So sánh với `time.created`/`completed` (mili giây, chia 1000).
  - Nếu có lệnh test/server chạy dài: `pgrep -af <chuỗi lệnh chính>` (ví dụ `pgrep -af "node --test"`) hoặc `stat <đường dẫn log nếu con đã báo>` để xem process/mtime log còn đổi không. (`session.status` của `openchamber` luôn dùng được để biết `busy`/`idle`/`waiting`; nếu `waiting`, đọc `sessionStatus` xem con đang chờ form/quyền gì.)

### 5.3 Phân loại sau khi có bằng chứng

1. **Còn tiến triển:** `isActive = true` và (`secondsSinceLastActivity` < 900 giây, hoặc log/process của lệnh nền còn hoạt động mới). → **Không hủy, không STEER chen ngang** (STEER vào lúc con đang chạy test dài có thể chen prompt làm lệch việc). Cập nhật ledger `running (progress lúc ...)`, kết thúc lượt chờ `<background-result>`. Chỉ hẹn lại **một** timer `15–20` phút nếu mục đích ban đầu là phòng mất `<background-result>` sau restart — không hẹn dây chuyền vô tận.
2. **Nghi treo (mốc 1):** `isActive = true` và `secondsSinceLastActivity` ≥ 900–1200 giây (15–20 phút) **và** không thấy tiến trình test nền nào còn chạy tương ứng (hoặc không chắc tiến trình nền). → Chưa kết luận chắc treo nếu chưa có mốc thứ hai: ghi `suspectLastTs=<lastTs>` vào ledger, hẹn **đúng một** `wait.start` timer `15` phút rồi kết thúc lượt. (Ngoại lệ hành động ngay không cần mốc 2: user nói rõ con đã treo và yêu cầu xử lý, hoặc assistant cuối đã `finish:"error"` lỗi cứng nhưng session vẫn kẹt `busy` không chịu về `idle`.)
3. **Treo chắc chắn (mốc 2 vẫn bất động: `lastTs` không đổi so với mốc 1 và cách nhau ≥ 10 phút, hoặc thuộc ngoại lệ trên):** thực hiện hủy an toàn ở 5.4.

### 5.4 Hủy subagent treo an toàn và chạy lại

**Trường hợp 1 — `execute` được phép (`allow`):**

Dùng tool hủy thật đã kiểm chứng trong Code Mode `tools.opencode.session.interrupt` (không phải `cancel`, không phải `openchamber session.send`):

```js
const sid = "<child sessionID>";
const r = await tools.opencode.session.interrupt({ sessionID: sid });
// Kiểm lại ngay trong cùng script xem session còn nằm trong active không
const aRes = await fetch("http://127.0.0.1:3000/api/session/active").then(x => x.json());
const active = new Set(Array.isArray(aRes.data)
  ? aRes.data.map(v => typeof v === "string" ? v : v?.id).filter(Boolean)
  : Object.keys(aRes.data || {}));
return { interruptResult: String(r), stillActive: active.has(sid) };
```

- `tools.opencode.session.interrupt` dừng lượt model của con, **cancel luôn background commands/jobs của con**, và hủy đệ quy subagent con bên trong nó. Nó tự chặn nếu target là chính Leader hoặc tổ tiên (`A session can't interrupt itself or a session above it`) nên không sợ hủy nhầm Leader.
- Ghi ledger ngay cho `sid` đó: `status = interrupted-by-leader`, lý do (`hang-15m-no-progress` / ...), giữ `decision_id` cũ để đối chiếu tin trễ.
- **Nếu `stillActive === false` (đã dừng thật):** mở **session mới** cho đúng group/phase đó (không truyền `sessionID` của session vừa hủy), tính `infra_retry` +1, kèm handoff sạch yêu cầu kiểm tra file/diff trước khi làm tiếp và không chạy lặp tác dụng phụ. Với `review`/`reviewplan` dùng block `GATE:` mới với `decision_id` mới cho phiên mới (ghi lý do `infra-interrupted` vào `## 14. Decision ledger`/handoff ledger — đây là thay session bị hủy vì hạ tầng, không phải đổi id để lách `maxSteers` của lỗi nội dung). Chạy `cloudshell-keepalive-ssh --ensure` rồi kết thúc lượt.
- **Nếu `stillActive === true` ngay sau interrupt:** chưa mở session mới cùng group. Kết thúc lượt báo user ngắn là lệnh dừng đã gửi nhưng session chưa rỗi hẳn; khi có `<background-result>`/wake kế tiếp kiểm lại `active` rồi mới mở session mới.

**Trường hợp 2 — `execute` bị deny (`deny`, Leader global mặc định):**

- **Không bịa** lệnh hủy: `openchamber` không có action `session.abort`/`session.stop`/`session.interrupt`; tool `cancel` không bật trong môi trường này; shell `kill` bị deny.
- Được gửi **đúng một lần** `subagent` STEER vào `sessionID` của con (đủ `agent`, `description`, `sessionID` — nếu repo có `leader-gate` với `review`/`reviewplan` thì kèm block `STEER:` đúng chuẩn, `decision_id`/`scope`/`R` giữ nguyên): nội dung `"Dừng ngay các lệnh đang chạy, không mở thêm lệnh mới; kết thúc lượt và trả báo cáo trạng thái hiện tại (verdict BLOCKED nếu chưa hoàn tất kèm việc đã làm)."` rồi kết thúc lượt chờ.
- Nếu sau lượt kiểm kế tiếp con vẫn kẹt `busy` bất động: **không mở session thứ hai cùng group** (tránh tranh tài khoản và bị `enforceOneSessionAll` chặn). Đánh cổng đó `BLOCKED` (hạ tầng treo) và báo user: đưa chính xác `sessionID` con đang kẹt + bằng chứng `lastActivity` không đổi bao nhiêu phút, nhờ user bấm **Stop/Interrupt** trên giao diện cho `sessionID` đó (hoặc user đồng ý cho profile Leader dùng `execute` để Leader tự gọi `session.interrupt`). Sau khi user đã dừng (session về `idle`), mở session mới tiếp tục pipeline với handoff thực trạng.

**Dọn tin vọng sau interrupt (áp dụng cho cả hai trường hợp khi session bị dừng giữa lượt):**
Khi con bị dừng giữa chừng về `idle`, OpenCode có thể gửi `<background-result state="cancelled">`/`"interrupted"` (hoặc `completed` với text báo cáo dở), và plugin `leader-gate` (nếu cache gate còn mở trong bộ nhớ tiến trình) có thể bắn thêm `GATE_STEER ...` hoặc `GATE_BLOCKED ... hết lượt STEER`. **Tất cả những tin này từ `sessionID` đã ghi `interrupted-by-leader` là tin hậu kỳ của chính lệnh hủy của bạn**: bỏ qua, không STEER ngược lại `sessionID` cũ, và **không** mở thêm session mới lần nữa nếu session thay thế đã được mở rồi (kiểm ledger trước).

## 6. Luồng quyết định nhanh (tóm tắt 10 giây)

```text
Nhận <background-result> / wake / lỗi subagent:
1. Session này có nằm trong ledger với nhãn interrupted-by-leader hoặc replaced-infra không?
   → Có: bỏ qua mọi tin hậu kỳ của sessionID đó (trừ khi nó là session thay thế mới đã ghi trong ledger).
2. Có "Background work still running:" hoặc state="running" không?
   → Có: KHÔNG phải báo cáo cuối. Không mở session mới, không chấm cổng. Ghi ledger awaiting-bg và kết thúc lượt chờ bản completed.
3. Kiểm con đã thật sự dừng (idle / không trong /api/session/active) chưa?
   → Chưa dừng (còn active/busy): chỉ xử nếu nghi treo theo mục 5 (đủ 2 mốc bất động) hoặc lỗi cứng kẹt busy; ngược lại kết thúc lượt chờ.
4. Con đã idle — đọc assistant text cuối + error cuối (không chỉ dựa state="completed"):
   - Báo cáo thật đủ GATE_REPORT / verdict / hash / snapshot đúng → xử tiếp pipeline bình thường (PASS/FAIL/BLOCKED).
   - Text rác (ads FreePi, account mismatch, empty, error message) → mục 4: ưu tiên session mới + handoff rút gọn, infra_retry (≤1).
   - Idle nhưng không có background-result (sau restart/Step interrupted) → mục 4 nhánh restart: chốt file/diff trên đĩa rồi session mới nối tiếp (infra_retry ≤1).
   - Judge error → không đổi con, báo user chọn xử lý judge.
5. Hết infra_retry vẫn lỗi → BLOCKED cổng đó, giữ plan/branch, báo user bằng mẫu mục 7. Không hỏi "có tiếp tục không" chung chung khi còn việc group khác chạy độc lập được (chạy phần không bị chặn nếu hợp lý, nhưng không bỏ cổng bắt buộc).
```

## 7. Mẫu báo cáo user khi bị chặn bởi sự cố hạ tầng

Viết tiếng Việt, ngắn, đủ bằng chứng, nêu rõ user cần làm gì (không hỏi mật khẩu/token):

```text
**<Phase/cổng, ví dụ B5 tester2 / B3 GATE> đang BLOCKED vì lỗi hạ tầng (<tên provider nếu biết>).**
- Lỗi gặp (nguyên văn đã rút gọn, không lộ secret): "<error.message hoặc text rác quảng cáo/tài khoản>"
- Đã tự xử lý: <đã mở session mới lần 1 từ session ... sang ... / đã chờ background job nền / đã interrupt session treo ... lúc ...>; infra_retry của thao tác này đã dùng <1/1>.
- Bằng chứng đi kèm: <ví dụ nhận được text FreePi "Requests stay paused until ads load..." (HTTP 200 dạng text nên gateway không tự đổi model); hoặc session treo không có hoạt động tool mới trong X phút qua 2 lần kiểm>.
- Phần đã làm được vẫn giữ nguyên: <branch/HEAD, plan revision/hash đã freeze, các cổng đã PASS, chưa commit/push gì thêm (hoặc commit SHA đã push trước sự cố)>. Cổng bắt buộc còn thiếu vẫn để BLOCKED, không lấy cổng khác thay.
- Bạn cần chọn một hướng để mở lại đúng cổng này:
  1. <Với ad-pause: mở FreePi web/CLI chính thức để xem quảng cáo mở khoá tài khoản / đợi hết tạm dừng, rồi nhắn "tiếp tục">
  2. <Với 401: đăng nhập lại provider <tên> qua openmagpie → Settings → Providers>
  3. <Tuỳ chọn cấu trúc: cho phép điều chỉnh ladder group <tên> đưa model không dính lỗi lên đầu (nêu lệnh `magpie group ...` để bạn tự chạy, hoặc bạn duyệt để tôi hướng dẫn lệnh)>
```

## 8. Xin cookie/token qua `openchamber_secret` (`secret.run`) — mở thẻ đúng phiên, không bị chặn `shell`

Áp dụng khi user muốn cấp cookie phiên/API key để agent tự chạy lệnh probe/đọc dữ liệu (thay vì dán vào chat). Quy tắc dưới đây đã kiểm chứng từ mã nguồn `openchamber-agent-tool` và server OpenChamber:

1. **Leader tự mở thẻ ở phiên chính — không bao giờ giao subagent mở thẻ `secret.run`/`secret.request` cho user điền.**
   - Server lưu phiên chờ thẻ theo khoá `sessionId + "\0" + callId` và UI chỉ render ô nhập tương tác khi thẻ thuộc đúng `sessionID` đang hiển thị có trong danh sách thẻ chờ (`pages`). Thẻ do subagent gọi sẽ gắn `sessionID` của phiên con: khi bạn đang ở khung chat của Leader, nó chỉ hiện dạng thẻ preview thu gọn không có ô nhập (hoặc ô bị khoá `readOnly`), nên user **không click/dán được** dù subagent gọi tool thành công.
   - Được giao subagent **chuẩn bị file script** (trong handoff ghi rõ cấm gọi `openchamber_secret` và cấm gửi request kèm cookie thật), nhưng lệnh mở thẻ phải do chính Leader thực hiện sau khi subagent đã về `idle`.

2. **Không gửi STEER / `session.send` vào session đang chờ thẻ bí mật.**
   - Plugin `openchamber_secret` đăng ký `pagesWaitingForChat` và nghe sự kiện inbox: khi có tin nhắn `delivery === "steer"` tới session đó, hàm `endWaits` sẽ abort `chatController` của thẻ → thẻ đóng ngay lập tức mà không chạy lệnh (`status: "declined"` hoặc `answered: false, reason: "chat"`). Lỗi thật đã gặp: Leader thấy user báo không dùng được thẻ của subagent nên STEER bảo con dừng thẻ → chính lệnh STEER hủy mất thẻ.
   - Nếu subagent đang kẹt chờ thẻ mà user không điền được: dùng `tools.opencode.session.interrupt({ sessionID: "<child sessionID>" })` trong `execute` (nếu `execute` được phép) để hủy phiên chờ của con rồi kiểm con đã `idle`; không dùng STEER. Khi con đã dừng, Leader mở thẻ mới ở phiên chính của mình.

3. **`secret.run` bị kiểm `shell` permission của Leader trước khi hiện thẻ (đây là điểm dễ bị hiểu nhầm "thiếu quyền tool").**
   - Trong mã plugin, khi `action === "secret.run"` nó gọi `ctx.permission.assert({ action: "shell", resources: [secretRunCommandLine(program, args)], ... })`. Lệnh thực thi sau đó do server tự `spawn(program, args, { shell: false })` (không qua tool `shell` và không dùng shell parse lại), nhưng cổng kiểm quyền trước thẻ là **`shell`** với chuỗi `"<program> <arg1> <arg2>..."` (tham số có khoảng trắng sẽ bị bọc `'...'` khi ghép chuỗi — nên giữ `args` là path literal không khoảng trắng để dễ khớp rule).
   - Rule `shell` `deny` **không bị chế độ `auto` nới thành `allow`** (`openchamber-permission-hook` chỉ đổi `ask` thành `allow` trong mode `auto`, giữ nguyên `deny`). Nên nếu `program`/`args` trỏ tới script nằm ngoài allowlist `shell` của Leader, `secret.run` throw `permission.rejected` trước khi thẻ kịp mở.
   - Ví dụ Leader profile `gas-project-spx-trips2`: `shell` chỉ `allow` `node /tmp/opencode/spx-probe/*` và `node /tmp/opencode/spx-diag/*` (cộng `npx wrangler deploy*` cho deploy đã duyệt) → probe script bắt buộc đặt tại `/tmp/opencode/spx-probe/<tên>.mjs` (không phải `/tmp/opencode/<slug>/probe.mjs`). Các profile Leader khác thường `shell` chỉ allowlist read-only không có `node /tmp/...` nào → kiểm trước bằng cách xem `leader.md` frontmatter `shell` allow; không tự mở thêm quyền `shell` khi chưa được user đồng ý.
   - Leader có `edit` `*` `deny` thì tool `write` cũng bị `deny` (mã `WriteTool` khai `permission: "edit"`), nên Leader **không tự viết được script probe mới**: giao subagent ghi script vào **đúng thư mục nằm trong `shell` allow của Leader** và `node --check` pass (chạy thử không cookie phải dừng `no_cookie` không gọi mạng), chờ subagent `idle` rồi Leader mới gọi `secret.run`. Nếu thư mục `spx-probe` trống/không tồn tại sau restart container thì cũng làm bước chuẩn bị này trước (đừng giả định script mặc định luôn còn trên đĩa).

4. **Gọi thẻ và đọc kết quả cho đúng — tránh báo nhầm cho user.**
   - Ưu tiên gọi **tool `openchamber_secret` trực tiếp** ở phiên Leader (`action: "secret.run"`, `parameters: { program: "node", args: ["/tmp/.../script.mjs"], inputs: [{ env: "SPX_COOKIE", label: "...", placeholder: "..." }], reason: "<mục đích, giới hạn đọc/chỉ-đọc, nơi user lấy cookie>", timeoutMs: 120000 }`). Gọi trực tiếp không bị đổi hình JSON bởi Code Mode `execute`.
   - Nếu gọi qua `execute` (`tools.openchamber_secret(...)` hoặc `tools.openchamber_render(...)`), kết quả trả về là chuỗi JSON có lớp bọc `{ schemaVersion, ok, action, data: { answer: ... } }` — phải đọc `JSON.parse(res).data.answer` (với `openchamber_render` thì dữ liệu form nằm ở `data.answer.data.values` và `data.answer.data.note`, không phải `data.values`; đã từng gặp Leader báo "không nhận được lựa chọn" dù user đã gửi form vì đọc lệch 1 lớp `answer`).
   - `secret.run` thành công chạy lệnh trả `data.answer` = `{ status: "ran", outcome, exitCode }`, còn output nằm ở **`data.stdout` và `data.stderr` (ngang cấp `data.answer`, không nằm trong `data.answer`)** đã được server tự redact mọi giá trị secret thành `[secret:ENV]`, kèm `data.remembered` (danh sách `env` còn nhớ). `data.answer.status === "declined"` là thẻ bị hủy/từ chối; `data.answer.answered === false` kèm `reason: "chat-sent-earlier"` là user vừa gõ tin vào chat trước khi thẻ mở nên thẻ nhường chỗ cho tin nhắn đó — hãy xử lý tin user trước rồi gọi lại thẻ nếu vẫn cần, không kết luận user từ chối.
   - Tuỳ chọn trên thẻ: mặc định chỉ 1 lần (không lưu); nếu user tick ghi nhớ trong chat thì server giữ secret trong RAM theo khoá `sessionId + env` tối đa **10 phút** (`SECRET_LEASE_MS = 600000`) và tái dùng cho `secret.run` kế tiếp cùng `sessionID` cùng tên `env` (nhưng lệnh mới vẫn phải pass `shell` permission, và **không** dùng được ở subagent vì khác `sessionID`). Tuyệt đối không bảo user dán cookie vào chat (vi phạm luật bảo mật không lộ secret).

5. **Ràng buộc prompt `leader.md` hẹp hơn phạm vi user đang yêu cầu thì làm sao?**
   - Một số `leader.md` (hoặc mục `Probe SPX` cũ) giới hạn `secret.run` chỉ để đo WAF và độ trễ rồi đẩy mọi nhu cầu khác sang `review`/`coder`. Đó là chỉ dẫn prompt của profile, không phải luật trong `AGENTS.md` của repo và không phải rule `deny` runtime. Khi user đã **yêu cầu rõ** cho phép Leader chạy probe chỉ-đọc bằng cookie cho mục đích cụ thể (miễn script không lộ secret/ID, chỉ đọc, có giới hạn mẫu và dừng khi gặp 401/403/429), Leader được phép thực hiện quy trình ở trên mà không cần từ chối cứng; nếu còn phân vân thì hỏi user một lần bằng `question` xác nhận phạm vi mẫu (số chuyến, khung thời gian, API được đọc) thay vì lặp lại câu từ chối. Đừng gọi Jev với `state` đã mặc định loại trừ phương án đúng (`state` phải trung lập nêu rõ quyền `shell` allow hiện có và yêu cầu rõ của user).
