import AppKit
import SwiftUI

@main
struct MacCueApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // SwiftUI needs at least one scene. Settings really live in SettingsWindowController;
        // this scene is never meant to show, and redirects if anything still opens it.
        Settings {
            SettingsSceneRedirect(openSettings: { appDelegate.openSettings() })
        }
        .commands {
            // Replaces SwiftUI's Settings… item, which would otherwise open the scene above.
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { appDelegate.openSettings() }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .appSettings) {
                Button("Open Palette") { appDelegate.openPalette() }
            }
        }
    }
}

/// Fallback content for the SwiftUI Settings scene: closes its own window and opens the real one.
private struct SettingsSceneRedirect: View {
    let openSettings: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .background(WindowCloser())
            .onAppear(perform: openSettings)
    }
}

private struct WindowCloser: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            view.window?.close()
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
