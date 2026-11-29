import SwiftUI
import UIKit

struct RepositoryHomeView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var store: PackageRepositoryStore
    @ObservedObject private var appLog = AppLog.shared
    @State private var copiedDeviceInfo = false
    @State private var installedBundleIDs: Set<String> = []
    @State private var checkingGameBundles = false
    @State private var gameLaunchError: String?
    @AppStorage("selectedGameBundleID") private var selectedGameBundleID = "com.garena.ffvn"

    private let gameChoices = [
        ("Free Fire VN", "com.garena.ffvn"),
        ("Free Fire MAX", "com.dts.freefiremax"),
        ("Free Fire TH", "com.dts.freefireth")
    ]

    let onOpenSettings: () -> Void
    let onOpenLogs: () -> Void

    var body: some View {
        NavigationStack {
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
            .alert(
                language.text("repository.game_launch_failed_title"),
                isPresented: Binding(
                    get: { gameLaunchError != nil },
                    set: { if !$0 { gameLaunchError = nil } }
                )
            ) {
                Button(language.text("common.ok"), role: .cancel) {
                    gameLaunchError = nil
                }
            } message: {
                Text(language.text("repository.game_launch_failed", gameLaunchError ?? ""))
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
                ForEach(gameChoices.indices, id: \.self) { index in
                    let game = gameChoices[index]
                    Button {
                        selectedGameBundleID = game.1
                        if !openApplicationForBundleID(game.1) {
                            gameLaunchError = game.0
                            refreshGameBundles()
                        }
                    } label: {
                        HStack(spacing: 16) {
                            gameIcon(for: game.1)
                                .frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Circle()
                                        .fill(installedBundleIDs.contains(game.1) ? Color.green : Color.orange)
                                        .frame(width: 13, height: 13)
                                        .overlay(Circle().stroke(Color.black, lineWidth: 2))
                                        .offset(x: 3, y: -3)
                                }

                            VStack(alignment: .leading, spacing: 6) {
                                Text(game.0)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                Text(language.text(
                                    checkingGameBundles
                                        ? "settings.game_checking"
                                        : (installedBundleIDs.contains(game.1)
                                            ? "settings.game_ready"
                                            : "settings.game_unverified")
                                ))
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(installedBundleIDs.contains(game.1) ? Color.green : .orange)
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
                                    selectedGameBundleID == game.1 ? Color.red.opacity(0.45) : Color.clear,
                                    lineWidth: 1
                                )
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedGameBundleID == game.1 ? .isSelected : [])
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
        let bundleIDsToCheck = gameChoices.map(\.1)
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
