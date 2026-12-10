import SwiftUI
import UIKit
import UserNotifications

struct RepositoryHomeView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var store: PackageRepositoryStore
    @ObservedObject private var appLog = AppLog.shared
    @State private var copiedDeviceInfo = false
    @State private var deviceCode = HoangXuanTuAccount.loadDeviceCode()
    @State private var storedAPIKey = HoangXuanTuAccount.loadAPIKey()
    @State private var installedBundleIDs: Set<String> = []
    @State private var checkingGameBundles = false
    @AppStorage("selectedGameBundleID") private var selectedGameBundleID = "com.garena.ffvn"
    @State private var gameNavigationPath: [RepositoryGameChoice] = []

    private let gameChoices = [
        RepositoryGameChoice(name: "Free Fire VN", bundleID: "com.garena.ffvn"),
        RepositoryGameChoice(name: "Free Fire MAX", bundleID: "com.dts.freefiremax"),
        RepositoryGameChoice(name: "Free Fire TH", bundleID: "com.dts.freefireth")
    ]

    let onOpenSettings: () -> Void
    let onOpenLogs: () -> Void

    var body: some View {
        NavigationStack(path: $gameNavigationPath) {
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 12) {
                    profileHeader
                    deviceCard
                    gameSelection
                    recentActivity
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 13)
                .padding(.top, 10)
                .padding(.bottom, 18)
            }
            .background(Color.clear.ignoresSafeArea())
            .refreshable {
                refreshGameBundles()
                await store.refreshAllAndWait()
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: RepositoryGameChoice.self) { game in
                RepositoryGameActionsView(
                    game: game,
                    isInstalled: installedBundleIDs.contains(game.bundleID)
                )
            }
            .onAppear {
                store.refreshAllIfNeeded()
                refreshGameBundles()
                refreshAccountInfo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .hoangXuanTuAccountDidChange)) { _ in
                refreshAccountInfo()
            }
        }
    }

    private var gameSelection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.text("repository.choose_game").uppercased())
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .tracking(2.2)
                .foregroundStyle(.secondary.opacity(0.62))

            VStack(spacing: 8) {
                ForEach(gameChoices) { game in
                    Button {
                        selectedGameBundleID = game.bundleID
                        gameNavigationPath.append(game)
                    } label: {
                        HStack(spacing: 16) {
                            gameIcon(for: game.bundleID)
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Circle()
                                        .fill(installedBundleIDs.contains(game.bundleID) ? Color.green : Color.orange)
                                        .frame(width: 13, height: 13)
                                        .overlay(Circle().stroke(Color.black, lineWidth: 2))
                                        .offset(x: 3, y: -3)
                                }

                            VStack(alignment: .leading, spacing: 6) {
                                Text(game.name)
                                .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                Text(language.text(
                                    checkingGameBundles
                                        ? "settings.game_checking"
                                        : (installedBundleIDs.contains(game.bundleID)
                                            ? "settings.game_ready"
                                            : "settings.game_unverified")
                                ))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(installedBundleIDs.contains(game.bundleID) ? Color.green : .orange)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.secondary.opacity(0.75))
                                .frame(width: 28, height: 28)
                                .background(Color(uiColor: .tertiarySystemFill), in: Circle())
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(
                                    selectedGameBundleID == game.bundleID ? Color.red.opacity(0.45) : Color.clear,
                                    lineWidth: 1
                                )
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedGameBundleID == game.bundleID ? .isSelected : [])
                }
            }

            Text(language.text("repository.games_refresh_hint"))
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(.secondary.opacity(0.5))
        }
    }

    @ViewBuilder
    private func gameIcon(for bundleID: String) -> some View {
        let assetName = bundleID == "com.dts.freefiremax" ? "FreeFireMaxIcon" : "FreeFireClassicIcon"
        if let image = UIImage(named: assetName) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .scaleEffect(1.42)
                .clipped()
        } else {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .tertiarySystemFill))
        }
    }

    private func refreshGameBundles() {
        guard !checkingGameBundles else { return }
        checkingGameBundles = true
        let bundleIDsToCheck = gameChoices.map(\.bundleID)
        DispatchQueue.global(qos: .userInitiated).async {
            // Use the same API, MCM, and container-metadata sources as the Files tab.
            let apiApps = ContainerStore.installedAppsFromAPI()
            let targetBundleIDs = Set(bundleIDsToCheck)
            let dynamicIdentifiers = Set(ContainerStore.dynamicAppIdentifiers())
                .intersection(targetBundleIDs)
            let mcmCandidateApps = ContainerStore.installedAppsFromMHACandidates(
                identifiers: bundleIDsToCheck
            )
            let filesystemApps = ContainerStore.containersFromFilesystem()
            let filesystemMetadataIDs = Set(filesystemApps.compactMap { app -> String? in
                guard let bundleID = ContainerStore.readContainerMetadata(
                    containerPath: app.containerPath
                )?.bundleID,
                      targetBundleIDs.contains(bundleID) else {
                    return nil
                }
                return bundleID
            })
            var identifiers = Set(
                apiApps.map(\.bundleID)
                    + mcmCandidateApps.map(\.bundleID)
            )
            identifiers.formUnion(dynamicIdentifiers)
            identifiers.formUnion(filesystemMetadataIDs)
            DispatchQueue.main.async {
                installedBundleIDs = identifiers
                checkingGameBundles = false
            }
        }
    }

    private var profileHeader: some View {
        HStack(spacing: 9) {
            AppLogo(size: 40)
            Text("Ho\u{00E0}ng Xu\u{00E2}n T\u{00FA}")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.primary)
            Spacer()
            Button {
                refreshGameBundles()
                refreshAccountInfo()
                Task { await store.refreshAllAndWait() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 11))
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.red.opacity(0.38), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("home.refresh"))
        }
        .padding(.vertical, 2)
    }

    private var deviceCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "number")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color(red: 1, green: 0.22, blue: 0.32))
                .frame(width: 42, height: 42)
                .background(Color.red.opacity(0.16), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(language.text("home.device_code"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary.opacity(0.55))
                Text(deviceCode ?? language.text(storedAPIKey == nil ? "home.api_key_missing" : "home.device_code_missing"))
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(language.text(storedAPIKey == nil ? "home.api_key_missing" : "home.api_key_saved"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(storedAPIKey == nil ? Color.orange : Color.green)
            }
            Spacer(minLength: 0)
            Button {
                if let deviceCode {
                    UIPasteboard.general.string = deviceCode
                    copiedDeviceInfo = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedDeviceInfo = false }
                } else {
                    onOpenSettings()
                }
            } label: {
                Image(systemName: copiedDeviceInfo && deviceCode != nil ? "checkmark" : (deviceCode == nil ? "key.fill" : "doc.on.doc"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.red)
                    .frame(width: 40, height: 40)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text(deviceCode == nil ? "settings.api_key" : "accessibility.copy"))
        }
        .padding(11)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color(uiColor: .tertiarySystemFill), lineWidth: 1))
    }

    private func refreshAccountInfo() {
        deviceCode = HoangXuanTuAccount.loadDeviceCode()
        storedAPIKey = HoangXuanTuAccount.loadAPIKey()
    }
    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(language.text("logs.title").uppercased())
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(.secondary.opacity(0.62))
                Spacer()
                Button(language.text("home.view_all")) { onOpenLogs() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .overlay(Capsule().stroke(Color.red.opacity(0.45), lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 7) {
                if appLog.entries.isEmpty {
                    Text(language.text("logs.empty_title"))
                        .foregroundStyle(.secondary.opacity(0.55))
                        .font(.system(size: 12, design: .monospaced))
                } else {
                    ForEach(Array(appLog.entries.suffix(4).reversed().enumerated()), id: \.offset) { _, entry in
                        Text(entry)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(entry.localizedCaseInsensitiveContains("error") ? .red : .green)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(11)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color(uiColor: .tertiarySystemFill), lineWidth: 1))
    }

}

private struct RepositoryGameChoice: Hashable, Identifiable {
    let name: String
    let bundleID: String

    var id: String { bundleID }
}

private struct RepositoryGameActionsView: View {
    @Environment(\.appLanguage) private var language
    @Environment(\.scenePhase) private var scenePhase

    let game: RepositoryGameChoice
    let isInstalled: Bool

    @AppStorage("inject.patchFiles.cleanupPendingBundleID") private var pendingCleanupBundleID = ""
    @AppStorage("inject.patchFiles.cleanupPendingAt") private var pendingCleanupTimestamp = 0.0
    @AppStorage("inject.patchFiles.cleanupSawBackground") private var pendingCleanupSawBackground = false
    @State private var operationInProgress = false
    @State private var showsInjectConfirmation = false
    @State private var showsCleanupConfirmation = false
    @State private var operationMessage: String?
    @State private var operationSucceeded = true
    @State private var sharedFileURL: URL?
    @State private var showsFileShareSheet = false

    private let singBoxMTURL = URL(string: "https://apps.apple.com/app/sing-box-mt/id6785326793")!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                identityCard
                if pendingCleanupBundleID == game.bundleID {
                    Text(language.text("repository.game_cleanup_pending"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }
                Link(destination: singBoxMTURL) {
                    resourceActionLabel(
                        title: language.text("repository.game_sing_box_mt"),
                        subtitle: language.text("repository.game_app_store_subtitle"),
                        systemImage: "app.fill",
                        trailingImage: "arrow.up.right"
                    )
                }
                .buttonStyle(.plain)

                Button(action: prepareBundledFileForSharing) {
                    resourceActionLabel(
                        title: language.text("repository.game_get_file"),
                        subtitle: language.text("repository.game_get_file_subtitle"),
                        systemImage: "square.and.arrow.down.fill",
                        trailingImage: "square.and.arrow.up"
                    )
                }
                .buttonStyle(.plain)

                Button {
                    showsInjectConfirmation = true
                } label: {
                    actionLabel(
                        title: language.text("repository.game_inject"),
                        systemImage: "bolt.fill",
                        prominent: true
                    )
                }
                .disabled(!isInstalled || operationInProgress)

                Button {
                    showsCleanupConfirmation = true
                } label: {
                    actionLabel(
                        title: language.text("repository.game_clean_files"),
                        systemImage: "trash"
                    )
                }
                .disabled(!isInstalled || operationInProgress)

            }
            .padding(18)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.clear.ignoresSafeArea())
        .navigationTitle(game.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            language.text("repository.game_inject_confirm_title"),
            isPresented: $showsInjectConfirmation,
            titleVisibility: .visible
        ) {
            Button(language.text("repository.game_inject"), role: .destructive, action: injectFiles)
            Button(language.text("common.cancel"), role: .cancel) { }
        } message: {
            Text(language.text("repository.game_inject_confirm_message"))
        }
        .confirmationDialog(
            language.text("repository.game_cleanup_confirm_title"),
            isPresented: $showsCleanupConfirmation,
            titleVisibility: .visible
        ) {
            Button(language.text("repository.game_clean_files"), role: .destructive, action: cleanFiles)
            Button(language.text("common.cancel"), role: .cancel) { }
        } message: {
            Text(language.text("repository.game_cleanup_confirm_message"))
        }
        .alert(
            language.text(operationSucceeded ? "common.done" : "common.failed"),
            isPresented: Binding(
                get: { operationMessage != nil },
                set: { if !$0 { operationMessage = nil } }
            )
        ) {
            Button(language.text("common.ok"), role: .cancel) { operationMessage = nil }
        } message: {
            Text(operationMessage ?? "")
        }
        .sheet(isPresented: $showsFileShareSheet, onDismiss: clearSharedFile) {
            if let sharedFileURL {
                RepositoryActivityShareSheet(fileURL: sharedFileURL)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background, !pendingCleanupBundleID.isEmpty {
                pendingCleanupSawBackground = true
            } else if phase == .active {
                retryPendingCleanupIfNeeded()
            }
        }
    }

    private var identityCard: some View {
        HStack(spacing: 13) {
            let iconName = game.bundleID == "com.dts.freefiremax"
                ? "FreeFireMaxIcon"
                : "FreeFireClassicIcon"
            if let icon = UIImage(named: iconName) {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(1.42)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.red)
                    .frame(width: 56, height: 56)
                    .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(game.name).font(.headline)
                Text(game.bundleID)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Text(language.text(isInstalled ? "settings.game_ready" : "settings.game_unverified"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isInstalled ? Color.green : Color.orange)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(uiColor: .tertiarySystemFill), lineWidth: 0.75))
    }

    private func actionLabel(title: String, systemImage: String, prominent: Bool = false) -> some View {
        Group {
            if operationInProgress {
                ProgressView().tint(.white)
                    .frame(maxWidth: .infinity)
                    .padding(15)
            } else {
                Label(title, systemImage: systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(15)
            }
        }
        .foregroundStyle(prominent ? Color.black : Color.white.opacity(0.88))
        .background(
            prominent ? Color.white : Color(uiColor: .tertiarySystemFill),
            in: RoundedRectangle(cornerRadius: prominent ? 8 : 10, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: prominent ? 8 : 10, style: .continuous)
                .stroke(prominent ? Color.clear : Color.white.opacity(0.08), lineWidth: 0.7)
        }
        .contentShape(RoundedRectangle(cornerRadius: prominent ? 8 : 10))
    }

    private func resourceActionLabel(
        title: String,
        subtitle: String,
        systemImage: String,
        trailingImage: String
    ) -> some View {
        HStack(spacing: 11) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 34, height: 34)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary.opacity(0.62))
            }

            Spacer(minLength: 8)

            Image(systemName: trailingImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary.opacity(0.72))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.7)
        }
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func prepareBundledFileForSharing() {
        guard let fileData = BundledPatchData.data(named: "Tubebong.bpf") else {
            showResult(language.text("repository.game_get_file_failed"), succeeded: false)
            return
        }

        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Tubebong.bpf", isDirectory: false)
        do {
            try? FileManager.default.removeItem(at: fileURL)
            try fileData.write(to: fileURL, options: .atomic)
            sharedFileURL = fileURL
            showsFileShareSheet = true
        } catch {
            showResult(language.text("repository.game_get_file_failed"), succeeded: false)
        }
    }

    private func clearSharedFile() {
        if let sharedFileURL {
            try? FileManager.default.removeItem(at: sharedFileURL)
        }
        sharedFileURL = nil
    }

    private func injectFiles() {
        guard let target = GameTarget(rawValue: game.bundleID), !operationInProgress else { return }
        operationInProgress = true
        Task { @MainActor in
            do {
                try await Task.detached(priority: .userInitiated) {
                    _ = try InjectionManager.shared.injectBundledPatchFiles(into: target)
                }.value
                pendingCleanupBundleID = target.rawValue
                pendingCleanupTimestamp = Date().timeIntervalSince1970
                pendingCleanupSawBackground = false
                _ = await scheduleSuccessNotification()
                let backgroundTaskID = UIApplication.shared.beginBackgroundTask(
                    withName: "3105.AutoCleanupInjectedFiles",
                    expirationHandler: { log("inject: background time expired before cleanup") }
                )
                let result = await InjectionManager.shared.relaunchGame(target)
                switch result {
                case .failed:
                    showResult(language.text("repository.game_inject_open_failed"), succeeded: false)
                case .restarted, .openedWithoutConfirmedRestart:
                    if backgroundTaskID != .invalid {
                        try? await Task.sleep(nanoseconds: 15_000_000_000)
                        do {
                            let removed = try await Task.detached(priority: .userInitiated) {
                                try InjectionManager.shared.removeInjectedPatchFiles(from: target)
                            }.value
                            pendingCleanupBundleID = ""
                            pendingCleanupTimestamp = 0
                            pendingCleanupSawBackground = false
                            log("inject: automatic cleanup removed \(removed) patch files")
                            showResult(language.text("repository.game_inject_success"), succeeded: true)
                        } catch {
                            log("inject: automatic cleanup failed: \(error.localizedDescription)")
                            showResult(language.text("repository.game_cleanup_pending"), succeeded: false)
                        }
                    } else {
                        showResult(language.text("repository.game_cleanup_pending"), succeeded: true)
                    }
                }
                if backgroundTaskID != .invalid { UIApplication.shared.endBackgroundTask(backgroundTaskID) }
            } catch {
                showResult(error.localizedDescription, succeeded: false)
            }
            operationInProgress = false
        }
    }

    private func cleanFiles() {
        guard let target = GameTarget(rawValue: game.bundleID), !operationInProgress else { return }
        operationInProgress = true
        Task { @MainActor in
            do {
                let removedCount = try await Task.detached(priority: .userInitiated) {
                    try InjectionManager.shared.removeInjectedPatchFiles(from: target)
                }.value
                if pendingCleanupBundleID == target.rawValue {
                    pendingCleanupBundleID = ""
                    pendingCleanupTimestamp = 0
                    pendingCleanupSawBackground = false
                }
                showResult(language.text("repository.game_cleanup_success", String(removedCount)), succeeded: true)
            } catch {
                showResult(error.localizedDescription, succeeded: false)
            }
            operationInProgress = false
        }
    }

    private func retryPendingCleanupIfNeeded() {
        guard scenePhase == .active,
              pendingCleanupSawBackground,
              pendingCleanupBundleID == game.bundleID,
              !operationInProgress,
              let target = GameTarget(rawValue: pendingCleanupBundleID) else { return }
        let elapsed = Date().timeIntervalSince1970 - pendingCleanupTimestamp
        let delay = max(0, 15 - elapsed)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard scenePhase == .active,
                  pendingCleanupSawBackground,
                  pendingCleanupBundleID == target.rawValue else { return }
            Task { @MainActor in
                do {
                    let count = try await Task.detached(priority: .userInitiated) {
                        try InjectionManager.shared.removeInjectedPatchFiles(from: target)
                    }.value
                    pendingCleanupBundleID = ""
                    pendingCleanupTimestamp = 0
                    pendingCleanupSawBackground = false
                    log("inject: resumed cleanup removed \(count) patch files")
                } catch {
                    log("inject: resumed cleanup failed: \(error.localizedDescription)")
                }
            }
        }
    }

    @MainActor
    private func scheduleSuccessNotification() async -> Bool {
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()

        if settings.authorizationStatus == .notDetermined {
            guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else {
                return false
            }
            settings = await center.notificationSettings()
        }

        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else {
            return false
        }

        let content = UNMutableNotificationContent()
        content.title = language.text("inject_files.notification_title")
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "inject-success-\(UUID().uuidString)",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        )
        do {
            try await center.add(request)
            return true
        } catch {
            log("inject: could not schedule success notification: \(error.localizedDescription)")
            return false
        }
    }

    @MainActor
    private func showResult(_ message: String, succeeded: Bool) {
        operationMessage = message
        operationSucceeded = succeeded
    }
}

private struct RepositoryActivityShareSheet: UIViewControllerRepresentable {
    let fileURL: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}

struct RepositoryNewView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var store: PackageRepositoryStore
    @State private var packages: [RepositoryPackageRecord] = []
    @State private var showSimulatedPackageDetail = false
    @State private var simulatedPackageDetailGate = OneShotPresentationGate()

    let onOpenSettings: () -> Void
    let onOpenLogs: () -> Void

    var body: some View {
        NavigationStack {
            List {
                if packages.isEmpty {
                    Section {
                        emptyState
                    }
                } else {
                    Section {
                        ForEach(packages) { record in
                            NavigationLink(value: record) {
                                RepositoryNewPackageRow(record: record)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(language.text("tab.new"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppUtilityToolbar(
                    language: language,
                    onOpenSettings: onOpenSettings,
                    onOpenLogs: onOpenLogs
                )
            }
            .navigationDestination(for: RepositoryPackageRecord.self) { record in
                RepositoryPackageDetailView(record: record)
            }
            .navigationDestination(isPresented: $showSimulatedPackageDetail) {
                if let record = packages.first {
                    RepositoryPackageDetailView(record: record)
                }
            }
            .refreshable {
                await store.refreshAllAndWait()
                rebuildPackages()
            }
            .onAppear {
                store.refreshAllIfNeeded()
                rebuildPackages()
                openSimulatedPackageDetailIfNeeded()
            }
            .onChange(of: store.packages) { _ in
                rebuildPackages()
                openSimulatedPackageDetailIfNeeded()
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if store.isRefreshing && !store.sources.isEmpty {
            HStack(spacing: 10) {
                ProgressView()
                Text(language.text("repository.refreshing"))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
        } else {
            VStack(spacing: 12) {
                Image(systemName: store.sources.isEmpty ? "shippingbox" : "clock")
                    .font(.system(size: AppTheme.emptyIconSize, weight: .light))
                    .foregroundStyle(AppTheme.accent)
                Text(language.text(
                    store.sources.isEmpty
                        ? "repository.no_sources_title"
                        : "repository.new_empty_title"
                ))
                .font(.headline)
                Text(language.text(
                    store.sources.isEmpty
                        ? "repository.no_sources_message"
                        : "repository.new_empty_message"
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        }
    }

    private func rebuildPackages() {
        packages = PackageRepositoryFeedPolicy.newest(store.packages)
    }

    private func openSimulatedPackageDetailIfNeeded() {
#if targetEnvironment(simulator)
        guard ProcessInfo.processInfo.arguments.contains(
            "--simulate-package-detail"
        ), !packages.isEmpty, simulatedPackageDetailGate.claim() else {
            return
        }
        DispatchQueue.main.async {
            showSimulatedPackageDetail = true
        }
#endif
    }
}

struct RepositorySearchView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var store: PackageRepositoryStore
    @State private var searchText = ""

    let onOpenSettings: () -> Void
    let onOpenLogs: () -> Void

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var results: [RepositoryPackageRecord] {
        guard !query.isEmpty else { return [] }
        return store.packages.filter { record in
            let package = record.package
            return package.name.localizedCaseInsensitiveContains(query)
                || package.author.localizedCaseInsensitiveContains(query)
                || package.summary.localizedCaseInsensitiveContains(query)
                || package.identifier.localizedCaseInsensitiveContains(query)
                || record.sourceName.localizedCaseInsensitiveContains(query)
                || (package.category?.localizedCaseInsensitiveContains(query) ?? false)
                || package.tags.contains {
                    $0.localizedCaseInsensitiveContains(query)
                }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AppSearchField(
                    text: $searchText,
                    prompt: language.text("repository.search_prompt"),
                    clearLabel: language.text("common.clear")
                )
                Divider()
                List {
                    if query.isEmpty {
                        searchPrompt
                            .listRowSeparator(.hidden)
                    } else if results.isEmpty {
                        searchEmpty
                            .listRowSeparator(.hidden)
                    } else {
                        Section(language.text(
                            "repository.search_results",
                            Int64(results.count)
                        )) {
                            ForEach(results) { record in
                                NavigationLink(value: record) {
                                    RepositoryPackageRow(record: record)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    await store.refreshAllAndWait()
                }
            }
            .navigationTitle(language.text("repository.search"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppUtilityToolbar(
                    language: language,
                    onOpenSettings: onOpenSettings,
                    onOpenLogs: onOpenLogs
                )
            }
            .navigationDestination(for: RepositoryPackageRecord.self) { record in
                RepositoryPackageDetailView(record: record)
            }
            .onAppear {
                store.refreshAllIfNeeded()
            }
        }
    }

    private var searchPrompt: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: AppTheme.emptyIconSize, weight: .light))
                .foregroundStyle(AppTheme.accent)
            Text(language.text("repository.search_title"))
                .font(.headline)
            Text(language.text("repository.search_message"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }

    private var searchEmpty: some View {
        VStack(spacing: 12) {
            Image(systemName: "shippingbox")
                .font(.system(size: AppTheme.emptyIconSize, weight: .light))
                .foregroundStyle(.secondary)
            Text(language.text("repository.search_empty"))
                .font(.headline)
            Text(language.text("repository.search_empty_message"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }
}

private struct RepositoryFeaturedCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var imageLoader = RepositoryImageLoader()
    let record: RepositoryPackageRecord
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            artwork

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.28),
                    .init(color: .black.opacity(0.16), location: 0.56),
                    .init(color: .black.opacity(0.78), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(record.package.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)

                Text(record.package.author)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary.opacity(0.84))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .shadow(color: .black.opacity(0.42), radius: 1, y: 1)
        }
        .frame(width: width, height: height, alignment: .bottomLeading)
        .background(Color(uiColor: .secondarySystemFill))
        .clipShape(
            RoundedRectangle(
                cornerRadius: 14,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    Color(uiColor: .separator).opacity(0.24),
                    lineWidth: 0.5
                )
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .task(id: record.package.iconURL) {
            guard let iconURL = record.package.iconURL else { return }
            await imageLoader.load(url: iconURL, maximumPixelSize: 640)
        }
    }

    private var artwork: some View {
        Rectangle()
            .fill(Color(uiColor: .secondarySystemFill))
            .overlay {
                if let image = imageLoader.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if imageLoader.didFail {
                    placeholder
                } else if record.package.iconURL == nil {
                    placeholder
                } else {
                    ProgressView()
                        .tint(.white)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: record.package.kind == .wallpaper
            ? "photo.fill"
            : "shippingbox.fill")
            .font(.system(size: 30, weight: .medium))
            .foregroundStyle(.secondary.opacity(0.82))
    }
}

private struct RepositoryCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.12),
                value: configuration.isPressed
            )
    }
}

private struct RepositoryNewPackageRow: View {
    @Environment(\.appLanguage) private var language
    let record: RepositoryPackageRecord

    var body: some View {
        HStack(spacing: 12) {
            RepositoryPackageIcon(package: record.package, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.package.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(language.text(
                    "repository.home_package_meta",
                    record.package.author,
                    record.sourceName
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let publishedAt = record.package.publishedAt {
                Text(
                    publishedAt,
                    format: .dateTime.day().month(.abbreviated)
                )
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}
