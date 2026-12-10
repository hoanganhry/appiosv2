<p align="center">
  <img src="docs/images/app-icon.png" width="132" alt="Biểu tượng ứng dụng 3105">
</p>

<h1 align="center">3105</h1>

<p align="center">
  Kho nội dung và trình quản lý Patch, dữ liệu ứng dụng, Dialer và hình nền dành cho iOS.
</p>

<p align="center">
  <img alt="Phiên bản" src="https://img.shields.io/badge/phiên%20bản-2.1-E6753A?style=flat-square">
  <img alt="iOS" src="https://img.shields.io/badge/iOS-17.0–18.7.1%20%7C%2026.0–26.7.2%20%7C%2027.0–27.2-222222?style=flat-square">
  <img alt="Ngôn ngữ" src="https://img.shields.io/badge/ngôn%20ngữ-English%20%7C%20Tiếng%20Việt%20%7C%20简体中文-E6753A?style=flat-square">
</p>

<p align="center"><a href="README.md">English</a> · <a href="docs/PATCH_GUIDE.vi.md">Hướng dẫn Patch</a> · <a href="#giấy-phép">Giấy phép</a></p>

> [!WARNING]
> 3105 là phần mềm nghiên cứu để quản lý thiết bị cá nhân. Chỉ sử dụng trên thiết bị và dữ liệu thuộc quyền sở hữu của bạn, đồng thời luôn sao lưu trước khi thay đổi dữ liệu ứng dụng.

## Giao diện

<p align="center">
  <img src="docs/images/home.png" width="245" alt="Trang chủ 3105">
  &nbsp;
  <img src="docs/images/patches.png" width="245" alt="Patch 3105">
  &nbsp;
  <img src="docs/images/cleaner.png" width="245" alt="Dọn dẹp 3105">
</p>

## Có gì mới trong 2.1

- **Gộp engine sandbox** — route mở rộng (App Group) từ PoC `worse_query` chạy song song với kernel chain; một bộ điều phối chọn route theo máy.
- **Hỗ trợ iOS 26.0–26.7.2 và 27.0–27.2** — route mở rộng phủ các bản mới, route kernel giữ đọc/ghi toàn ổ đĩa trên 17.0–18.7.1, 26.0–26.6.1 và các bản 27 beta đã xác minh.
- **Bảng điều khiển sandbox** — nút khiên trên thanh công cụ Files (và Settings → Advanced): route hiện tại, App Group, chế độ flag iOS 26, probe 6 gốc container.
- **Tầng liệt kê thứ ba** — dùng `pathleak` khi `FileManager` và `bad_query_list` đều rỗng.
- **Trạng thái theo route** — không còn hiện nút kernel exploit trên máy chỉ có route mở rộng.

## Có gì mới trong 2.0

- **Kho nội dung mới** — khám phá Patch, hình nền, Dialer và tính năng 3105 từ Dành cho bạn, Mới cập nhật hoặc từng nguồn; tiến trình tải và kết quả cài đặt được hiển thị rõ ràng.
- **Đã cài gọn gàng hơn** — mọi nội dung đã tải được quản lý tại một nơi, có tên, biểu tượng và loại nội dung để dễ nhận biết. 3105 cũng thông báo khi gói đã cài có bản cập nhật.
- **Patch linh hoạt hơn** — một Patch có thể dùng cho nhiều ứng dụng và App Group, tự tìm dữ liệu phù hợp trên từng máy và vẫn áp dụng được những phần đang có trên thiết bị.
- **Tùy chỉnh Patch** — tác giả có thể cho người dùng nhập nội dung, bật công tắc hoặc chọn giá trị trước khi áp dụng. Patch hỗ trợ thay file, chỉnh sửa plist/JSON và mật khẩu tùy chọn.
- **Khôi phục an toàn hơn** — cải thiện sao lưu, đặt lại, khôi phục và xóa Patch đang hoạt động; kết quả mỗi thao tác được thông báo rõ ràng hơn.
- **Dialer** — hỗ trợ gói `.3105pass`, tự nhận dạng kiểu phím sáng, tối và chữ đậm theo dữ liệu có trên thiết bị.
- **Hình nền từ kho** — tải và quản lý gói `.tendies` ngay trong ứng dụng, xem ảnh trong mô tả và xóa nội dung đã cài tại mục Đã cài.
- **Trình quản lý Tệp mới** — tách rõ Workspace 3105, Application và App Group; bổ sung tệp ẩn, thẻ Tệp, yêu thích, thông tin file và trình chỉnh sửa plist đơn giản.
- **Tính năng 3105** — Dọn dẹp trở thành tính năng có thể cài hoặc gỡ; Footnote màn hình khóa và Supervised có trên các bản iOS 27 được hỗ trợ.
- **Giao diện và phản hồi** — thiết kế lại trang chủ, nguồn, chi tiết gói và Đã cài; trạng thái tương thích, tải xuống, cài đặt và lỗi đều dễ hiểu hơn.

So với 1.1.1, bản 2.0 chuyển 3105 từ một bộ công cụ riêng lẻ thành một nơi thống nhất để tìm, cài đặt và quản lý nội dung.

## Tính năng chính

- Khám phá và cài nội dung trực tiếp từ nhiều nguồn trong Kho 3105.
- Quản lý Patch, hình nền, Dialer và tính năng 3105 trong mục **Đã cài**.
- Duyệt dữ liệu theo tên ứng dụng, **bundle identifier** hoặc App Group.
- Trình quản lý tệp có tìm kiếm, xem trước, chia sẻ, nhập nhiều tệp, sao chép, di chuyển, đổi tên, xóa, nén/giải nén ZIP, thẻ Tệp và yêu thích.
- Tạo và nhập Patch `.3105` hỗ trợ nhiều ứng dụng, App Group, tùy chỉnh trước khi áp dụng và mật khẩu tùy chọn.
- Cài Dialer `.3105pass`, hình nền `.tendies` và các tính năng do 3105 cung cấp.
- Sao lưu và khôi phục file gốc khi áp dụng Patch; chỉ xóa dữ liệu tạm đã xác định khi sử dụng Dọn dẹp.
- 3105 không cài jailbreak, bootstrap hay daemon thường trú và không inject mã vào ứng dụng bên thứ ba. Do ứng dụng vẫn dùng khai thác thiết bị và có thể sửa dữ liệu app, không thể bảo đảm vượt qua mọi cơ chế kiểm tra tính toàn vẹn hoặc phát hiện jailbreak.
- Hỗ trợ tiếng Anh, tiếng Việt và tiếng Trung giản thể.

## Phiên bản iOS đã xác minh

| iOS | Route kernel | Route mở rộng | Kết quả |
| --- | --- | --- | --- |
| 17.0 – 17.7.x | ✅ | — | Hỗ trợ đầy đủ |
| 18.0 – 18.7.1 | ✅ | — | Hỗ trợ đầy đủ |
| 26.0 – 26.6.1 | ✅ | ✅ | Hỗ trợ đầy đủ |
| 26.7 – 26.7.2 | ❌ | ✅ | Hỗ trợ theo container |
| 27.0 beta 1 `24A5355q` | ✅ | ✅ | Hỗ trợ đầy đủ |
| 27.0 beta 2 `24A5370h` | ✅ | ✅ | Hỗ trợ đầy đủ |
| 27.0 beta 3 / public beta 1 `24A5380h` | ✅ | ✅ | Hỗ trợ đầy đủ |
| 27.0 beta 4 / public beta 2 `24A5390f` | ✅ | ✅ | Hỗ trợ đầy đủ |
| 27.0 – 27.2 (build khác) | ❌ | ✅ | Hỗ trợ theo container |
| 27.3 trở lên | ❌ | ❌ | Chưa hỗ trợ |
| 19 – 25 | ❌ | ❌ | Chưa hỗ trợ |

Hai route được thử theo thứ tự:

1. **Route kernel** — `kexploit_opa334` → `sandbox_escape` → `bad_query`. Đọc/ghi toàn ổ đĩa, dùng cho patch, cleaner, wallpaper và MHA-C2.
2. **Route mở rộng** — gộp từ PoC `worse_query` (26.0–26.7.2 / 27.2). Xin sandbox extension qua App Group, không đụng kernel. Phạm vi giới hạn trong container: `/var/mobile/Containers/Data/Application`, `.../InternalDaemon`, `.../PluginKitPlugin`, `.../Shared/AppGroup`, và `/var/containers/Data/System` + `/var/containers/Shared/SystemGroup` trên iOS 27.

Route mở rộng cần App Group có trong profile ký — mặc định `group.com.3105.sandbox`, sửa trong `ThreeOneOSFive/ThreeOneOSFive.entitlements` hoặc ngay trong bảng điều khiển sandbox. Chi tiết: [docs/SANDBOX_MERGE.md](docs/SANDBOX_MERGE.md).

Những build không có trong bảng sẽ được đánh dấu là không hỗ trợ.

## Lưu ý cài đặt

- Các chức năng trên thiết bị yêu cầu ứng dụng được ký bằng **chứng chỉ doanh nghiệp**.
- Không hỗ trợ SideStore, AltStore, 3uTools hoặc LiveContainer.
- Bundle ID `com.apple.mobile.MobileHouseArrest` được giữ có chủ đích cho luồng MHA-C2.
- Cây mã nguồn không chứa chứng chỉ, provisioning profile, ứng dụng đã ký hoặc IPA; phần Release có thể cung cấp IPA unsigned.

## Tác giả và ghi công

3105 được phát triển và thiết kế bởi [YangJiii](https://x.com/duongduong0908). Xem [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) để biết các dự án và nhà phát triển nền tảng đã được sử dụng/tham khảo.

## Giấy phép

Phần mã gốc của 3105 được phát hành theo [GNU General Public License v3.0](LICENSE). Thành phần của bên thứ ba vẫn tuân theo bản quyền và điều khoản của dự án nguồn tương ứng; xem [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
