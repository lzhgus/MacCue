import ServiceManagement
import XCTest
@testable import MacCue

final class LaunchAtLoginServiceTests: XCTestCase {
    private final class FakeLoginItem: LoginItemRegistering {
        var status: SMAppService.Status
        var calls: [String] = []
        var registerError: Error?

        init(status: SMAppService.Status) {
            self.status = status
        }

        func register() throws {
            calls.append("register")
            if let registerError {
                throw registerError
            }
            status = .enabled
        }

        func unregister() throws {
            calls.append("unregister")
            status = .notRegistered
        }
    }

    func testEnablingRegistersMainApp() throws {
        let fake = FakeLoginItem(status: .notRegistered)
        let service = LaunchAtLoginService(service: fake)

        try service.setEnabled(true)

        XCTAssertEqual(fake.calls, ["register"])
        XCTAssertTrue(service.isEnabled)
    }

    func testDisablingUnregisters() throws {
        let fake = FakeLoginItem(status: .enabled)
        let service = LaunchAtLoginService(service: fake)

        try service.setEnabled(false)

        XCTAssertEqual(fake.calls, ["unregister"])
        XCTAssertFalse(service.isEnabled)
    }

    func testNoOpWhenAlreadyInRequestedState() throws {
        let fake = FakeLoginItem(status: .enabled)

        try LaunchAtLoginService(service: fake).setEnabled(true)

        XCTAssertEqual(fake.calls, [])
    }

    func testReportsPendingApproval() {
        let service = LaunchAtLoginService(service: FakeLoginItem(status: .requiresApproval))

        XCTAssertTrue(service.requiresApproval)
        XCTAssertFalse(service.isEnabled)
    }

    func testPropagatesRegistrationErrors() {
        let fake = FakeLoginItem(status: .notRegistered)
        fake.registerError = NSError(domain: "test", code: 1)

        XCTAssertThrowsError(try LaunchAtLoginService(service: fake).setEnabled(true))
    }
}
