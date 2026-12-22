import AppKit
import Sparkle

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let isRunningTests: Bool = {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }()

    private var coordinator: AppCoordinator?
    private lazy var updaterController = SPUStandardUpdaterController(
        startingUpdater: !Self.isRunningTests,
        updaterDelegate: nil,
        userDriverDelegate: nil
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
