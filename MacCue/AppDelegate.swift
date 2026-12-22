import AppKit
import Sparkle

final class AppDelegate: NSObject, NSApplicationDelegate, SPUStandardUserDriverDelegate {
    static let isRunningTests: Bool = {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }()

    private var coordinator: AppCoordinator?
    private lazy var updaterController = SPUStandardUpdaterController(
        startingUpdater: !Self.isRunningTests,
        updaterDelegate: nil,
        userDriverDelegate: self
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        let updateController = Self.isRunningTests ? nil : SparkleUpdateController(controller: updaterController)
        let coordinator = AppCoordinator(updateController: updateController)
        coordinator.start()
        self.coordinator = coordinator
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator = nil
    }

    // MARK: Entry points (app menu, URL scheme)

    func openSettings() {
        coordinator?.showSettings()
    }

    func openPalette() {
        coordinator?.openPaletteFromExternalTrigger()
    }

    /// `maccue://palette`, `maccue://settings?tab=…`
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            coordinator?.handleURL(url)
        }
    }

    // MARK: SPUStandardUserDriverDelegate

    /// A menu bar app has no Dock icon to badge, so scheduled update alerts must not pop up
    /// behind other apps; Sparkle then shows them gently and we bring MacCue forward.
    var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        if handleShowingUpdate, !state.userInitiated {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

/// Adapts Sparkle's standard controller to `UpdateControlling`.
final class SparkleUpdateController: UpdateControlling {
    private let controller: SPUStandardUpdaterController

    init(controller: SPUStandardUpdaterController) {
        self.controller = controller
    }

    var canCheckForUpdates: Bool {
        controller.updater.canCheckForUpdates
    }

    var automaticallyChecksForUpdates: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }
}
