import SwiftUI

@main
struct MacCueApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            // Settings live in SettingsWindowController (an agent app has no app menu to reach this scene).
            EmptyView()
        }
    }
}
