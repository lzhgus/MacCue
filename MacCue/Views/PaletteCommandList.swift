import SwiftUI

// MARK: - List

struct PaletteCommandList: View {
    @ObservedObject var viewModel: PaletteViewModel
    @ObservedObject var settingsStore: PaletteSettingsStore
    let onEffect: (PaletteEffect) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rowFrames: [String: ClosedRange<CGFloat>] = [:]
    @State private var viewportHeight: CGFloat = 0
    @State private var previousSelectedIndex = 0

    private static let coordinateSpace = "paletteList"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // Results are capped (50), so a plain VStack keeps every row's frame known for scrolling.
                VStack(alignment: .leading, spacing: PaletteLayout.rowSpacing) {
                    ForEach(Array(viewModel.results.enumerated()), id: \.element.command.id) { index, result in
                        if let section = viewModel.sections.first(where: { $0.range.lowerBound == index }) {
                            Text(section.title)
                                .font(MacCueTheme.Font.sectionHeader)
                                .foregroundStyle(MacCueTheme.textTertiary)
                                .padding(.horizontal, 10)
                                .frame(height: PaletteLayout.sectionHeaderHeight - PaletteLayout.rowSpacing, alignment: .bottomLeading)
                                .accessibilityAddTraits(.isHeader)
                        }

                        row(result, index: index)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, PaletteLayout.listVerticalPadding / 2)
            }
            .scrollIndicators(.automatic)
            .coordinateSpace(name: Self.coordinateSpace)
            .background(GeometryReader { geometry in
                Color.clear.preference(key: ViewportHeightKey.self, value: geometry.size.height)
            })
            .onPreferenceChange(RowFrameKey.self) { rowFrames = $0 }
            .onPreferenceChange(ViewportHeightKey.self) { viewportHeight = $0 }
            .onChange(of: viewModel.selectedIndex) { _, newIndex in
                scrollIfNeeded(to: newIndex, proxy: proxy)
            }
        }
    }

    private func row(_ result: CommandSearchResult, index: Int) -> some View {
        let command = result.command
        return PaletteRow(
            result: result,
            isSelected: index == viewModel.selectedIndex,
            isHovered: viewModel.hoveredCommandID == command.id,
            density: settingsStore.density,
            showMenuPaths: settingsStore.showMenuPaths,
            showKeyboardShortcuts: settingsStore.showKeyboardShortcuts,
            showCheckedStatus: settingsStore.showCheckedStatus,
            onToggleFavorite: {
                onEffect(.request(.commandAction(.toggleFavorite, command)))
            }
        )
        .id(command.id)
        .background(GeometryReader { geometry in
            let frame = geometry.frame(in: .named(Self.coordinateSpace))
            Color.clear.preference(key: RowFrameKey.self, value: [command.id: frame.minY...frame.maxY])
        })
        .onHover { isInside in
            viewModel.updateHover(commandID: command.id, isInside: isInside, pointerLocation: NSEvent.mouseLocation)
        }
        .onTapGesture {
            viewModel.select(commandID: command.id)
            onEffect(viewModel.run(command))
        }
        .contextMenu {
            ForEach(Array(PaletteCommandAction.actions(for: command).enumerated()), id: \.offset) { actionIndex, action in
                Button(role: action.isDestructive ? .destructive : nil) {
                    viewModel.presentActions(for: command)
                    onEffect(viewModel.activateAction(at: actionIndex))
                } label: {
                    Label(action.title(for: command, appName: viewModel.appName), systemImage: action.symbolName)
                }
            }
        }
    }

    private func scrollIfNeeded(to index: Int, proxy: ScrollViewProxy) {
        defer { previousSelectedIndex = index }
        guard viewModel.results.indices.contains(index) else {
            return
        }

        let id = viewModel.results[index].command.id
        let decision = PaletteScrollPolicy.decision(
            selectedRowFrame: rowFrames[id],
            viewportHeight: viewportHeight,
            isMovingDown: index >= previousSelectedIndex
        )

        let anchor: UnitPoint
        switch decision {
        case .none:
            return
        case .alignTop:
            // Keep a section header visible when the row starts a section.
            anchor = .top
        case .alignBottom:
            anchor = .bottom
        }

        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
            proxy.scrollTo(id, anchor: anchor)
        }
    }
}

private struct RowFrameKey: PreferenceKey {
    static var defaultValue: [String: ClosedRange<CGFloat>] = [:]

    static func reduce(value: inout [String: ClosedRange<CGFloat>], nextValue: () -> [String: ClosedRange<CGFloat>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct ViewportHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Row

struct PaletteRow: View {
    let result: CommandSearchResult
    let isSelected: Bool
    let isHovered: Bool
    let density: PaletteDensity
    let showMenuPaths: Bool
    let showKeyboardShortcuts: Bool
    let showCheckedStatus: Bool
    let onToggleFavorite: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    private var command: Command {
        result.command
    }

    private var menuPath: String? {
        guard showMenuPaths, let subtitle = command.subtitle, !subtitle.isEmpty else {
            return nil
        }
        return subtitle
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MacCueTheme.Metrics.rowCornerRadius, style: .continuous)

        HStack(spacing: 10) {
            Image(systemName: PaletteCommandSymbol.name(for: command))
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(isSelected ? MacCueTheme.accent : MacCueTheme.textSecondary)
                .frame(width: 22)
                .accessibilityHidden(true)

            if density == .compact {
                HStack(spacing: 8) {
                    titleLine
                    if let menuPath {
                        Text(menuPath)
                            .font(MacCueTheme.Font.subtitle)
                            .foregroundStyle(MacCueTheme.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(menuPath)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    titleLine
                    if let menuPath {
                        Text(menuPath)
                            .font(MacCueTheme.Font.subtitle)
                            .foregroundStyle(MacCueTheme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(menuPath)
                    }
                }
            }

            Spacer(minLength: 8)

            trailingAccessories
        }
        .padding(.horizontal, 10)
        .frame(height: PaletteLayout.rowHeight(density))
        .background(shape.fill(background))
        .overlay {
            if isSelected, contrast == .increased {
                shape.strokeBorder(MacCueTheme.accent.opacity(0.65), lineWidth: 1)
            }
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var background: Color {
        if isSelected {
            return MacCueTheme.selectionFill
        }
        return isHovered ? MacCueTheme.hoverFill : .clear
    }

    private var titleLine: some View {
        HStack(spacing: 6) {
            Text(HighlightedTitle.attributed(command.title, ranges: result.titleHighlightRanges, density: density))
                .lineLimit(1)
                .layoutPriority(1)

            if result.matchSource == .alias, let alias = result.matchedAlias {
                MatchChip(text: "Alias: \(alias)")
            } else if result.matchSource == .transliteration {
                MatchChip(text: "Pinyin")
            }
        }
    }

    @ViewBuilder
    private var trailingAccessories: some View {
        HStack(spacing: 8) {
            if showCheckedStatus, command.isChecked {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MacCueTheme.textSecondary)
                    .accessibilityLabel("Checked")
            }

            if !command.isSubmenu, command.rankSignals.isFavorite || isSelected || isHovered {
                Button(action: onToggleFavorite) {
                    Image(systemName: command.rankSignals.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(command.rankSignals.isFavorite ? MacCueTheme.accent : MacCueTheme.textTertiary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(command.rankSignals.isFavorite ? "Remove from Favorites (⌘⇧F)" : "Add to Favorites (⌘⇧F)")
                .accessibilityLabel(command.rankSignals.isFavorite ? "Remove from Favorites" : "Add to Favorites")
            }

            if showKeyboardShortcuts, let shortcut = command.shortcut, !shortcut.isEmpty {
                KeycapRow(shortcut: shortcut)
            }

            if command.isSubmenu {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MacCueTheme.textTertiary)
                    .accessibilityLabel("Submenu")
            }
        }
    }
}

private struct MatchChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(MacCueTheme.textSecondary)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(MacCueTheme.keycapFill))
    }
}

enum HighlightedTitle {
    /// The title with matched characters set in semibold `accentReadable`.
    static func attributed(_ title: String, ranges: [Range<String.Index>], density: PaletteDensity) -> AttributedString {
        var attributed = AttributedString(title)
        attributed.font = MacCueTheme.Font.commandTitle(density)
        attributed.foregroundColor = MacCueTheme.textPrimary

        for range in ranges {
            guard range.lowerBound >= title.startIndex, range.upperBound <= title.endIndex,
                  let attributedRange = Range(range, in: attributed)
            else {
                continue
            }
            attributed[attributedRange].font = .system(size: density == .compact ? 13 : 14, weight: .semibold)
            attributed[attributedRange].foregroundColor = MacCueTheme.accentReadable
        }

        return attributed
    }
}

/// One monochrome SF Symbol per command, chosen from its source and title.
enum PaletteCommandSymbol {
    static func name(for command: Command) -> String {
        if command.isSubmenu {
            return "list.bullet.indent"
        }

        if case .custom(let custom) = command.action {
            if command.source == .system {
                return custom.kind == .open ? "gearshape" : "switch.2"
            }
            switch custom.kind {
            case .shellScript: return "terminal"
            case .appleScript: return "applescript"
            case .open: return "arrow.up.forward.app"
            case .shortcut: return "square.2.layers.3d"
            }
        }

        let title = command.title.localizedLowercase
        let keywords: [(String, String)] = [
            ("new folder", "folder.badge.plus"), ("folder", "folder"), ("copy", "doc.on.doc"),
            ("cut", "scissors"), ("paste", "doc.on.clipboard"), ("undo", "arrow.uturn.backward"),
            ("redo", "arrow.uturn.forward"), ("close", "xmark"), ("quit", "power"), ("print", "printer"),
            ("save", "square.and.arrow.down"), ("export", "square.and.arrow.up"), ("share", "square.and.arrow.up"),
            ("open", "arrow.up.forward.square"), ("new", "plus.square"), ("find", "magnifyingglass"),
            ("search", "magnifyingglass"), ("go to", "arrow.right.circle"), ("back", "chevron.backward"),
            ("forward", "chevron.forward"), ("zoom", "plus.magnifyingglass"), ("settings", "gearshape"),
            ("preferences", "gearshape"), ("tab", "rectangle.on.rectangle"), ("window", "macwindow"),
            ("delete", "trash"), ("trash", "trash"), ("bookmark", "bookmark"), ("help", "questionmark.circle"),
            ("select", "checkmark.rectangle"), ("view", "eye"), ("sort", "arrow.up.arrow.down"),
        ]
        if let match = keywords.first(where: { title.contains($0.0) }) {
            return match.1
        }

        switch command.menuPath.first?.localizedLowercase {
        case "file": return "doc"
        case "edit": return "pencil"
        case "view": return "eye"
        case "window": return "macwindow"
        case "help": return "questionmark.circle"
        default: return "command"
        }
    }
}

// MARK: - Actions panel

struct PaletteActionsPanel: View {
    @ObservedObject var viewModel: PaletteViewModel
    let onEffect: (PaletteEffect) -> Void

    @FocusState private var isAliasFieldFocused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        Group {
            if viewModel.isEditingAlias {
                aliasEditor
            } else {
                actionList
            }
        }
        .padding(8)
        .frame(width: 290)
        .background(shape.fill(MacCueTheme.surfaceElevated))
        .overlay(shape.strokeBorder(MacCueTheme.divider, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 6)
    }

    private var actionList: some View {
        VStack(spacing: 0) {
            ForEach(Array(viewModel.availableActions.enumerated()), id: \.offset) { index, action in
                let isSelected = index == viewModel.actionsSelectedIndex
                Button {
                    onEffect(viewModel.activateAction(at: index))
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: action.symbolName)
                            .font(.system(size: 12))
                            .frame(width: 16)
                            .foregroundStyle(action.isDestructive ? MacCueTheme.danger : (isSelected ? MacCueTheme.accent : MacCueTheme.textSecondary))
                        Text(action.title(for: viewModel.actionTarget, appName: viewModel.appName))
                            .font(.system(size: 13))
                            .foregroundStyle(action.isDestructive ? MacCueTheme.danger : MacCueTheme.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        if let shortcut = action.shortcut {
                            KeycapRow(shortcut: shortcut, size: 16)
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: PaletteLayout.actionRowHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? MacCueTheme.selectionFill : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var aliasEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Aliases for \(viewModel.actionTarget?.title ?? "command")")
                .font(MacCueTheme.Font.sectionHeader)
                .foregroundStyle(MacCueTheme.textTertiary)
                .lineLimit(1)

            TextField("e.g. dup, clone", text: $viewModel.aliasDraft)
                .textFieldStyle(.roundedBorder)
                .focused($isAliasFieldFocused)
                .accessibilityLabel("Aliases, separated by commas")

            HStack(spacing: 10) {
                Text("Separate with commas")
                Spacer()
                FooterHintLabel(label: "Save", shortcut: "↩")
                FooterHintLabel(label: "Cancel", shortcut: "⎋")
            }
            .font(MacCueTheme.Font.footer)
            .foregroundStyle(MacCueTheme.textSecondary)
        }
        .frame(height: PaletteLayout.aliasEditorHeight - 16)
        .onAppear {
            DispatchQueue.main.async {
                isAliasFieldFocused = true
            }
        }
    }
}

private struct FooterHintLabel: View {
    let label: String
    let shortcut: String

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
            KeycapRow(shortcut: shortcut, size: 16)
        }
    }
}
