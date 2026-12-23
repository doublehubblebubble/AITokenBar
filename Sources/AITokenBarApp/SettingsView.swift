#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import AITokenBarCore

struct SettingsView: View {
    @Bindable var store: UsageStore
    var onChange: () -> Void

    @State private var openAIKey = ""
    @State private var anthropicKey = ""
    @State private var budgetText = ""
    @State private var savedVisible = false
    @State private var manualsExpanded = false
    @State private var advancedExpanded = false

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Menu bar") {
                    Picker("Label", selection: $store.settings.menuBarFormat) {
                        ForEach(MenuBarFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }
                    .onChange(of: store.settings.menuBarFormat) { _, _ in
                        onChange()
                    }
                    Picker("Refresh", selection: $store.settings.refreshIntervalSeconds) {
                        Text("1 min").tag(60)
                        Text("5 min").tag(300)
                        Text("15 min").tag(900)
                        Text("30 min").tag(1800)
                    }
                    TextField("Budget USD", text: $budgetText)
                    Toggle("Notify at budget", isOn: $store.settings.budgetNotificationsEnabled)
                    Toggle("Launch at Login", isOn: $store.settings.launchAtLogin)
                    helper(overflowTip)
                }

                Section("Detected on this Mac") {
                    detectedToggle(
                        ProviderID.claudeCode,
                        title: "Claude Code CLI",
                        badge: store.detection.claude.rawValue,
                        note: "Reads local Claude Code logs. No API key."
                    )
                    detectedToggle(
                        ProviderID.codexCLI,
                        title: "Codex CLI",
                        badge: store.detection.codex.rawValue,
                        note: "Reads local Codex session logs. No API key."
                    )
                    detectedToggle(
                        ProviderID.ollama,
                        title: "Ollama (local)",
                        badge: store.detection.ollama.rawValue,
                        note: "Off by default. Local models only."
                    )
                    if store.settings.isEnabled(ProviderID.ollama) {
                        TextField("Ollama URL", text: $store.settings.ollamaBaseURL)
                    }
                }

                Section {
                    DisclosureGroup("Manual Web Subscriptions", isExpanded: $manualsExpanded) {
                        helper("Only for web-only plans without a local CLI. Turn on a preset, or add any other AI.")
                        ForEach($store.settings.manuals) { $manual in
                            manualRow($manual)
                        }
                        Button("+ Add AI") {
                            store.settings.addManualSubscription()
                            manualsExpanded = true
                        }
                    }
                }

                Section {
                    DisclosureGroup("Advanced: Read-only API Keys", isExpanded: $advancedExpanded) {
                        helper("Optional — only for pay-as-you-go org API billing. Personal subscriptions do not need API keys. Stored only in macOS Keychain.")
                        providerToggle(ProviderID.openAIOrg, title: "OpenAI Org", note: "Read-only org usage. Personal plans do not need this.")
                        SecureField("Admin Key", text: $openAIKey)
                        Button("Save OpenAI key") { saveKey(openAIKey, account: ProviderID.openAIOrg) }

                        providerToggle(ProviderID.anthropicOrg, title: "Anthropic Org", note: "Read-only org usage. Personal plans do not need this.")
                        SecureField("Admin Key", text: $anthropicKey)
                        Button("Save Anthropic key") { saveKey(anthropicKey, account: ProviderID.anthropicOrg) }

                        providerToggle(ProviderID.prepaid, title: "Prepaid ledger", note: "Optional manual remaining balance.")
                        if store.settings.isEnabled(ProviderID.prepaid) {
                            TextField("Label", text: $store.settings.prepaid.label)
                            TextField("Balance", value: $store.settings.prepaid.balance, format: .number)
                            TextField("Currency", text: $store.settings.prepaid.currency)
                            TextField("Link", text: $store.settings.prepaid.link)
                        }
                    }
                }

                Section("Backup") {
                    HStack {
                        Button("Export JSON") { exportSettings() }
                        Button("Import JSON") { importSettings() }
                    }
                    helper("Export includes toggles and display options only.")
                }
            }
            .formStyle(.grouped)
            .layoutPriority(1)

            Divider()
            HStack {
                Button("Re-detect") {
                    store.redetect()
                }
                .disabled(store.isDetecting)
                Spacer()
                if savedVisible {
                    Text("Saved")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Save") {
                    applyBudget()
                    onChange()
                    savedVisible = true
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
            .background(.bar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if let budget = store.settings.monthlyBudgetUSD {
                budgetText = String(format: "%.2f", budget)
            }
            store.redetect()
        }
        .onDisappear {
            applyBudget()
            onChange()
        }
    }

    private var overflowTip: String {
        if NSAppDelegate.shared?.isLikelyOverflowed == true {
            return "On macOS 27, if AITokenBar is hidden behind «, click « and Command-drag it right. Also confirm System Settings → Menu Bar → Allow in the Menu Bar is on."
        }
        return "Notched displays: keep the label compact. If the item sits behind «, Command-drag it right."
    }

    @ViewBuilder
    private func manualRow(_ manual: Binding<ManualAccount>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if manual.wrappedValue.isPreset {
                    Toggle(manual.wrappedValue.name, isOn: manual.enabled)
                } else {
                    Toggle("", isOn: manual.enabled)
                        .labelsHidden()
                    TextField("Kimi, DeepSeek", text: manual.name)
                    Button("Remove") {
                        store.settings.removeManualSubscription(id: manual.wrappedValue.id)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }
            }
            if manual.wrappedValue.enabled {
                Slider(value: manual.percent, in: 0...100, step: 1)
                Text(UsageFormat.percent(manual.wrappedValue.percent))
                    .font(.caption)
                DatePicker(
                    "Resets",
                    selection: Binding(
                        get: { manual.wrappedValue.resetAt ?? Date() },
                        set: { manual.wrappedValue.resetAt = $0 }
                    ),
                    displayedComponents: [.date, .hourAndMinute]
                )
                TextField("Dashboard URL", text: manual.dashboardURL)
            }
        }
    }

    private func helper(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func detectedToggle(_ id: String, title: String, badge: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Toggle(title, isOn: binding(for: id))
                Spacer(minLength: 8)
                Text(store.isDetecting ? "…" : badge)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            helper(note)
        }
    }

    private func providerToggle(_ id: String, title: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: binding(for: id))
            helper(note)
        }
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { store.settings.isEnabled(id) },
            set: { enabled in
                if let index = store.settings.providers.firstIndex(where: { $0.id == id }) {
                    store.settings.providers[index].enabled = enabled
                } else {
                    store.settings.providers.append(ProviderToggle(id: id, enabled: enabled))
                }
            }
        )
    }

    private func saveKey(_ value: String, account: String) {
        store.credentialStore().setSecret(value, for: account)
        onChange()
        store.refresh()
    }

    private func applyBudget() {
        let trimmed = budgetText.trimmingCharacters(in: .whitespacesAndNewlines)
        store.settings.monthlyBudgetUSD = trimmed.isEmpty ? nil : Double(trimmed)
    }

    private func exportSettings() {
        applyBudget()
        guard let data = try? SettingsIO.exportData(store.settings) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "aitokenbar-settings.json"
        if panel.runModal() == .OK, let url = panel.url {
            try? data.write(to: url)
        }
    }

    private func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url),
           var imported = try? SettingsIO.importSettings(data) {
            imported.normalizeProviders()
            store.settings = imported
            onChange()
        }
    }
}
#endif
