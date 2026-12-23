#if os(macOS)
import SwiftUI
import AppKit
import AITokenBarCore

struct PopoverView: View {
    @Bindable var store: UsageStore
    var onRefresh: () -> Void
    var onSettings: () -> Void
    var onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            if store.snapshot.accounts.isEmpty {
                Text("No enabled accounts. Open Settings to turn providers on.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(store.snapshot.accounts) { account in
                            AccountRow(account: account)
                        }
                    }
                }
            }
            if let error = store.lastError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
        .padding(12)
        .frame(width: 312, height: popoverHeight, alignment: .top)
    }

    private var popoverHeight: CGFloat {
        let rows = max(store.snapshot.accounts.count, 1)
        let raw = 78 + CGFloat(rows) * 68 + (store.lastError == nil ? 0 : 22)
        return min(max(raw, 240), 480)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("AITokenBar")
                    .font(.headline)
                Text(store.statusLine)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .disabled(store.isRefreshing)
            .help("Refresh")
            Button(action: onSettings) {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings")
            Button(action: onQuit) {
                Image(systemName: "power")
            }
            .buttonStyle(.borderless)
            .help("Quit")
        }
    }
}

private struct AccountRow: View {
    let account: AccountUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(account.name)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(account.detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if let percent = account.percentUsed {
                ProgressBar(percent: percent)
            }
            HStack {
                if let reset = MenuBarLabel.resetLabel(account.resetAt) {
                    Text("Resets \(reset)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if account.status == .error || account.status == .needsSetup, let message = account.errorMessage {
                    Text(message)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            if let link = account.dashboardURL, let url = URL(string: link) {
                Button("Open dashboard") {
                    NSWorkspace.shared.open(url)
                }
                .buttonStyle(.link)
                .font(.caption2)
            }
        }
    }
}

private struct ProgressBar: View {
    let percent: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(tint)
                    .frame(width: max(2, geo.size.width * CGFloat(min(max(percent, 0), 100) / 100)))
            }
        }
        .frame(height: 4)
    }

    private var tint: Color {
        switch ProgressTint.from(percent: percent) {
        case .normal: return Color.accentColor
        case .warning: return Color.orange
        case .danger: return Color.red
        }
    }
}
#endif
