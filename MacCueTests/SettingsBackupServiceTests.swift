import XCTest
@testable import MacCue

final class SettingsBackupServiceTests: XCTestCase {
    private var suiteNames: [String] = []

    override func tearDown() {
        suiteNames.forEach { UserDefaults().removePersistentDomain(forName: $0) }
        suiteNames = []
        super.tearDown()
    }

    func testExportsVersionedPayloadWithEverySection() throws {
        let source = makeEnvironment()
        populate(source)

        let data = try source.service.exportJSON()
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(json["schemaVersion"] as? Int, 1)
        for key in ["defaultBehavior", "appBehaviors", "menuBlacklistRules", "menuCommandAliasRules", "customCommands", "paletteSettings"] {
            XCTAssertNotNil(json[key], "Missing \(key)")
        }
    }

    func testReplaceImportRoundTripsIntoEmptyInstall() throws {
        let source = makeEnvironment()
        populate(source)
        let data = try source.service.exportJSON()

        let destination = makeEnvironment()
        destination.customCommands.save(CustomCommand(id: "local", title: "Local", kind: .open, payload: "/"))
        try destination.service.importJSON(data, strategy: .replace)

        XCTAssertEqual(destination.service.currentPayload(), source.service.currentPayload())
        XCTAssertFalse(destination.customCommands.customCommands.contains { $0.id == "local" })
    }

    func testMergeImportUnionsCollectionsAndKeepsLocalScalars() throws {
        let source = makeEnvironment()
        populate(source)
        let data = try source.service.exportJSON()

        let destination = makeEnvironment()
        destination.rules.setDefaultBehavior(.disabled)
        destination.rules.setBehavior(.enabled, for: "com.local.app")
        destination.rules.setMenuBlacklistRules([
            MenuBlacklistRule(appScope: "com.example.app", targetPath: ["File", "Print"], mode: .excludeSelf),
        ])
        destination.customCommands.save(CustomCommand(id: "local", title: "Local", kind: .open, payload: "/"))
        destination.customCommands.save(CustomCommand(id: "shared", title: "Old Title", kind: .open, payload: "/"))
        destination.palette.setDensity(.compact)

        try destination.service.importJSON(data, strategy: .merge)

        XCTAssertEqual(destination.rules.defaultBehavior, .disabled)
        XCTAssertEqual(destination.palette.density, .compact)
        XCTAssertEqual(destination.rules.behavior(for: "com.local.app"), .enabled)
        XCTAssertEqual(destination.rules.behavior(for: "com.example.app"), .auto)
        // Identical rule from another machine (different UUID) is not duplicated.
        XCTAssertEqual(destination.rules.menuBlacklistRules.count, 1)
        XCTAssertEqual(destination.rules.aliases(forMenuPath: ["Edit", "Copy"], appScope: "com.example.app"), ["dup"])
        XCTAssertEqual(destination.customCommands.customCommands.map(\.id), ["local", "shared"])
        XCTAssertEqual(destination.customCommands.customCommands.last?.title, "Shared")
    }

    func testRejectsUnsupportedSchemaVersionWithoutWriting() throws {
        let destination = makeEnvironment()
        destination.customCommands.save(CustomCommand(id: "local", title: "Local", kind: .open, payload: "/"))
        var payload = destination.service.currentPayload()
        payload.schemaVersion = 2
        payload.customCommands = []
        let data = try JSONEncoder().encode(payload)

        XCTAssertThrowsError(try destination.service.importJSON(data, strategy: .replace)) { error in
            XCTAssertEqual(error as? SettingsBackupError, .unsupportedSchemaVersion(2))
        }
        XCTAssertEqual(destination.customCommands.customCommands.map(\.id), ["local"])
    }

    func testRejectsMalformedJSON() {
        let destination = makeEnvironment()

        XCTAssertThrowsError(try destination.service.importJSON(Data("{}".utf8), strategy: .merge))
    }

    // MARK: - Helpers

    private struct Environment {
        let rules: RulesStore
        let customCommands: CustomCommandStore
        let palette: PaletteSettingsStore
        let service: SettingsBackupService
    }

    private func makeEnvironment() -> Environment {
        let suiteName = "MacCueTests.Backup.\(UUID().uuidString)"
        suiteNames.append(suiteName)
        let defaults = UserDefaults(suiteName: suiteName)!
        let rules = RulesStore(defaults: defaults)
        let customCommands = CustomCommandStore(defaults: defaults)
        let palette = PaletteSettingsStore(defaults: defaults)
        return Environment(
            rules: rules,
            customCommands: customCommands,
            palette: palette,
            service: SettingsBackupService(rulesStore: rules, customCommandStore: customCommands, paletteSettingsStore: palette)
        )
    }

    private func populate(_ environment: Environment) {
        environment.rules.setDefaultBehavior(.enabled)
        environment.rules.setBehavior(.auto, for: "com.example.app")
        environment.rules.setMenuBlacklistRules([
            MenuBlacklistRule(appScope: "com.example.app", targetPath: ["File", "Print"], mode: .excludeSelf),
        ])
        environment.rules.setMenuCommandAliasRule(appScope: "com.example.app", targetPath: ["Edit", "Copy"], aliases: ["dup"])
        environment.customCommands.save(CustomCommand(id: "shared", title: "Shared", kind: .shellScript, payload: "echo hi"))
        environment.palette.setAppearanceMode(.dark)
        environment.palette.setEnableBuiltInSystemCommands(true)
    }
}
