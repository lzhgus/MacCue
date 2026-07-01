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
        if !Self.isRunningTests {
            _ = updaterController
        }

        let coordinator = AppCoordinator()
        coordinator.start()
        self.coordinator = coordinator
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator = nil
    }
}
