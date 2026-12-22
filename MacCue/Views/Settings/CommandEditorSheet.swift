import SwiftUI

struct CommandEditorSheet: View {
    @State var draft: CommandEditorDraft
    /// Bundle ID of the app Settings was opened for, if any.
    let currentBundleID: String?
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
                Toggle(scopeLabel, isOn: $draft.usesCurrentApplication)
                    .disabled(draft.scopeBundleID(currentBundleID: currentBundleID) == nil && !draft.usesCurrentApplication)
                Toggle("Enabled", isOn: $draft.isEnabled)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(draft.id == nil ? "Add" : "Save") { onSave(draft) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isValid || !draft.canSave(currentBundleID: currentBundleID))
            }
            .padding()
        }
        .frame(width: 480)
    }

    private var scopeLabel: String {
        guard let bundleID = draft.scopeBundleID(currentBundleID: currentBundleID) else {
            return "Only in the current app"
        }
        return "Only in \(SettingsFormatting.appName(for: bundleID))"
    }
}
