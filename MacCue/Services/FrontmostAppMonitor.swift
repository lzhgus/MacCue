import AppKit

final class FrontmostAppMonitor {
    private let resolver: FrontmostAppResolver
    private var activationObserver: NSObjectProtocol?
    private var cachedExternalApplication: NSRunningApplication?

    init(ownBundleIdentifier: String? = Bundle.main.bundleIdentifier) {
        self.resolver = FrontmostAppResolver(ownBundleIdentifier: ownBundleIdentifier)
    }

    deinit {
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
        }
    }

    func start() {
        rememberIfExternal(NSWorkspace.shared.frontmostApplication)

        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.rememberIfExternal(application)
        }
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

    private func rememberIfExternal(_ application: NSRunningApplication?) {
        guard let application,
              resolver.isExternal(bundleIdentifier: application.bundleIdentifier) else {
            return
        }

        cachedExternalApplication = application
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
