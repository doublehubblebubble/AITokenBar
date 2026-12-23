#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import AITokenBarCore

struct SettingsView: View {
    @Bindable var store: UsageStore
    var onChange: () -> Void

    @State private var budgetText = ""
    @State private var savedVisible = false
    @State private var showAddVendor = false
    @State private var editingVendor: ConnectedVendor?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("+ Add AI Vendor") {
                    editingVendor = nil
                    showAddVendor = true
                }
                .buttonStyle(.borderedProminent)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)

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
                    TextField("Budget USD", text: $budgetText, prompt: Text("Optional"))
                        .textFieldStyle(.roundedBorder)
                    Toggle("Notify at budget", isOn: $store.settings.budgetNotificationsEnabled)
                    Toggle("Launch at Login", isOn: $store.settings.launchAtLogin)
                    helper(overflowTip)
                }

                Section("Detected on this Mac") {
                    if store.detection.claude != .notInstalled {
                        detectedToggle(
                            ProviderID.claudeCode,
                            title: "Claude Code CLI",
                            badge: store.detection.claude.rawValue,
                            note: "Reads local Claude Code logs. No API key."
                        )
                    }
                    if store.detection.codex != .notInstalled {
                        detectedToggle(
                            ProviderID.codexCLI,
                            title: "Codex CLI",
                            badge: store.detection.codex.rawValue,
                            note: "Reads local Codex session logs. No API key."
                        )
                    }
                    if store.detection.antigravity != .notFound {
                        detectedToggle(
                            ProviderID.antigravity,
                            title: "Antigravity CLI",
                            badge: store.detection.antigravity.rawValue,
                            note: store.detection.antigravityNote.isEmpty
                                ? "Reads agy usage. No API key."
                                : store.detection.antigravityNote
                        )
                    }
                    if store.detection.grok != .notFound {
                        detectedToggle(
                            ProviderID.grokCLI,
                            title: "Grok CLI",
                            badge: store.detection.grok == .detected
                                ? (store.detection.grokNote.isEmpty ? "Detected" : "Found")
                                : store.detection.grok.rawValue,
                            note: store.detection.grokNote.isEmpty
                                ? "Quiet local probe. No API key."
                                : store.detection.grokNote
                        )
                    }
                    detectedToggle(
                        ProviderID.ollama,
                        title: "Ollama (local)",
                        badge: store.detection.ollama.rawValue,
                        note: store.detection.ollama == .detected
                            ? "Reachable on this Mac. Off by default."
                            : "Off by default. Local models only."
                    )
                    if store.settings.isEnabled(ProviderID.ollama) {
                        TextField("Ollama URL", text: $store.settings.ollamaBaseURL, prompt: Text("http://localhost:11434"))
                            .textFieldStyle(.roundedBorder)
                    }
                    if store.detection.claude == .notInstalled
                        && store.detection.codex == .notInstalled
                        && store.detection.antigravity == .notFound
                        && store.detection.grok == .notFound
                        && !store.isDetecting {
                        helper("No local AI CLIs detected yet. Use Re-detect after installing one.")
                    }
                }

                Section {
                    if store.settings.vendors.isEmpty {
                        helper("No API vendors yet. Add one to show prepaid balance or org usage.")
                    }
                    ForEach(store.settings.vendors) { vendor in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(vendor.name.isEmpty ? vendor.kind.rawValue : vendor.name)
                                helper(VendorPresets.preset(for: vendor.kind)?.note ?? vendor.kind.rawValue)
                            }
                            Spacer()
                            Button("Edit") { editingVendor = vendor }
                                .buttonStyle(.borderless)
                            Button("Remove") {
                                store.credentialStore().deleteSecret(for: vendor.keychainAccount)
                                store.settings.removeVendor(id: vendor.id)
                                onChange()
                                store.refresh()
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    HStack {
                        Text("Connected Vendors")
                        Spacer()
                        Button("+ Add AI Vendor") {
                            editingVendor = nil
                            showAddVendor = true
                        }
                        .buttonStyle(.borderless)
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
            DispatchQueue.main.async {
                NSApp.keyWindow?.makeFirstResponder(nil)
            }
        }
        .onDisappear {
            applyBudget()
            onChange()
        }
        .sheet(isPresented: $showAddVendor) {
            AddVendorSheet(store: store, existing: nil) {
                showAddVendor = false
                onChange()
                store.refresh()
            } onCancel: {
                showAddVendor = false
            }
        }
        .sheet(item: $editingVendor) { vendor in
            AddVendorSheet(store: store, existing: vendor) {
                editingVendor = nil
                onChange()
                store.refresh()
            } onCancel: {
                editingVendor = nil
            }
        }
    }

    private var overflowTip: String {
        if NSAppDelegate.shared?.isLikelyOverflowed == true {
            return "On macOS 27, if AITokenBar is hidden behind «, click « and Command-drag it right. Also confirm System Settings → Menu Bar → Allow in the Menu Bar is on."
        }
        return "Notched displays: keep the label compact. If the item sits behind «, Command-drag it right."
    }

    private func helper(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func detectedToggle(_ id: String, title: String, badge: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 8) {
                Toggle("", isOn: binding(for: id))
                    .labelsHidden()
                    .toggleStyle(.switch)
                Text(title)
                    .lineLimit(1)
                Text(store.isDetecting ? "…" : badge)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.12)))
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
                Spacer(minLength: 0)
            }
            helper(note)
        }
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { store.settings.isEnabled(id) },
            set: { enabled in
                store.settings.setEnabled(id, enabled)
            }
        )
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

private enum AddVendorMode: String, CaseIterable, Identifiable {
    case apiKey = "API Key"
    case localCLI = "Local CLI Login"
    var id: String { rawValue }
}

private struct AddVendorSheet: View {
    @Bindable var store: UsageStore
    var existing: ConnectedVendor?
    var onSave: () -> Void
    var onCancel: () -> Void

    @State private var mode: AddVendorMode = .apiKey
    @State private var selectedKind: VendorKind = .openAIOrg
    @State private var name = ""
    @State private var teamID = ""
    @State private var endpointURL = ""
    @State private var balancePath = ""
    @State private var currencyLabel = ""
    @State private var searchTerm = ""
    @State private var apiKey = ""
    @State private var formError = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(existing == nil ? "Add AI Vendor" : "Edit AI Vendor")
                .font(.headline)
            Picker("Mode", selection: $mode) {
                ForEach(AddVendorMode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .disabled(existing != nil)

            if mode == .apiKey {
                apiKeyForm
            } else {
                localCLIForm
            }

            if !formError.isEmpty {
                Text(formError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button("Cancel", action: onCancel)
                Spacer()
                if mode == .apiKey {
                    Button(existing == nil ? "Add" : "Save") { saveVendor() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 480, height: 540)
        .onAppear(perform: loadExisting)
    }

    private var apiKeyForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(VendorPresets.presets) { preset in
                    Button {
                        selectedKind = preset.kind
                        if name.isEmpty || VendorPresets.presets.contains(where: { $0.name == name }) {
                            name = preset.kind == .customEndpoint ? "" : preset.name
                        }
                    } label: {
                        HStack {
                            Text(preset.name)
                            Spacer()
                            if selectedKind == preset.kind {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    if !preset.note.isEmpty, selectedKind == preset.kind {
                        Text(preset.note)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if selectedKind == .customEndpoint {
                    TextField("Name", text: $name, prompt: Text("Name"))
                        .textFieldStyle(.roundedBorder)
                    TextField("HTTPS URL", text: $endpointURL, prompt: Text("https://"))
                        .textFieldStyle(.roundedBorder)
                    TextField("JSON field path", text: $balancePath, prompt: Text("Optional, e.g. data.balance"))
                        .textFieldStyle(.roundedBorder)
                    TextField("Currency label", text: $currencyLabel, prompt: Text("Optional"))
                        .textFieldStyle(.roundedBorder)
                }

                if selectedKind == .xaiBalance {
                    TextField("Team ID", text: $teamID, prompt: Text("Team ID"))
                        .textFieldStyle(.roundedBorder)
                }

                if selectedKind == .cursorTeams {
                    TextField("Seat filter", text: $searchTerm, prompt: Text("Optional"))
                        .textFieldStyle(.roundedBorder)
                }

                SecureField(VendorPresets.preset(for: selectedKind)?.keyPrompt ?? "API Key", text: $apiKey, prompt: Text("Paste read-only key"))
                    .textFieldStyle(.roundedBorder)
                Text("Keys stay in the macOS Keychain. AITokenBar never asks for passwords.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var localCLIForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                cliRow("Claude Code", status: cliStatus(store.detection.claude), command: "claude")
                cliRow("Codex CLI", status: cliStatus(store.detection.codex), command: "codex")
                cliRow(
                    "Antigravity (agy)",
                    status: agyStatus,
                    command: store.detection.antigravity == .updateNeeded ? "agy update" : "agy"
                )
                cliRow("Grok CLI", status: grokStatus, command: "grok")
                cliRow("Ollama", status: store.detection.ollama == .detected ? "Detected" : "Not found", command: "ollama")
                Text("AITokenBar never asks for passwords or scrapes browser or CLI auth tokens.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Button("Re-detect") { store.redetect() }
                    .disabled(store.isDetecting)
            }
        }
    }

    private var agyStatus: String {
        switch store.detection.antigravity {
        case .detected, .found: return "Detected"
        case .updateNeeded: return "Update needed"
        default: return "Not found"
        }
    }

    private var grokStatus: String {
        store.detection.grok == .notFound ? "Not found" : "Detected"
    }

    private func cliStatus(_ badge: LocalProbeBadge) -> String {
        switch badge {
        case .found, .detected, .running: return "Detected"
        case .updateNeeded: return "Update needed"
        default: return "Not found"
        }
    }

    private func cliRow(_ title: String, status: String, command: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Copy Command") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(command, forType: .string)
                }
                Button("Open Terminal") {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }

    private func loadExisting() {
        guard let existing else { return }
        mode = .apiKey
        selectedKind = existing.kind
        name = existing.name
        teamID = existing.teamID
        endpointURL = existing.endpointURL
        balancePath = existing.balancePath
        currencyLabel = existing.currencyLabel
        searchTerm = existing.searchTerm
    }

    private func saveVendor() {
        formError = ""
        if selectedKind == .customEndpoint {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedName.isEmpty {
                formError = "Enter a name."
                return
            }
            if !EndpointURL.isAllowed(endpointURL) {
                formError = "Use an HTTPS URL."
                return
            }
        }
        if selectedKind == .xaiBalance, teamID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            formError = "Enter a Team ID."
            return
        }
        if selectedKind != .customEndpoint, existing == nil,
           store.settings.vendors.contains(where: { $0.kind == selectedKind }) {
            formError = "That vendor is already connected."
            return
        }
        let preset = VendorPresets.preset(for: selectedKind)
        var vendor = existing ?? ConnectedVendor(kind: selectedKind, name: "")
        vendor.kind = selectedKind
        vendor.name = selectedKind == .customEndpoint
            ? name.trimmingCharacters(in: .whitespacesAndNewlines)
            : (preset?.name ?? name)
        vendor.teamID = teamID.trimmingCharacters(in: .whitespacesAndNewlines)
        vendor.endpointURL = endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
        vendor.balancePath = balancePath.trimmingCharacters(in: .whitespacesAndNewlines)
        vendor.currencyLabel = currencyLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        vendor.searchTerm = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        vendor.enabled = true
        store.settings.upsertVendor(vendor)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKey.isEmpty {
            store.credentialStore().setSecret(trimmedKey, for: vendor.keychainAccount)
        }
        onSave()
    }
}
#endif
