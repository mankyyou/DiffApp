# DiffNote

Ứng dụng macOS so sánh hai văn bản cạnh nhau, viết bằng Swift và AppKit. Mọi thao tác so sánh đều chạy trên máy. App không gửi nội dung ra mạng và không tự lưu lịch sử làm việc.

## Sử dụng

Mở `dist/DiffNote.app` trên máy Mac hoặc kéo app vào Applications. Bấm **Ví dụ** để xem thử.

- Dán văn bản vào **Bản gốc** và **Bản mới**, gõ trực tiếp hoặc mở tệp ở từng khung. Nút dán trên thanh công cụ thay toàn bộ nội dung của khung. ⌘V trong khung chỉ thay vùng đang chọn.
- Khi cả hai bên có nội dung, app tự so sánh. Nhấn **So sánh** để quay về vùng khác biệt đầu tiên hoặc so với một bên trống.
- Màu xanh lá chỉ dòng thêm, đỏ chỉ dòng xóa, vàng chỉ dòng sửa. Phần gạch chéo giữ các dòng tương ứng ngang nhau và không xuất hiện khi sao chép hay lưu.
- Bấm mũi tên lên hoặc xuống để chuyển vùng. Bấm mũi tên sang trái hoặc phải để chép cả vùng đang chọn sang bên đích. Thao tác này chỉ sửa trong bộ nhớ. Dùng ⌘Z ở khung đích để hoàn tác.
- **Tùy chọn** cho phép bỏ qua khoảng trắng trong dòng, bỏ qua chữ hoa/thường hoặc tắt cuộn đồng bộ.
- Lưu từng bên trước khi thoát. Khi đổi bên, lịch sử hoàn tác của hai khung được đặt lại.

| Phím | Chức năng |
| --- | --- |
| ⌘O / ⌘S | Mở / Lưu thành ở khung đang chọn |
| ⌘↩ | So sánh |
| ⌘] / ⌘[ | Vùng tiếp theo / trước đó |
| F3 / ⇧F3 | Vùng tiếp theo / trước đó (có thể cần giữ Fn) |
| ⌥⌘← / ⌥⌘→ | Chép vùng sang trái / phải |
| ⇧⌘D | Đổi bên |
| ⌘N | Xóa cả hai |
| ⌘F | Tìm trong khung đang chọn |

Đọc tệp văn bản UTF-8 hoặc UTF-16 có BOM. Khi lưu, app dùng UTF-8 và xuống dòng LF. Một ký tự xuống dòng cuối tệp được tính là một dòng trống. Với các khối rất lớn, app dùng các dòng trùng nhau làm mốc để giới hạn bộ nhớ, nên cách chia vùng có thể khác các công cụ khác. Các cặp dòng dài từ 8.192 đơn vị UTF-16 trở lên chỉ được tô màu theo dòng.

## Biên dịch và kiểm tra

Cần macOS 13 trở lên, Swift 5.9+ và Xcode Command Line Tools. Không cần thư viện bên ngoài.

```sh
swift run DiffCoreTests
swift build
.build/debug/DiffNote --check-ui
./Scripts/build.sh
```

Kiểm thử giao diện cần phiên đăng nhập đồ họa macOS. Script tạo `dist/DiffNote.app` và `dist/DiffNote.zip` cho kiến trúc của máy biên dịch, ký ad hoc để dùng cục bộ.
