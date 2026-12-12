# Chrome headful + Xvfb cho chrome-devtools MCP

Máy cài theo repo này chạy **Chrome thật (headful) dưới `xvfb-run`**, không dùng
`chrome-headless-shell`. Lý do: Google chặn đăng nhập trong Chrome headless
(“This browser or app may not be secure”), nên `tester3` không thể mở webapp GAS
có cookie đăng nhập nếu MCP chạy headless.

## Cài

```bash
bash scripts/install-chrome.sh          # cài xvfb + google-chrome-stable (apt)
bash scripts/install-chrome.sh --check  # chỉ kiểm
```

Script idempotent, cần `sudo` không hỏi mật khẩu. Kết quả mong đợi:

- `/usr/bin/google-chrome` (bản stable từ Google)
- `xvfb-run` + `Xvfb`

`bootstrap.sh` gọi script này ở bước 5 (trước khi cài OpenCode/MCP).

### Tự động sau Cloud Shell restart

Cloud Shell xoá `/usr` và `/opt` khi VM restart nhưng giữ `$HOME`. Vì vậy
`openchamber` và `openmagpie` gọi `scripts/ensure-chrome-devtools.sh` trước khi
bật OpenChamber:

- thiếu Chrome/Xvfb → cài lại bằng `install-chrome.sh`;
- thiếu entry `chrome-devtools` trong `~/.config/opencode/opencode.jsonc` (hoặc
  `opencode.json` ở bản cũ) → đặt router `direct` rồi `magpie library sync` (hoặc
  chạy `setup-mcp.sh`);
- đủ cả hai → im lặng, gần như tức thì.

`.deb` của Chrome được giữ trong `~/.cache/magpie-cloudshell/`, nên lần cài lại
chỉ mất vài giây thay vì tải lại ~110 MB. Chạy tay khi cần:

```bash
bash scripts/ensure-chrome-devtools.sh          # cài/ghi lại nếu thiếu
bash scripts/ensure-chrome-devtools.sh --check  # chỉ kiểm, exit 1 nếu thiếu
```

## Đăng ký MCP

`scripts/setup-mcp.sh` tự chọn nhánh:

| Máy | Đăng ký chrome-devtools |
| :-- | :-- |
| Có `/usr/bin/google-chrome` + `xvfb-run` | `xvfb-run -a --server-args="-screen 0 1280x900x24" node …/chrome-devtools-mcp.js --executablePath=/usr/bin/google-chrome --userDataDir=~/.cache/chrome-devtools-mcp/chrome-profile --chromeArg=--no-sandbox --chromeArg=--disable-dev-shm-usage --ignoreDefaultChromeArg=--enable-automation --viewport=1280x900` |
| Không có Chrome thật | `chrome-headless-shell` trong cache puppeteer, `--headless --isolated` |

Headful giữ `--userDataDir` cố định để **cookie đăng nhập Google sống qua các phiên**.
Máy khác muốn dùng chung profile thì copy thư mục đó, hoặc đăng nhập lại một lần.

Entry headful được đặt ở chế độ **direct** (`magpie library mcp router
chrome-devtools direct`) để mỗi agent thấy tool `chrome-devtools_*` trực tiếp —
rule permission của agent khớp tên đó, và tránh hai Chrome cùng giữ profile qua
hub. Sau khi thêm/sửa entry phải mở **phiên OpenCode mới** mới nạp tool.

## Kiểm

```bash
bash scripts/doctor.sh | grep -i chrome
```

Hoặc trong một phiên agent có `chrome-devtools`:

1. `list_pages` → thấy trang.
2. `evaluate_script` → `navigator.userAgent` **không** chứa `HeadlessChrome`,
   `window.innerWidth/Height` = 1280×900.

## Sự cố thường gặp

| Triệu chứng | Nguyên nhân | Xử lý |
| :-- | :-- | :-- |
| `Protocol error (Target.setDiscoverTargets): Target closed` | Hai Chrome cùng `--userDataDir` (MCP + một Chrome khác đang mở) | Đóng Chrome kia, xoá `SingletonLock`/`SingletonSocket`/`SingletonCookie` trong profile rồi gọi lại |
| Google báo “This browser or app may not be secure” | Đang chạy headless hoặc `--enable-automation` | Dùng đúng entry headful ở trên (có `--ignoreDefaultChromeArg=--enable-automation`) |
| `Could not find Google Chrome executable for channel 'stable'` | `--executablePath` trỏ sai hoặc thiếu Chrome | Chạy `bash scripts/install-chrome.sh`, kiểm `/usr/bin/google-chrome --version` |
| Đăng nhập xong nhưng phiên sau vẫn là trang login | Chrome bị kill trước khi ghi cookie | Đóng bằng CDP `Browser.close`, chờ tiến trình thoát; đừng `kill -9` ngay sau khi vào app |

## Bảo mật

- Profile `~/.cache/chrome-devtools-mcp/chrome-profile` chứa cookie Google — không
  copy vào repo, không chia sẻ, không đưa vào ảnh chụp.
- `--no-sandbox` chỉ dùng trong container/CI; máy người dùng thật thì bỏ.
- Không in URL webapp, Spreadsheet ID hay email đầy đủ trong log/chat.
