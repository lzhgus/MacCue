import SwiftUI

/// Palette 2.0. Keyboard input is routed by `PaletteWindowController` (single route); this view
/// only renders state and reports clicks as `PaletteEffect`s.
struct PaletteView: View {
    @ObservedObject var viewModel: PaletteViewModel
    @ObservedObject var settingsStore: PaletteSettingsStore
    let onEffect: (PaletteEffect) -> Void

    @FocusState private var isSearchFocused: Bool
    @State private var showsSpinner = false

    private var layoutInput: PaletteLayout.Input {
        viewModel.layoutInput(density: settingsStore.density)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MacCueTheme.Metrics.paletteCornerRadius, style: .continuous)

        VStack(spacing: 0) {
            searchBar
            if !viewModel.breadcrumb.isEmpty {
                breadcrumbBar
            }
            if viewModel.showsAccessibilityBanner {
                accessibilityBanner
            }
            if let message = viewModel.lastErrorMessage {
                errorBanner(message)
            }
            content
                .frame(height: PaletteLayout.listHeight(layoutInput))
                .overlay(alignment: .top) {
                    // Overlaid, not stacked, so the hairline never adds to the computed height.
                    Rectangle().fill(MacCueTheme.divider).frame(height: 0.5)
                }
            footer
        }
        .frame(width: MacCueTheme.Metrics.paletteWidth, height: PaletteLayout.totalHeight(layoutInput), alignment: .top)
        .background(PaletteVisualEffectBackground())
        .clipShape(shape)
        .foregroundStyle(MacCueTheme.textPrimary)
        .onAppear(perform: focusSearchField)
        .onChange(of: viewModel.searchFocusRequest) { _, _ in
            focusSearchField()
        }
        .task(id: viewModel.isLoading) {
            // Only show a spinner for slow scans, so warm caches never flicker.
            guard viewModel.isLoading else {
                showsSpinner = false
                return
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
            if !Task.isCancelled {
                showsSpinner = viewModel.isLoading
            }
        }
    }

    // MARK: - Search

    private var searchBar: some View {
        HStack(spacing: 12) {
            targetIcon(size: 26)

            TextField("", text: $viewModel.query, prompt: Text(placeholder).foregroundStyle(MacCueTheme.textTertiary))
                .textFieldStyle(.plain)
                .font(MacCueTheme.Font.searchField)
                .focused($isSearchFocused)
                .accessibilityLabel(placeholder)

            if showsSpinner {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Loading menu commands")
            }
        }
        .padding(.horizontal, 18)
        .frame(height: PaletteLayout.searchBarHeight)
    }

    private var placeholder: String {
        if let appName = viewModel.appName, !appName.isEmpty {
            return "Search \(appName) commands…"
        }
        return "Search commands…"
    }

    @ViewBuilder
    private func targetIcon(size: CGFloat) -> some View {
        if let icon = viewModel.appIcon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "command")
                .font(.system(size: size * 0.6, weight: .regular))
                .foregroundStyle(MacCueTheme.textSecondary)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }

    private var breadcrumbBar: some View {
        HStack(spacing: 8) {
            Button {
                viewModel.exitSubmenu()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .semibold))
                    KeycapRow(shortcut: "⇧⇥", size: 16)
                }
                .foregroundStyle(MacCueTheme.textSecondary)
            }
            .buttonStyle(.plain)
            .help("Back (⇧⇥)")
            .accessibilityLabel("Back to parent menu")

            Text(([viewModel.appName].compactMap { $0 } + viewModel.breadcrumb).joined(separator: " › "))
                .font(MacCueTheme.Font.subtitle)
                .foregroundStyle(MacCueTheme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(height: PaletteLayout.breadcrumbHeight, alignment: .top)
    }

    /// Shown instead of the full-panel guide when commands that need no permission are listed.
    private var accessibilityBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.shield")
                .foregroundStyle(MacCueTheme.accent)
            Text("Accessibility needed to read app menus")
                .font(MacCueTheme.Font.subtitle)
                .foregroundStyle(MacCueTheme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button("Open Settings") {
                onEffect(.request(.openAccessibilitySettings))
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .foregroundStyle(MacCueTheme.accentReadable)
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(MacCueTheme.selectionFill.opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.horizontal, 12)
        .frame(height: PaletteLayout.accessibilityBannerHeight, alignment: .top)
        .accessibilityElement(children: .combine)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(MacCueTheme.warning)
            Text(message)
                .font(MacCueTheme.Font.subtitle)
                .foregroundStyle(MacCueTheme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            Button {
                viewModel.lastErrorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(MacCueTheme.textSecondary)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss error")
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(MacCueTheme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.horizontal, 12)
        .frame(height: PaletteLayout.errorBannerHeight, alignment: .top)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        ZStack(alignment: .bottomTrailing) {
            if let state = viewModel.emptyState {
                PaletteEmptyStateView(state: state, appName: viewModel.appName, viewModel: viewModel, onEffect: onEffect)
            } else {
                PaletteCommandList(viewModel: viewModel, settingsStore: settingsStore, onEffect: onEffect)
            }

            if viewModel.isActionsMenuPresented {
                PaletteActionsPanel(viewModel: viewModel, onEffect: onEffect)
                    .padding(8)
                    .transition(.opacity)
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                if viewModel.appIcon != nil {
                    targetIcon(size: 14)
                }
                Text(footerStatus)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            ForEach(footerHints, id: \.label) { hint in
                FooterHint(label: hint.label, shortcut: hint.shortcut)
            }

            Button {
                viewModel.toggleActionsMenu()
            } label: {
                FooterHint(label: "Actions", shortcut: "⌘K")
            }
            .buttonStyle(.plain)
            .help("Show actions for the selected command (⌘K)")
        }
        .font(MacCueTheme.Font.footer)
        .foregroundStyle(MacCueTheme.textSecondary)
        .padding(.horizontal, 14)
        .frame(height: PaletteLayout.footerHeight)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(MacCueTheme.divider)
                .frame(height: 0.5)
        }
    }

    private var footerStatus: String {
        if viewModel.emptyState == .accessibilityMissing {
            return "Accessibility required"
        }
        let name = viewModel.appName ?? "MacCue"
        let isSearching = !viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard isSearching else {
            return name
        }
        let count = viewModel.results.count
        return "\(name) · \(count) \(count == 1 ? "result" : "results")"
    }

    private var footerHints: [(label: String, shortcut: String)] {
        if viewModel.emptyState == .accessibilityMissing {
            return [("Open Settings", "↩")]
        }
        guard let command = viewModel.selectedCommand else {
            return []
        }
        if command.isSubmenu {
            return [("Enter submenu", "⇥")]
        }
        return [("Run", "↩")]
    }

    private func focusSearchField() {
        DispatchQueue.main.async {
            isSearchFocused = true
        }
    }
}

private struct FooterHint: View {
    let label: String
    let shortcut: String

    var body: some View {
        HStack(spacing: 5) {
            Text(label)
            KeycapRow(shortcut: shortcut, size: 16)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Empty states

struct PaletteEmptyStateView: View {
    let state: PaletteEmptyState
    let appName: String?
    @ObservedObject var viewModel: PaletteViewModel
    let onEffect: (PaletteEffect) -> Void

    var body: some View {
        VStack(spacing: 10) {
            if state == .loading {
                ProgressView()
                    .controlSize(.regular)
                    .padding(.bottom, 2)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(MacCueTheme.textTertiary)
            }

            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MacCueTheme.textPrimary)

            Text(message)
                .font(MacCueTheme.Font.subtitle)
                .foregroundStyle(MacCueTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            if let button = buttonTitle {
                Button(button, action: performButtonAction)
                    .buttonStyle(.borderedProminent)
                    .tint(MacCueTheme.accent)
                    .controlSize(.regular)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .contain)
    }

    private var symbol: String {
        switch state {
        case .accessibilityMissing: return "lock.shield"
        case .appDisabled: return "pause.circle"
        case .loading: return "hourglass"
        case .noMatches: return "magnifyingglass"
        case .noMenus: return "menubar.rectangle"
        }
    }

    private var title: String {
        switch state {
        case .accessibilityMissing: return "Accessibility permission needed"
        case .appDisabled: return "MacCue is off for \(appName ?? "this app")"
        case .loading: return "Reading menus…"
        case .noMatches: return "No matching commands"
        case .noMenus: return "No readable menus"
        }
    }

    private var message: String {
        switch state {
        case .accessibilityMissing:
            return "MacCue reads app menus locally through macOS Accessibility. Nothing leaves your Mac."
        case .appDisabled:
            return "The hotkey is passed through to this app. You can turn MacCue back on here."
        case .loading:
            return "Keep typing — results appear as soon as the menus are read."
        case .noMatches:
            return "Try fewer letters, a menu name, or an alias."
        case .noMenus:
            return "\(appName ?? "This app") didn't expose any menu commands. It may still be launching."
        }
    }

    private var buttonTitle: String? {
        switch state {
        case .accessibilityMissing: return "Open Accessibility Settings"
        case .appDisabled: return "Enable for This App"
        case .loading: return nil
        case .noMatches: return "Clear Search"
        case .noMenus: return "Retry"
        }
    }

    private func performButtonAction() {
        switch state {
        case .accessibilityMissing:
            onEffect(.request(.openAccessibilitySettings))
        case .appDisabled:
            onEffect(.request(.enableTargetApp))
        case .noMatches:
            viewModel.query = ""
            viewModel.requestSearchFocus()
        case .noMenus:
            onEffect(.request(.retryScan))
        case .loading:
            break
        }
    }
}

#Preview {
    PaletteView(
        viewModel: PaletteViewModel(commands: [
            Command(
                id: "preview.new-folder",
                source: .menu,
                appScope: "com.apple.finder",
                title: "New Folder",
                subtitle: "File",
                menuPath: ["File", "New Folder"],
                shortcut: "⌘⇧N",
                aliases: [],
                searchTokens: ["File", "New Folder"],
                isEnabled: true,
                isChecked: false,
                rankSignals: CommandRankSignals(),
                action: .menu(path: ["File", "New Folder"])
            ),
        ]),
        settingsStore: PaletteSettingsStore(),
        onEffect: { _ in }
    )
}
