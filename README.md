# Messenger giả (app iOS) — chat giả, ghi chú, tự trả lời, đặt lịch thông báo

Ứng dụng này mô phỏng giao diện Messenger để bạn tự trò chuyện với người dùng giả. Nó KHÔNG kết nối Facebook/Messenger thật và không gửi tin cho ai.

## Tính năng
- Danh sách đoạn chat: ghim, tắt thông báo, xóa, tìm kiếm, tin chưa đọc.
- Ghi chú: ghi chú của bạn và của người dùng giả hiện ở đầu danh sách.
- Người dùng giả và nhóm: thêm ảnh đại diện, tên, link Facebook (nút "Trang cá nhân" trong cài đặt đoạn chat sẽ mở link).
- Chat: gửi chữ, gửi ảnh, nút icon thả nhanh, bảng emoji, dấu "+" chỉ để trang trí.
- Cài đặt đoạn chat: biệt danh, màu tin nhắn, nền chat (màu hoặc ảnh), đổi icon thả nhanh, tìm kiếm, xem ảnh đã gửi.
- Menu → Trả lời tự động: khi bạn nhắn đúng một đoạn văn, người dùng giả hiện "đang nhập…" (thời gian theo độ dài tin, khoảng 3,3 ký tự/giây) rồi tự trả lời.
- Menu → Đặt lịch tin nhắn: đến giờ có thông báo kiểu Messenger và tin nhắn tự xuất hiện trong đoạn chat.

## Các file (tất cả ở thư mục gốc, riêng build-ipa.yml nằm trong .github/workflows/)
project.yml · Store.swift · Components.swift · HomeViews.swift · ChatViews.swift · MenuViews.swift · MessengerApp.swift · icon.b64 · .github/workflows/build-ipa.yml

Nếu repo cũ còn ContentView.swift thì xóa nó đi (file mới không dùng).

## Build IPA bằng GitHub
1. Upload các file .swift, project.yml, icon.b64 vào thư mục gốc repo (ghi đè file cũ).
2. Xóa ContentView.swift cũ.
3. Vào Actions → Build IPA → Run workflow. Xong thì tải Messenger.ipa ở mục Releases.
4. Cài bằng SideStore (không dùng LiveContainer).

## Lưu ý
- Tin nhắn tự trả lời chỉ chạy khi app đang mở.
- Dữ liệu lưu trên máy; gỡ app thì mất.
- iOS giữ tối đa 64 thông báo hẹn giờ (app đặt 60 lịch gần nhất).
