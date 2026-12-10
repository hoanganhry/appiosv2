import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var appState: AppState
    @AppStorage(FeatureVisibility.developerModeStorageKey)
    private var developerModeEnabled = false
    @AppStorage(FeatureVisibility.hideFilesTabStorageKey)
    private var hideFilesTab = false
    @AppStorage(AppAppearance.storageKey)
    private var appearance = AppAppearance.system.rawValue
    @State private var showSandboxConsole = false

    var showsDoneButton = true

    init(showsDoneButton: Bool = true) {
        self.showsDoneButton = showsDoneButton
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        AppLogo()

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Hoàng Xuân Tú").font(.headline)
                            Text(language.text("common.version", appVersion))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Picker("Giao diện", selection: $appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.displayName).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle(isOn: $hideFilesTab) {
                        Label(language.text("settings.hide_files_tab"), systemImage: "folder.badge.minus")
                    }
                    Toggle(isOn: $developerModeEnabled) {
                        Label(
                            language.text("settings.developer_mode"),
                            systemImage: "hammer.fill"
                        )
                    }
                } header: {
                    Text(language.text("dashboard.features"))
                }

                Section(language.text("common.device") + " · " + language.text("settings.verified_versions")) {
                    LabeledContent(language.text("dashboard.hardware_model"), value: AppInfo.displayMachineName)
                    LabeledContent(language.text("settings.ios_version"), value: "\(AppInfo.osVersion) (\(AppInfo.osBuild))")
                    HStack {
                        Text(language.text("settings.current_version"))
                        Spacer()
                        Text(language.text(appState.isSupported ? "settings.supported" : "settings.unsupported"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appState.isSupported ? Color.green : Color.red)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((appState.isSupported ? Color.green : Color.red).opacity(0.12), in: Capsule())
                    }
                    LabeledContent("iOS 17", value: ExploitSupportPolicy.verifiedIOS17Range)
                    LabeledContent("iOS 18", value: ExploitSupportPolicy.verifiedIOS18Range)
                    LabeledContent("iOS 26", value: ExploitSupportPolicy.verifiedIOS26Range)
                    LabeledContent("iOS 27", value: ExploitSupportPolicy.verifiedIOS27Range)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(language.text("settings.verified_kernel_builds"))
                            .font(.body)
                        ForEach(ExploitSupportPolicy.verifiedIOS27Builds, id: \.build) { version in
                            Text(versionLabel(version))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    Button {
                        showSandboxConsole = true
                    } label: {
                        Label(language.text("sandbox.title"), systemImage: "shield.lefthalf.filled")
                    }
                } header: {
                    Text(language.text("settings.advanced"))
                }

                Section(language.text("settings.contact")) {
                    contactRow(name: "Zalo", detail: "0927921520", icon: "message.fill", url: "https://zalo.me/0927921520")
                    contactRow(name: language.text("settings.group_betu"), detail: "Telegram", icon: "paperplane.fill", url: "https://t.me/pinyicheat")
                    contactRow(name: language.text("settings.admin"), detail: "@hoangxuantu1907", icon: "person.crop.circle.fill", url: "https://t.me/hoangxuantu1907")
                }
            }
            .tint(AppTheme.accent)
            .navigationTitle(language.text("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .preferredColorScheme(AppAppearance(rawValue: appearance)?.colorScheme)
            .background(AppTheme.pageBackground.ignoresSafeArea())
            .controlSize(.small)
            .sheet(isPresented: $showSandboxConsole) { SandboxConsoleView() }
            .toolbar {
                if showsDoneButton {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(language.text("common.done")) { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
            }
        }
    }


    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "AppReleaseDisplayVersion") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "1.0"
    }

    private func versionLabel(
        _ version: (beta: Int, publicBeta: Int?, build: String)
    ) -> String {
        if let publicBeta = version.publicBeta {
            return language.text(
                "settings.developer_public_beta_build",
                Int64(version.beta),
                Int64(publicBeta),
                version.build
            )
        }
        return language.text(
            "settings.developer_beta_build",
            Int64(version.beta),
            version.build
        )
    }

    @ViewBuilder
    private func contactRow(name: String, detail: String, icon: String, url: String) -> some View {
        if let destination = URL(string: url) {
            Link(destination: destination) {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .foregroundStyle(AppTheme.accent)
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel("\(name), \(detail)")
        }
    }
}
