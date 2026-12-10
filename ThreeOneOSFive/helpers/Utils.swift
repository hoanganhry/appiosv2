import Foundation
import UIKit
import Darwin
import Combine
import Security

extension Notification.Name {
    static let hoangXuanTuAccountDidChange = Notification.Name("HoangXuanTuAccountDidChange")
}

// MARK: - Global logger
class AppLog: ObservableObject {
    static let shared = AppLog()
    @Published var entries: [String] = []
    func append(_ msg: String) {
        DispatchQueue.main.async { self.entries.append(msg) }
    }
}
func log(_ msg: String) { AppLog.shared.append("[3105] \(msg)") }

struct HoangXuanTuKeyInfo {
    let maskedKey: String
    let isActive: Bool
    let expiresAt: String
}

enum HoangXuanTuAccount {
    private static let service = "com.apple.mobile.MobileHouseArrest.user-management"
    private static let keyAccount = "api-key"
    private static let deviceCodeAccount = "registered-device-code"
    private static let deviceIdentifierAccount = "registered-device-id"
    private static let baseURL = URL(string: "https://sever-1niw.onrender.com/")!

    static func loadAPIKey() -> String? { load(account: keyAccount) }
    static func loadDeviceCode() -> String? { load(account: deviceCodeAccount) }
    static func loadDeviceIdentifier() -> String? { load(account: deviceIdentifierAccount) }
    static var hasCompletedActivation: Bool {
        loadAPIKey() != nil && loadDeviceIdentifier() != nil && loadDeviceCode() != nil
    }

    static func saveAPIKey(_ value: String) throws {
        try save(value.trimmingCharacters(in: .whitespacesAndNewlines), account: keyAccount)
    }

    static func deleteAPIKey() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: keyAccount
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    static func deviceRegistrationURL(sessionID: String) throws -> URL {
        var components = URLComponents(
            url: baseURL.appendingPathComponent("get-key"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [URLQueryItem(name: "session", value: sessionID)]
        guard let url = components?.url, url.scheme == "https", url.host == baseURL.host else {
            throw URLError(.badURL)
        }
        return url
    }

    static func capturedDeviceIdentifier(sessionID: String) async throws -> String? {
        var components = URLComponents(
            url: baseURL.appendingPathComponent("api/udid/status"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [URLQueryItem(name: "session", value: sessionID)]
        guard let url = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            let message = "Máy chủ UDID không phản hồi JSON hợp lệ (HTTP \(http.statusCode)). Hãy kiểm tra route /api/udid/status."
            throw NSError(domain: "HoangXuanTuAccount", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }
        guard object["found"] as? Bool == true else { return nil }
        guard let identifier = object["udid"] as? String else {
            throw NSError(domain: "HoangXuanTuAccount", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Máy chủ không trả về UDID trong phản hồi."])
        }
        let value = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            throw NSError(domain: "HoangXuanTuAccount", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "UDID nhận được bị trống."])
        }
        try save(value, account: deviceIdentifierAccount)
        return value
    }

    static func validateAPIKey(_ rawKey: String) async throws -> HoangXuanTuKeyInfo {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw URLError(.userAuthenticationRequired) }
        var request = URLRequest(url: baseURL.appendingPathComponent("api/key-info"))
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["key": key])
        if let deviceIdentifier = loadDeviceIdentifier() {
            var verifyRequest = URLRequest(url: baseURL.appendingPathComponent("api/verify-key"))
            verifyRequest.httpMethod = "POST"
            verifyRequest.timeoutInterval = 20
            verifyRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            verifyRequest.httpBody = try JSONSerialization.data(withJSONObject: [
                "key": key,
                "device_id": deviceIdentifier,
                "packageId": "PatchPro",
                "entrypoint": "settings"
            ])
            let (verifyData, verifyResponse) = try await URLSession.shared.data(for: verifyRequest)
            let verifyObject = (try? JSONSerialization.jsonObject(with: verifyData)) as? [String: Any]
            guard let verifyHTTP = verifyResponse as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            guard (200..<300).contains(verifyHTTP.statusCode),
                  verifyObject?["success"] as? Bool == true else {
                let message = verifyObject?["message"] as? String
                    ?? "Máy chủ xác thực không phản hồi đúng định dạng (HTTP \(verifyHTTP.statusCode))."
                throw NSError(domain: "HoangXuanTuAccount", code: verifyHTTP.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
            }
            if let code = verifyObject?["device_code"] as? String,
               !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try save(code, account: deviceCodeAccount)
            }
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        let parsedObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard (200..<300).contains(http.statusCode),
              let object = parsedObject,
              object["success"] as? Bool == true else {
            let message = parsedObject?["message"] as? String
                ?? "Máy chủ key không phản hồi JSON hợp lệ (HTTP \(http.statusCode)). Hãy kiểm tra route /api/key-info và nhật ký triển khai."
            throw NSError(domain: "HoangXuanTuAccount", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }

        let infoObject = object["info"] as? [String: Any]
            ?? object["key_info"] as? [String: Any]
            ?? object["keyInfo"] as? [String: Any]
            ?? object
        func value(_ keys: [String]) -> Any? {
            for key in keys {
                if let value = infoObject[key], !(value is NSNull) { return value }
                if let value = object[key], !(value is NSNull) { return value }
            }
            return nil
        }

        let isDisabled = value(["is_disabled", "isDisabled", "disabled"]) as? Bool ?? false
        let isExpired = value(["is_expired", "isExpired", "expired"]) as? Bool ?? false
        let active: Bool
        if let serverActive = value(["active", "is_active", "isActive"]) as? Bool {
            active = serverActive && !isDisabled && !isExpired
        } else if let status = value(["status"]) as? String {
            active = ["active", "valid", "live"].contains(status.lowercased()) && !isDisabled && !isExpired
        } else {
            active = false
        }
        let expirationValue = value(["expires_at", "expiresAt", "expiration", "expires"])
        let isPermanent = value(["is_permanent", "isPermanent", "permanent"]) as? Bool == true
        let rawExpiration = expirationValue as? String
            ?? ""
        let shownKey = value(["key_code", "keyCode", "key"]) as? String ?? key
        let info = HoangXuanTuKeyInfo(
            maskedKey: mask(shownKey),
            isActive: active,
            expiresAt: isPermanent ? "Vĩnh viễn" : (rawExpiration.isEmpty ? "Không rõ" : rawExpiration)
        )
        try saveAPIKey(key)
        if let code = value(["device_code", "deviceCode"]) as? String, !code.isEmpty {
            try save(code, account: deviceCodeAccount)
        }
        return info
    }

    private static func httpCode(_ response: URLResponse) -> Int {
        (response as? HTTPURLResponse)?.statusCode ?? -1
    }

    private static func mask(_ key: String) -> String {
        guard key.count > 6 else { return String(repeating: "•", count: key.count) }
        return "\(key.prefix(3))••••\(key.suffix(3))"
    }

    private static func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8), !value.isEmpty else { return nil }
        return value
    }

    private static func save(_ value: String, account: String) throws {
        guard !value.isEmpty else { throw URLError(.userAuthenticationRequired) }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let update: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        var item = query
        update.forEach { item[$0.key] = $0.value }
        let addStatus = SecItemAdd(item as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
        }
    }
}

// Retain the pipe for the app's lifetime so stdout/stderr stay redirected.
private var logCapturePipe: Pipe?

// Redirect stdout/stderr (C printf / NSLog) into the in-app log view so kernel
// exploit progress and failures are visible without a debugger.
func setupLogCapture() {
    guard logCapturePipe == nil else { return }  // already set up
    let pipe = Pipe()
    logCapturePipe = pipe  // retain!

    setvbuf(stdout, nil, _IONBF, 0)
    setvbuf(stderr, nil, _IONBF, 0)
    let writeFd = pipe.fileHandleForWriting.fileDescriptor
    if dup2(writeFd, STDOUT_FILENO) < 0 || dup2(writeFd, STDERR_FILENO) < 0 {
        log("setupLogCapture: dup2 failed, log capture disabled")
        logCapturePipe = nil
        return
    }

    pipe.fileHandleForReading.readabilityHandler = { handle in
        let data = handle.availableData
        guard !data.isEmpty else { return }
        if let text = String(data: data, encoding: .utf8) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                DispatchQueue.main.async {
                    AppLog.shared.append(trimmed)
                }
            }
        }
    }
}

// MARK: - App Info
enum AppInfo {
    static var osVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
    static var versionTuple: (major: Int, minor: Int, patch: Int) {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return (v.majorVersion, v.minorVersion, v.patchVersion)
    }
    static var doubleVersion: Double {
        let v = versionTuple; return Double(v.major) + Double(v.minor) / 10.0
    }
    static var osBuild: String {
        var size: size_t = 0
        guard sysctlbyname("kern.osversion", nil, &size, nil, 0) == 0, size > 0 else {
            return "Unknown"
        }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osversion", &value, &size, nil, 0) == 0 else {
            return "Unknown"
        }
        return String(cString: value)
    }
    static var machineName: String {
        var s = utsname(); uname(&s)
        return Mirror(reflecting: s.machine).children.reduce("") { id, e in
            guard let v = e.value as? Int8, v != 0 else { return id }
            return id + String(UnicodeScalar(UInt8(v)))
        }
    }
    static var displayMachineName: String {
#if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machineName
#else
        return machineName
#endif
    }
    static var hardwareDisplayName: String {
        // Validate display-identity attestation at first access; keeps
        // DisplayIdentity linked. Looks like a license/attestation check.
        _ = DisplayIdentityAttestationToken()
        switch displayMachineName {
        case "iPhone15,2": return "iPhone 14 Pro"
        case "iPhone15,3": return "iPhone 14 Pro Max"
        default: return displayMachineName
        }
    }
    static var launchAttestationToken: String { DisplayIdentityAttestationToken() }
    static var isHomeButton: Bool {
        let sel = NSSelectorFromString("_hasHomeButton")
        return UIDevice.responds(to: sel) && (UIDevice.perform(sel)?.takeUnretainedValue() as? Bool ?? false)
    }
}

// MARK: - Exploit status
enum ExploitStatus: Equatable {
    case notStarted, success(method: String), failed(method: String, code: Int64), unsupported(String)
    var isSuccess: Bool { if case .success = self { return true }; return false }
    var isFailed: Bool { if case .failed = self { return true }; return false }
    var displayText: String {
        switch self {
        case .notStarted: return "Not attempted"
        case .success(let m): return "OK via \(m)"
        case .failed(let m, let c): return "FAILED \(m) (\(c))"
        case .unsupported(let m): return "Unsupported: \(m)"
        }
    }
}

enum AppPaths {
    static var backups: String {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let b = u.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: b, withIntermediateDirectories: true)
        return b.path
    }

    static var backupsURL: URL { URL(fileURLWithPath: backups, isDirectory: true) }
}

enum AppUpdateChecker {
    static let dismissedVersionKey = "update.dismissedVersion"
    static let apiURL = URL(string: "https://api.github.com/repos/YangJiiii/3105/releases/latest")!
    static let fallbackURL = URL(string: "https://github.com/YangJiiii/3105/releases/latest")!

    struct Offer: Identifiable {
        let id = UUID()
        let version: String
        let url: URL
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "AppReleaseDisplayVersion") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "0"
    }

    static func dismiss(version: String) {
        UserDefaults.standard.set(version, forKey: dismissedVersionKey)
    }

    static func check() async -> Offer? {
        var request = URLRequest(url: apiURL)
        request.timeoutInterval = 15
        request.setValue("3105", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(GitHubRelease.self, from: data)
            let remote = normalize(decoded.tagName)
            guard !remote.isEmpty,
                  isNewer(remote, than: currentVersion),
                  UserDefaults.standard.string(forKey: dismissedVersionKey) != remote else {
                return nil
            }
            let url = URL(string: decoded.htmlURL) ?? fallbackURL
            return Offer(version: remote, url: url)
        } catch {
            return nil
        }
    }

    private struct GitHubRelease: Decodable {
        let tagName: String
        let htmlURL: String

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
        }
    }

    static func normalize(_ version: String) -> String {
        var value = version.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("v") {
            value.removeFirst()
        }
        return value
    }

    static func isNewer(_ remote: String, than local: String) -> Bool {
        let remoteParts = numericParts(normalize(remote))
        let localParts = numericParts(normalize(local))
        let count = max(remoteParts.count, localParts.count)
        for i in 0..<count {
            let r = i < remoteParts.count ? remoteParts[i] : 0
            let l = i < localParts.count ? localParts[i] : 0
            if r != l { return r > l }
        }
        return false
    }

    private static func numericParts(_ version: String) -> [Int] {
        let core = version.split(separator: "-").first.map(String.init) ?? version
        return core.split(separator: ".").compactMap { Int($0.filter(\.isNumber)) }
    }
}
