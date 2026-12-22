import AppKit
import ApplicationServices
import Foundation
import os

/// Shared signposter: view intervals in Instruments under "com.maccue.app / Performance".
enum PerformanceSignposts {
    static let signposter = OSSignposter(subsystem: "com.maccue.app", category: "Performance")
}

struct ScannedMenuItem: Identifiable {
    let id: String
    let title: String
    let menuPath: [String]
    let shortcut: String?
    let isEnabled: Bool
    let isChecked: Bool
    let children: [ScannedMenuItem]
    let element: AXUIElement?
}

/// Attributes of one AX menu node, decoded from a single batched AX request.
struct MenuItemAttributes: Equatable {
    static let attributeNames: [String] = [
        kAXTitleAttribute,
        kAXChildrenAttribute,
        "AXMenuItemCmdChar",
        "AXMenuItemCmdModifiers",
        kAXEnabledAttribute,
        "AXMenuItemMarkChar",
    ]

    var title: String = ""
    var children: [AXUIElement] = []
    var shortcut: String?
    var isEnabled: Bool = true
    var isChecked: Bool = false

    /// Decodes the array returned by `AXUIElementCopyMultipleAttributeValues`, ordered as
    /// `attributeNames`. Slots holding an `AXValue` of type `.axError` (attribute missing or
    /// unsupported) fall back to defaults.
    init(values: [Any]) {
        func value<T>(_ index: Int) -> T? {
            guard values.indices.contains(index), !Self.isErrorPlaceholder(values[index]) else {
                return nil
            }

            return values[index] as? T
        }

        title = value(0) ?? ""
        children = value(1) ?? []
        isEnabled = value(4) ?? true
        isChecked = !((value(5) as String?)?.isEmpty ?? true)

        if let key: String = value(2), !key.isEmpty {
            shortcut = MenuShortcutFormatter.format(key: key, modifiers: value(3) ?? 0)
        }
    }

    init() {}

    static func isErrorPlaceholder(_ value: Any) -> Bool {
        let cfValue = value as CFTypeRef
        guard CFGetTypeID(cfValue) == AXValueGetTypeID() else {
            return false
        }

        // Safe: the type ID check above guarantees this is an AXValue.
        return AXValueGetType(cfValue as! AXValue) == .axError
    }
}

final class MenuScanner {
    private let messagingTimeout: Float

    /// - Parameter messagingTimeout: Seconds to wait on each AX request to the target app,
    ///   so an unresponsive app cannot stall MacCue.
    init(messagingTimeout: Float = 0.5) {
        self.messagingTimeout = messagingTimeout
    }

    /// Scans the full menu bar. Returns `[]` when cancelled, so callers never see a partial tree.
    func scan(
        application: NSRunningApplication,
        isCancelled: () -> Bool = { false }
    ) -> [ScannedMenuItem] {
        guard application.processIdentifier != 0 else {
            return []
        }

        let signposter = PerformanceSignposts.signposter
        let state = signposter.beginInterval("MenuScan", id: signposter.makeSignpostID())
        defer { signposter.endInterval("MenuScan", state) }

        return withApplicationElement(application) { appElement in
            guard let menuBar = menuBar(of: appElement) else {
                return []
            }

            var cancelled = false
            let items = readAttributes(of: menuBar).children.compactMap { element in
                scan(element: element, parentPath: [], isCancelled: isCancelled, cancelled: &cancelled)
            }
            return cancelled ? [] : items
        }
    }

    /// Re-locates a single menu item by walking `path` from the menu bar, returning an item
    /// backed by a fresh `AXUIElement`. Children are not scanned.
    func resolveMenuItem(path: [String], in application: NSRunningApplication) -> ScannedMenuItem? {
        guard !path.isEmpty, application.processIdentifier != 0 else {
            return nil
        }

        return withApplicationElement(application) { appElement in
            guard let menuBar = menuBar(of: appElement) else {
                return nil
            }

            return resolve(remaining: path[...], fullPath: path, in: readAttributes(of: menuBar).children)
        }
    }

    private func withApplicationElement<T>(
        _ application: NSRunningApplication,
        _ body: (AXUIElement) -> T
    ) -> T {
        let appElement = AXUIElementCreateApplication(application.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, messagingTimeout)
        defer { AXUIElementSetMessagingTimeout(appElement, 0) }
        return body(appElement)
    }

    private func menuBar(of appElement: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXMenuBarAttribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else {
            return nil
        }

        return (value as! AXUIElement)
    }

    private func scan(
        element: AXUIElement,
        parentPath: [String],
        isCancelled: () -> Bool,
        cancelled: inout Bool
    ) -> ScannedMenuItem? {
        guard !cancelled else {
            return nil
        }
        guard !isCancelled() else {
            cancelled = true
            return nil
        }

        let attributes = readAttributes(of: element)
        let nextPath = attributes.title.isEmpty ? parentPath : parentPath + [attributes.title]
        let scannedChildren = attributes.children.compactMap { child in
            scan(element: child, parentPath: nextPath, isCancelled: isCancelled, cancelled: &cancelled)
        }

        guard !attributes.title.isEmpty || !scannedChildren.isEmpty else {
            return nil
        }

        return ScannedMenuItem(
            id: nextPath.joined(separator: "\u{1F}"),
            title: attributes.title,
            menuPath: nextPath,
            shortcut: attributes.shortcut,
            isEnabled: attributes.isEnabled,
            isChecked: attributes.isChecked,
            children: scannedChildren,
            element: element
        )
    }

    private func resolve(
        remaining: ArraySlice<String>,
        fullPath: [String],
        in elements: [AXUIElement]
    ) -> ScannedMenuItem? {
        guard let wanted = remaining.first else {
            return nil
        }

        for element in elements {
            let attributes = readAttributes(of: element)

            if attributes.title.isEmpty {
                // Untitled AXMenu containers sit between a menu item and its children.
                if let match = resolve(remaining: remaining, fullPath: fullPath, in: attributes.children) {
                    return match
                }
                continue
            }

            guard attributes.title == wanted else {
                continue
            }

            if remaining.count == 1 {
                return ScannedMenuItem(
                    id: fullPath.joined(separator: "\u{1F}"),
                    title: attributes.title,
                    menuPath: fullPath,
                    shortcut: attributes.shortcut,
                    isEnabled: attributes.isEnabled,
                    isChecked: attributes.isChecked,
                    children: [],
                    element: element
                )
            }

            return resolve(remaining: remaining.dropFirst(), fullPath: fullPath, in: attributes.children)
        }

        return nil
    }

    private func readAttributes(of element: AXUIElement) -> MenuItemAttributes {
        // Per-element timeouts do not propagate to derived elements, so bound each request.
        // This is a local call with no IPC; child elements are fresh refs and need no reset.
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        var values: CFArray?
        let result = AXUIElementCopyMultipleAttributeValues(
            element,
            MenuItemAttributes.attributeNames as CFArray,
            AXCopyMultipleAttributeOptions(rawValue: 0),
            &values
        )

        guard result == .success, let values = values as? [Any] else {
            return MenuItemAttributes()
        }

        return MenuItemAttributes(values: values)
    }
}
