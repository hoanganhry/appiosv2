import CryptoKit
import Foundation
import UIKit

// MARK: - Game target

enum GameTarget: String, CaseIterable, Identifiable, Sendable, Hashable {
    case freeFire = "com.dts.freefireth"
    case freeFireMax = "com.dts.freefiremax"
    case freeFireVN = "com.garena.ffvn"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .freeFire: return "Free Fire TH"
        case .freeFireMax: return "Free Fire MAX"
        case .freeFireVN: return "Free Fire VN"
        }
    }

    var icon: String {
        switch self {
        case .freeFire, .freeFireMax, .freeFireVN: return "gamecontroller.fill"
        }
    }
}

struct MenuAssetFile {
    let fileName: String
    let data: Data
    let expectedBytes: Int
    let expectedSHA256: String
}

struct MenuAssetInstallReceipt: Sendable {
    let destinationDirectory: URL
    let backupDirectory: URL?
}

struct PatchFileInjectionReceipt: Sendable {
    let destinationDirectory: URL
    let backupDirectory: URL?
    let copiedFileCount: Int
}

enum GameRelaunchResult: Sendable {
    case restarted
    case openedWithoutConfirmedRestart
    case failed
}

enum MenuAssetInstallError: LocalizedError {
    case gameContainerMissing
    case gameAssetDirectoryMissing
    case invalidAssetName(String)
    case assetIntegrityFailed(String)
    case unsafeTarget(String)

    var errorDescription: String? {
        switch self {
        case .gameContainerMissing:
            return "Không tìm thấy vùng dữ liệu của game hoặc Patch Pro chưa có quyền truy cập."
        case .gameAssetDirectoryMissing:
            return "Không tìm thấy thư mục gameassetbundles trong game. Hãy mở game và tải tài nguyên trước rồi thử lại."
        case .invalidAssetName(let name):
            return "Tên tài nguyên không hợp lệ: \(name)"
        case .assetIntegrityFailed(let name):
            return "Kích thước hoặc SHA-256 không khớp cho \(name)."
        case .unsafeTarget(let path):
            return "Đường dẫn đích không an toàn hoặc không thể ghi: \(path)"
        }
    }
}

// MARK: - Injection errors

enum InjectError: LocalizedError {
    case gameNotInstalled(String)
    case containerNotFound
    case accessDenied(String)
    case patchFileNotFound(String)
    case writeFailed(String)
    case configWriteFailed
    case invalidConfigFile
    case launchFailed
    case simulatorUnsupported
    case unsupportedOS

    var errorDescription: String? {
        switch self {
        case .gameNotInstalled(let game):
            return "Game chưa được cài đặt: \(game)"
        case .containerNotFound:
            return "Không tìm thấy container game"
        case .accessDenied(let message):
            return "Truy cập bị từ chối: \(message)"
        case .patchFileNotFound(let file):
            return "Không tìm thấy file patch: \(file)"
        case .writeFailed(let message):
            return "Ghi file thất bại: \(message)"
        case .configWriteFailed:
            return "Không ghi được config"
        case .invalidConfigFile:
            return "localConfig.json không hợp lệ"
        case .launchFailed:
            return "Không khởi động được game"
        case .simulatorUnsupported:
            return "Cần thiết bị iOS thật"
        case .unsupportedOS:
            return "iOS version không được hỗ trợ"
        }
    }
}

// MARK: - Patch file names

private enum PatchFile: String {
    case asmPatch = "Assembly-CSharp-patch.bytes"
    case config = "localConfig.json"

    func destRelativePath(for game: GameTarget) -> String {
        switch self {
        case .asmPatch:
            switch game {
            case .freeFire, .freeFireMax, .freeFireVN:
                return "Documents/Assembly-CSharp-patch.bytes"
            }
        case .config:
            return "Documents/localConfig.json"
        }
    }
}

// MARK: - Container bridge

private final class ContainerBridge {
    static func findContainerUUID(bundleID: String) throws -> URL {
        guard let path = ContainerStore.resolveAppContainerPath(bundleID: bundleID) else {
            throw InjectError.containerNotFound
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static func probeAccess(containerURL: URL) throws {
        let probe = containerURL.appendingPathComponent(".ffxc_access_probe")
        do {
            try "probe".write(to: probe, atomically: true, encoding: .utf8)
            try FileManager.default.removeItem(at: probe)
        } catch {
            throw InjectError.accessDenied(error.localizedDescription)
        }
    }

    static func resolveGameTargetURL(
        bundleID: String,
        relativePath: String,
        containerRoot: URL
    ) throws -> URL {
        let canonicalRoot = ContainerDiscoveryMerger.canonicalPath(containerRoot.path)
        guard (try? PatchPathValidator.canonicalBundleIdentifier(bundleID)) == bundleID,
              ContainerStore.isApplicationContainerPath(canonicalRoot) else {
            throw PatchPackageError.unsafeTargetPath
        }
        let canonicalURL = URL(fileURLWithPath: canonicalRoot, isDirectory: true)
        return try PatchPathValidator.resolveContainedTargetURL(
            relativePath: relativePath,
            containerRoot: canonicalURL
        )
    }
}

// MARK: - Main injection manager

final class InjectionManager {
    static let shared = InjectionManager()
    private init() {}

    private func checkOS() throws {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        guard version.majorVersion >= 14 else {
            throw InjectError.unsupportedOS
        }
    }

    private func checkDevice() throws {
#if targetEnvironment(simulator)
        throw InjectError.simulatorUnsupported
#endif
    }

    private func checkInstalled(_ game: GameTarget) throws {
        guard UIApplication.shared.canOpenURL(URL(string: "\(game.rawValue)://")!) else {
            throw InjectError.gameNotInstalled(game.displayName)
        }
    }

    private func bundledPatchData(named name: String) throws -> Data {
        let resourceURL = URL(fileURLWithPath: name)
        let resourceName = resourceURL.deletingPathExtension().lastPathComponent
        let resourceExtension = resourceURL.pathExtension
        let resourceDirectories = [
            "HoangXuanTuAssets",
            "views/HoangXuanTuAssets",
            "ThreeOneOSFive/views/HoangXuanTuAssets",
        ]
        let url = resourceDirectories.compactMap {
            Bundle.main.url(
                forResource: resourceName,
                withExtension: resourceExtension,
                subdirectory: $0
            )
        }.first ?? Bundle.main.url(forResource: resourceName, withExtension: resourceExtension)
        guard let url,
              let data = try? Data(contentsOf: url) else {
            throw InjectError.patchFileNotFound(name)
        }
        return data
    }

    func injectBundledPatchFiles(into game: GameTarget) throws -> PatchFileInjectionReceipt {
        try checkOS()
        try checkDevice()

        let patchData = try bundledPatchData(named: PatchFile.asmPatch.rawValue)
        let configData = try bundledPatchData(named: PatchFile.config.rawValue)
        guard let config = try? JSONSerialization.jsonObject(with: configData),
              config is [String: Any] else {
            throw InjectError.invalidConfigFile
        }

        let containerURL = try ContainerBridge.findContainerUUID(bundleID: game.rawValue)
        try ContainerBridge.probeAccess(containerURL: containerURL)

        let fileManager = FileManager.default
        let documentsURL = try ContainerBridge.resolveGameTargetURL(
            bundleID: game.rawValue,
            relativePath: "Documents",
            containerRoot: containerURL
        )
        try fileManager.createDirectory(
            at: documentsURL,
            withIntermediateDirectories: true,
            attributes: nil
        )
        guard isSafeExistingDirectory(documentsURL, containerRoot: containerURL) else {
            throw InjectError.accessDenied("Documents folder is not a safe writable directory")
        }

        let payloads: [(name: String, data: Data)] = [
            (PatchFile.asmPatch.rawValue, patchData),
            (PatchFile.config.rawValue, configData)
        ]
        var plannedWrites: [(name: String, destination: URL, data: Data, previousData: Data?)] = []

        for payload in payloads {
            let relativePath = "Documents/\(payload.name)"
            let destination = try ContainerBridge.resolveGameTargetURL(
                bundleID: game.rawValue,
                relativePath: relativePath,
                containerRoot: containerURL
            )
            let previousData: Data?
            if fileManager.fileExists(atPath: destination.path) {
                guard let attributes = try? fileManager.attributesOfItem(atPath: destination.path),
                      let fileType = attributes[.type] as? FileAttributeType,
                      fileType == .typeRegular,
                      let existingData = try? Data(contentsOf: destination) else {
                    throw InjectError.writeFailed("Unsafe destination: \(destination.path)")
                }
                previousData = existingData
            } else {
                previousData = nil
            }
            plannedWrites.append((payload.name, destination, payload.data, previousData))
        }

        let backupDirectory: URL?
        let filesToBackup = plannedWrites.filter { $0.previousData != nil }
        if filesToBackup.isEmpty {
            backupDirectory = nil
        } else {
            let appDocuments = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let backupURL = appDocuments
                .appendingPathComponent("InjectBackups", isDirectory: true)
                .appendingPathComponent(game.rawValue, isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try fileManager.createDirectory(
                at: backupURL,
                withIntermediateDirectories: true,
                attributes: nil
            )
            for item in filesToBackup {
                try item.previousData!.write(
                    to: backupURL.appendingPathComponent(item.name),
                    options: .atomic
                )
            }
            backupDirectory = backupURL
        }

        var attemptedWrites: [(destination: URL, previousData: Data?)] = []
        do {
            for item in plannedWrites {
                attemptedWrites.append((item.destination, item.previousData))
                try item.data.write(to: item.destination, options: .atomic)
                guard try Data(contentsOf: item.destination) == item.data else {
                    throw InjectError.writeFailed("Verification failed for \(item.name)")
                }
            }
        } catch {
            for attempted in attemptedWrites.reversed() {
                do {
                    if let previousData = attempted.previousData {
                        try previousData.write(to: attempted.destination, options: .atomic)
                    } else if fileManager.fileExists(atPath: attempted.destination.path) {
                        try fileManager.removeItem(at: attempted.destination)
                    }
                } catch {
                    log("inject: rollback failed for \(attempted.destination.path): \(error.localizedDescription)")
                }
            }
            throw error
        }

        return PatchFileInjectionReceipt(
            destinationDirectory: documentsURL,
            backupDirectory: backupDirectory,
            copiedFileCount: payloads.count
        )
    }

    func removeInjectedPatchFiles(from game: GameTarget) throws -> Int {
        try checkOS()
        try checkDevice()

        let expectedFiles: [(name: String, data: Data)] = [
            (PatchFile.asmPatch.rawValue, try bundledPatchData(named: PatchFile.asmPatch.rawValue)),
            (PatchFile.config.rawValue, try bundledPatchData(named: PatchFile.config.rawValue))
        ]
        let containerURL = try ContainerBridge.findContainerUUID(bundleID: game.rawValue)
        try ContainerBridge.probeAccess(containerURL: containerURL)

        let fileManager = FileManager.default
        let documentsURL = try ContainerBridge.resolveGameTargetURL(
            bundleID: game.rawValue,
            relativePath: "Documents",
            containerRoot: containerURL
        )
        guard isSafeExistingDirectory(documentsURL, containerRoot: containerURL) else {
            throw InjectError.accessDenied("Documents folder is not a safe writable directory")
        }

        var plannedRemovals: [(name: String, url: URL, data: Data)] = []
        for expectedFile in expectedFiles {
            let destination = try ContainerBridge.resolveGameTargetURL(
                bundleID: game.rawValue,
                relativePath: "Documents/\(expectedFile.name)",
                containerRoot: containerURL
            )
            guard fileManager.fileExists(atPath: destination.path) else { continue }
            guard let attributes = try? fileManager.attributesOfItem(atPath: destination.path),
                  let fileType = attributes[.type] as? FileAttributeType,
                  fileType == .typeRegular,
                  let currentData = try? Data(contentsOf: destination),
                  currentData == expectedFile.data else {
                throw InjectError.writeFailed("Refusing to remove an unexpected file: \(expectedFile.name)")
            }
            plannedRemovals.append((expectedFile.name, destination, currentData))
        }

        var removedFiles: [(url: URL, data: Data)] = []
        do {
            for item in plannedRemovals {
                try fileManager.removeItem(at: item.url)
                guard !fileManager.fileExists(atPath: item.url.path) else {
                    throw InjectError.writeFailed("Could not remove injected file: \(item.name)")
                }
                removedFiles.append((item.url, item.data))
            }
        } catch {
            for item in removedFiles.reversed() {
                do {
                    try item.data.write(to: item.url, options: .atomic)
                } catch {
                    log("inject: cleanup rollback failed for \(item.url.path): \(error.localizedDescription)")
                }
            }
            throw error
        }

        return removedFiles.count
    }

    func installMenuAssets(
        _ assets: [MenuAssetFile],
        into game: GameTarget
    ) throws -> MenuAssetInstallReceipt {
        guard !assets.isEmpty else {
            throw MenuAssetInstallError.gameAssetDirectoryMissing
        }
        guard let containerPath = ContainerStore.resolveAppContainerPath(bundleID: game.rawValue) else {
            throw MenuAssetInstallError.gameContainerMissing
        }

        let containerURL = URL(fileURLWithPath: containerPath, isDirectory: true)
        let (destinationDirectory, relativeDirectory) = try menuAssetDirectory(
            in: containerURL,
            bundleID: game.rawValue
        )
        let fileManager = FileManager.default
        var plannedWrites: [(asset: MenuAssetFile, destination: URL, previousData: Data?)] = []
        var seenNames = Set<String>()

        for asset in assets {
            let leafName = URL(fileURLWithPath: asset.fileName).lastPathComponent
            let digest = asset.expectedSHA256.lowercased()
            guard leafName == asset.fileName,
                  !asset.fileName.contains("\\"),
                  (asset.fileName as NSString).pathExtension.lowercased() == "bin",
                  seenNames.insert(asset.fileName).inserted else {
                throw MenuAssetInstallError.invalidAssetName(asset.fileName)
            }
            let actualDigest = SHA256.hash(data: asset.data)
                .map { String(format: "%02x", $0) }
                .joined()
            guard asset.data.count == asset.expectedBytes,
                  digest.count == 64,
                  actualDigest == digest else {
                throw MenuAssetInstallError.assetIntegrityFailed(asset.fileName)
            }

            let relativePath = "\(relativeDirectory)/\(asset.fileName)"
            let destination = try PatchPathValidator.resolveTargetURL(
                bundleID: game.rawValue,
                relativePath: relativePath,
                containerRoot: containerURL
            )
            let existingAttributes = try? fileManager.attributesOfItem(atPath: destination.path)
            if let attributes = existingAttributes {
                guard let fileType = attributes[.type] as? FileAttributeType,
                      fileType == .typeRegular else {
                    throw MenuAssetInstallError.unsafeTarget(destination.path)
                }
                let previousData: Data
                do {
                    previousData = try Data(contentsOf: destination)
                } catch {
                    throw MenuAssetInstallError.unsafeTarget(destination.path)
                }
                if previousData != asset.data {
                    plannedWrites.append((asset, destination, previousData))
                }
            } else {
                plannedWrites.append((asset, destination, nil))
            }
        }

        let backupDirectory: URL?
        let filesToBackup = plannedWrites.filter { $0.previousData != nil }
        if filesToBackup.isEmpty {
            backupDirectory = nil
        } else {
            let documentsURL = FileManager.default.urls(
                for: .documentDirectory,
                in: .userDomainMask
            )[0]
            let backupURL = documentsURL
                .appendingPathComponent("InjectAssets", isDirectory: true)
                .appendingPathComponent("Backups", isDirectory: true)
                .appendingPathComponent(game.rawValue, isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try fileManager.createDirectory(
                at: backupURL,
                withIntermediateDirectories: true,
                attributes: nil
            )
            for item in filesToBackup {
                try item.previousData!.write(
                    to: backupURL.appendingPathComponent(item.asset.fileName),
                    options: .atomic
                )
            }
            backupDirectory = backupURL
        }

        var attemptedWrites: [(destination: URL, previousData: Data?)] = []
        do {
            for item in plannedWrites {
                attemptedWrites.append((item.destination, item.previousData))
                try item.asset.data.write(to: item.destination, options: .atomic)
                let writtenData = try Data(contentsOf: item.destination)
                let writtenDigest = SHA256.hash(data: writtenData)
                    .map { String(format: "%02x", $0) }
                    .joined()
                guard writtenData.count == item.asset.expectedBytes,
                      writtenDigest == item.asset.expectedSHA256.lowercased() else {
                    throw MenuAssetInstallError.assetIntegrityFailed(item.asset.fileName)
                }
            }
        } catch {
            for attempted in attemptedWrites.reversed() {
                do {
                    if let previousData = attempted.previousData {
                        try previousData.write(to: attempted.destination, options: .atomic)
                    } else if fileManager.fileExists(atPath: attempted.destination.path) {
                        try fileManager.removeItem(at: attempted.destination)
                    }
                } catch {
                    log("inject: rollback failed for \(attempted.destination.path): \(error.localizedDescription)")
                }
            }
            throw error
        }

        log("inject: installed \(plannedWrites.count) menu asset(s) for \(game.rawValue) at \(destinationDirectory.path)")
        return MenuAssetInstallReceipt(
            destinationDirectory: destinationDirectory,
            backupDirectory: backupDirectory
        )
    }

    func relaunchGame(_ game: GameTarget) async -> GameRelaunchResult {
        let bundleID = game.rawValue
        let didTerminate = await MainActor.run {
            terminateApplicationForBundleID(bundleID)
        }

        // Let LaunchServices finish stopping the old process before reopening it.
        try? await Task.sleep(nanoseconds: 750_000_000)

        let didLaunch = await MainActor.run {
            openApplicationForBundleID(bundleID)
        }
        if didLaunch {
            return didTerminate ? .restarted : .openedWithoutConfirmedRestart
        }

        guard let url = URL(string: "\(bundleID)://") else { return .failed }
        let didOpenURL: Bool = await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                UIApplication.shared.open(url, options: [:]) { success in
                    continuation.resume(returning: success)
                }
            }
        }
        guard didOpenURL else { return .failed }
        return didTerminate ? .restarted : .openedWithoutConfirmedRestart
    }

    private func menuAssetDirectory(
        in containerURL: URL,
        bundleID: String
    ) throws -> (url: URL, relativePath: String) {
        let assetPath = "contentcache/Optional/ios/optionalavatarres/gameassetbundles"
        let candidates = [
            "Documents/\(assetPath)",
            "Library/Caches/\(assetPath)",
            "Library/Application Support/\(assetPath)",
            assetPath
        ]

        for relativePath in candidates {
            let directory = try PatchPathValidator.resolveTargetURL(
                bundleID: bundleID,
                relativePath: relativePath,
                containerRoot: containerURL
            )
            let canonicalRoot = PatchPathValidator.canonicalFileURL(containerURL)
            let canonicalDirectory = PatchPathValidator.canonicalFileURL(directory)
            guard canonicalDirectory.path.hasPrefix(canonicalRoot.path + "/"),
                  isSafeExistingDirectory(directory, containerRoot: containerURL) else {
                continue
            }
            return (directory, relativePath)
        }
        throw MenuAssetInstallError.gameAssetDirectoryMissing
    }

    private func isSafeExistingDirectory(_ directory: URL, containerRoot: URL) -> Bool {
        let fileManager = FileManager.default
        let root = PatchPathValidator.canonicalFileURL(containerRoot)
        let target = PatchPathValidator.canonicalFileURL(directory)
        guard target.path.hasPrefix(root.path + "/") else { return false }

        let relativeComponents = target.path
            .dropFirst(root.path.count + 1)
            .split(separator: "/")
        var current = root
        for component in relativeComponents {
            current.appendPathComponent(String(component))
            guard let attributes = try? fileManager.attributesOfItem(atPath: current.path),
                  let type = attributes[.type] as? FileAttributeType,
                  type != .typeSymbolicLink else {
                return false
            }
        }
        guard let finalAttributes = try? fileManager.attributesOfItem(atPath: target.path),
              let finalType = finalAttributes[.type] as? FileAttributeType,
              finalType == .typeDirectory else {
            return false
        }
        return true
    }

    func inject(into game: GameTarget, config: [String: Any]) async -> Result<Void, Error> {
        do {
            try checkOS()
            try checkDevice()

            let containerURL = try ContainerBridge.findContainerUUID(bundleID: game.rawValue)
            try ContainerBridge.probeAccess(containerURL: containerURL)

            let patchData = try bundledPatchData(named: PatchFile.asmPatch.rawValue)
            let patchDest = containerURL.appendingPathComponent(
                PatchFile.asmPatch.destRelativePath(for: game)
            )

            let docsDir = containerURL.appendingPathComponent("Documents")
            try? FileManager.default.createDirectory(
                at: docsDir,
                withIntermediateDirectories: true,
                attributes: nil
            )

            if FileManager.default.fileExists(atPath: patchDest.path) {
                try FileManager.default.removeItem(at: patchDest)
            }
            try patchData.write(to: patchDest, options: .atomic)

            let configData = try JSONSerialization.data(
                withJSONObject: config,
                options: [.prettyPrinted]
            )
            let configDest = containerURL.appendingPathComponent(
                PatchFile.config.destRelativePath(for: game)
            )

            guard FileManager.default.createFile(
                atPath: configDest.path,
                contents: configData,
                attributes: nil
            ) else {
                throw InjectError.configWriteFailed
            }

            guard FileManager.default.fileExists(atPath: patchDest.path),
                  FileManager.default.fileExists(atPath: configDest.path)
            else {
                throw InjectError.writeFailed("File không tồn tại sau khi ghi")
            }

            if case .failed = await relaunchGame(game) {
                throw InjectError.launchFailed
            }

            return .success(())
        } catch {
            return .failure(error)
        }
    }

    func wipe(from game: GameTarget) async -> Result<Void, Error> {
        do {
            let containerURL = try ContainerBridge.findContainerUUID(bundleID: game.rawValue)
            let files = [
                PatchFile.asmPatch.destRelativePath(for: game),
                PatchFile.config.destRelativePath(for: game)
            ]

            for relativePath in files {
                let url = containerURL.appendingPathComponent(relativePath)
                if FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.removeItem(at: url)
                }
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }
}
