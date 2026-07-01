import AppKit
import ApplicationServices
import Foundation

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

final class MenuScanner {
    func scan(application: NSRunningApplication) -> [ScannedMenuItem] {
        guard application.processIdentifier != 0 else {
            return []
        }

        let appElement = AXUIElementCreateApplication(application.processIdentifier)
        guard let menuBar: AXUIElement = copyAttribute(kAXMenuBarAttribute, from: appElement) else {
            return []
        }

        let children: [AXUIElement] = copyAttribute(kAXChildrenAttribute, from: menuBar) ?? []
        return children.compactMap { scan(element: $0, parentPath: []) }
    }

    private func scan(element: AXUIElement, parentPath: [String]) -> ScannedMenuItem? {
        let title = title(for: element)
        let nextPath = title.isEmpty ? parentPath : parentPath + [title]
        let children: [AXUIElement] = copyAttribute(kAXChildrenAttribute, from: element) ?? []
        let scannedChildren = children.compactMap { scan(element: $0, parentPath: nextPath) }

        guard !title.isEmpty || !scannedChildren.isEmpty else {
            return nil
        }

        return ScannedMenuItem(
            id: nextPath.joined(separator: "\u{1F}"),
            title: title,
            menuPath: nextPath,
            shortcut: shortcut(for: element),
            isEnabled: isEnabled(element),
            isChecked: isChecked(element),
            children: scannedChildren,
            element: element
        )
    }

    private func title(for element: AXUIElement) -> String {
        copyAttribute(kAXTitleAttribute, from: element) ?? ""
    }

    private func isEnabled(_ element: AXUIElement) -> Bool {
        copyAttribute(kAXEnabledAttribute, from: element) ?? true
    }

    private func isChecked(_ element: AXUIElement) -> Bool {
        guard let mark: String = copyAttribute("AXMenuItemMarkChar", from: element) else {
            return false
        }

        return !mark.isEmpty
    }

    private func shortcut(for element: AXUIElement) -> String? {
        guard let key: String = copyAttribute("AXMenuItemCmdChar", from: element),
              !key.isEmpty
        else {
            return nil
        }

        let modifiers: Int = copyAttribute("AXMenuItemCmdModifiers", from: element) ?? 0
        return MenuShortcutFormatter.format(key: key, modifiers: modifiers)
    }

    private func copyAttribute<T>(_ attribute: String, from element: AXUIElement) -> T? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard result == .success else {
            return nil
        }

        return value as? T
    }
}
