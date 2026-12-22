import AppKit

/// An entry in the ⌘K Actions panel.
enum PaletteCommandAction: Equatable {
    case run
    case toggleFavorite
    case setAlias
    case copyMenuPath
    case hideInApp
    case openSettings
    case editCommand
    case duplicateCommand
    case deleteCommand

    /// Actions offered for `command`; with no command only Settings is available.
    static func actions(for command: Command?) -> [PaletteCommandAction] {
        guard let command else {
            return [.openSettings]
        }

        switch command.action {
        case .submenu:
            return [.run, .copyMenuPath, .hideInApp, .openSettings]
        case .menu:
            return [.run, .toggleFavorite, .setAlias, .copyMenuPath, .hideInApp, .openSettings]
        case .custom:
            if command.source == .custom, command.id.hasPrefix("custom:") {
                return [.run, .toggleFavorite, .editCommand, .duplicateCommand, .deleteCommand]
            }
            // Built-in system actions and the accessibility shortcut are not user-editable.
            return [.run, .toggleFavorite, .openSettings]
        }
    }

    func title(for command: Command?, appName: String?) -> String {
        switch self {
        case .run:
            return command?.isSubmenu == true ? "Open Submenu" : "Run Command"
        case .toggleFavorite:
            return command?.rankSignals.isFavorite == true ? "Remove from Favorites" : "Add to Favorites"
        case .setAlias:
            return "Set Alias…"
        case .copyMenuPath:
            return "Copy Menu Path"
        case .hideInApp:
            return "Hide in \(appName ?? "This App")"
        case .openSettings:
            return "Open MacCue Settings…"
        case .editCommand:
            return "Edit Command…"
        case .duplicateCommand:
            return "Duplicate Command"
        case .deleteCommand:
            return "Delete Command…"
        }
    }

    var symbolName: String {
        switch self {
        case .run: return "return"
        case .toggleFavorite: return "star"
        case .setAlias: return "character.cursor.ibeam"
        case .copyMenuPath: return "doc.on.doc"
        case .hideInApp: return "eye.slash"
        case .openSettings: return "gearshape"
        case .editCommand: return "pencil"
        case .duplicateCommand: return "plus.square.on.square"
        case .deleteCommand: return "trash"
        }
    }

    var shortcut: String? {
        switch self {
        case .run: return "↩"
        case .toggleFavorite: return "⌘⇧F"
        case .openSettings: return "⌘,"
        default: return nil
        }
    }

    var isDestructive: Bool {
        self == .deleteCommand
    }
}

/// Work the palette cannot do itself; handled by `AppCoordinator`.
enum PaletteRequest: Equatable {
    case commandAction(PaletteCommandAction, Command)
    case setAliases(Command, [String])
    case openSettings
    case openAccessibilitySettings
    case enableTargetApp
    case retryScan

    /// Requests that hand off to another window close the palette first.
    var closesPalette: Bool {
        switch self {
        case .openSettings, .openAccessibilitySettings:
            return true
        case .commandAction(let action, _):
            return action == .editCommand || action == .deleteCommand || action == .openSettings
        case .setAliases, .enableTargetApp, .retryScan:
            return false
        }
    }
}

/// Outcome of a key press or click, for the window controller to apply.
enum PaletteEffect: Equatable {
    /// Not ours: let the text field / system have the event.
    case unhandled
    /// Consumed; any state change already happened in the view model.
    case handled
    case execute(Command)
    case request(PaletteRequest)
    case dismiss
}

enum PaletteEmptyState: Equatable {
    case accessibilityMissing
    case appDisabled
    case loading
    case noMatches
    case noMenus
}

struct PaletteSection: Equatable {
    let title: String
    let range: Range<Int>
}

// MARK: - Layout

/// Height math shared by the SwiftUI view (list frame) and the window controller (window frame),
/// so the two always agree.
enum PaletteLayout {
    static let searchBarHeight: CGFloat = 56
    static let breadcrumbHeight: CGFloat = 28
    static let errorBannerHeight: CGFloat = 38
    static let accessibilityBannerHeight: CGFloat = 38
    static let footerHeight: CGFloat = 34
    static let sectionHeaderHeight: CGFloat = 24
    static let rowSpacing: CGFloat = 2
    static let listVerticalPadding: CGFloat = 12
    static let emptyStateHeight: CGFloat = 200
    static let actionRowHeight: CGFloat = 28
    static let actionsPanelPadding: CGFloat = 16
    static let aliasEditorHeight: CGFloat = 92
    static let screenMargin: CGFloat = 12
    /// Fraction of the screen height left above the palette when it first appears.
    static let initialTopInsetRatio: CGFloat = 0.18

    struct Input: Equatable {
        var rowCount: Int
        var sectionCount: Int = 0
        var showsBreadcrumb = false
        var showsAccessibilityBanner = false
        var showsError = false
        var showsEmptyState = false
        var actionsRowCount = 0
        var isEditingAlias = false
        var density: PaletteDensity = .comfortable
    }

    static func rowHeight(_ density: PaletteDensity) -> CGFloat {
        density == .compact ? 34 : 48
    }

    static func maxVisibleRows(_ density: PaletteDensity) -> Int {
        density == .compact ? 11 : 8
    }

    static func listHeight(_ input: Input) -> CGFloat {
        let rowPitch = rowHeight(input.density) + rowSpacing
        var height: CGFloat
        if input.showsEmptyState || input.rowCount == 0 {
            height = emptyStateHeight
        } else {
            let content = CGFloat(input.rowCount) * rowPitch
                + CGFloat(input.sectionCount) * sectionHeaderHeight
                + listVerticalPadding
            let cap = CGFloat(maxVisibleRows(input.density)) * rowPitch + listVerticalPadding
            height = min(content, cap)
        }

        // The actions panel floats over the list, so the list must be tall enough to hold it.
        if input.actionsRowCount > 0 || input.isEditingAlias {
            let panel = input.isEditingAlias
                ? aliasEditorHeight
                : CGFloat(input.actionsRowCount) * actionRowHeight + actionsPanelPadding
            height = max(height, panel + listVerticalPadding)
        }

        return height
    }

    static func totalHeight(_ input: Input) -> CGFloat {
        searchBarHeight
            + (input.showsBreadcrumb ? breadcrumbHeight : 0)
            + (input.showsAccessibilityBanner ? accessibilityBannerHeight : 0)
            + (input.showsError ? errorBannerHeight : 0)
            + listHeight(input)
            + footerHeight
    }

    /// Tallest the palette can get, used to place it so later growth never moves its top edge.
    static func maximumHeight(density: PaletteDensity) -> CGFloat {
        totalHeight(Input(
            rowCount: maxVisibleRows(density),
            showsBreadcrumb: true,
            showsAccessibilityBanner: true,
            showsError: true,
            density: density
        ))
    }

    /// Window frame for `contentHeight`. Keeps the current top edge (`maxY`) so the search field
    /// never jumps; only moves it when the palette would otherwise leave `visibleFrame`.
    static func frame(
        contentHeight: CGFloat,
        width: CGFloat = MacCueTheme.Metrics.paletteWidth,
        currentFrame: NSRect?,
        visibleFrame: NSRect,
        maximumHeight: CGFloat
    ) -> NSRect {
        let usableHeight = max(visibleFrame.height - 2 * screenMargin, 0)
        let height = min(contentHeight, usableHeight)

        var top = currentFrame?.maxY ?? initialTop(visibleFrame: visibleFrame, maximumHeight: min(maximumHeight, usableHeight))
        top = min(top, visibleFrame.maxY - screenMargin)
        if top - height < visibleFrame.minY + screenMargin {
            top = visibleFrame.minY + screenMargin + height
        }

        var x = currentFrame?.minX ?? (visibleFrame.midX - width / 2)
        x = min(max(x, visibleFrame.minX), max(visibleFrame.maxX - width, visibleFrame.minX))

        return NSRect(x: x, y: top - height, width: width, height: height).integral
    }

    static func initialTop(visibleFrame: NSRect, maximumHeight: CGFloat) -> CGFloat {
        let preferred = visibleFrame.maxY - visibleFrame.height * initialTopInsetRatio
        let lowestAllowed = visibleFrame.minY + screenMargin + maximumHeight
        return min(max(preferred, lowestAllowed), visibleFrame.maxY - screenMargin)
    }
}

// MARK: - Scrolling

/// Scrolls only when the selected row is (partly) outside the viewport, aligning it to the
/// nearest edge instead of re-centering on every key press.
enum PaletteScrollPolicy {
    enum Decision: Equatable {
        case none
        case alignTop
        case alignBottom
    }

    static func decision(
        selectedRowFrame: ClosedRange<CGFloat>?,
        viewportHeight: CGFloat,
        isMovingDown: Bool
    ) -> Decision {
        guard let frame = selectedRowFrame else {
            return isMovingDown ? .alignBottom : .alignTop
        }

        let tolerance: CGFloat = 1
        if frame.lowerBound < -tolerance {
            return .alignTop
        }
        if frame.upperBound > viewportHeight + tolerance {
            return .alignBottom
        }
        return .none
    }
}
