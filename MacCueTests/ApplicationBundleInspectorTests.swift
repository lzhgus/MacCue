import XCTest
@testable import MacCue

final class ApplicationBundleInspectorTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUp() {
        super.setUp()
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacCueTests.\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
    }

    override func tearDown() {
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        temporaryDirectory = nil
        super.tearDown()
    }

    func testReadsBundleIdentifierAndNameFromApplicationBundle() throws {
        let appURL = try makeApplicationBundle(
            name: "Example",
            bundleIdentifier: "com.example.app",
            bundleName: "Example App"
        )

        let application = ApplicationBundleInspector().application(at: appURL)

        XCTAssertEqual(application?.name, "Example App")
        XCTAssertEqual(application?.bundleID, "com.example.app")
    }

    func testFallsBackToFileNameWhenBundleNameIsMissing() throws {
        let appURL = try makeApplicationBundle(
            name: "Example",
            bundleIdentifier: "com.example.app",
            bundleName: nil
        )

        let application = ApplicationBundleInspector().application(at: appURL)

        XCTAssertEqual(application?.name, "Example")
        XCTAssertEqual(application?.bundleID, "com.example.app")
    }

    func testReturnsNilWhenBundleIdentifierIsMissing() throws {
        let appURL = temporaryDirectory.appendingPathComponent("Example.app", isDirectory: true)
        let contentsURL = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contentsURL, withIntermediateDirectories: true)
        let plistURL = contentsURL.appendingPathComponent("Info.plist")
        try (["CFBundleName": "Example"] as NSDictionary).write(to: plistURL)

        XCTAssertNil(ApplicationBundleInspector().application(at: appURL))
    }

    private func makeApplicationBundle(
        name: String,
        bundleIdentifier: String,
        bundleName: String?
    ) throws -> URL {
        let appURL = temporaryDirectory.appendingPathComponent("\(name).app", isDirectory: true)
        let contentsURL = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contentsURL, withIntermediateDirectories: true)

        var plist: [String: String] = [
            "CFBundleIdentifier": bundleIdentifier
        ]
        if let bundleName {
            plist["CFBundleName"] = bundleName
        }

        let plistURL = contentsURL.appendingPathComponent("Info.plist")
        try (plist as NSDictionary).write(to: plistURL)
        return appURL
    }
}
