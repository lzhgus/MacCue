import ApplicationServices
import XCTest
@testable import MacCue

final class MenuScannerAttributesTests: XCTestCase {
    func testRequestsAllSixAttributesInOneBatchInFixedOrder() {
        XCTAssertEqual(MenuItemAttributes.attributeNames, [
            kAXTitleAttribute,
            kAXChildrenAttribute,
            "AXMenuItemCmdChar",
            "AXMenuItemCmdModifiers",
            kAXEnabledAttribute,
            "AXMenuItemMarkChar",
        ])
    }

    func testDecodesBatchedValues() {
        let attributes = MenuItemAttributes(values: [
            "Save As…" as NSString,
            [] as NSArray,
            "S" as NSString,
            NSNumber(value: 1), // shift
            kCFBooleanFalse as Any,
            "✓" as NSString,
        ])

        XCTAssertEqual(attributes.title, "Save As…")
        XCTAssertEqual(attributes.shortcut, "⌘⇧S")
        XCTAssertFalse(attributes.isEnabled)
        XCTAssertTrue(attributes.isChecked)
        XCTAssertTrue(attributes.children.isEmpty)
    }

    func testErrorPlaceholdersFallBackToDefaults() {
        let error = axErrorPlaceholder()
        let attributes = MenuItemAttributes(values: [
            "File" as NSString, error, error, error, error, error,
        ])

        XCTAssertEqual(attributes.title, "File")
        XCTAssertNil(attributes.shortcut)
        XCTAssertTrue(attributes.isEnabled)
        XCTAssertFalse(attributes.isChecked)
        XCTAssertTrue(attributes.children.isEmpty)
    }

    func testMissingOrMistypedSlotsAreTolerated() {
        let attributes = MenuItemAttributes(values: [NSNumber(value: 3)])

        XCTAssertEqual(attributes.title, "")
        XCTAssertTrue(attributes.isEnabled)
        XCTAssertNil(attributes.shortcut)
    }

    func testDetectsOnlyAXErrorValuesAsPlaceholders() {
        XCTAssertTrue(MenuItemAttributes.isErrorPlaceholder(axErrorPlaceholder()))
        XCTAssertFalse(MenuItemAttributes.isErrorPlaceholder("title" as NSString))

        var point = CGPoint(x: 1, y: 2)
        let pointValue = AXValueCreate(.cgPoint, &point)!
        XCTAssertFalse(MenuItemAttributes.isErrorPlaceholder(pointValue))
    }

    func testResolveMenuItemRejectsEmptyPath() {
        XCTAssertNil(MenuScanner().resolveMenuItem(path: [], in: NSRunningApplication.current))
    }

    private func axErrorPlaceholder() -> AXValue {
        var error = AXError.attributeUnsupported
        return AXValueCreate(.axError, &error)!
    }
}
