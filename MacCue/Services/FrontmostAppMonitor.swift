import AppKit

final class FrontmostAppMonitor {
    /// Called on the main queue whenever an app other than MacCue becomes active.
    var onExternalApplicationActivated: ((NSRunningApplication) -> Void)?
    /// Called on the main queue with the PID of any terminated app.
    var onApplicationTerminated: ((pid_t) -> Void)?

    private let resolver: FrontmostAppResolver
    private var observers: [NSObjectProtocol] = []
    private var cachedExternalApplication: NSRunningApplication?

    init(ownBundleIdentifier: String? = Bundle.main.bundleIdentifier) {
        self.resolver = FrontmostAppResolver(ownBundleIdentifier: ownBundleIdentifier)
    }

    deinit {
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    }

    func start() {
        guard observers.isEmpty else {
            return
        }

        rememberIfExternal(NSWorkspace.shared.frontmostApplication)

        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleActivation(Self.application(from: notification))
        })
        observers.append(center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let application = Self.application(from: notification) else {
                return
            }

            self?.handleTermination(application)
        })
    }

    func frontmostApplication() -> NSRunningApplication? {
        let frontmostApplication = NSWorkspace.shared.frontmostApplication
        if resolver.isExternal(bundleIdentifier: frontmostApplication?.bundleIdentifier) {
            rememberIfExternal(frontmostApplication)
            return frontmostApplication
        }

        guard resolver.shouldUseCachedExternalApplication(
            frontmostBundleIdentifier: frontmostApplication?.bundleIdentifier
        ) else {
            return nil
        }

        guard let cachedExternalApplication, !cachedExternalApplication.isTerminated else {
            return nil
        }

        return cachedExternalApplication
    }

    private func handleActivation(_ application: NSRunningApplication?) {
        guard rememberIfExternal(application), let application else {
            return
        }

        onExternalApplicationActivated?(application)
    }

    private func handleTermination(_ application: NSRunningApplication) {
        if cachedExternalApplication?.processIdentifier == application.processIdentifier {
            cachedExternalApplication = nil
        }

        onApplicationTerminated?(application.processIdentifier)
    }

    @discardableResult
    private func rememberIfExternal(_ application: NSRunningApplication?) -> Bool {
        guard let application,
              resolver.isExternal(bundleIdentifier: application.bundleIdentifier) else {
            return false
        }

        cachedExternalApplication = application
        return true
    }

    private static func application(from notification: Notification) -> NSRunningApplication? {
        notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    }
}

struct FrontmostAppResolver {
    private let ownBundleIdentifier: String?

    init(ownBundleIdentifier: String?) {
        self.ownBundleIdentifier = ownBundleIdentifier
    }

    func isExternal(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier, let ownBundleIdentifier else {
            return true
        }

        return bundleIdentifier != ownBundleIdentifier
    }

    func shouldUseCachedExternalApplication(frontmostBundleIdentifier: String?) -> Bool {
        guard let frontmostBundleIdentifier, let ownBundleIdentifier else {
            return true
        }

        return frontmostBundleIdentifier == ownBundleIdentifier
    }
}
