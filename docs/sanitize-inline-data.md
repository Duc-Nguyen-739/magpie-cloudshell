# sanitize-inline-data — chặn lỗi `image_unscreenable` của FreePi

## Triệu chứng

OpenCode/OpenChamber báo không gửi được tin, đại loại:

```
FreePi2: send images inline as PNG, JPEG, GIF or WebP
(at most 16 new images and 64 in total per request)
(HTTP 400, image_unscreenable, request id …)
```

Lỗi lặp lại ở **mọi lần retry**, dù prompt không hề đính kèm ảnh. Thường gặp ở
`review` và `reviewplan` — hai vai hay `grep`/`read` file `index.html` của dự án.

## Nguyên nhân

1. `index.html` của dự án có một dòng CSS rất dài (hàng trăm KB) chứa ảnh splash
   dạng `data:image/webp;base64,…`.
2. Khi agent `grep` `index.html` để tìm `outbox`, `client_id`, `cid`…, các chữ này
   **tình cờ nằm trong chính chuỗi base64**, nên `grep` trả về cả dòng khổng lồ.
3. OpenCode cắt output tool (`read` giữ 2.000 ký tự đầu của một dòng; shell cắt
   khoảng 50 KB đầu + cuối; agent còn hay dùng `grep ... | cut -c1-200/300`).
   Chuỗi `data:image/...;base64,…` bị cắt giữa chừng — **thường chỉ còn 100–350
   ký tự base64**, không phải chuỗi dài.
4. FreePi quét mọi chuỗi `data:image/...;base64,` trong text như một ảnh. Gặp
   base64 hỏng (kể cả chuỗi bị cắt ngắn hoặc rỗng), nó trả `HTTP 400 image_unscreenable`.
5. Chuỗi hỏng đã nằm trong history, nên lần gửi sau vẫn gửi lại và vẫn lỗi.

Đây **không phải** lỗi code GAS/Sheets. Nó là lỗi ở ranh giới OpenCode → FreePi.

## Cách sửa

Plugin OpenCode toàn máy:

| | |
|---|---|
| Nguồn trong repo | `config/plugins/sanitize-inline-data.js` |
| Đích khi cài | `~/.config/opencode/plugins/sanitize-inline-data.js` |
| Cài bằng | `bash scripts/setup-opencode.sh` (hoặc `bash bootstrap.sh`) |
| Máy đã cài, chỉ cần cập nhật | `bash scripts/setup-opencode.sh --no-mcp` |

Plugin thay mọi `data:<mime>;base64,<…>` trong text — **mọi độ dài**, kể cả chuỗi
bị cắt ngắn hay rỗng — bằng:

```
[inline data image/webp omitted: 1954 base64 chars]
```

ở hai chỗ:

- `tool.execute.after` — output tool được làm sạch **trước khi lưu** vào session;
- riêng preview shell bị OpenCode cắt dòng dài thành đầu + đuôi quanh mốc
  `[part of line … cut …]`: phần đầu có tiền tố `data:image/...;base64,` được thay
  placeholder; phần đuôi base64 thô (mất tiền tố) được thay bằng
  `[base64 blob omitted: N chars]`;
- `session.context` / `compaction` / `generate` / `title` — history cũ được làm
  sạch **trước khi gửi model** (gồm cả nội dung tool result và tham số tool call
  trong history).

Nhờ hook context, các session đã bị lỗi vẫn tiếp tục được, không cần xoá history.

> Bản trước chỉ thay data URI từ 512 ký tự base64 trở lên. Chuỗi bị cắt bằng
> `cut -c1-200` / `cut -c1-300` chỉ còn ~130–350 ký tự nên lọt qua và vẫn gây
> `image_unscreenable`; bản hiện tại bỏ ngưỡng này.

Plugin **không** đụng:

- part ảnh/file thật (`type: "file"` hoặc `"image"`) trong context thường;

Ngoại lệ có chủ đích: part ảnh/file trong kết quả `take_screenshot` bị thay bằng text
`[screenshot omitted: use take_snapshot with filePath]`; data URI nằm trong key `url`
cũng bị thay. Như vậy ảnh chụp màn hình không đi vào context FreePi.

## Phạm vi

Plugin nằm ở tầng OpenCode, không phải từng account FreePi. Mọi request do OpenCode
gửi đi đều được làm sạch, nên cả 7 account `freepi` … `freepi7` đều được bảo vệ khi
đi qua OpenCode. Client nào gọi thẳng gateway magpie/FreePi (script, dịch vụ ngoài)
thì không đi qua hook này.

## Kiểm chứng

```sh
ls -l ~/.config/opencode/plugins/sanitize-inline-data.js
python3 -m unittest tests.test_sanitize_plugin -v
```

Trên một session `group/reviewplan`, mở/đọc dòng `index.html` có ảnh base64: output
tool phải hiện placeholder `[inline data … omitted: N base64 chars]`, và request
không còn trả 400 `image_unscreenable`.

## Bảo trì

Sửa **nguồn trong repo** (`config/plugins/sanitize-inline-data.js`), không sửa bản
trong `~/.config/opencode/plugins/`; sau đó chạy lại `bash scripts/setup-opencode.sh
--no-mcp`. Test offline nằm ở `tests/test_sanitize_plugin.py`.
