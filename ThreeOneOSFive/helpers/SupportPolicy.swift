//
//  SupportPolicy.swift
//  3105
//
//  Version support after merging the worse_query extension escape into 3105.
//
//  Two independent escape routes now exist, so "supported" is no longer the
//  same question as "the kernel exploit has offsets for this build":
//
//    Route A — kernel chain (kexploit_opa334 + sandbox_escape + bad_query)
//              iOS 17.0–17.7.x, 18.0–18.7.1, 26.0–26.6.1, and the verified
//              iOS 27 beta builds below.
//    Route B — App Group extension chain (containermanagerd + worse_query)
//              iOS 26.0–26.7.2 and 27.0–27.2. No kernel exploit involved, so it
//              also works on builds Route A does not know about.
//
//  The merged build stays usable on 26.7.x / 27.1–27.2 through Route B and
//  keeps full read/write breadth on Route A devices.
//

import Foundation

enum EscapeRoute: Equatable {
    /// Both routes work.
    case kernel
    /// Only the extension route works.
    case extensionOnly
    case unsupported

    var isSupported: Bool { self != .unsupported }
}

enum ExploitSupportPolicy {
    static let verifiedIOS17Range = "17.0–17.7.x"
    static let verifiedIOS18Range = "18.0–18.7.1"
    static let verifiedIOS26Range = "26.0–26.7.2"
    static let verifiedIOS27Range = "27.0–27.2"

    /// Builds the kernel chain was actually verified against.
    static let verifiedIOS27Builds: [(beta: Int, publicBeta: Int?, build: String)] = [
        (1, nil, "24A5355q"),
        (2, nil, "24A5370h"),
        (3, 1, "24A5380h"),
        (4, 2, "24A5390f")
    ]

    static func iOS27BetaNumber(for build: String) -> Int? {
        verifiedIOS27Builds.first { $0.build == build }?.beta
    }

    static func iOS27PublicBetaNumber(for build: String) -> Int? {
        verifiedIOS27Builds.first { $0.build == build }?.publicBeta
    }

    // MARK: Route A — kernel chain

    /// iOS 17 / 18: kexploit_opa334 alone is enough to reach app containers.
    static func supportsKernelExploit(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }

        if major == 17 {
            return minor <= 7
        }

        if major == 18 {
            return minor < 7 || (minor == 7 && patch <= 1)
        }

        return false
    }

    /// Everything the kernel chain covers, including iOS 26 and the verified
    /// iOS 27 beta builds.
    static func supportsKernelEscape(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        if supportsKernelExploit(major: major, minor: minor, patch: patch) {
            return true
        }

        if major == 26 {
            guard minor >= 0, patch >= 0 else { return false }
            return minor < 6 || (minor == 6 && patch <= 1)
        }

        guard major == 27, minor == 0, patch == 0 else { return false }
        return iOS27BetaNumber(for: build) != nil
    }

    // MARK: Route B — App Group extension chain

    /// The reach of worse_query as merged: iOS 26.0–26.7.2 and 27.0–27.2.
    static func supportsExtensionEscape(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }

        switch major {
        case 26:
            return minor < 7 || (minor == 7 && patch <= 2)
        case 27:
            return minor <= 2
        default:
            return false
        }
    }

    // MARK: Combined

    static func route(major: Int, minor: Int, patch: Int, build: String) -> EscapeRoute {
        if supportsKernelEscape(major: major, minor: minor, patch: patch, build: build) {
            return .kernel
        }
        if supportsExtensionEscape(major: major, minor: minor, patch: patch) {
            return .extensionOnly
        }
        return .unsupported
    }

    static func isSupported(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        route(major: major, minor: minor, patch: patch, build: build).isSupported
    }

    /// Human-readable one-liner used by Settings and the sandbox console.
    static var supportedRangeSummary: String {
        "iOS 17.0–17.7.x, 18.0–18.7.1, 26.0–26.7.2, 27.0–27.2"
    }
}
