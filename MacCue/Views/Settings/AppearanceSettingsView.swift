import SwiftUI

struct AppearanceSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section("Theme") {
                Picker("Appearance", selection: .deferred(
                    get: { viewModel.appearanceMode },
                    set: { viewModel.setAppearanceMode($0) }
                )) {
                    Text("System").tag(PaletteAppearanceMode.system)
                    Text("Light").tag(PaletteAppearanceMode.light)
                    Text("Dark").tag(PaletteAppearanceMode.dark)
                }
                .pickerStyle(.segmented)

                Picker("Density", selection: .deferred(
                    get: { viewModel.density },
                    set: { viewModel.setDensity($0) }
                )) {
                    Text("Comfortable").tag(PaletteDensity.comfortable)
                    Text("Compact").tag(PaletteDensity.compact)
                }
                .pickerStyle(.segmented)
            }

            Section("Rows") {
                Toggle("Show menu paths", isOn: .deferred(
                    get: { viewModel.showMenuPaths },
                    set: { viewModel.setShowMenuPaths($0) }
                ))
                Toggle("Show checked status", isOn: .deferred(
                    get: { viewModel.showCheckedStatus },
                    set: { viewModel.setShowCheckedStatus($0) }
                ))
                Toggle("Show keyboard shortcuts", isOn: .deferred(
                    get: { viewModel.showKeyboardShortcuts },
                    set: { viewModel.setShowKeyboardShortcuts($0) }
                ))
            }

            Section("Preview") {
                PaletteRowPreview(viewModel: viewModel)
            }
        }
        .formStyle(.grouped)
    }
}

/// A real `PaletteRow` rendered with the current settings, on a palette-like surface.
private struct PaletteRowPreview: View {
    @ObservedObject var viewModel: SettingsViewModel

    private static let command = Command(
        id: "preview:duplicate",
        source: .menu,
        appScope: nil,
        title: "Duplicate",
        subtitle: "File › Duplicate",
        menuPath: ["File", "Duplicate"],
        shortcut: "⇧⌘S",
        aliases: [],
        searchTokens: [],
        isEnabled: true,
        isChecked: true,
        rankSignals: CommandRankSignals(),
        action: .menu(path: ["File", "Duplicate"])
    )

    var body: some View {
        let title = Self.command.title
        PaletteRow(
            result: CommandSearchResult(
                command: Self.command,
                score: 0,
                titleHighlightRanges: [title.startIndex..<title.index(title.startIndex, offsetBy: 3)]
            ),
            isSelected: true,
            isHovered: false,
            density: viewModel.density,
            showMenuPaths: viewModel.showMenuPaths,
            showKeyboardShortcuts: viewModel.showKeyboardShortcuts,
            showCheckedStatus: viewModel.showCheckedStatus,
            onToggleFavorite: {}
        )
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MacCueTheme.surface)
        )
        .allowsHitTesting(false)
    }
}
