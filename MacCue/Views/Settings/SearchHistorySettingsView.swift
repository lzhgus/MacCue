import SwiftUI
import UniformTypeIdentifiers

struct SearchHistorySettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var pendingImportURL: URL?
    @State private var confirmsClearHistory = false

    var body: some View {
        Form {
            Section {
                Toggle("Record usage history", isOn: .deferred(
                    get: { viewModel.recordUsageHistory },
                    set: { viewModel.setRecordUsageHistory($0) }
                ))
            } footer: {
                Text("Used commands rank higher and appear under Recent. History stays on this Mac.")
            }

            Section("Backup & Restore") {
                HStack {
                    Button("Export Settings…", action: exportBackup)
                    Button("Import Settings…", action: chooseBackup)
                }
                if let result = viewModel.backupResult {
                    Label(result.message, systemImage: result.isError ? "exclamationmark.triangle" : "checkmark.circle")
                        .font(.callout)
                        .foregroundStyle(result.isError ? MacCueTheme.danger : MacCueTheme.success)
                }
            }

            Section {
                if viewModel.commandHistoryEntries.isEmpty {
                    Text("No ranking data yet.").foregroundStyle(.secondary)
                }
                ForEach(viewModel.commandHistoryEntries) { entry in
                    HStack {
                        Image(systemName: entry.isFavorite ? "star.fill" : "clock")
                            .foregroundStyle(entry.isFavorite ? MacCueTheme.accent : .secondary)
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title(for: entry)).lineLimit(1)
                            Text(subtitle(for: entry)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Button("Clear History…", role: .destructive) { confirmsClearHistory = true }
                    .disabled(viewModel.commandHistoryEntries.isEmpty)
            } header: {
                Text("Ranking Data")
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            "Import settings",
            isPresented: Binding(get: { pendingImportURL != nil }, set: { if !$0 { pendingImportURL = nil } })
        ) {
            Button("Merge with Current Settings") { importBackup(.merge) }
            Button("Replace Current Settings", role: .destructive) { importBackup(.replace) }
        } message: {
            Text("Merge keeps your current rules and adds the imported ones. Replace overwrites everything.")
        }
        .confirmationDialog("Clear usage history?", isPresented: $confirmsClearHistory) {
            Button("Clear History", role: .destructive) { viewModel.clearHistory() }
        } message: {
            Text("Usage counts and favorites are removed.")
        }
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "MacCue Settings.json"
        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }
        viewModel.exportBackup(to: url)
    }

    private func chooseBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }
        pendingImportURL = url
    }

    private func importBackup(_ strategy: SettingsBackupService.ImportStrategy) {
        if let url = pendingImportURL {
            viewModel.importBackup(from: url, strategy: strategy)
        }
        pendingImportURL = nil
    }

    private func title(for entry: CommandHistoryEntry) -> String {
        if entry.commandID.hasPrefix("custom:"),
           let command = viewModel.customCommands.first(where: { "custom:\($0.id)" == entry.commandID }) {
            return command.title
        }
        if entry.commandID.hasPrefix("menu:") {
            let parts = entry.commandID.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
            if parts.count == 3 {
                return String(parts[2]).replacingOccurrences(of: "/", with: " › ")
            }
        }
        return entry.commandID
    }

    private func subtitle(for entry: CommandHistoryEntry) -> String {
        var parts = ["Used \(entry.usageCount) \(entry.usageCount == 1 ? "time" : "times")"]
        if let lastUsedAt = entry.lastUsedAt {
            parts.append("last \(lastUsedAt.formatted(date: .abbreviated, time: .shortened))")
        }
        if entry.commandID.hasPrefix("menu:") {
            let parts2 = entry.commandID.split(separator: ":", maxSplits: 2)
            if parts2.count == 3, parts2[1] != "global" {
                parts.append(SettingsFormatting.appName(for: String(parts2[1])))
            }
        }
        return parts.joined(separator: " · ")
    }
}
