import SwiftUI
import UIKit

struct RepositoryHomeView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var store: PackageRepositoryStore
    @ObservedObject private var appLog = AppLog.shared
    @State private var copiedDeviceInfo = false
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
    let onOpenPatches: () -> Void

    var body: some View {
        NavigationStack(path: $gameNavigationPath) {
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 22) {
                    profileHeader
                    deviceCard
                    gameSelection
                    recentActivity
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 28)
            }
            .background(Color.black.ignoresSafeArea())
            .refreshable {
                refreshGameBundles()
                await store.refreshAllAndWait()
            }
            .toolbar(.hidden, for: .navigationBar)
            .preferredColorScheme(.dark)
            .navigationDestination(for: RepositoryGameChoice.self) { game in
                RepositoryGameActionsView(
                    game: game,
                    isInstalled: installedBundleIDs.contains(game.bundleID),
                    onOpenPatches: onOpenPatches
                )
            }
            .onAppear {
                store.refreshAllIfNeeded()
                refreshGameBundles()
            }
        }
    }

    private var gameSelection: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(language.text("repository.choose_game").uppercased())
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .tracking(3)
                .foregroundStyle(.white.opacity(0.62))

            VStack(spacing: 12) {
                ForEach(gameChoices) { game in
                    Button {
                        selectedGameBundleID = game.bundleID
                        gameNavigationPath.append(game)
                    } label: {
                        HStack(spacing: 16) {
                            gameIcon(for: game.bundleID)
                                .frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Circle()
                                        .fill(installedBundleIDs.contains(game.bundleID) ? Color.green : Color.orange)
                                        .frame(width: 13, height: 13)
                                        .overlay(Circle().stroke(Color.black, lineWidth: 2))
                                        .offset(x: 3, y: -3)
                                }

                            VStack(alignment: .leading, spacing: 6) {
                                Text(game.name)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                Text(language.text(
                                    checkingGameBundles
                                        ? "settings.game_checking"
                                        : (installedBundleIDs.contains(game.bundleID)
                                            ? "settings.game_ready"
                                            : "settings.game_unverified")
                                ))
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(installedBundleIDs.contains(game.bundleID) ? Color.green : .orange)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.12), in: Circle())
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(white: 0.085), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 21, style: .continuous)
                                .stroke(
                                    selectedGameBundleID == game.bundleID ? Color.red.opacity(0.45) : Color.clear,
                                    lineWidth: 1
                                )
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedGameBundleID == game.bundleID ? .isSelected : [])
                }
            }

            Text(language.text("repository.games_refresh_hint"))
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    @ViewBuilder
    private func gameIcon(for bundleID: String) -> some View {
        let assetName = bundleID == "com.dts.freefiremax" ? "FreeFireMaxIcon" : "FreeFireClassicIcon"
        if let image = UIImage(named: assetName) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.1))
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
        HStack(spacing: 12) {
            AppLogo(size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text("3105")
                    .font(.system(size: 25, weight: .bold))
                    .foregroundStyle(.white)
                Text(language.text("home.subtitle"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer()
            Button {
                refreshGameBundles()
                Task {
                    await store.refreshAllAndWait()
                }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.red.opacity(0.38), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("home.refresh"))
        }
        .padding(.vertical, 2)
    }

    private var deviceCard: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(Color.red.opacity(0.16))
                Image(systemName: "iphone.gen3")
                    .font(.system(size: 27, weight: .semibold))
                    .foregroundStyle(Color(red: 1, green: 0.22, blue: 0.32))
            }
            .frame(width: 62, height: 62)

            VStack(alignment: .leading, spacing: 5) {
                Text(language.text("home.device"))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                Text("\(AppInfo.displayMachineName) · iOS \(AppInfo.osVersion)")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 2)
            Button {
                UIPasteboard.general.string = "\(AppInfo.displayMachineName) · iOS \(AppInfo.osVersion) (\(AppInfo.osBuild))"
                copiedDeviceInfo = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedDeviceInfo = false }
            } label: {
                Image(systemName: copiedDeviceInfo ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color.red)
                    .frame(width: 54, height: 54)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 17))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("accessibility.copy"))
        }
        .padding(16)
        .background(Color(white: 0.095), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 25, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(language.text("logs.title").uppercased())
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .tracking(3)
                    .foregroundStyle(.white.opacity(0.62))
                Spacer()
                Button(language.text("home.view_all")) { onOpenLogs() }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .overlay(Capsule().stroke(Color.red.opacity(0.45), lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 9) {
                if appLog.entries.isEmpty {
                    Text(language.text("logs.empty_title"))
                        .foregroundStyle(.white.opacity(0.55))
                        .font(.system(size: 15, design: .monospaced))
                } else {
                    ForEach(Array(appLog.entries.suffix(4).reversed().enumerated()), id: \.offset) { _, entry in
                        Text(entry)
                            .font(.system(size: 14, weight: .medium, design: .monospaced))
                            .foregroundStyle(entry.localizedCaseInsensitiveContains("error") ? .red : .green)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(white: 0.055), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .padding(16)
        .background(Color(white: 0.075), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 25, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

}

private struct RepositoryGameChoice: Hashable, Identifiable {
    let name: String
    let bundleID: String

    var id: String { bundleID }
}

private struct RepositoryGameActionsView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var patchStore: PatchProjectStore

    let game: RepositoryGameChoice
    let isInstalled: Bool
    let onOpenPatches: () -> Void

    @State private var patchToInject: PatchLibraryItem?
    @State private var showsInjectConfirmation = false
    @State private var showsCleanupConfirmation = false
    @State private var operationInProgress = false
    @State private var operationMessage: String?
    @State private var operationSucceeded = true

    private var compatiblePatches: [PatchLibraryItem] {
        patchStore.items.filter { item in
            guard let project = item.project else { return false }
            return project.rules.contains { $0.bundleID == game.bundleID }
                || project.directories.contains { $0.bundleID == game.bundleID }
        }
    }

    private var cleanablePatches: [PatchLibraryItem] {
        compatiblePatches.filter { item in
            guard let receipt = DevicePatchService.latestReceipt(projectID: item.id),
                  let bundleIDs = try? PatchTransaction.requiredBundleIdentifiers(for: receipt) else {
                return false
            }
            return Set(bundleIDs) == Set([game.bundleID])
        }
    }

    private var activePatchesForGame: [PatchLibraryItem] {
        compatiblePatches.filter { item in
            guard let receipt = DevicePatchService.latestReceipt(projectID: item.id),
                  let bundleIDs = try? PatchTransaction.requiredBundleIdentifiers(for: receipt) else {
                return false
            }
            return bundleIDs.contains(game.bundleID)
        }
    }

    private var multiTargetPatchesForGame: [PatchLibraryItem] {
        let cleanableIDs = Set(cleanablePatches.map(\.id))
        return activePatchesForGame.filter { !cleanableIDs.contains($0.id) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                identityCard

                Button {
                    if !openApplicationForBundleID(game.bundleID) {
                        operationSucceeded = false
                        operationMessage = language.text("repository.game_launch_failed", game.name)
                    }
                } label: {
                    Label(language.text("repository.game_open"), systemImage: "play.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(13)
                        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .disabled(!isInstalled)

                Text(language.text("repository.game_inject_section").uppercased())
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.62))

                if patchStore.isBusy && compatiblePatches.isEmpty {
                    ProgressView()
                        .tint(.white)
                        .frame(maxWidth: .infinity)
                        .padding(22)
                } else if compatiblePatches.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(language.text("repository.game_no_patches"))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.58))
                        Button(action: onOpenPatches) {
                            Label(language.text("repository.game_open_patches"), systemImage: "shippingbox")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                } else {
                    ForEach(compatiblePatches) { item in
                        patchActionCard(item)
                    }
                }

                Button {
                    showsCleanupConfirmation = true
                } label: {
                    if operationInProgress {
                        ProgressView().tint(.white)
                            .frame(maxWidth: .infinity)
                    } else {
                        Label(language.text("repository.game_clean_files"), systemImage: "trash")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .padding(15)
                .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 15))
                .disabled(cleanablePatches.isEmpty || operationInProgress || !isInstalled)

                if !multiTargetPatchesForGame.isEmpty {
                    Text(language.text("repository.game_multitarget_cleanup"))
                        .font(.caption)
                        .foregroundStyle(.orange.opacity(0.8))
                } else if cleanablePatches.isEmpty && activePatchesForGame.isEmpty {
                    Text(language.text("repository.game_no_files_to_clean"))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(18)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle(game.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            language.text("patch.apply_confirm_title"),
            isPresented: $showsInjectConfirmation,
            titleVisibility: .visible
        ) {
            Button(language.text("repository.game_inject"), role: .destructive) {
                if let patchToInject { inject(patchToInject) }
            }
            Button(language.text("common.cancel"), role: .cancel) { patchToInject = nil }
        } message: {
            Text(language.text("patch.apply_confirm_message"))
        }
        .confirmationDialog(
            language.text("patch.restore_confirm_title"),
            isPresented: $showsCleanupConfirmation,
            titleVisibility: .visible
        ) {
            Button(language.text("repository.game_clean_files"), role: .destructive, action: cleanFiles)
            Button(language.text("common.cancel"), role: .cancel) { }
        } message: {
            Text(language.text("patch.restore_confirm_message"))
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
    }

    private var identityCard: some View {
        HStack(spacing: 13) {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.red)
                .frame(width: 48, height: 48)
                .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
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
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
    }

    private func patchActionCard(_ item: PatchLibraryItem) -> some View {
        let receipt = DevicePatchService.latestReceipt(projectID: item.id)
        let isActive = receipt.flatMap {
            try? PatchTransaction.requiredBundleIdentifiers(for: $0)
        }?.contains(game.bundleID) == true
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(item.project?.name ?? language.text("patch.locked_project"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(language.text(isActive ? "repository.game_patch_active" : "repository.game_patch_ready"))
                    .font(.caption)
                    .foregroundStyle(isActive ? Color.green : Color.white.opacity(0.55))
            }
            Spacer(minLength: 8)
            Button {
                patchToInject = item
                showsInjectConfirmation = true
            } label: {
                if operationInProgress {
                    ProgressView().tint(.black)
                } else {
                    Text(language.text("repository.game_inject"))
                        .font(.caption.weight(.bold))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.black)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.white, in: Capsule())
            .disabled(isActive || operationInProgress || !isInstalled)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 16))
    }

    private func inject(_ item: PatchLibraryItem) {
        guard let baseProject = item.project,
              baseProject.allBundleIdentifiers.contains(game.bundleID),
              !operationInProgress else { return }
        operationInProgress = true
        let targetBundleID = game.bundleID

        Task.detached(priority: .userInitiated) {
            do {
                let sourceProject = item.summary.schemaVersion >= 2 && item.canInspectContents
                    ? try PatchProjectLibrary.synchronizeWorkspace(item: item)
                    : baseProject
                let gameProject = PatchProject(
                    id: sourceProject.id,
                    name: sourceProject.name,
                    author: sourceProject.author,
                    isPrivate: sourceProject.isPrivate,
                    createdAt: sourceProject.createdAt,
                    updatedAt: sourceProject.updatedAt,
                    bundleIdentifiers: [targetBundleID],
                    directories: sourceProject.directories.filter { $0.bundleID == targetBundleID },
                    rules: sourceProject.rules.filter { $0.bundleID == targetBundleID }
                )
                _ = try DevicePatchService.apply(project: gameProject)
                await MainActor.run {
                    patchStore.reload()
                    operationInProgress = false
                    operationSucceeded = true
                    operationMessage = language.text("patch.applied_message")
                    patchToInject = nil
                }
            } catch {
                await MainActor.run {
                    operationInProgress = false
                    operationSucceeded = false
                    operationMessage = localizedError(error, item: item)
                    patchToInject = nil
                }
            }
        }
    }

    private func cleanFiles() {
        let itemsToClean = cleanablePatches
        let patches = itemsToClean.compactMap { item -> PatchTransactionReceipt? in
            DevicePatchService.latestReceipt(projectID: item.id)
        }
        guard !patches.isEmpty, !operationInProgress else { return }
        let containsPrivatePatch = itemsToClean.contains {
            $0.project?.isPrivate == true && !$0.isAuthorCopy
        }
        operationInProgress = true

        Task.detached(priority: .userInitiated) {
            do {
                for receipt in patches {
                    try DevicePatchService.restore(receipt: receipt)
                }
                await MainActor.run {
                    patchStore.reload()
                    operationInProgress = false
                    operationSucceeded = true
                    operationMessage = language.text("patch.restored_message")
                }
            } catch {
                await MainActor.run {
                    operationInProgress = false
                    operationSucceeded = false
                    operationMessage = containsPrivatePatch
                        ? language.text("patch.error.private_operation")
                        : localizedError(error)
                }
            }
        }
    }

    private func localizedError(_ error: Error, item: PatchLibraryItem? = nil) -> String {
        guard let patchError = error as? PatchPackageError else {
            return error.localizedDescription
        }
        if item?.project?.isPrivate == true, item?.isAuthorCopy == false {
            return language.text("patch.error.private_operation")
        }
        if let argument = patchError.localizationArgument {
            return language.text(patchError.localizationKey, argument)
        }
        return language.text(patchError.localizationKey)
    }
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
                    .foregroundStyle(.white)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)

                Text(record.package.author)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.84))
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
            .foregroundStyle(.white.opacity(0.82))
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
