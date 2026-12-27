# Routing group — chín group mẫu + group/free

Group là nhiều model mà agent chọn như **một**. OpenCode và OpenChamber trỏ vào
`group/leader`; gateway quyết định model nào trả lời từng lượt, và tự chuyển model kế
tiếp khi model hiện tại hỏng, hết quota hoặc bị chặn.

> **Model trong group do bạn tự chọn.** Các ladder trong tài liệu này là **ví dụ**;
> repo không đồng bộ ladder từ máy tham chiếu và `finish.sh` không reset group đã có.

## Định nghĩa

Chín group mẫu: sáu group subagent (`review`, `reviewplan`, `coder`, `tester`,
`tester-2`, `tester-3`) dùng `routing=order`, `effort=auto`, classifier
`opencode-zen/jev-1.13-free`; `group/leader` chỉ `routing=order`, `stays=turn`, levels
`max` (không classifier/effort); `group/main` dùng classifier/effort + `context=131000`;
`group/compress` dùng `routing=order`, `levels=low`, không classifier/effort;
**không group nào có rule**. Levels hiện tại trên máy tham chiếu:
`main` `low,high,max`; `leader` `max`; `review`/`reviewplan`/`coder` và ba tester
`low,high,max`. `group/free` là group cho **tác vụ phụ** (title/tên session, tóm tắt,
docs) của OpenCode/OpenChamber, người dùng tự quản ladder; `group/compress` lo nén hội
thoại OpenCode V2.

### `group/main` — chat thường ngày (ví dụ)

`stays=session` để hội thoại bám một tài khoản, prompt cache còn giá trị. Máy tham
chiếu **bật** group này (không agent nào dùng mặc định; OpenCode/OpenChamber dùng
`group/leader`). Ladder hiện tại: `freepi/deepseek-v4.1-flash` →
`autoclaw/zai_glm-5.3-flash` (hai bậc `agy-cli` và `glm-5.3-flash` đang thiếu/không
expose).

```sh
magpie group add "Main" \
  models=freepi/deepseek-v4.1-flash,workbuddy-ai/hy4flash-free,agy-cli/gemini-3.8-flash,agy-cli/gemini-2.5-flash-lite,autoclaw/zai_glm-5.3-flash,workbuddy-ai/glm-5.3-flash \
  routing=order stays=session
magpie group set main levels=low,high,max classifier=opencode-zen/jev-1.13-free effort=auto context=131000
# bật/tắt: magpie group on main · magpie group off main
```

### `group/leader` — OpenChamber: plan + điều phối

`stays=turn`; máy tham chiếu hiện dùng `workbuddy-ai/minimax-m4:max` →
`workbuddy-ai/deepseek-v4.1-flash:max`, levels `max`. Đây là group **ví dụ**;
model do bạn chọn. `gpt-6-astra` từng bị bỏ khỏi group vì pool upstream của Xingchi
trả 503 — xem [`providers.md`](providers.md).

```sh
magpie group add "Leader" \
  models=xingchi/gpt-6.1-sol:high,freepi6/deepseek-v4.1-flash,agy-cli/claude-opus-4-6-thinking,workbuddy-ai/deepseek-v4.1-flash-sg \
  routing=order stays=turn
magpie group set leader levels=max
```

### `group/review` — khảo sát codebase và viết plan

`stays=turn` để sau này thêm bậc failover mà không phải đổi kiểu giữ hội thoại.
Levels `low,high,xhigh,max`, classifier `opencode-zen/jev-1.13-free` + `effort=auto`:
Jev đánh giá từng turn và có thể nâng `#high` lên `xhigh`/`max` (model 6.3 astra có
`high,xhigh,max`).

```sh
magpie group add "Review" \
  models=freepi/deepseek-v4.1-flash:high,workbuddy-ai/deepseek-v4.1-flash-sg:high,workbuddy-ai/hy4flash-free:high \
  routing=order stays=turn
magpie group set review levels=low,high,xhigh,max classifier=opencode-zen/jev-1.13-free effort=auto
```

Repo đã có ba bậc; thêm bằng `magpie group set review models+=<provider/model>`. Nên
đặt model khác family ở cuối ladder để failover thật sự khi FreePi cạn quota.

### `group/reviewplan` — kiểm chứng/sửa plan và audit cuối

Dùng tài khoản FreePi chính để không giành slot với `review`; WorkBuddy dự phòng.
Cùng levels/classifier/effort với `group/review`; hiện chưa có model khác family nên việc
kiểm chứng chưa độc lập hoàn toàn. Thêm model khác family khi có điều kiện.

```sh
magpie group add "Reviewplan" \
  models=freepi5/deepseek-v4.1-flash:high,workbuddy-ai/deepseek-v4.1-flash-sg:high,workbuddy-ai/hy4flash-free:high \
  routing=order stays=turn
magpie group set reviewplan levels=low,high,xhigh,max classifier=opencode-zen/jev-1.13-free effort=auto
```

`scripts/setup-groups.sh` chỉ tạo hai group này khi thiếu; `--force` **không** reset
chúng. `finish.sh` không dùng `--force`, nên ladder người dùng tự thêm không bị xoá.
Muốn reset:
`magpie group rm review` (hoặc `reviewplan`) rồi chạy lại script.

### `group/coder` — viết code theo plan

FreePi chính `high`, DeepSeek SG `high` dự phòng.

```sh
magpie group add "Coder" \
  models=freepi/deepseek-v4.1-flash:high,workbuddy-ai/deepseek-v4.1-flash-sg:high \
  routing=order stays=turn
magpie group set coder levels=low,high,max classifier=opencode-zen/jev-1.13-free effort=auto
```

### `group/tester` — kiểm tra, chạy test

FreePi4 để ba tester chạy song song không giành slot; WorkBuddy GLM dự phòng.

```sh
magpie group add "Tester" \
  models=freepi4/deepseek-v4.1-flash,workbuddy-ai/glm-5.3-flash \
  routing=order stays=turn
magpie group set tester levels=low,high,max classifier=opencode-zen/jev-1.13-free effort=auto
```

### `group/tester-2` — tester độc lập, chạy song song

FreePi2 đứng đầu; WorkBuddy và AutoClaw dự phòng. Dùng pool khác Tester để hai bên
không giành cùng một quota.

```sh
magpie group add "Tester 2" \
  models=freepi2/deepseek-v4.1-flash,workbuddy-ai/hy4flash-free,autoclaw/zai_glm-5.3-flash \
  routing=order stays=turn
magpie group set tester-2 levels=low,high,max classifier=opencode-zen/jev-1.13-free effort=auto
```

### `group/tester-3` — tester thứ ba, soi hợp đồng dữ liệu

FreePi3 đứng đầu; Kiro, AutoClaw, Gemini và hai bậc WorkBuddy dự phòng.

```sh
magpie group add "Tester 3" \
  models=freepi3/deepseek-v4.1-flash,kiro/claude-haiku-4.5,autoclaw/zai_glm-5.3-flash,agy-cli/gemini-3.8-flash,workbuddy-ai/hy4flash-free,workbuddy-ai/deepseek-v4.1-flash-sg \
  routing=order stays=turn
magpie group set tester-3 levels=low,high,max classifier=opencode-zen/jev-1.13-free effort=auto
```

### `group/compress` — nén hội thoại của OpenCode V2

`scripts/setup-groups.sh` tạo group này khi thiếu (giữ nguyên ladder nếu đã có, trừ
`--force`). OpenCode trỏ `agents.compaction.model` vào `magpie/group/compress`. Group
dùng `routing=order`, `stays=off`, `levels=low`, không classifier/effort. Trên máy
tham chiếu hiện tại:

```sh
magpie group add "compress" \
  models=workbuddy-ai/deepseek-v4.1-flash,autoclaw/zai_glm-5.3-flash,opencode-zen-free/deepseek-v4.1-flash-free,tokenharbor/deepseek-v4.1-flash:free,freepi8/deepseek-v4.1-flash \
  routing=order stays=off
magpie group set compress levels=low
```

Cấu hình nén (`compaction.auto/background`, `buffer: "25%"`, `keep.tokens: 30000`) do
`scripts/setup-agents.sh` + `scripts/set-opencode-compaction.py` đặt khi thiếu — xem
[`opencode.md`](opencode.md).

### `group/free` — group cho tác vụ phụ

Do **người dùng tự tạo** (không có trong `setup-groups.sh`). Trên máy tham chiếu hiện
tại: `routing=order`, `stays=off`, `levels=none`, không classifier/effort, ladder
`nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` →
`opencode-zen-free/deepseek-v4.1-flash-free` → `freepi7/deepseek-v4.1-flash` →
`workbuddy-ai/deepseek-v4.1-flash`. OpenCode và OpenChamber trỏ **small model**
(title/tên session, tóm tắt, docs) vào `magpie/group/free`; riêng nén hội thoại dùng
`group/compress`.

### Provider đang tắt

Đang tắt: `copilot`, `kilo`, `cline`, `autoclaw`; `xingchi` bật (`gpt-6.3-astra`).
`opencode-zen-free` **bật** (free tier hoạt động lại 2026-11-25); `agnes`, `aihubmix`,
`tokenharbor`, `openrouter`, `nvidia` bật; `qoder`/`antigravity` chỉ còn record trong
`providers.json` và không hiện vì thiếu plugin; `kiro`/`sybil` có plugin nhưng chưa
đăng nhập nên không hiện; `agy-cli` **không cài** trên máy tham chiếu (repo vẫn cài như
tuỳ chọn). `aihubmix` chỉ còn 1 model `-free` đang expose; model `-free` cũ trả câu từ
chối khi tài khoản chưa nạp tiền — đừng đưa vào group nào.
`opencode-zen` vẫn bật nhưng **chỉ** giữ `jev-1.13-free` làm classifier, không phải
rung fallback: script đọc danh sách đang expose rồi bỏ mọi model khác, nên model free
mới của Zen không tự lọt vào.

Group đã bỏ khỏi định nghĩa (`code`, `glm`, `deepseek`) được
`setup-groups.sh --force` xoá bằng `magpie group rm`, vì `group add` không dọn group
thừa. `free` **không** nằm trong danh sách này: nó là group tác vụ phụ đang dùng, không
phải tên cũ của group nén.

## Vì sao như vậy

**Chia group theo vai.** Leader, Review, Reviewplan, Coder và ba Tester là bảy vai khác
nhau, nên mỗi vai một group thay vì dùng rule `intent` trong một group chung: classifier
có thể đoán sai, còn group riêng thì lượt nào cũng bắt đầu đúng model. Cách này cũng cho
ba tester chạy song song mà không tranh nhau một ladder.

**Thứ tự model.**

- `main`: FreePi trước, rồi GLM-5.3 Flash của AutoClaw.
  Nếu FreePi đầu ladder 429 nhiều thì bỏ khỏi group hoặc tắt tạm bằng
  `magpie group off main`.
- `leader`: WorkBuddy MiniMax-M4 `:max` trước, DeepSeek V4.1 Flash `:max` dự phòng.
  Đây là ladder hiện tại của máy tham chiếu; bạn có thể đổi sang model khác.
- `review`: WorkBuddy DeepSeek V4.1 Flash trước, FreePi4 `:max` dự phòng.
- `reviewplan`: FreePi `:max` trước, WorkBuddy DeepSeek dự phòng.
- `coder`: FreePi3 `:max`, WorkBuddy DeepSeek dự phòng.
- `tester`: FreePi2 `:high` → TokenHarbor Muse Ember (free) → AiHubMix Muse Ember
  (free).
- `tester-2`: FreePi7 `:high` → AutoClaw GLM → TokenHarbor Muse Ember.
- `tester-3`: WorkBuddy DeepSeek → FreePi5 `:max` → AutoClaw GLM.

**Chia tài khoản FreePi.** Trên máy tham chiếu: `main`/`reviewplan` dùng FreePi chính
(15k credit/ngày), `review` FreePi4, `coder` FreePi3, `tester` FreePi2, `tester-2`
FreePi7, `tester-3` FreePi5. Nhờ vậy ba tester và
review/reviewplan chạy song song không giành một slot "one request at a time" của cùng
tài khoản.

`routing=order` nghĩa là model đầu trả lời; chỉ khi nó không trả lời được mới sang model
sau.

**`stays`.** `session` giữ một tài khoản suốt phiên → prompt cache còn giá trị, rẻ và
nhanh; dùng cho chat. `turn` cho phép đổi model mỗi lượt; dùng cho pipeline
Leader → Review → Reviewplan → Coder → Tester.

**`levels`.** Phần lớn group mở `low`, `high`, `max`; `leader` chỉ mở `max` (model
trong ladder ghim `:max`). Model nào không có mức được chọn thì magpie gửi mức gần
nhất.

**`effort=auto` + `classifier`.** Mỗi lượt, model nhỏ `opencode-zen/jev-1.13-free` đọc
yêu cầu và chọn mức reasoning thay vì agent luôn dùng một mức. Rẻ hơn cho câu hỏi ngắn,
vẫn sâu cho việc khó. Classifier chỉ là model *phụ*: nó không nằm trong ladder, không
hiện ra cho agent chọn.

**Không rule.** Ảnh và nén hội thoại đã có đường riêng: ảnh do agent gửi thẳng model đọc
được ảnh, còn nén hội thoại do OpenCode tự làm (`agents.compaction.model` trỏ
`group/compress`, `compaction.buffer: "25%"`, `keep.tokens: 30000`) chứ không dựa vào
rule `compact` của gateway.

## Sửa group

```sh
magpie group main                      # xem định nghĩa hiện tại
magpie group leader
magpie groups                          # danh sách + agent nào dùng

magpie group set main models+=freepi/deepseek-v4.1-flash   # thêm vào cuối
magpie group set main models-=autoclaw/zai_glm-5.3-flash   # bỏ
magpie group set leader stays=session                      # đổi cách giữ hội thoại
magpie group set main levels=low,medium,high,max
magpie group set main effort=agent                         # tắt classifier, để agent tự chọn
magpie group set main classifier=opencode-zen/jev-1.13-free

magpie group rule main                    # rule đang có, đánh số
magpie group rule add main use=… tokens=200k
magpie group rule rm main 2
magpie group rm coder                     # xoá group
```

Lưu ý: `magpie group add <tên đã dùng>` **thay** group đó. `scripts/setup-groups.sh`
chỉ thay khi có `--force`; `finish.sh` và `bootstrap.sh` gọi **không** `--force` để
không reset ladder người dùng đã sửa. Ngoại lệ: `review`/`reviewplan` chỉ được tạo
khi thiếu, `--force` cũng không reset; `group/compress` giữ ladder nếu đã có (chỉ thay
khi `--force`). Reset một group bằng `magpie group rm <id>` rồi chạy lại script.

## Kiểm tra

```sh
magpie group main | head -20
magpie groups
magpie claude group/main      # nếu có Claude Code
magpie opencode group/main
```

Agent đọc model lúc khởi động — mở phiên mới để thấy thay đổi.
