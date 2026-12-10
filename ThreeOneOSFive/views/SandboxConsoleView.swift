//
//  SandboxConsoleView.swift
//  3105
//
//  Diagnostics for both escape routes. Shows which route is live, lets the user
//  point the App Group identifier at the one their provisioning profile carries,
//  and probes every container root the merged engine documents.
//

import SwiftUI

struct SandboxConsoleView: View {
    @Environment(\.appLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    @State private var probes: [EscapeProbe] = []
    @State private var isProbing = false
    @State private var groupIdentifier = ExtensionEscape.shared.groupIdentifier
    @State private var flagsMode = ExtensionEscape.shared.flagsMode
    @State private var route = SandboxAccess.route
    @State private var activeCount = ExtensionEscape.shared.activeCount
    @State private var lastMessage: String?

    var body: some View {
        NavigationStack {
            List {
                routeSection
                configurationSection
                probeSection
                actionsSection
                footerSection
            }
            .navigationTitle(language.text("sandbox.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(language.text("common.done")) { dismiss() }
                }
            }
            .onAppear { refreshState() }
        }
    }

    // MARK: Sections

    private var routeSection: some View {
        Section {
            LabeledContent(language.text("sandbox.route"), value: language.text(route.titleKey))
            LabeledContent(
                language.text("sandbox.active_extensions"),
                value: "\(activeCount)"
            )
            LabeledContent(
                language.text("sandbox.group_state"),
                value: ExtensionEscape.shared.hasAccessGroup
                    ? language.text("sandbox.group_state.ok")
                    : language.text("sandbox.group_state.missing")
            )
        } header: {
            Text(language.text("sandbox.route_header"))
        } footer: {
            Text(language.text("sandbox.route_footer"))
        }
    }

    private var configurationSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(language.text("sandbox.group"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(
                    ExtensionEscape.defaultGroupIdentifier,
                    text: $groupIdentifier
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.callout.monospaced())
                .onSubmit { persistGroup() }
            }

            Picker(language.text("sandbox.flags"), selection: $flagsMode) {
                ForEach(EscapeFlagsMode.allCases) { mode in
                    Text(language.text(mode.titleKey)).tag(mode)
                }
            }
            .onChange(of: flagsMode) { newValue in
                ExtensionEscape.shared.flagsMode = newValue
            }

            Text(language.text(flagsMode.detailKey))
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text(language.text("sandbox.configuration"))
        } footer: {
            Text(language.text("sandbox.group_footer"))
        }
    }

    private var probeSection: some View {
        Section {
            ForEach(probes) { probe in
                probeRow(probe)
            }

            Button {
                runProbes(onlyMissing: false)
            } label: {
                HStack {
                    if isProbing { ProgressView().padding(.trailing, 4) }
                    Text(isProbing
                         ? language.text("sandbox.presets.running")
                         : language.text("sandbox.presets.run"))
                }
            }
            .disabled(isProbing)

            if let lastMessage {
                Text(lastMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(language.text("sandbox.presets"))
        } footer: {
            Text(language.text("sandbox.presets_footer"))
        }
    }

    private var actionsSection: some View {
        Section {
            Button(role: .destructive) {
                SandboxAccess.releaseAll()
                lastMessage = language.text("sandbox.released")
                refreshState()
            } label: {
                Text(language.text("sandbox.release_all"))
            }
        }
    }

    private var footerSection: some View {
        Section {
            Text(language.text("sandbox.support_summary"))
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text(language.text("sandbox.support"))
        }
    }

    // MARK: Rows

    private func probeRow(_ probe: EscapeProbe) -> some View {
        HStack(spacing: 12) {
            Image(systemName: probe.preset.symbol)
                .foregroundStyle(probe.ok ? AppTheme.accent : Color.secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(language.text(probe.preset.titleKey))
                    .font(.callout)
                Text(probe.preset.path)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)

                if let errorKey = probe.errorKey {
                    Text(language.text(errorKey))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Image(systemName: probe.ok ? "checkmark.circle.fill" : "xmark.circle")
                    .foregroundStyle(probe.ok ? Color.green : Color.orange)
                if let childCount = probe.childCount {
                    Text(language.text("sandbox.child_count", Int64(childCount)))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                Text(String(format: "%.0f ms", probe.elapsed * 1000))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: Actions

    private func persistGroup() {
        ExtensionEscape.shared.groupIdentifier = groupIdentifier
        groupIdentifier = ExtensionEscape.shared.groupIdentifier
        refreshState()
    }

    private func refreshState() {
        route = SandboxAccess.route
        activeCount = ExtensionEscape.shared.activeCount
        groupIdentifier = ExtensionEscape.shared.groupIdentifier
        flagsMode = ExtensionEscape.shared.flagsMode
    }

    private func runProbes(onlyMissing: Bool) {
        persistGroup()
        // An explicit probe is the user's request to retry the route, so drop any
        // cooldown left over from an earlier batch failure.
        SandboxAccess.resetExtensionCooldown()
        isProbing = true
        lastMessage = nil
        let mode = flagsMode

        DispatchQueue.global(qos: .userInitiated).async {
            let results = ExtensionEscape.shared.probeAll(mode: mode)
            DispatchQueue.main.async {
                probes = results
                isProbing = false
                route = SandboxAccess.route
                activeCount = ExtensionEscape.shared.activeCount

                let pass = results.filter(\.ok).count
                lastMessage = language.text(
                    "sandbox.presets.result",
                    Int64(pass),
                    Int64(results.count)
                )
            }
        }
    }
}
