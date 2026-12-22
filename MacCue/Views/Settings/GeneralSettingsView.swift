import KeyboardShortcuts
import SwiftUI

struct GeneralSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var confirmsReset = false

    var body: some View {
        Form {
            Section("Palette Shortcut") {
                LabeledContent("Open MacCue") {
                    KeyboardShortcuts.Recorder("", name: .togglePalette) { _ in
                        viewModel.refreshHotKeyConflicts()
                    }
                }
                if !viewModel.hotKeyConflicts.isEmpty, let app = viewModel.currentApplication {
                    Label {
                        Text("\(app.name) also uses this shortcut for \(viewModel.hotKeyConflicts.joined(separator: ", ")). Smart Routing lets the app keep it.")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(MacCueTheme.warning)
                    }
                    .font(.callout)
                }
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: .deferred(
                    get: { viewModel.launchAtLoginEnabled },
                    set: { viewModel.setLaunchAtLogin($0) }
                ))
                if viewModel.launchAtLoginRequiresApproval {
                    Text("Allow MacCue in System Settings › General › Login Items to finish.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if let error = viewModel.launchAtLoginError {
                    Text(error).font(.callout).foregroundStyle(MacCueTheme.danger)
                }
            }

            Section("Accessibility") {
                LabeledContent("Permission") {
                    Label(
                        viewModel.isAccessibilityTrusted ? "Granted" : "Not granted",
                        systemImage: viewModel.isAccessibilityTrusted ? "checkmark.circle.fill" : "xmark.circle"
                    )
                    .foregroundStyle(viewModel.isAccessibilityTrusted ? MacCueTheme.success : MacCueTheme.danger)
                }
                HStack {
                    Button("Open Accessibility Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Button("Refresh") { viewModel.refresh() }
                    Spacer()
                    Button("Reset Permission…", role: .destructive) { confirmsReset = true }
                }
            }

            Section {
                Picker("When the hotkey is pressed", selection: .deferred(
                    get: { viewModel.defaultBehavior },
                    set: { viewModel.setDefaultBehavior($0) }
                )) {
                    ForEach([AppBehaviorRule.enabled, .auto, .disabled], id: \.self) { rule in
                        Text(rule.displayName).tag(rule)
                    }
                }
                Text(viewModel.defaultBehavior.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Default Behavior")
            } footer: {
                Text("Override this per app in Applications.")
            }

            Section("Updates") {
                Toggle("Automatically check for updates", isOn: .deferred(
                    get: { viewModel.automaticallyChecksForUpdates },
                    set: { viewModel.setAutomaticallyChecksForUpdates($0) }
                ))
                .disabled(!viewModel.canCheckForUpdates)
                Button("Check for Updates…") { viewModel.checkForUpdates() }
                    .disabled(!viewModel.canCheckForUpdates)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Reset Accessibility permission?", isPresented: $confirmsReset) {
            Button("Reset Permission", role: .destructive) { viewModel.resetAccessibilityPermission() }
        } message: {
            Text("MacCue's Accessibility entry is removed. You'll need to grant permission again.")
        }
    }
}
