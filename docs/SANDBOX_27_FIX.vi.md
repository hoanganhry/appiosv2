# Vì sao route sandbox không chạy trên iOS 27.0–27.2 và đã sửa gì

Tài liệu này giải thích **từng lỗi cụ thể** làm route mở rộng (`worse_query`) chết trên
iOS 27.0–27.2, khiến trình duyệt container không đọc được file và bước quét MHA-C2 không
hiện dữ liệu ứng dụng. Tất cả đều là lỗi logic trong mã nguồn, không phải "máy không hỗ trợ".

---

## 1. Chuỗi hỏng

Trước khi sửa, một lần mở thư mục của app khác đi qua chuỗi sau:

```
FileBrowserView.load()
  └─ ContainerStore.grantContainerAccess(path)
       └─ SandboxAccess.acquire(path)
            ├─ kernelGrant()        → nil (iOS 27 không có offset kernel)
            └─ ExtensionEscape.shared.acquire(path)
                 └─ worse_query()
                      └─ dlsym(RTLD_DEFAULT, "sandbox_extension_consume")  ← CHẾT Ở ĐÂY
```

`dlsym(RTLD_DEFAULT, …)` chỉ tìm trong các image **đã nạp sẵn** của tiến trình.
`libsystem_sandbox.dylib` không nằm trong danh sách đó trên 26.7.x / 27.0–27.2, nên
`consume_extension == NULL` → hàm trả về `WQResultSymbolResolution` (-2).

Kéo theo:

- `ExtensionEscape.symbolsAvailable == false`
- `SandboxAccess.route == .none`
- mọi `acquire()` trả `nil` → `grantContainerAccess()` trả `-1`
- `FileManager.contentsOfDirectory()` bị sandbox từ chối → danh sách rỗng
- `readContainerMetadata()` không mở được plist → container chỉ còn UUID, không có bundle ID
- bước quét MHA-C2 trả về 0 app

Đúng như triệu chứng bạn gặp: **route "không hoạt động" chứ không phải chạy rồi sai**.

---

## 2. Danh sách lỗi đã sửa

### 2.1. Phân giải symbol sai thư viện (lỗi gốc)

`worse_query.m` và `bad_query.c` đều dùng `dlsym(RTLD_DEFAULT, "sandbox_extension_consume")`.
`SBX.swift` trong cùng repo thì `dlopen("/usr/lib/system/libsystem_sandbox.dylib")` — tức là
chính dự án đã biết symbol này không chắc có trong `RTLD_DEFAULT`.

**Sửa:** mở tường minh `/usr/lib/system/libsystem_sandbox.dylib` (kèm các đường dự phòng
`libsystem_kernel.dylib`, `libsandbox.dylib`), giữ handle suốt vòng đời tiến trình, chỉ
fallback về `RTLD_DEFAULT` khi thật sự không mở được. Đồng thời bỏ kiểu `dlopen`/`dlclose`
mỗi lần gọi — trước đây con trỏ hàm có thể trỏ vào image vừa bị gỡ.

### 2.2. Chọn layout flag cứng, không bao giờ thử layout còn lại

```objc
// cũ
engine.query_set_flags(query, alt_flags ? 0x0000000800000000ULL : 0x0000008000000000ULL);
```

`resolveAlternateFlags()` suy ra layout từ chuỗi phiên bản (`isAppGroup && major <= 26`).
Trên 27.0–27.2 nó luôn chọn `standard`. Bản iOS nào từ chối layout đó thì
`container_query_get_single_result()` trả `NULL` → `-5` / `-6` → route chết, **không có
lần thử thứ hai**.

**Sửa:** `ExtensionEscape.acquire()` giờ thử layout thứ nhất; nếu nhận đúng `-5`
(query bị từ chối) hoặc `-6` (kernel không cấp extension) thì tự động thử layout còn lại.
Layout nào chạy được thì ghi nhớ theo App Group, các lần sau chỉ tốn **một** vòng gọi
containermanagerd. Đổi App Group hoặc đổi chế độ flag trong bảng điều khiển sẽ xoá ghi nhớ.

### 2.3. `Library/Caches` của App Group bị phá và không dựng lại

`worse_query()` xoá `Library/Caches` rồi tạo symlink. Nhưng nhiều nhánh lỗi
(`WQResultQueryCreation`, `WQResultSymlinkCreation`) `return` luôn mà **không** gọi
`wq_restore_caches()`. Từ đó thư mục Caches không còn, mọi lần gọi sau đều thất bại —
route chết vĩnh viễn cho tới khi mở lại app.

**Sửa:** gom về một nhãn `cleanup` duy nhất, mọi đường thoát đều chạy `wq_restore_caches()`.

### 2.4. Use-after-free trên `xpc_object_t` của query

```objc
engine.query_set_identifiers(query, identifier);
...
xpc_release(identifier);          // ← giải phóng
void *result = engine.query_get_single_result(query);   // ← dùng sau
```

Nếu containermanagerd không retain object, đây là đọc bộ nhớ đã giải phóng — biểu hiện là
crash ngẫu nhiên hoặc `-5` không đoán trước.

**Sửa:** `xpc_release(identifier)` chuyển xuống sau khi query đã thực thi xong.

### 2.5. Quét metadata MHA-C2 bị chặn bởi phép thử ghi của kernel

```swift
// cũ
if KernelExploit.requiresSandboxEscape, !KernelExploit.hasSandboxAccess() {
    return nil
}
```

`hasSandboxAccess()` tạo/ghi/xoá một file thử trong
`/private/var/mobile/Containers/Data/Application`. Route mở rộng **không thể ghi** vào gốc
đó (extension cấp theo từng container), nên hàm luôn trả `false` → bước quét metadata
**luôn** bị bỏ qua trên 27.0–27.2 → không app nào hiện dữ liệu.

**Sửa:** chỉ yêu cầu *có* một route còn sống (`SandboxAccess.route != .none`), không đòi
quyền ghi của kernel.

### 2.6. Đọc metadata container mà không xin extension

`readContainerMetadata()` mở thẳng
`.com.apple.mobile_container_manager.metadata.plist` bằng `fopen()`. Trên route mở rộng,
đường dẫn nằm ngoài tầm với cho tới khi một extension cho **chính container đó** được
consume.

**Sửa:** `SandboxAccess.acquire(containerPath)` trước khi đọc, `release` sau khi đọc xong.

### 2.7. Liệt kê thư mục bỏ qua route mở rộng

`ContainerStore.enumerateDirectories()` chạy `FileManager → bad_query_list → pathleak`.
`bad_query_list` cần kernel, nên trên 27.x chỉ còn `pathleak` (chậm và chỉ liệt kê con
trực tiếp). Bản sao đúng của logic này (`SandboxAccess.enumerateChildren`) thì **không được
gọi ở đâu cả**.

**Sửa:** `enumerateDirectories()` uỷ quyền cho `SandboxAccess.enumerateChildren()`, thứ tự
`FileManager → xin grant + FileManager → bad_query_list → pathleak`.

### 2.8. `listFiles()` nhả extension trước khi `stat()` các con

Nếu extension bị release trước vòng lặp `attributesOfItem`, mọi dòng đều `EPERM` và bị
`continue` — thư mục hiện rỗng dù đã liệt kê được tên.

**Sửa:** giữ grant suốt hàm; nếu `FileManager` vẫn bị từ chối thì fallback sang
`SandboxAccess.enumerateChildren()`.

### 2.9. Grant không đếm tham chiếu

Các helper liệt kê gọi nhau: ngoài `acquire(path)` rồi trong lại `acquire(path)` lần nữa.
Bản cũ release ngay ở lớp trong → extension bị thu hồi khi lớp ngoài còn cần.

**Sửa:** `SandboxAccess` đếm tham chiếu theo handle; chỉ release thật khi về 0.

### 2.10. Điều hướng vào thư mục con không xin lại quyền

`FileBrowserView.load()` chỉ xin token **một lần** (`!hasGranted`) cho gốc container. Mở
sâu vào thư mục con không xin lại gì cả.

**Sửa:** mỗi lần `load()` đều xin token cho **đúng đường dẫn đang mở**.

### 2.11. Đổi App Group / chế độ flag không có hiệu lực

Handle cũ vẫn nằm trong cache nên đổi cấu hình xong vẫn dùng token của cấu hình trước.

**Sửa:** setter của `groupIdentifier` và `flagsMode` gọi `releaseAll()` + xoá ghi nhớ layout.

### 2.12. Bảng điều khiển sandbox báo sai trạng thái

`refreshExtensionEscapeStatus()` chỉ `log()` khi thất bại, không đặt `exploitStatus`, nên
UI đứng ở "Not attempted" mãi.

**Sửa:** đặt `.failed(method:code:)` kèm mã lỗi thật (`-1` thiếu App Group, `-2` thiếu
symbol, `-5`/`-6` cả hai layout bị từ chối).

---

## 3. Cách xác nhận sau khi build

1. Mở app → **Settings → Advanced → Sandbox console**.
2. Dòng **Active route** phải là `Extension escape (containers)` trên 27.0–27.2.
   - `Not active` + mã `-1` → provisioning profile thiếu App Group.
   - `Not active` + mã `-2` → không nạp được `libsystem_sandbox` / `containermanager`.
   - mã `-5` / `-6` → cả hai layout đều bị từ chối, gửi log `extension-escape:` để đối chiếu.
3. Bấm **Probe all roots**. Sáu gốc phải liệt kê được (số mục > 0).
4. Vào **Files** → danh sách app phải hiện **tên app + bundle ID**, không còn UUID trần.
5. Mở một app bất kỳ → phải thấy `Library`, `Documents`, `tmp` và mở sâu được.

Nếu bước 3 ra "Extension issued, but the directory cannot be listed": extension đã cấp
nhưng bản iOS chưa mở gốc đó — đổi **Flag mode** sang `Compatibility` (26.x) hoặc
`Standard` rồi probe lại. Cơ chế retry sẽ tự thử layout còn lại.

---

## 4. Giới hạn của bản sửa này

- **Chưa build, chưa ký, chưa chạy trên máy thật.** Môi trường soạn mã không có
  Xcode/Theos và không thể ký enterprise. Toàn bộ thay đổi là mã nguồn; phải build bằng
  `make` trên macOS (hoặc Theos trên Linux) với chứng chỉ của bạn.
- Route mở rộng vẫn **giới hạn theo container**: patch hệ thống, PosterBoard wallpaper và
  các tính năng cần toàn ổ đĩa vẫn cần route kernel (iOS 17.0–18.7.1, 26.0–26.6.1,
  27 beta 1–4).
- Mỗi container cần một extension riêng; quét toàn bộ máy sẽ chậm hơn route kernel.
- iOS 27.3 trở lên và iOS 19–25 vẫn chưa hỗ trợ.
