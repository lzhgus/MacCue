import AppKit
import Combine
import SwiftUI
import XCTest
@testable import MacCue

// MARK: - Palette without Accessibility permission

final class AccessibilityMissingPaletteTests: XCTestCase {
    private let prompt = makePaletteCommand(id: PaletteViewModel.accessibilityPromptCommandID, title: "Grant Accessibility Access")

    private func makeUntrustedViewModel(_ commands: [Command]) -> PaletteViewModel {
        let viewModel = PaletteViewModel(commands: commands + [prompt])
        viewModel.isAccessibilityMissing = true
        return viewModel
    }

    func testCustomCommandsAreListedWithCompactBanner() {
        let deploy = makeCustomPaletteCommand(CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make", aliases: ["ship"]))
        let viewModel = makeUntrustedViewModel([deploy])

        XCTAssertNil(viewModel.emptyState)
        XCTAssertTrue(viewModel.showsAccessibilityBanner)
        XCTAssertTrue(viewModel.layoutInput(density: .comfortable).showsAccessibilityBanner)
        XCTAssertTrue(viewModel.results.map(\.command.id).contains(deploy.id))
    }

    func testAliasSearchAndHighlightingWorkWithoutPermission() {
        let deploy = makeCustomPaletteCommand(CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make", aliases: ["ship"]))
        let viewModel = makeUntrustedViewModel([deploy])

        viewModel.query = "ship"
        XCTAssertEqual(viewModel.results.first?.command.id, deploy.id)
        XCTAssertEqual(viewModel.results.first?.matchedAlias, "ship")

        viewModel.query = "depl"
        let first = viewModel.results.first
        XCTAssertEqual(first?.command.id, deploy.id)
        XCTAssertFalse(first?.titleHighlightRanges.isEmpty ?? true)
        XCTAssertTrue(viewModel.showsAccessibilityBanner)
    }

    func testOnlyPromptKeepsFullPanelGuide() {
        let viewModel = makeUntrustedViewModel([])

        XCTAssertEqual(viewModel.emptyState, .accessibilityMissing)
        XCTAssertFalse(viewModel.showsAccessibilityBanner)
        XCTAssertFalse(viewModel.layoutInput(density: .comfortable).showsAccessibilityBanner)
    }

    func testBannerAddsItsHeightToLayout() {
        let base = PaletteLayout.Input(rowCount: 3, density: .comfortable)
        var withBanner = base
        withBanner.showsAccessibilityBanner = true

        XCTAssertEqual(
            PaletteLayout.totalHeight(withBanner) - PaletteLayout.totalHeight(base),
            PaletteLayout.accessibilityBannerHeight
        )
    }
}

// MARK: - Settings setters publish only on change

final class SettingsSetterPublishingTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        suiteName = "MacCueTests.Round2.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testUnchangedValueDoesNotPublishAndChangeUpdatesOnlyItsField() {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: { nil },
            menuItemsProvider: { [] },
            accessibilityPermissionProvider: { true },
            historyStore: CommandHistoryStore(userDefaults: defaults),
            customCommandStore: CustomCommandStore(defaults: defaults),
            paletteSettingsStore: PaletteSettingsStore(defaults: defaults)
        )
        var publishCount = 0
        let cancellable = viewModel.objectWillChange.sink { publishCount += 1 }
        defer { cancellable.cancel() }

        viewModel.setAppearanceMode(viewModel.appearanceMode)
        viewModel.setDensity(viewModel.density)
        viewModel.setShowMenuPaths(viewModel.showMenuPaths)
        XCTAssertEqual(publishCount, 0)

        let densityBefore = viewModel.density
        viewModel.setAppearanceMode(.dark)
        XCTAssertEqual(publishCount, 1)
        XCTAssertEqual(viewModel.appearanceMode, .dark)
        XCTAssertEqual(viewModel.density, densityBefore)
    }
}

// MARK: - Palette backdrop tint

final class PaletteBackdropTintTests: XCTestCase {
    private func alpha(of color: Color, in name: NSAppearance.Name) -> CGFloat {
        var result: CGFloat = -1
        NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
            result = NSColor(color).usingColorSpace(.sRGB)!.alphaComponent
        }
        return result
    }

    func testTintIsMostlyOpaqueInLightAndLighterInDark() {
        XCTAssertEqual(alpha(of: MacCueTheme.paletteBackdropTint, in: .aqua), 0.82, accuracy: 0.01)
        XCTAssertEqual(alpha(of: MacCueTheme.paletteBackdropTint, in: .darkAqua), 0.58, accuracy: 0.01)
    }
}
