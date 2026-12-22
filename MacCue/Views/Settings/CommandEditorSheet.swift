import SwiftUI

struct CommandEditorDraft: Identifiable, Equatable {
    /// `nil` for a new command.
    var id: String?
    var title = ""
    var kind: CustomCommandKind = .shellScript
    var payload = ""
    var aliases = ""
    var usesCurrentApplication = false
    var isEnabled = true

    init() {}

    init(command: CustomCommand) {
        id = command.id
        title = command.title
        kind = command.kind
        payload = command.payload
        aliases = command.aliases.joined(separator: ", ")
        usesCurrentApplication = command.appScope != nil
        isEnabled = command.isEnabled
    }

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !payload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct CommandEditorSheet: View {
    @State var draft: CommandEditorDraft
    let canScopeToCurrentApp: Bool
    let currentAppName: String?
    let onSave: (CommandEditorDraft) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Title", text: $draft.title, prompt: Text("Open Project Folder"))
                Picker("Type", selection: $draft.kind) {
                    ForEach(CustomCommandKind.allCases, id: \.self) { kind in
                        Label(kind.displayName, systemImage: kind.iconName).tag(kind)
                    }
                }
                if draft.kind.isScript {
                    LabeledContent(draft.kind == .shellScript ? "Script" : "AppleScript") {
                        TextEditor(text: $draft.payload)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(minHeight: 120)
                            .scrollContentBackground(.hidden)
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(MacCueTheme.divider))
                    }
                } else {
                    TextField(draft.kind == .open ? "Target" : "Shortcut", text: $draft.payload, prompt: Text(draft.kind.payloadPlaceholder))
                }
                TextField("Aliases", text: $draft.aliases, prompt: Text("comma, separated"))
                Toggle("Only in \(currentAppName ?? "the current app")", isOn: $draft.usesCurrentApplication)
                    .disabled(!canScopeToCurrentApp && !draft.usesCurrentApplication)
                Toggle("Enabled", isOn: $draft.isEnabled)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(draft.id == nil ? "Add" : "Save") { onSave(draft) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isValid)
            }
            .padding()
        }
        .frame(width: 480)
    }
}
