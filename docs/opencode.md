# OpenCode + magpie — chúng nối với nhau thế nào

OpenCode không gọi thẳng WorkBuddy/AutoClaw. Nó gọi **một** provider tên `magpie`,
trỏ vào gateway local; magpie mới là chỗ biết model nào thuộc provider nào.

```
opencode    ──HTTP──▶  http://127.0.0.1:3425/v1  ──▶  group/leader  ──▶  provider thật
openchamber ──HTTP──▶  http://127.0.0.1:3425/v1  ──▶  group/leader  ──▶  provider thật
```

## magpie ghi gì vào `opencode.jsonc`

Khi bạn chạy `magpie opencode group/leader`, magpie sửa
`~/.config/opencode/opencode.jsonc` (bản OpenCode cũ dùng `opencode.json`; giữ nguyên phần còn lại) và thêm/cập nhật:

```json
{
  "model": "magpie/group/leader",
  "providers": {
    "magpie": {
      "name": "magpie",
      "package": "aisdk:@ai-sdk/openai-compatible",
      "compatibility": { "supportsPromptCacheKey": true },
      "settings": {
        "baseURL": "http://127.0.0.1:3425/v1",
        "apiKey": "magpie"
      },
      "models": {
        "group/leader": { "name": "Leader · routing group", "limit": { "context": 1000000, "output": 128000 }, "variants": [ … ] },
        "group/main":   { "name": "Main · routing group", … },
        "autoclaw/zai_glm-5.3-flash": { … },
        "…": {}
      }
    }
  }
}
```

- `apiKey: "magpie"` là chuỗi giả — gateway local không kiểm tra key. Đừng đổi thành key thật.
- Trên máy này (OpenCode V2) khối `providers.magpie` **không có `models`**: OpenCode
  tự hỏi gateway `GET /v1/models` rồi dựng danh sách, nên nó luôn khớp cái magpie đang
  phục vụ — hiện **9 `group/*`** (gồm `group/compress`) + các model lẻ
  (`freepi/…` … `freepi7/…`, `nvidia/…`, `opencode-zen-free/…`). Bản OpenCode cũ
  (hoặc file do OpenChamber sinh) có thể kèm map `models` tĩnh; cả hai cách đều chạy,
  chỉ đừng sửa tay.
- Mỗi group có `variants` đúng bằng levels của group: `max` với `leader`,
  `low`/`high`/`max` với phần lớn group còn lại; gọi
  `magpie/group/leader#max` là chọn mức đó.
- **Đừng sửa tay khối `providers.magpie`**: lần sau magpie ghi đè. Muốn đổi thì đổi ở
  magpie (`magpie provider …`, `magpie group …`, `magpie model name …`) rồi chạy lại
  `magpie opencode …`.

OpenCode V2 tự nạp lại cấu hình khi file đổi; agent đang chạy vẫn giữ model của phiên
hiện tại — mở phiên mới.

## Nén hội thoại dùng group/compress

OpenCode V2 tự viết summary khi nén hội thoại. Cấu hình trong
`~/.config/opencode/opencode.json` (máy tham chiếu):

```json
"agents": {
  "compaction": { "model": "magpie/group/compress" }
},
"compaction": {
  "auto": true,
  "background": true,
  "buffer": "25%",
  "keep": { "tokens": 30000 }
}
```

`scripts/setup-agents.sh` (chạy trong `bootstrap.sh` và `finish.sh`) gọi
`scripts/set-opencode-compaction.py` để thêm các khoá trên khi thiếu: model ưu tiên
`magpie/group/compress`, lùi `magpie/group/free` khi máy chưa có compress; chưa có cả
hai thì để OpenCode tự chọn (model của session). Script **chỉ thêm khi thiếu** — nếu
bạn đã đặt model/khoá khác, nó giữ nguyên và cảnh báo (`different:…`).

- `group/compress` do `scripts/setup-groups.sh` tạo khi thiếu: `routing=order`,
  `stays=off`, `levels=low`, không classifier/effort. Trên máy tham chiếu:
  `workbuddy-ai/deepseek-v4.1-flash` →
  `opencode-zen-free/deepseek-v4.1-flash-free` →
  `freepi7/deepseek-v4.1-flash-1214`. Sửa ladder bằng
  `magpie group set compress models=…` (script không reset ladder đã sửa, trừ `--force`).
- `group/free` (người dùng tạo) dành cho tác vụ phụ: small model/title/tóm tắt/docs và
  walkthrough của OpenChamber, không dùng cho nén hội thoại.
- `compaction.background: true` cho phép OpenCode nén ở nền; `compaction.buffer: "25%"`
  là ngưỡng kích hoạt nén (mặc định 15% context) — không phải `context` của group.
- `compaction.keep.tokens: 30000` giữ lại 30k token gần nhất khi nén.
- Nếu lượt nén lỗi (model free chậm/rate-limit), OpenCode chỉ fallback về model session
  khi **không resolve được** model, không phải khi request lỗi. Theo dõi lượt nén đầu.
- Kiểm tra: `magpie group compress`; `opencode api get /api/agent/compaction` → model
  `group/compress`; `bash scripts/doctor.sh` kiểm tra đủ `buffer`/`keep`/`background`.
- Revert: xoá `agents.compaction` hoặc đặt `"model"` về model của group chính; xoá
  `compaction.buffer`/`compaction.keep` nếu muốn về mặc định OpenCode.

## Provider khác trong cùng file

Máy này còn khai báo một số provider gọi thẳng: `bynara`, `kiraai`, `kira`, `kiro`,
`pendraa`, `amdradeon`, `dsh`, `tokenharbor`, `tokenhabor`; `disabled_providers` hiện
chặn hầu hết các entry đó. Đây là relay/key riêng, repo không kèm key. Cách gọn hơn là
đưa vào magpie để mọi agent dùng chung — xem `docs/providers.md` mục "Thêm relay".

## Plugin và instructions toàn cục

- `opencode.jsonc` không có khoá `plugins`; `compaction.auto`, `compaction.background`
  là `true`, `compaction.buffer` `"25%"`, `compaction.keep.tokens` `30000`. Các plugin
  một file trong `~/.config/opencode/plugins/` (`sanitize-inline-data.js`,
  `jev-builtin.js`) tự nạp, không cần khai báo.
  `leader-gate.js` không nằm ở đây: nó đi kèm repo dự án
  (`<repo>/.opencode/plugins/leader-gate.js` + `<repo>/.opencode/leader-gate.json`).
- `~/.config/opencode/AGENTS.md` là instructions toàn cục (tiếng Việt + phong cách).
  `scripts/setup-opencode.sh` cài khi thiếu; `--sync` mới ghi đè (có backup). Nội dung
  này cũng được `setup-openchamber.sh` dùng làm `globalBehaviorPrompt`.
- Plugin OpenCode khác: `sanitize-inline-data` (chặn data URI base64 bị cắt);
  `magpie-models.js` do magpie tự sinh. RTK (`rtk.ts`) **đã tắt**: `setup-opencode.sh`,
  `finish.sh` gọi [`scripts/disable-rtk.sh`](../scripts/disable-rtk.sh) để chuyển
  plugin sang `~/.config/opencode/plugins-disabled/` (và gỡ hook `rtk hook` khỏi
  `~/.claude/settings.json` nếu có). Agent vẫn giữ rule `rtk*` deny + `rtk recall*`
  allow để phòng bypass; chi tiết ở [`docs/rtk.md`](rtk.md).

## Agent tự viết (leader + 6 subagent)

Bảy agent có thể nằm ở **một trong hai chỗ**:

- `~/.config/opencode/agents/` — toàn máy, mọi repo thấy (do `bootstrap.sh` /
  `scripts/setup-opencode.sh` cài).
- `<repo>/.opencode/agents/` — riêng một repo, commit theo repo được. Cài bằng
  `bash scripts/setup-project-agents.sh <đường-dẫn-repo>` (thêm `--sync` để cập nhật,
  `--dry-run` để xem trước). Script chỉ cài 7 file `.md`, không đụng group/MCP/plugin.

Mỗi file có frontmatter chọn model:

| File | Vai trò | Model |
|---|---|---|
| `leader.md` | primary; chốt task mode, điều phối, quyết định qua cổng. Không sửa gì; shell read-only (allowlist). Plan lớn: chia part rời cho review + reviewplan co-write rồi giao review merge và reviewplan kiểm lại | `magpie/group/leader#max` |
| `review.md` | khảo sát, brief hướng hoặc báo cáo CONSULT; viết plan STANDARD/STRICT hoặc part (`GIAI ĐOẠN: PLAN PART`), merge part (`GIAI ĐOẠN: PLAN MERGE`); chỉ ghi trong `.opencode/plans/` | `magpie/group/review` |
| `reviewplan.md` | gác hướng (`DIRECTION`), đồng viết part plan lớn (`MODE: COWRITE`), kiểm chứng plan merge (`GATE`/`PLAN`), audit cuối; chỉ ghi trong `.opencode/plans/` | `magpie/group/reviewplan` |
| `coder.md` | triển khai/sửa code theo plan; không tự lên plan, không tự duyệt | `magpie/group/coder` |
| `tester.md` | coverage `functional`: AC tự động + regression chính; không sửa source, không browser | `magpie/group/tester` |
| `tester2.md` | coverage `adversarial`: biên, lỗi đầu vào, quyền, idempotency, chất lượng assertion | `magpie/group/tester-2` |
| `tester3.md` | coverage `runtime` + `ui` khi bắt buộc; lái browser chính | `magpie/group/tester-3` |

`scripts/setup-opencode.sh` mặc định chỉ cài file còn thiếu và **tự lùi model về
`magpie/group/leader`** nếu máy chưa có group/model đó. Muốn cập nhật cả file đã có:
`bash scripts/setup-opencode.sh --sync --no-mcp` — backup, giữ dòng `model:` cục bộ,
ghi atomic từng file, không đụng group/MCP. Sửa model bằng cách sửa dòng `model:`.

Bản trong repo dùng cùng logic nhưng ghi vào `<repo>/.opencode/agents/`:
`bash scripts/setup-project-agents.sh <repo> [--sync|--dry-run|--no-model-check]`.
Model **không bị ghim** — chọn group/model riêng cho từng máy; máy thiếu group/model
thì lùi về `group/leader`, hoặc giữ nguyên bằng `--no-model-check`. Đừng commit
`.opencode/agents-backups/`.

Leader chỉ được gọi `review`, `reviewplan`, `coder`, `tester`, `tester2`, `tester3`;
các subagent đặt `permissions: subagent resource:"*" effect: deny` — không được tự gọi
agent khác. Leader còn bị deny `read`, `glob`, `grep`, `edit`, `shell`, `webfetch`,
`websearch`, `skill`, `execute`; chỉ giữ `question`, sáu subagent và MCP đọc.

Đó là bộ toàn máy. Profile theo project (`config/profiles/<tên>/agents/`) nới quyền
theo từng repo (leader trips2 được `read`/`glob`/`grep`/`webfetch`/`websearch`/`skill`/
`execute`; leader handling/trips2 có `execute` cho `tools.jev.decide`; các ngoại lệ khai
báo ở `config/agent-contract.json` mục `profiles.<tên>.leader`). Ba profile đang dùng:
`spx-exception-handling`, `gas-project-spx-trips`, `gas-project-spx-trips2`; repo khác
không dùng 7 agent thì tắt trong `opencode.json` của repo đó.

Review/Reviewplan (mọi profile + bộ toàn máy) là kênh thông tin của Leader: shell
deny-list best-effort cho lệnh phá huỷ, được `webfetch`/`websearch`, MCP
`magpie-web-search`/`magpie-sessions`/`cloudflare-docs`, `chrome-devtools` **read-only**
(một browser tại một thời điểm, nhường `tester3`), `execute` cho tool đọc; chỉ ghi
`.opencode/plans/**` + artifact Spec Kit được phép, không sửa source/test. Tester chỉ
được ghi file test thuộc ownership `testerN`; `tester`/`tester2` bị deny
`chrome-devtools`, `tester3` giữ quyền lái browser. Đây là giới hạn best-effort,
**không phải sandbox**: shell vẫn chạy bằng quyền user host.

Mỗi agent có mục `## Skill`: Leader gửi `Skill: <id> (required|optional)` (hoặc
`Skill: tự chọn`, `Skill: không`) trong prompt, agent tự gọi tool `skill` trước khi
làm. Leader không tự nạp skill. Chỉ id thật sự có trong catalog của phiên mới nạp
được; skill required thiếu → `BLOCKED`, optional thiếu → cảnh báo và làm tiếp.

## Skill

Luật của bảy agent (2026-11-20): **chỉ dùng skill của repo đang làm** — các thư mục
trong `skills/` của project, khai báo ở `opencode.json` — cộng hai skill môi trường
`opencode` và `report` khi câu hỏi đúng phạm vi. **Cấm nạp skill từ thư viện magpie**
(`magpie-skills`, `banner-design`, `brand`, `design`, `slides`, `ui-styling`,
`find-skills`, `magpie-setup`, …): thư viện chỉ là nguồn để cập nhật bản mới về repo.
Hai ngoại lệ của magpie được nạp khi giao đích danh **và có trong catalog**:
`magpie-sessions` (tra lịch sử phiên) và `magpie-quota` (quota/đăng nhập).

**Availability là runtime:** `opencode api get /api/skill` trên máy này từng chỉ trả
`opencode`, `report`, `magpie-skills`, `openchamber-extensions` — không có đủ 12 skill
repo. Vì vậy prompt ghi `required`/`optional`; required thiếu là `BLOCKED`, optional
thiếu chỉ cảnh báo. Không hard-code rằng mọi project có đủ danh sách skill.

`~/.config/opencode/skills/magpie-skills` vẫn tồn tại trên máy — đó là bundle do magpie
quản lý (symlink vào `~/.config/magpie/skill-router/<hash>`) — nhưng agent không dùng;
đừng giao id trong đó. `scripts/setup-opencode.sh` cài **một skill Jev** `jev-judge`
vào `~/.config/opencode/skills/jev-judge/` (protocol gọi `jev.decide`); thư viện magpie
vẫn tự hand over qua `magpie library`, còn skill của project do chính project khai
trong `opencode.json`. Không đụng các skill khác.

Leader giữ bảng "Task → Skill repo → Giao cho" và bảng skill theo vai; `Skill: tự chọn`
chỉ mở trong đúng danh sách của vai đó. Id không khớp thì giao `Skill: không`.

## Plugin toàn máy

`scripts/setup-opencode.sh` cài hai plugin vào `~/.config/opencode/plugins/`:

| Plugin | Vai trò |
|---|---|
| `sanitize-inline-data.js` | Thay mọi data URI base64 inline (kể cả bị cắt ngắn) bằng placeholder trước khi lưu/gửi model, chặn lỗi FreePi `image_unscreenable` |
| `jev-builtin.js` | Tool `jev.decide` + permission gate staging/main + screen `webfetch`/`websearch`; main chỉ bị chặn ở `spx-exception-handling`, repo khác tự do; dùng `opencode/jev-1.13-free`, không key riêng |

Plugin sanitize chạy ở tầng OpenCode nên áp dụng cho mọi provider/account đi qua
OpenCode, kể cả 7 FreePi. Chi tiết nguyên nhân và cách kiểm chứng:
[`docs/sanitize-inline-data.md`](sanitize-inline-data.md).

## MCP server

`scripts/setup-mcp.sh` thêm sáu server vào thư viện magpie rồi ghi vào OpenCode
(và Gemini CLI, agy nếu có): `magpie-sessions`, `magpie-vision`, `magpie-web-search`
(do magpie chạy, trỏ `MAGPIE_ADDR` về gateway), `cloudflare-docs` (remote),
`chrome-devtools`, và `magpie-settings` (chỉ gán cho `opencode`). Server nào đã có thì
bỏ qua; `magpie library mcp router on` bật hub `magpie`, rồi `magpie library sync` ở
cuối ghi lại nếu file agent bị sửa tay. `magpie-browser` **tắt mặc định** vì nó chỉ
có ích khi có trình duyệt thật; thêm bằng `MAGPIE_MCP_BROWSER=1`.

| MCP | Trạng thái trên máy headless | Ghi chú |
|---|---|---|
| `magpie-sessions` | ✓ dùng được | đọc lại phiên của mọi agent trên máy; cần gateway sống |
| `magpie-vision` | ✓ dùng được | đọc ảnh bằng model `vision` của magpie; cần gateway sống |
| `magpie-web-search` | ✓ dùng được | cần một search API: `magpie search add you` (miễn phí, không key, 100 lượt/ngày) |
| `cloudflare-docs` | ✓ dùng được | remote HTTP, cần mạng ra ngoài |
| `chrome-devtools` | ✓ dùng được | Chrome thật (headful) dưới `xvfb-run`, profile `~/.cache/chrome-devtools-mcp/chrome-profile`; entry **direct** trong OpenCode. `openchamber`/`openmagpie` tự cài lại sau Cloud Shell restart |
| `magpie-settings` | ✓ dùng được | chỉ gán cho `opencode`; đọc/đổi settings magpie qua MCP |
| `chrome-live` | ➖ entry tay | chỉ có trong `opencode.jsonc`, trỏ `--browserUrl=http://127.0.0.1:9222`; không nằm trong library nên không sync |

**Tên action permission của MCP giữ dấu gạch ngang của server:** đúng là
`chrome-devtools_*` / `chrome-devtools_navigate_page`, **không** phải
`chrome_devtools_*`. Probe runtime ngày 2026-11-20 xác nhận rule underscore không
khớp và tool vẫn gọi được; rule hyphen ẩn tool khỏi cả direct tool lẫn Code Mode.
Khi thêm MCP mới, kiểm tên action bằng một phiên thử trước khi tin rule.
| `magpie-browser` | ✗ tắt | cần Chrome/Edge thật của người dùng + extension Magpie Browser đang mở; trên máy này đã `magpie library mcp off magpie-browser`. Muốn dùng: `MAGPIE_MCP_BROWSER=1 bash scripts/setup-mcp.sh` rồi `magpie library mcp on magpie-browser`, sau đó cài extension |

`chrome-devtools`: `setup-mcp.sh` cài module vào
`~/.local/share/chrome-devtools-mcp` (bền hơn cache `mcp-npm`/`npx`, thứ có thể bị
dọn) rồi ghi đè cục bộ bằng `magpie library mcp here chrome-devtools …` và đặt
router **direct**. Máy có Chrome thật + Xvfb thì chạy headful dưới `xvfb-run` trên
profile cố định; máy không cài được Chrome thật thì lùi về `chrome-headless-shell`
(`--headless --isolated`). Sau Cloud Shell restart, `openchamber`/`openmagpie` gọi
`scripts/ensure-chrome-devtools.sh` để cài lại Chrome/Xvfb và ghi lại entry MCP
nếu thiếu — xem [`docs/chrome-headful.md`](chrome-headful.md).

Script kiểm **file mà `chrome-devtools-mcp` tự gọi** (`/opt/google/chrome/chrome`,
channel `stable`), không kiểm `command -v google-chrome`: máy này có
`~/.local/bin/google-chrome` là symlink sang chrome-for-testing, nên phép thử theo
PATH tưởng là có Chrome trong khi mọi tool vẫn chết với
`Could not find Google Chrome executable for channel 'stable' at: /opt/google/chrome/chrome`.

Nếu sau này muốn bật `magpie-browser` trên Cloud Shell: `magpie library mcp on
magpie-browser`, rồi trong trình duyệt của bạn mở link preview mà
`magpie-headless-status` in ra → **Library → Magpie Browser → Set up the
extension…** → tải `Magpie Browser Extension.zip`, giải nén, mở
`chrome://extensions`, bật Developer mode, **Load unpacked**, chọn thư mục
`Magpie Browser Extension`. Extension nối bằng một key riêng chỉ mở được trình
duyệt (không gọi được model/MCP). Đóng Chrome là tool mất kết nối; mở lại Chrome
là tự nối. Chưa cài extension thì mọi lệnh `browser` trả “Magpie Browser isn't
connected…”.

OpenCode V2 tự nạp lại cấu hình khi file đổi (agent, command, skill, MCP); phiên
đang chạy vẫn giữ model/quyền/tool của phiên hiện tại, nên **mở phiên mới** để nhận
thay đổi. Nếu MCP không cập nhật, kiểm `opencode api get /api/mcp` rồi mở phiên mới;
chỉ restart service khi thật sự kẹt. Kiểm tra nhanh:

```sh
magpie library                 # 5 server đang bật (+ magpie-browser không gán agent)
magpie library mcp show chrome-devtools
magpie search                  # phải có ít nhất một API
```

## Kiểm tra

```sh
magpie opencode                 # model + small model + file config
magpie opencode small           # model phụ cho title/tóm tắt
opencode --version
opencode debug paths config     # nơi OpenCode đọc cấu hình
python3 scripts/check-agents.py # contract/permissions của 7 profile
python3 scripts/sync-agents.py --check
```

Trong OpenCode: `/models` phải thấy `magpie/group/leader` và các model `magpie/...`.

## Lỗi thường gặp

| Triệu chứng | Nguyên nhân | Xử lý |
|---|---|---|
| Model list rỗng | gateway chưa chạy | `openmagpie`, rồi `magpie healthcheck` |
| `ECONNREFUSED 127.0.0.1:3425` | magpie tắt | `magpie-headless-start` |
| Model không có trong `/models` | magpie chưa ghi lại config | `magpie opencode group/leader` |
| Đổi model mà agent không đổi | agent đọc model lúc khởi động | mở phiên mới / restart OpenCode |
| Subagent lỗi "model not found" | group riêng chưa có | chạy `bash scripts/setup-groups.sh`, rồi mở phiên mới |
| Title/tóm tắt chậm hoặc lỗi | small model trỏ `group/free` (rotate nhiều model) | đổi ladder của `group/free`, hoặc ghim model nhanh: `magpie opencode small magpie/workbuddy-ai/hy4flash-free` |

Tài liệu OpenCode V2: <https://opencode.ai/v2/docs/>
