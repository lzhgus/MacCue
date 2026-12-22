import Foundation
import ServiceManagement

/// The slice of `SMAppService` MacCue uses, so tests can substitute a fake.
protocol LoginItemRegistering {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemRegistering {}

final class LaunchAtLoginService {
    private let service: LoginItemRegistering

    init(service: LoginItemRegistering = SMAppService.mainApp) {
        self.service = service
    }

    var isEnabled: Bool {
        service.status == .enabled
    }

    /// Registered, but the user still has to allow it in System Settings › Login Items.
    var requiresApproval: Bool {
        service.status == .requiresApproval
    }

    func setEnabled(_ isEnabled: Bool) throws {
        guard isEnabled != self.isEnabled else {
            return
        }

        if isEnabled {
            try service.register()
        } else {
            try service.unregister()
        }
    }
}
