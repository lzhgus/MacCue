import Foundation

/// First-launch flow: ask for Accessibility, then show the hotkey once permission lands.
final class OnboardingViewModel: ObservableObject {
    enum Step: Equatable {
        case needsAccessibility
        case ready
    }

    static let pollInterval: TimeInterval = 1.5

    @Published private(set) var step: Step
    @Published private(set) var hotKeyDescription: String?
    @Published private(set) var launchAtLoginEnabled: Bool
    @Published private(set) var launchAtLoginError: String?

    private let accessibilityPermissionProvider: () -> Bool
    private let hotKeyDescriptionProvider: () -> String?
    private let launchAtLoginService: LaunchAtLoginService
    private var pollTimer: Timer?

    init(
        accessibilityPermissionProvider: @escaping () -> Bool,
        hotKeyDescriptionProvider: @escaping () -> String?,
        launchAtLoginService: LaunchAtLoginService
    ) {
        self.accessibilityPermissionProvider = accessibilityPermissionProvider
        self.hotKeyDescriptionProvider = hotKeyDescriptionProvider
        self.launchAtLoginService = launchAtLoginService
        step = accessibilityPermissionProvider() ? .ready : .needsAccessibility
        hotKeyDescription = hotKeyDescriptionProvider()
        launchAtLoginEnabled = launchAtLoginService.isEnabled
    }

    deinit {
        pollTimer?.invalidate()
    }

    /// Hotkey split into keycaps; falls back to the default ⇧⌘P.
    var hotKeyKeycaps: [String] {
        MenuShortcutFormatter.displayTokens(for: hotKeyDescription ?? "⇧⌘P")
    }

    /// Re-reads permission; called by the poll timer and when the app becomes active.
    func refreshPermission() {
        let isTrusted = accessibilityPermissionProvider()
        hotKeyDescription = hotKeyDescriptionProvider()
        if isTrusted, step != .ready {
            step = .ready
            stopPolling()
        } else if !isTrusted, step == .ready {
            step = .needsAccessibility
        }
    }

    func startPolling() {
        guard pollTimer == nil, step == .needsAccessibility else {
            return
        }
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            self?.refreshPermission()
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    var isPolling: Bool {
        pollTimer != nil
    }

    func setLaunchAtLogin(_ isEnabled: Bool) {
        do {
            try launchAtLoginService.setEnabled(isEnabled)
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        launchAtLoginEnabled = launchAtLoginService.isEnabled
    }
}
