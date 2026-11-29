import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var language
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var appState: AppState
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue
    @AppStorage(FeatureVisibility.cleanerStorageKey) private var cleanerEnabled = true
    @AppStorage(FeatureVisibility.developerModeStorageKey)
    private var developerModeEnabled = false
    @AppStorage(FeatureVisibility.hideFilesTabStorageKey)
    private var hideFilesTab = false
    @State private var activationKey = ""
    @State private var storedAPIKey = HoangXuanTuAccount.loadAPIKey()
    @State private var keyInfo: HoangXuanTuKeyInfo?
    @State private var isCheckingAPIKey = false
    @State private var accountMessage: String?
    @State private var accountSucceeded = false
    @State private var deviceIdentifier = HoangXuanTuAccount.loadDeviceIdentifier()
    @State private var deviceCode = HoangXuanTuAccount.loadDeviceCode()
    @State private var registrationSessionID: String?
    @State private var registrationPollTask: Task<Void, Never>?
    @State private var isCapturingDeviceID = false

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

                Section(language.text("settings.language")) {
                    Picker(language.text("settings.language"), selection: $languageCode) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.displayName).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section {
                    Toggle(isOn: $hideFilesTab) {
                        Label(language.text("settings.hide_files_tab"), systemImage: "folder.badge.minus")
                    }
                    Toggle(isOn: $cleanerEnabled) {
                        Label(language.text("tab.cleaner"), systemImage: "sparkles")
                    }
                    Toggle(isOn: $developerModeEnabled) {
                        Label(
                            language.text("settings.developer_mode"),
                            systemImage: "hammer.fill"
                        )
                    }
                } header: {
                    Text(language.text("dashboard.features"))
                } footer: {
                    Text(language.text("settings.developer_mode_footer"))
                }

                if WallpaperFeatureSupportPolicy.isSupported(
                    major: AppInfo.versionTuple.major
                ) {
                    Section {
                        NavigationLink {
                            WallpaperResetSettingsView()
                        } label: {
                            Label(
                                language.text("wallpaper.reset"),
                                systemImage: "arrow.counterclockwise"
                            )
                        }
                    } header: {
                        Text(language.text("tab.wallpapers"))
                    } footer: {
                        Text(language.text("wallpaper.reset_settings_footer"))
                    }
                }

                Section(language.text("common.device")) {
                    LabeledContent(language.text("dashboard.hardware_model"), value: AppInfo.displayMachineName)
                    LabeledContent(language.text("settings.ios_version"), value: "\(AppInfo.osVersion) (\(AppInfo.osBuild))")
                }

                Section {
                    if isCheckingAPIKey {
                        ProgressView(language.text("settings.api_key_checking"))
                    } else if let storedAPIKey, let keyInfo {
                        LabeledContent(language.text("settings.api_key_value"), value: keyInfo.maskedKey)
                        LabeledContent(
                            language.text("settings.api_key_status"),
                            value: language.text(keyInfo.isActive ? "settings.active" : "settings.inactive")
                        )
                        .foregroundStyle(keyInfo.isActive ? Color.green : Color.red)
                        LabeledContent(language.text("settings.api_key_expiry"), value: keyInfo.expiresAt)
                        Button(language.text("settings.api_key_remove"), role: .destructive) {
                            do {
                                try HoangXuanTuAccount.deleteAPIKey()
                                self.storedAPIKey = nil
                                self.keyInfo = nil
                                NotificationCenter.default.post(name: .hoangXuanTuAccountDidChange, object: nil)
                            } catch {
                                showAccountMessage(error.localizedDescription, success: false)
                            }
                        }
                    } else {
                        SecureField(language.text("settings.api_key_placeholder"), text: $activationKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button {
                            validateAPIKey()
                        } label: {
                            Label(language.text("settings.api_key_validate"), systemImage: "checkmark.shield.fill")
                        }
                        .disabled(activationKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if let accountMessage {
                        Text(accountMessage)
                            .font(.caption)
                            .foregroundStyle(accountSucceeded ? Color.green : Color.red)
                    }
                } header: {
                    Text(language.text("settings.api_key"))
                } footer: {
                    Text(language.text("settings.api_key_footer"))
                }

                Section {
                    if let deviceIdentifier {
                        LabeledContent(language.text("settings.device_registered"), value: maskedDeviceIdentifier(deviceIdentifier))
                    }
                    if let deviceCode {
                        LabeledContent(language.text("home.device_code"), value: deviceCode)
                            .textSelection(.enabled)
                    }
                    Button {
                        startDeviceRegistration()
                    } label: {
                        if isCapturingDeviceID {
                            ProgressView(language.text("settings.device_capturing"))
                        } else {
                            Label(
                                language.text(deviceCode == nil ? "settings.device_get_code" : "settings.device_refresh_code"),
                                systemImage: "number"
                            )
                        }
                    }
                    .disabled(isCapturingDeviceID)
                } header: {
                    Text(language.text("settings.device_code_section"))
                } footer: {
                    Text(language.text("settings.device_code_footer"))
                }

                Section {
                    HStack {
                        Text(language.text("settings.current_version"))
                        Spacer()
                        Text(language.text(appState.isSupported ? "settings.supported" : "settings.unsupported"))
                        .foregroundStyle(appState.isSupported ? Color.green : Color.red)
                    }
                    LabeledContent("iOS 17", value: ExploitSupportPolicy.verifiedIOS17Range)
                    LabeledContent("iOS 18", value: ExploitSupportPolicy.verifiedIOS18Range)
                    LabeledContent("iOS 26", value: ExploitSupportPolicy.verifiedIOS26Range)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("iOS 27.0")
                            .font(.body)
                        ForEach(ExploitSupportPolicy.verifiedIOS27Builds, id: \.build) { version in
                            Text(versionLabel(version))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text(language.text("settings.verified_versions"))
                } footer: {
                    Text(language.text("settings.supported_versions_footer"))
                }

                Section(language.text("settings.social_media")) {
                    creditsRow(
                        name: "GitHub",
                        role: language.text("social.github_role"),
                        url: "https://github.com/YangJiiii/3105"
                    )
                    creditsRow(
                        name: "Cộng Đồng IOSVN",
                        role: language.text("social.iosvn_role"),
                        url: "https://t.me/ioscrackvn"
                    )
                }

                Section(language.text("settings.credits")) {
                    creditsRow(
                        name: "YangJiii",
                        role: language.text("credit.yangjiii"),
                        url: "https://x.com/duongduong0908"
                    )
                    creditsRow(
                        name: "0xjohnnydev",
                        role: language.text("credit.filzaslop"),
                        url: "https://github.com/0xjohnnydev/FilzaSlop"
                    )
                    creditsRow(
                        name: "LeminLimez",
                        role: language.text("credit.pocket_poster"),
                        url: "https://github.com/leminlimez/Pocket-Poster"
                    )
                    creditsRow(
                        name: "CrazyMind90",
                        role: language.text("credit.sandbox_escape"),
                        url: "https://github.com/CrazyMind90"
                    )
                    creditsRow(
                        name: "forcequitOS",
                        role: language.text("credit.forcequit"),
                        url: "https://github.com/forcequitOS"
                    )
                }
            }
            .tint(AppTheme.accent)
            .navigationTitle(language.text("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .preferredColorScheme(.dark)
            .controlSize(.small)
            .onAppear { loadAccountKeyInfo() }
            .onReceive(NotificationCenter.default.publisher(for: .hoangXuanTuAccountDidChange)) { _ in
                loadAccountKeyInfo()
                deviceIdentifier = HoangXuanTuAccount.loadDeviceIdentifier()
                deviceCode = HoangXuanTuAccount.loadDeviceCode()
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active { pollDeviceRegistrationIfNeeded() }
            }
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

    private func loadAccountKeyInfo() {
        storedAPIKey = HoangXuanTuAccount.loadAPIKey()
        guard let storedAPIKey else {
            keyInfo = nil
            return
        }
        isCheckingAPIKey = true
        Task { @MainActor in
            defer { isCheckingAPIKey = false }
            do {
                keyInfo = try await HoangXuanTuAccount.validateAPIKey(storedAPIKey)
            } catch {
                keyInfo = nil
                showAccountMessage(error.localizedDescription, success: false)
            }
        }
    }

    private func validateAPIKey() {
        guard !activationKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isCheckingAPIKey else { return }
        isCheckingAPIKey = true
        Task { @MainActor in
            defer { isCheckingAPIKey = false }
            do {
                keyInfo = try await HoangXuanTuAccount.validateAPIKey(activationKey)
                storedAPIKey = HoangXuanTuAccount.loadAPIKey()
                deviceCode = HoangXuanTuAccount.loadDeviceCode()
                activationKey = ""
                showAccountMessage(language.text("settings.api_key_valid"), success: true)
                NotificationCenter.default.post(name: .hoangXuanTuAccountDidChange, object: nil)
            } catch {
                showAccountMessage(error.localizedDescription, success: false)
            }
        }
    }

    private func showAccountMessage(_ message: String, success: Bool) {
        accountMessage = message
        accountSucceeded = success
    }

    private func maskedDeviceIdentifier(_ value: String) -> String {
        guard value.count > 10 else { return value }
        return "\(value.prefix(6))…\(value.suffix(4))"
    }

    private func startDeviceRegistration() {
        guard !isCapturingDeviceID else { return }
        let sessionID = UUID().uuidString.lowercased()
        do {
            let url = try HoangXuanTuAccount.deviceRegistrationURL(sessionID: sessionID)
            registrationSessionID = sessionID
            isCapturingDeviceID = true
            openURL(url)
            pollDeviceRegistrationIfNeeded()
        } catch {
            showAccountMessage(error.localizedDescription, success: false)
        }
    }

    private func pollDeviceRegistrationIfNeeded() {
        guard let sessionID = registrationSessionID,
              registrationPollTask == nil else { return }
        registrationPollTask = Task { @MainActor in
            defer { registrationPollTask = nil }
            for _ in 0..<180 {
                guard !Task.isCancelled else { return }
                do {
                    if let identifier = try await HoangXuanTuAccount.capturedDeviceIdentifier(sessionID: sessionID) {
                        deviceIdentifier = identifier
                        registrationSessionID = nil
                        isCapturingDeviceID = false
                        if let key = HoangXuanTuAccount.loadAPIKey() {
                            do {
                                keyInfo = try await HoangXuanTuAccount.validateAPIKey(key)
                                deviceCode = HoangXuanTuAccount.loadDeviceCode()
                                showAccountMessage(language.text("settings.device_registered_success"), success: true)
                            } catch {
                                showAccountMessage(error.localizedDescription, success: false)
                            }
                        } else {
                            showAccountMessage(language.text("settings.device_registered_success"), success: true)
                        }
                        NotificationCenter.default.post(name: .hoangXuanTuAccountDidChange, object: nil)
                        return
                    }
                } catch {
                    log("account: waiting for device registration: \(error.localizedDescription)")
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
            registrationSessionID = nil
            isCapturingDeviceID = false
            showAccountMessage(language.text("settings.device_capture_timeout"), success: false)
        }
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
    private func creditsRow(name: String, role: String, url: String) -> some View {
        if let destination = URL(string: url) {
            Link(destination: destination) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(role)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(AppTheme.accent)
                        .frame(width: 28, height: 28)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel(language.text("accessibility.open_profile", name))
        }
    }
}
