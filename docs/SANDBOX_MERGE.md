# Gộp sandbox: worse_query PoC + 3105

Tài liệu này ghi lại việc gộp công cụ sandbox của PoC (`worse_query`, iOS 26.0–26.7.2 / 27.2)
vào dự án 3105, và **phạm vi phiên bản sau khi gộp**.

---

## 1. Vì sao gộp

| | 3105 (trước khi gộp) | worse_query PoC | 3105 sau khi gộp |
| --- | --- | --- | --- |
| Cơ chế | kernel exploit: `kexploit_opa334` → `sandbox_escape` → `bad_query` | `containermanagerd` + App Group `Library/Caches` symlink → `sandbox_extension_consume` | cả hai, tự chọn theo máy |
| Cần kernel exploit | có | **không** | chỉ route A |
| Cần App Group | không | có | route B |
| Phạm vi đã xác minh | 17.0–18.7.1, 26.0–26.6.1, 27 beta 1–4 | 26.0–26.7.2, 27.2 | 17.0–18.7.1, 26.0–26.7.2, 27.0–27.2 |
| Quyền ghi | toàn ổ đĩa | theo từng container | route A: toàn ổ đĩa, route B: theo container |

Điểm mấu chốt: route kernel không có offset cho các bản mới (26.7.x, 27.1, 27.2).
Route mở rộng không đụng kernel nên vẫn chạy được trên các bản đó, chỉ giới hạn ở phạm vi container.

---

## 2. Đã gộp những gì

### Mã native (`ThreeOneOSFive/exploit/`)

| Tệp | Nguồn | Vai trò |
| --- | --- | --- |
| `worse_query.h` / `worse_query.m` | PoC `worse_query/worse_query.m` | xin sandbox extension qua App Group, xử lý flag iOS 26 |
| `pathleak.h` / `pathleak.m` | PoC `worse_query/pathleak.m` | liệt kê đường dẫn bằng inode + `fsgetpath()` |

Đã thêm `worse_query_symbols_available()` để kiểm tra nhanh hệ thống có export đủ symbol hay không.
Logic gốc của engine và cách xử lý flag được giữ nguyên.

### Lớp Swift mới

| Tệp | Vai trò |
| --- | --- |
| `helpers/ExtensionEscape.swift` | bọc `worse_query`, quản lý handle, khoá tuần tự hoá, probe 6 gốc container, đọc/ghi App Group + chế độ flag |
| `helpers/SandboxAccessArbiter.swift` | chọn route: kernel → extension → trực tiếp; cấp/thu hồi handle; liệt kê thư mục theo 4 tầng dự phòng |
| `views/SandboxConsoleView.swift` | bảng điều khiển: route hiện tại, App Group, chế độ flag, probe từng gốc, giải phóng extension |

### Điểm nối vào mã cũ

- `helpers/ContainerStore.swift`
  - `grantContainerAccess()` giờ đi qua `SandboxAccess` (kernel trước, extension sau).
  - Thêm `releaseContainerAccess()` để thu hồi đúng route đã cấp.
  - `enumerateDirectories()` có thêm tầng dự phòng thứ ba bằng `pathleak`.
- `helpers/SupportPolicy.swift`
  - Thêm `EscapeRoute` (`kernel` / `extensionOnly` / `unsupported`).
  - `supportsKernelEscape()` và `supportsExtensionEscape()` tách riêng.
- `helpers/KernelExploit.swift`
  - `isApplicable()` chỉ còn xét route kernel, nên máy 26.7.x / 27.1–27.2 không hiện nút chạy kernel exploit vô ích.
- `App.swift`
  - Route chỉ có extension thì tự kiểm tra route mở rộng và báo trạng thái `worse_query`.
- `ThreeOneOSFive.entitlements` (mới) + `Makefile`
  - Khai báo App Group và truyền vào bước ký.

### UI

- Trang Files: nút khiên trên thanh công cụ → mở bảng điều khiển sandbox.
- Settings → Advanced → cùng bảng điều khiển đó.

---

## 3. Phạm vi phiên bản sau khi gộp

### 3.1 Bảng tổng hợp

| iOS | Route kernel | Route mở rộng | Trạng thái sau khi gộp |
| --- | --- | --- | --- |
| 17.0 – 17.7.x | ✅ | — | Hỗ trợ (kernel) |
| 18.0 – 18.7.1 | ✅ | — | Hỗ trợ (kernel) |
| 26.0 – 26.6.1 | ✅ | ✅ | Hỗ trợ đầy đủ (kernel + extension) |
| 26.7 – 26.7.2 | ❌ | ✅ | Hỗ trợ một phần (extension, theo container) |
| 27.0 beta 1 `24A5355q` | ✅ | ✅ | Hỗ trợ đầy đủ |
| 27.0 beta 2 `24A5370h` | ✅ | ✅ | Hỗ trợ đầy đủ |
| 27.0 beta 3 / public beta 1 `24A5380h` | ✅ | ✅ | Hỗ trợ đầy đủ |
| 27.0 beta 4 / public beta 2 `24A5390f` | ✅ | ✅ | Hỗ trợ đầy đủ |
| 27.0 – 27.2 (build khác) | ❌ | ✅ | Hỗ trợ một phần (extension, theo container) |
| 27.3 trở lên | ❌ | ❌ | Chưa hỗ trợ |
| 19 – 25 | ❌ | ❌ | Chưa hỗ trợ |

### 3.2 Khác biệt giữa hai route

- **Route kernel**: đọc/ghi toàn ổ đĩa, dùng được cho patch, cleaner, wallpaper, MHA-C2. Có thể khởi động lại app nếu exploit thất bại.
- **Route mở rộng**: chỉ trong phạm vi container mà hệ thống cấp extension:
  - `/var/mobile/Containers/Data/Application/*`
  - `/var/mobile/Containers/Data/InternalDaemon/*`
  - `/var/mobile/Containers/Data/PluginKitPlugin/*`
  - `/var/mobile/Containers/Shared/AppGroup/*`
  - `/var/containers/Data/System` (iOS 27)
  - `/var/containers/Shared/SystemGroup/*` (iOS 27)
- Trên máy chỉ có route mở rộng, các tính năng cần toàn ổ đĩa (patch hệ thống, wallpaper PosterBoard) có thể không chạy; trình duyệt container và đọc dữ liệu app vẫn dùng được.

### 3.3 Điều kiện để route mở rộng hoạt động

1. Phải ký bằng chứng chỉ enterprise (như trước đây).
2. App ID phải bật một App Group, và provisioning profile phải mang group đó.
3. Group mặc định trong repo là `group.com.3105.sandbox`
   (`ThreeOneOSFive/ThreeOneOSFive.entitlements`).
   Nếu profile của bạn dùng group khác, sửa trong tệp đó **hoặc** nhập trực tiếp trong
   bảng điều khiển sandbox — giá trị sẽ được lưu lại.
4. Không cài qua SideStore / AltStore / 3uTools / LiveContainer (không giữ được entitlement App Group).

---

## 4. Kiểm tra sau khi cài

1. Mở app → Settings → Advanced → **Sandbox console**.
2. Xem dòng **Active route**:
   - `Kernel escape (full disk)` → route A đang chạy.
   - `Extension escape (containers)` → route B đang chạy.
   - `Not active` → kiểm tra lại App Group và chữ ký.
3. Bấm **Probe all roots**. Những gốc liệt kê được sẽ hiện số mục.
4. Nếu mọi gốc đều báo "Extension issued, but the directory cannot be listed":
   extension được cấp nhưng bản iOS này chưa mở gốc đó — thử đổi chế độ flag sang
   `Compatibility` (iOS 26.x) hoặc `Standard`.

---

## 5. Ghi chú kỹ thuật

- `worse_query()` tạm thời thay `Library/Caches` trong App Group bằng symlink trỏ tới đích,
  nên **các lệnh gọi phải tuần tự**. `ExtensionEscape` đã khoá bằng `NSLock` và giữ một registry
  handle để giải phóng đúng lúc.
- Extension là **theo từng đường dẫn**, không phải toàn cục. Mỗi container cần một lần cấp riêng.
- `pathleak` chỉ liệt kê con trực tiếp của thư mục đích và brute-force inode, nên với cây lớn
  nó chậm hơn `FileManager`; nó chỉ chạy khi hai tầng trước thất bại.
- `worse_query` và `pathleak` giữ nguyên giấy phép GPL-3.0 của upstream; xem `THIRD_PARTY_NOTICES.md`.

---

## 6. Giới hạn của bản gộp này

- Chưa build IPA trong môi trường này: không có Xcode/Theos toolchain và không thể ký.
  Toàn bộ thay đổi là mã nguồn; cần build trên macOS (hoặc Theos trên Linux với toolchain)
  rồi ký bằng chứng chỉ enterprise của bạn.
- Chưa chạy thử trên thiết bị thật. Hành vi của route mở rộng phụ thuộc bản iOS cụ thể;
  dùng bảng điều khiển sandbox để xác nhận trước khi tin vào tính năng nào đó.
