//
//  SandboxAccessArbiter.swift
//  3105
//
//  One place that decides how a container path becomes readable.
//
//  Route 1 — kernel escape (17.0–18.7.1, 26.0–26.6.1, 27 beta builds):
//            kexploit_opa334 + sandbox_escape in kexploit/, then bad_query()
//            hands out a token for the specific path.
//  Route 2 — extension escape (26.0–26.7.2 and 27.0–27.2): worse_query asks
//            containermanagerd for an extension through an App Group, no kernel
//            exploit involved. This is what keeps the merged build usable on
//            iOS builds the kernel chain does not know about.
//
//  Both routes are tried in order; the caller only sees a handle.
//

import Foundation
import Darwin

// MARK: - Route

enum SandboxRoute: Equatable {
    /// Kernel exploit active — the process can read the whole data volume.
    case kernelEscape
    /// Only the App Group extension route is usable.
    case extensionEscape
    /// Neither route is available; browsing stays inside the app container.
    case none

    var titleKey: String {
        switch self {
        case .kernelEscape: return "sandbox.route.kernel"
        case .extensionEscape: return "sandbox.route.extension"
        case .none: return "sandbox.route.none"
        }
    }
}

enum SandboxAccessSource: Equatable {
    case kernel
    case extensionEscape
    case direct

    var label: String {
        switch self {
        case .kernel: return "bad_query"
        case .extensionEscape: return "worse_query"
        case .direct: return "direct"
        }
    }
}

// MARK: - Grant

struct SandboxGrant {
    let path: String
    let handle: Int64
    let source: SandboxAccessSource
}

// MARK: - Arbiter

enum SandboxAccess {
    private static let registryLock = NSLock()
    private static var registry: [Int64: SandboxGrant] = [:]
    /// Nesting count per live handle. Enumeration helpers acquire a grant for a
    /// path and then call other helpers that acquire the *same* path again;
    /// without this the inner release would drop the extension before the outer
    /// caller had a chance to stat the children it just listed.
    private static var refCounts: [Int64: Int] = [:]

    /// Set the first time the extension engine actually hands out a handle.
    /// `route` cannot use it before the first acquire (nothing has been proven
    /// yet), but everything that needs "can this device read other containers
    /// at all?" should use `readAccessActive` instead of the kernel write probe.
    private static var extensionVerified = false

    /// The extension engine is expensive to fail: each attempt re-points the
    /// App Group symlink and round-trips containermanagerd. When it fails twice in
    /// a row, stop calling it for a short while so a full container scan does not
    /// stall on every single path.
    private static var consecutiveExtensionFailures = 0
    private static var extensionCooldownUntil: Date?
    private static let extensionCooldownInterval: TimeInterval = 20

    private static var extensionCoolingDown: Bool {
        guard let until = extensionCooldownUntil else { return false }
        if Date() < until { return true }
        extensionCooldownUntil = nil
        consecutiveExtensionFailures = 0
        return false
    }

    private static func noteExtensionFailure() {
        consecutiveExtensionFailures += 1
        if consecutiveExtensionFailures >= 2 {
            extensionCooldownUntil = Date().addingTimeInterval(extensionCooldownInterval)
            log("sandbox: extension route cooling down for \(Int(extensionCooldownInterval))s")
        }
    }

    private static func noteExtensionSuccess() {
        consecutiveExtensionFailures = 0
        extensionCooldownUntil = nil
        extensionVerified = true
    }

    /// Forces the next acquire() to try the extension route again.
    static func resetExtensionCooldown() {
        consecutiveExtensionFailures = 0
        extensionCooldownUntil = nil
    }

    /// Drops every cached grant. Call this when the App Group identifier or the
    /// flag mode changes — handles issued against the previous configuration are
    /// not reusable.
    static func invalidate() {
        releaseAll()
        extensionVerified = false
        resetExtensionCooldown()
    }

    /// The route this device currently has. Cached per call — cheap enough and
    /// always reflects a freshly finished escape attempt.
    static var route: SandboxRoute {
        if KernelExploit.hasSandboxAccess() {
            return .kernelEscape
        }
        if extensionRouteAvailable {
            return .extensionEscape
        }
        return .none
    }

    /// YES when a second route exists that is worth showing in diagnostics even
    /// while the kernel route is active.
    static var extensionRouteAvailable: Bool {
        ExtensionEscape.shared.hasAccessGroup && ExtensionEscape.shared.symbolsAvailable
    }

    /// YES when this process can read *other* containers, on either route.
    ///
    /// Do not use `KernelExploit.hasSandboxAccess()` for this: it writes a probe
    /// file into the container root, which the extension route legitimately
    /// cannot do. Gating on it is what made the MHA-C2 metadata scan return
    /// nothing on 27.0–27.2 even though the extension route was working.
    static var readAccessActive: Bool {
        if KernelExploit.hasSandboxAccess() { return true }
        return extensionVerified
    }

    // MARK: Acquire

    /// Obtains read access for `path`, preferring the kernel route.
    static func acquire(_ path: String) -> SandboxGrant? {
        let clean = path.hasSuffix("/") ? String(path.dropLast()) : path
        guard clean.hasPrefix("/") else { return nil }

        // A directory we can already enumerate needs no grant at all.
        if (try? FileManager.default.contentsOfDirectory(atPath: clean)) != nil {
            return SandboxGrant(path: clean, handle: -1, source: .direct)
        }

        if let handle = kernelGrant(clean), handle >= 0 {
            let grant = SandboxGrant(path: clean, handle: handle, source: .kernel)
            remember(grant)
            log("sandbox: kernel grant \(clean) -> \(handle)")
            return grant
        }

        guard !extensionCoolingDown else { return nil }

        switch ExtensionEscape.shared.acquire(clean) {
        case .success(let handle):
            noteExtensionSuccess()
            let grant = SandboxGrant(path: clean, handle: handle, source: .extensionEscape)
            remember(grant)
            log("sandbox: extension grant \(clean) -> \(handle)")
            return grant
        case .failure(let error):
            noteExtensionFailure()
            log("sandbox: no route for \(clean) (extension error \(error.rawValue))")
            return nil
        }
    }

    static func release(_ grant: SandboxGrant) {
        guard grant.handle >= 0 else { return }
        guard forget(handle: grant.handle) else { return }
        switch grant.source {
        case .direct:
            return
        case .kernel:
            bad_query_release(grant.handle)
        case .extensionEscape:
            ExtensionEscape.shared.release(path: grant.path)
        }
    }

    /// Releases by handle alone, for call sites that only kept the integer.
    static func release(handle: Int64) {
        guard handle >= 0 else { return }
        registryLock.lock()
        let grant = registry[handle]
        registryLock.unlock()

        if let grant {
            release(grant)
            return
        }
        // Unknown provenance: bad_query handles are the only ones that ever
        // reach here without a registry entry.
        bad_query_release(handle)
    }

    static func releaseAll() {
        registryLock.lock()
        let grants = Array(registry.values)
        registry.removeAll()
        refCounts.removeAll()
        registryLock.unlock()

        for grant in grants where grant.handle >= 0 {
            switch grant.source {
            case .direct:
                continue
            case .kernel:
                bad_query_release(grant.handle)
            case .extensionEscape:
                ExtensionEscape.shared.release(path: grant.path)
            }
        }
        ExtensionEscape.shared.releaseAll()
    }

    // MARK: Enumeration

    /// Lists a directory, falling through every mechanism in order:
    /// FileManager → grant + FileManager → bad_query_list → pathleak.
    static func enumerateChildren(_ root: String, maxInode: Int64 = 2_000_000) -> [String] {
        let clean = root.hasSuffix("/") ? String(root.dropLast()) : root
        guard clean.hasPrefix("/") else { return [] }

        if let names = try? FileManager.default.contentsOfDirectory(atPath: clean), !names.isEmpty {
            return names.map { (clean as NSString).appendingPathComponent($0) }
        }

        if let grant = acquire(clean) {
            defer { release(grant) }
            if let names = try? FileManager.default.contentsOfDirectory(atPath: clean), !names.isEmpty {
                return names.map { (clean as NSString).appendingPathComponent($0) }
            }
        }

        if let names = inodeWalk(clean, maxInode: maxInode), !names.isEmpty {
            log("sandbox: bad_query_list \(clean) -> \(names.count)")
            return names
        }

        if let names = pathleak(clean, UInt64(maxInode)), !names.isEmpty {
            log("sandbox: pathleak \(clean) -> \(names.count)")
            return names
        }

        log("sandbox: enumeration exhausted for \(clean)")
        return []
    }

    /// Like `enumerateChildren`, but keeps the grant alive while `body` runs so
    /// the caller can stat/open the children it just listed.
    static func withReadAccess<T>(_ path: String, _ body: () -> T) -> T {
        let grant = acquire(path)
        defer {
            if let grant { release(grant) }
        }
        return body()
    }

    // MARK: Internals

    private static func kernelGrant(_ path: String) -> Int64? {
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 else {
            return nil
        }
        var pathC = path.utf8CString.map { Int8($0) }
        return bad_query(&pathC, true, nil, false)
    }

    private static func inodeWalk(_ path: String, maxInode: Int64) -> [String]? {
        var pathC = path.utf8CString.map { Int8($0) }
        guard let result = bad_query_list(&pathC, maxInode) else { return nil }
        defer { free(result) }
        let list = String(cString: result).components(separatedBy: "\n").filter { !$0.isEmpty }
        return list
    }

    private static func remember(_ grant: SandboxGrant) {
        guard grant.handle >= 0 else { return }
        registryLock.lock()
        registry[grant.handle] = grant
        refCounts[grant.handle, default: 0] += 1
        registryLock.unlock()
    }

    /// Returns YES when the handle's last reference was dropped, meaning the
    /// caller now owns the real release.
    @discardableResult
    private static func forget(handle: Int64) -> Bool {
        guard handle >= 0 else { return false }
        registryLock.lock()
        defer { registryLock.unlock() }
        let remaining = (refCounts[handle] ?? 1) - 1
        if remaining > 0 {
            refCounts[handle] = remaining
            return false
        }
        refCounts.removeValue(forKey: handle)
        registry.removeValue(forKey: handle)
        return true
    }
}
