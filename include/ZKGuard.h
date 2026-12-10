/*
 * ZKGuard.h — v2 — Bảo vệ bản quyền + chống sửa đổi cho iOS (arm64/arm64e)
 *
 * Có gì mới so với v1:
 *   - Boot handshake: thư viện phải chứng minh nó đang chạy (server cấp challenge,
 *     lib ký HMAC). Ẩn/bỏ hộp nhập key => không có proof => server từ chối.
 *   - Lease token: server phát "vé" ngắn hạn. App phải gắn vé vào header
 *     X-ZKG-Lease của MỌI request API thật. Đây là thứ khiến việc patch
 *     "cho phép luôn" trở nên vô nghĩa — không có vé thì server không trả dữ liệu.
 *   - Tự kiểm tra hash thư viện (self_hash_stable): lib bị vá 1 byte là bị phát hiện.
 *   - Chuỗi nhạy cảm (endpoint, mã lỗi, đường dẫn jailbreak) được che trong binary.
 *   - ZKGSetKey(): đổi key tại chỗ, không cần khởi tạo lại toàn bộ.
 *
 * Tích hợp tối thiểu:
 *
 *   ZKGConfig cfg = {0};
 *   cfg.base_url      = "https://server-cua-ban";
 *   cfg.client_secret = "SECRET_NHUNG_LUC_BUILD";   // khớp policy.client_secret
 *   cfg.key           = licenseKey;
 *   cfg.package_id    = "PatchPro";
 *   cfg.app_version   = "2.0.0";
 *   ZKGInit(&cfg);
 *   ZKGSetBlockHandler(onBlocked);
 *   ZKGStart();
 *
 *   // Trước khi hiện menu / gọi API thật:
 *   if (!ZKGFeatureAllowed("menu")) { hienTrangThaiKhoa(); return; }
 *   NSString *lease = [NSString stringWithUTF8String:ZKGLeaseToken()];
 *   [req setValue:lease forHTTPHeaderField:@"X-ZKG-Lease"];
 */

#ifndef ZKGUARD_H
#define ZKGUARD_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define ZKG_VERSION "2.0.0"

/* Chỉ 13 hàm ZKG* được export; mọi hàm nội bộ bị ẩn khi build -fvisibility=hidden
   => cracker không thấy bảng ký hiệu để đặt breakpoint vào zkg_call/zkg_boot. */
#if defined(__GNUC__) || defined(__clang__)
#  define ZKG_API __attribute__((visibility("default")))
#else
#  define ZKG_API
#endif

/* Tên header mà app phải gắn vé vào (server đọc header này). */
#define ZKG_HEADER_LEASE "X-ZKG-Lease"
#define ZKG_HEADER_DEVICE "X-ZKG-Device"

typedef enum {
    ZKGStateUnknown  = 0,
    ZKGStateAllowed  = 1,
    ZKGStateLocked   = 2,
    ZKGStateBanned   = 3,
    ZKGStateTampered = 4,
    ZKGStateOffline  = 5,
    ZKGStateError    = 6
} ZKGState;

typedef struct {
    const char *base_url;
    const char *client_secret;
    const char *key;
    const char *device_id;
    const char *package_id;
    const char *app_version;
    const char *module_name;

    int heartbeat_seconds;          /* 0 = theo server */
    int offline_grace_seconds;      /* 0 = theo server (mặc định 600) */
    int strict;                     /* 1 = mọi bất thường đều khóa */
    int enforce_on_launch;          /* 1 = chặn ngay khi khởi động */
    int allow_offline_after_first;  /* 1 = lần đầu cần mạng, sau đó dùng lease */
} ZKGConfig;

typedef void (*ZKGBlockHandler)(ZKGState state, const char *code, const char *message);

/* Khởi tạo. Trả 0 nếu OK. */
ZKG_API int  ZKGInit(const ZKGConfig *cfg);

/* Đổi key tại chỗ (khi người dùng nhập key mới). */
ZKG_API void ZKGSetKey(const char *key);

/* Bắt đầu luồng kiểm tra nền. Trả trạng thái hiện tại ngay. */
ZKG_API ZKGState ZKGStart(void);

/* Lấy challenge mới từ server + ký proof (gọi tự động bên trong ZKGCheck). */
ZKG_API ZKGState ZKGBoot(void);

/* Kiểm tra đồng bộ (gọi trước khi mở menu / trước thao tác quan trọng). */
ZKG_API ZKGState ZKGCheck(void);

/* Gia hạn lease ngay. */
ZKG_API ZKGState ZKGHeartbeat(void);

ZKG_API ZKGState ZKGStateCurrent(void);
ZKG_API const char *ZKGLastCode(void);
ZKG_API const char *ZKGLastMessage(void);
ZKG_API const char *ZKGDeviceCode(void);
ZKG_API const char *ZKGInstallId(void);

/* Vé hiện tại ("" nếu chưa được phép). Gắn vào header ZKG_HEADER_LEASE. */
ZKG_API const char *ZKGLeaseToken(void);

/* 1 nếu vé còn hạn và trạng thái đang cho phép. */
ZKG_API int ZKGLeaseValid(void);

/* Trả 1 nếu được phép dùng tính năng. Gọi ở NHIỀU chỗ, không chỉ 1 chỗ. */
ZKG_API int ZKGFeatureAllowed(const char *feature);

/* Callback khi bị khóa/chặn (gọi trên main thread). */
ZKG_API void ZKGSetBlockHandler(ZKGBlockHandler handler);

/* Gửi sự kiện can thiệp lên server (không chặn UI). */
ZKG_API void ZKGReport(const char *type, const char *detail);

/* Xuất snapshot toàn vẹn dạng JSON — dùng đăng ký baseline trên dashboard. */
ZKG_API int ZKGIntegritySnapshot(char *out, size_t out_len);

/* Dừng luồng nền. */
ZKG_API void ZKGStop(void);

#ifdef __cplusplus
}
#endif

#endif /* ZKGUARD_H */
