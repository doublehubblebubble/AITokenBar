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
    @State private var runpodKey = ""
    @State private var budgetText = ""

    var body: some View {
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
                if NSAppDelegate.shared?.isLikelyOverflowed == true {
                    Text("On macOS 27, if AITokenBar is hidden behind «, click « and Command-drag it right. Also confirm System Settings → Menu Bar → Allow in the Menu Bar is on.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Notched displays: keep the label compact. If the item sits behind «, Command-drag it right.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Picker("Refresh", selection: $store.settings.refreshIntervalSeconds) {
                    Text("1 min").tag(60)
                    Text("5 min").tag(300)
                    Text("15 min").tag(900)
                    Text("30 min").tag(1800)
                }
                Toggle("Launch at Login", isOn: $store.settings.launchAtLogin)
            }

            Section("Budget") {
                TextField("Monthly budget USD (optional)", text: $budgetText)
                Toggle("Notify when budget is reached", isOn: $store.settings.budgetNotificationsEnabled)
            }

            Section("Tier 1 · Local auto-detect") {
                providerToggle(ProviderID.claudeCode, title: "Claude Code CLI", note: "Reads ~/.claude/projects JSONL logs on this Mac.")
                providerToggle(ProviderID.codexCLI, title: "Codex CLI", note: "Reads Codex session logs and rate-limit windows.")
                providerToggle(ProviderID.ollama, title: "Ollama", note: "Checks the local Ollama HTTP API.")
                TextField("Ollama URL", text: $store.settings.ollamaBaseURL)
            }

            Section("Tier 2 · Read-only API keys") {
                Text("Keys stay in the macOS Keychain and are never written to settings JSON.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                providerToggle(ProviderID.openAIOrg, title: "OpenAI Org", note: OpenAIOrgProvider.adminKeyNote)
                SecureField("OpenAI Organization Admin Key", text: $openAIKey)
                Button("Save OpenAI key") { saveKey(openAIKey, account: ProviderID.openAIOrg) }

                providerToggle(ProviderID.anthropicOrg, title: "Anthropic Org", note: AnthropicOrgProvider.adminKeyNote)
                SecureField("Anthropic Organization Admin Key", text: $anthropicKey)
                Button("Save Anthropic key") { saveKey(anthropicKey, account: ProviderID.anthropicOrg) }

                providerToggle(ProviderID.runpod, title: "RunPod billing", note: "Read-only balance and hourly burn. No create/destroy calls.")
                SecureField("RunPod read-only API key", text: $runpodKey)
                Button("Save RunPod key") { saveKey(runpodKey, account: ProviderID.runpod) }

                providerToggle(ProviderID.prepaid, title: "Prepaid ledger", note: "Manual remaining balance.")
                TextField("Label", text: $store.settings.prepaid.label)
                TextField("Balance", value: $store.settings.prepaid.balance, format: .number)
                TextField("Currency", text: $store.settings.prepaid.currency)
                TextField("Link", text: $store.settings.prepaid.link)
            }

            Section("Tier 3 · Manual snapshot") {
                ForEach($store.settings.manuals) { $manual in
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(manual.name, isOn: $manual.enabled)
                        if manual.enabled {
                            Slider(value: $manual.percent, in: 0...100, step: 1)
                            Text(UsageFormat.percent(manual.percent))
                                .font(.caption)
                            DatePicker(
                                "Resets",
                                selection: Binding(
                                    get: { manual.resetAt ?? Date() },
                                    set: { manual.resetAt = $0 }
                                ),
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            Text(manual.dashboardURL)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Settings file") {
                HStack {
                    Button("Export JSON") { exportSettings() }
                    Button("Import JSON") { importSettings() }
                }
                Text("Export includes toggles and display options only.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("Save") {
                applyBudget()
                onChange()
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(16)
        .frame(width: 420, height: 520)
        .onAppear {
            if let budget = store.settings.monthlyBudgetUSD {
                budgetText = String(format: "%.2f", budget)
            }
        }
        .onDisappear {
            applyBudget()
            onChange()
        }
    }

    private func providerToggle(_ id: String, title: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: binding(for: id))
            Text(note)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { store.settings.isEnabled(id) },
            set: { enabled in
                if let index = store.settings.providers.firstIndex(where: { $0.id == id }) {
                    store.settings.providers[index].enabled = enabled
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
           let imported = try? SettingsIO.importSettings(data) {
            store.settings = imported
            onChange()
        }
    }
}
#endif
