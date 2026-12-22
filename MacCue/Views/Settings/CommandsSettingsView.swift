import SwiftUI

struct CommandsSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var editorDraft: CommandEditorDraft?
    @State private var pendingDeletion: CustomCommand?
    @State private var showsSystemCommandDetails = false
    @State private var aliasDrafts: [String: String] = [:]

    var body: some View {
        Form {
            builtInSection
            customCommandsSection
            menuCommandsSection
        }
        .formStyle(.grouped)
        .sheet(item: $editorDraft) { draft in
            CommandEditorSheet(
                draft: draft,
                canScopeToCurrentApp: viewModel.currentApplication != nil,
                currentAppName: viewModel.currentApplication?.name,
                onSave: save,
                onCancel: { editorDraft = nil }
            )
        }
        .confirmationDialog(
            "Delete “\(pendingDeletion?.title ?? "")”?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let pendingDeletion {
                    viewModel.removeCustomCommand(id: pendingDeletion.id)
                }
                pendingDeletion = nil
            }
        } message: {
            Text("This can’t be undone.")
        }
        .onAppear(perform: openRequestedEditor)
        .onChange(of: viewModel.editingCustomCommandID) { _, _ in openRequestedEditor() }
    }

    // MARK: Built-in

    private var builtInSection: some View {
        Section {
            Toggle("Include built-in system commands", isOn: Binding(
                get: { viewModel.enableBuiltInSystemCommands },
                set: { viewModel.setEnableBuiltInSystemCommands($0) }
            ))
            DisclosureGroup("What's included", isExpanded: $showsSystemCommandDetails) {
                Text("Toggle Dark Mode, Show/Hide Hidden Files, Empty Trash, Sleep Display, Clear Clipboard, Lock Screen, and shortcuts to System Settings panes. Destructive ones ask before running.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("System Commands")
        }
    }

    // MARK: Custom

    private var customCommandsSection: some View {
        Section {
            if viewModel.customCommands.isEmpty {
                Text("Add shell scripts, AppleScripts, links, or Shortcuts to run from the palette.")
                    .foregroundStyle(.secondary)
            }
            ForEach(viewModel.customCommands) { command in
                HStack(spacing: 10) {
                    Image(systemName: command.kind.iconName)
                        .frame(width: 18)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(command.title)
                        Text(subtitle(for: command))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { command.isEnabled },
                        set: { viewModel.setCustomCommandEnabled(id: command.id, isEnabled: $0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    Menu {
                        Button("Edit…") { editorDraft = CommandEditorDraft(command: command) }
                        Button("Duplicate") { viewModel.duplicateCustomCommand(id: command.id) }
                        Divider()
                        Button("Delete…", role: .destructive) { pendingDeletion = command }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { editorDraft = CommandEditorDraft(command: command) }
            }
        } header: {
            HStack {
                Text("Custom Commands")
                Spacer()
                Button("Add Command…") { editorDraft = CommandEditorDraft() }
                    .buttonStyle(.borderless)
            }
        }
    }

    // MARK: Menu aliases & favorites

    private var menuCommandsSection: some View {
        Section {
            if viewModel.menuCommandSettings.isEmpty {
                Text("Open Settings from an app's palette to add aliases to its menu commands.")
                    .foregroundStyle(.secondary)
            }
            ForEach(viewModel.menuCommandSettings) { setting in
                HStack {
                    Button {
                        viewModel.setMenuCommandFavorite(candidateID: setting.id, isFavorite: !setting.isFavorite)
                    } label: {
                        Image(systemName: setting.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(setting.isFavorite ? MacCueTheme.accent : .secondary)
                    }
                    .buttonStyle(.borderless)
                    .help(setting.isFavorite ? "Remove from Favorites" : "Add to Favorites")
                    Text(setting.targetPath.joined(separator: " › "))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    TextField("Aliases", text: aliasBinding(for: setting), prompt: Text("aliases"))
                        .frame(width: 180)
                        .onSubmit {
                            viewModel.setMenuCommandAliases(
                                candidateID: setting.id,
                                aliases: SettingsFormatting.aliases(from: aliasDrafts[setting.id] ?? "")
                            )
                        }
                }
            }
        } header: {
            Text("Menu Commands in \(viewModel.currentApplication?.name ?? "Current App")")
        } footer: {
            Text("Separate aliases with commas and press Return to save.")
        }
    }

    // MARK: Helpers

    private func aliasBinding(for setting: SettingsMenuCommandSetting) -> Binding<String> {
        Binding(
            get: { aliasDrafts[setting.id] ?? setting.aliases.joined(separator: ", ") },
            set: { aliasDrafts[setting.id] = $0 }
        )
    }

    private func subtitle(for command: CustomCommand) -> String {
        var parts = [command.kind.displayName]
        if let scope = command.appScope {
            parts.append(SettingsFormatting.appName(for: scope))
        }
        if !command.aliases.isEmpty {
            parts.append(command.aliases.joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }

    private func openRequestedEditor() {
        guard let id = viewModel.editingCustomCommandID else {
            return
        }
        viewModel.editingCustomCommandID = nil
        if let command = viewModel.customCommands.first(where: { $0.id == id }) {
            editorDraft = CommandEditorDraft(command: command)
        }
    }

    private func save(_ draft: CommandEditorDraft) {
        let aliases = SettingsFormatting.aliases(from: draft.aliases)
        let payload = draft.payload.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = draft.id {
            viewModel.updateCustomCommand(
                id: id,
                title: title,
                kind: draft.kind,
                payload: payload,
                aliases: aliases,
                usesCurrentApplication: draft.usesCurrentApplication,
                isEnabled: draft.isEnabled
            )
        } else {
            viewModel.saveCustomCommand(
                title: title,
                kind: draft.kind,
                payload: payload,
                aliases: aliases,
                usesCurrentApplication: draft.usesCurrentApplication,
                isEnabled: draft.isEnabled
            )
        }
        editorDraft = nil
    }
}
