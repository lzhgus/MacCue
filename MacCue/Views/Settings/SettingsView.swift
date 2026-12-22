import SwiftUI

/// Native Settings: a sidebar of six panes, each a grouped `Form`.
struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: Binding(
                get: { viewModel.selectedTab },
                set: { if let tab = $0 { viewModel.selectedTab = tab } }
            )) { tab in
                Label(tab.title, systemImage: tab.symbolName)
                    .tag(tab)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 220)
        } detail: {
            detail
                .navigationTitle(viewModel.selectedTab.title)
        }
        .tint(MacCueTheme.accent)
        .frame(minWidth: 680, minHeight: 480)
    }

    @ViewBuilder
    private var detail: some View {
        switch viewModel.selectedTab {
        case .general:
            GeneralSettingsView(viewModel: viewModel)
        case .appearance:
            AppearanceSettingsView(viewModel: viewModel)
        case .applications:
            ApplicationsSettingsView(viewModel: viewModel)
        case .commands:
            CommandsSettingsView(viewModel: viewModel)
        case .searchHistory:
            SearchHistorySettingsView(viewModel: viewModel)
        case .about:
            AboutSettingsView(viewModel: viewModel)
        }
    }
}

// MARK: - Shared helpers

enum SettingsFormatting {
    /// Display name for an installed app, falling back to its bundle ID.
    static func appName(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
              let application = ApplicationBundleInspector().application(at: url)
        else {
            return bundleID
        }
        return application.name
    }

    static func appIcon(for bundleID: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map {
            NSWorkspace.shared.icon(forFile: $0.path)
        }
    }

    static func aliases(from text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

extension AppBehaviorRule {
    var displayName: String {
        switch self {
        case .enabled: return "Enabled"
        case .disabled: return "Disabled"
        case .auto: return "Smart Routing"
        }
    }

    var explanation: String {
        switch self {
        case .enabled:
            return "The hotkey always opens MacCue."
        case .auto:
            return "If the app already uses the hotkey in its own menus, the app keeps it."
        case .disabled:
            return "The hotkey is passed to the app; MacCue stays out of the way."
        }
    }
}

extension MenuBlacklistMode {
    var displayName: String {
        switch self {
        case .excludeSelf: return "Hide Item Only"
        case .excludeChildren: return "Hide Submenus"
        case .excludeSelfAndChildren: return "Hide Item and Submenus"
        }
    }
}

extension CustomCommandKind {
    var displayName: String {
        switch self {
        case .shellScript: return "Shell"
        case .appleScript: return "AppleScript"
        case .open: return "Open"
        case .shortcut: return "Shortcut"
        }
    }

    var iconName: String {
        switch self {
        case .shellScript: return "terminal"
        case .appleScript: return "applescript"
        case .open: return "arrow.up.forward.app"
        case .shortcut: return "square.2.layers.3d"
        }
    }

    var payloadPlaceholder: String {
        switch self {
        case .shellScript: return "open -a Terminal ~/Projects"
        case .appleScript: return "tell application \"Finder\" to activate"
        case .open: return "https://example.com or /Applications/Notes.app"
        case .shortcut: return "Shortcut name"
        }
    }

    /// Script kinds get a multiline monospaced editor.
    var isScript: Bool {
        self == .shellScript || self == .appleScript
    }
}

extension Binding {
    /// A binding whose writes run on the next main-queue turn. Settings controls write through
    /// to stores and published view-model state; deferring keeps those publishes out of the
    /// SwiftUI update that delivered the control's new value.
    static func deferred(get: @escaping () -> Value, set: @escaping (Value) -> Void) -> Binding<Value> {
        Binding(get: get, set: { value in
            DispatchQueue.main.async {
                set(value)
            }
        })
    }
}
