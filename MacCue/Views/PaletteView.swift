import SwiftUI

struct PaletteView: View {
    @ObservedObject var viewModel: PaletteViewModel
    @ObservedObject var settingsStore: PaletteSettingsStore
    let onExecute: (Command) -> Void
    let onDismiss: () -> Void

    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchField
            resultList
        }
        .frame(width: 680, height: 460)
        .background(PaletteBackground())
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(PaletteTheme.border.opacity(0.62), lineWidth: 2)
        }
        .onAppear {
            focusSearchField()
        }
        .onChange(of: viewModel.searchFocusRequest) { _, _ in
            focusSearchField()
        }
        .onSubmit {
            executeSelected()
        }
        .onExitCommand {
            onDismiss()
        }
        .onMoveCommand { direction in
            switch direction {
            case .up:
                viewModel.moveSelection(by: -1)
            case .down:
                viewModel.moveSelection(by: 1)
            default:
                break
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 14) {
            appIdentityIcon

            VStack(alignment: .leading, spacing: 8) {
                if let appName = viewModel.appName, !appName.isEmpty {
                    Text(appName)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(PaletteTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(PaletteTheme.mintLight))
                        .lineLimit(1)
                }

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(PaletteTheme.mint)

                    ZStack(alignment: .leading) {
                        if viewModel.query.isEmpty {
                            Text("Commands")
                                .font(.system(size: 26, weight: .heavy, design: .rounded))
                                .foregroundStyle(PaletteTheme.textSecondary.opacity(0.72))
                        }

                        TextField("", text: $viewModel.query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(PaletteTheme.text)
                            .focused($isSearchFocused)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(PaletteTheme.paperLight.opacity(0.94)))
                .overlay {
                    Capsule()
                        .stroke(isSearchFocused ? PaletteTheme.focus : PaletteTheme.border.opacity(0.48), lineWidth: 2.5)
                }
                .shadow(color: isSearchFocused ? PaletteTheme.focusShadow : PaletteTheme.inputShadow, radius: 0, x: 0, y: 3)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 20)
    }

    @ViewBuilder
    private var appIdentityIcon: some View {
        if let appIcon = viewModel.appIcon {
            Image(nsImage: appIcon)
                .resizable()
                .scaledToFit()
                .padding(7)
                .frame(width: 48, height: 48)
                .background(PaletteTheme.paperLight)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(PaletteTheme.border.opacity(0.52), lineWidth: 2)
                }
                .shadow(color: PaletteTheme.inputShadow, radius: 0, x: 0, y: 4)
        } else {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(PaletteTheme.mint)
                .frame(width: 48, height: 48)
                .background(PaletteTheme.paperLight)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(PaletteTheme.border.opacity(0.52), lineWidth: 2)
                }
                .shadow(color: PaletteTheme.inputShadow, radius: 0, x: 0, y: 4)
        }
    }

    private func focusSearchField() {
        DispatchQueue.main.async {
            isSearchFocused = true
        }
    }

    private var resultList: some View {
        Group {
            if viewModel.results.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(PaletteTheme.mint)
                    Text(emptyTitle)
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(PaletteTheme.text)
                    Text(emptySubtitle)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(PaletteTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PaletteTheme.paperLight.opacity(0.62))
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(Array(viewModel.results.enumerated()), id: \.element.command.id) { index, result in
                                PaletteRow(
                                    result: result,
                                    isSelected: index == viewModel.selectedIndex,
                                    showCheckedStatus: settingsStore.showCheckedStatus
                                )
                                .id(result.command.id)
                                .onTapGesture {
                                    viewModel.moveSelection(by: index - viewModel.selectedIndex)
                                    onExecute(result.command)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: viewModel.selectedCommandID) { _, selectedCommandID in
                        guard let selectedCommandID else {
                            return
                        }

                        proxy.scrollTo(selectedCommandID, anchor: .center)
                    }
                }
            }
        }
    }

    private func executeSelected() {
        guard let command = viewModel.selectedCommand else {
            return
        }

        onExecute(command)
    }

    private var isQueryEmpty: Bool {
        viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var emptyTitle: String {
        isQueryEmpty ? "Start typing" : "No commands"
    }

    private var emptySubtitle: String {
        isQueryEmpty ? "Search the front app's menu commands" : "Try a different keyword"
    }
}

private struct PaletteRow: View {
    let result: CommandSearchResult
    let isSelected: Bool
    let showCheckedStatus: Bool

    private var command: Command {
        result.command
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: iconStyle.name)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(isSelected ? PaletteTheme.selectedText : iconStyle.tint)
                .frame(width: 32, height: 32)
                .background(isSelected ? PaletteTheme.selectedText.opacity(0.2) : iconStyle.background)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(command.title)
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    if showCheckedStatus, command.isChecked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                    }
                }

                if let subtitle = command.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(isSelected ? PaletteTheme.selectedText.opacity(0.78) : PaletteTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 12)

            if let shortcut = command.shortcut {
                ShortcutKeycaps(shortcut: shortcut, isSelected: isSelected)
            }
        }
        .foregroundStyle(isSelected ? PaletteTheme.selectedText : PaletteTheme.text)
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(rowBackground)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(isSelected ? PaletteTheme.selectedStroke : PaletteTheme.border.opacity(0.34), lineWidth: 1.6)
        }
        .contentShape(Rectangle())
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: rowShadow, radius: 0, x: 0, y: isSelected ? 4 : 3)
        .offset(y: isSelected ? -1 : 0)
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isSelected {
            LinearGradient(
                colors: [PaletteTheme.mint, PaletteTheme.mintHover],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            PaletteTheme.paperLight.opacity(0.82)
        }
    }

    private var rowShadow: Color {
        isSelected ? PaletteTheme.mintShadow : PaletteTheme.inputShadow
    }

    private var iconStyle: CommandIconStyle {
        CommandIconStyle(command: command)
    }
}

private struct ShortcutKeycaps: View {
    let shortcut: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 5) {
            ForEach(MenuShortcutFormatter.displayTokens(for: shortcut), id: \.self) { token in
                Text(token)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(isSelected ? PaletteTheme.selectedText : PaletteTheme.text)
                    .frame(minWidth: 23, minHeight: 23)
                    .padding(.horizontal, token.count > 1 ? 6 : 0)
                    .background(keyBackground)
                    .overlay {
                        Capsule()
                            .stroke(isSelected ? PaletteTheme.selectedText.opacity(0.26) : PaletteTheme.border.opacity(0.42), lineWidth: 1.5)
                    }
                    .clipShape(Capsule())
            }
        }
    }

    private var keyBackground: Color {
        isSelected ? PaletteTheme.selectedText.opacity(0.18) : PaletteTheme.keycap
    }
}

private struct CommandIconStyle {
    let name: String
    let tint: Color
    let background: Color

    init(command: Command) {
        let title = command.title.localizedLowercase
        let menu = command.menuPath.first?.localizedLowercase ?? command.subtitle?.localizedLowercase ?? ""

        if command.source == .custom {
            self.init(name: "sparkles", tint: PaletteTheme.violet, background: PaletteTheme.violetLight)
        } else if title.contains("copy") {
            self.init(name: "doc.on.doc", tint: PaletteTheme.blue, background: PaletteTheme.blueLight)
        } else if title.contains("cut") {
            self.init(name: "scissors", tint: PaletteTheme.coral, background: PaletteTheme.coralLight)
        } else if title.contains("paste") {
            self.init(name: "clipboard", tint: PaletteTheme.leaf, background: PaletteTheme.leafLight)
        } else if title.contains("close") || title.contains("quit") {
            self.init(name: "xmark.circle", tint: PaletteTheme.coral, background: PaletteTheme.coralLight)
        } else if title.contains("print") {
            self.init(name: "printer", tint: PaletteTheme.violet, background: PaletteTheme.violetLight)
        } else if title.contains("save") || title.contains("download") {
            self.init(name: "square.and.arrow.down", tint: PaletteTheme.blue, background: PaletteTheme.blueLight)
        } else if title.contains("open") || title.contains("import") {
            self.init(name: "folder", tint: PaletteTheme.honey, background: PaletteTheme.honeyLight)
        } else if title.contains("back") {
            self.init(name: "arrow.left", tint: PaletteTheme.blue, background: PaletteTheme.blueLight)
        } else if title.contains("forward") {
            self.init(name: "arrow.right", tint: PaletteTheme.blue, background: PaletteTheme.blueLight)
        } else if title.contains("chat") {
            self.init(name: "bubble.left.and.bubble.right", tint: PaletteTheme.violet, background: PaletteTheme.violetLight)
        } else if title.contains("developer") {
            self.init(name: "hammer", tint: PaletteTheme.violet, background: PaletteTheme.violetLight)
        } else if title.contains("settings") || title.contains("preferences") {
            self.init(name: "gearshape", tint: PaletteTheme.textSecondary, background: PaletteTheme.paperLight)
        } else if menu.contains("bookmarks") || title.contains("bookmark") {
            self.init(name: "bookmark", tint: PaletteTheme.honey, background: PaletteTheme.honeyLight)
        } else if menu.contains("tabs") || title.contains("tab") {
            self.init(name: "rectangle.on.rectangle", tint: PaletteTheme.skyDeep, background: PaletteTheme.skyLight)
        } else if menu.contains("help") {
            self.init(name: "questionmark.circle", tint: PaletteTheme.honey, background: PaletteTheme.honeyLight)
        } else if menu.contains("view") {
            self.init(name: "eye", tint: PaletteTheme.leaf, background: PaletteTheme.leafLight)
        } else if menu.contains("window") {
            self.init(name: "macwindow", tint: PaletteTheme.skyDeep, background: PaletteTheme.skyLight)
        } else if menu.contains("edit") {
            self.init(name: "pencil", tint: PaletteTheme.blue, background: PaletteTheme.blueLight)
        } else if menu.contains("file") {
            self.init(name: "doc.text", tint: PaletteTheme.textSecondary, background: PaletteTheme.paperLight)
        } else {
            self.init(name: "command", tint: PaletteTheme.mint, background: PaletteTheme.mintLight)
        }
    }

    private init(name: String, tint: Color, background: Color) {
        self.name = name
        self.tint = tint
        self.background = background
    }
}

private struct PaletteBackground: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(
                colors: [PaletteTheme.paper, PaletteTheme.paperWarm, PaletteTheme.mintWash],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: "leaf.fill")
                .font(.system(size: 96, weight: .bold))
                .foregroundStyle(PaletteTheme.mint.opacity(0.08))
                .rotationEffect(.degrees(18))
                .offset(x: -24, y: 14)

            VStack(spacing: 0) {
                LinearGradient(
                    colors: [
                        PaletteTheme.sky.opacity(0.22),
                        PaletteTheme.sky.opacity(0.10),
                        PaletteTheme.sky.opacity(0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 128)
                Spacer()
            }
        }
    }
}

private enum PaletteTheme {
    static let paper = Color(red: 248.0 / 255.0, green: 248.0 / 255.0, blue: 240.0 / 255.0)
    static let paperWarm = Color(red: 247.0 / 255.0, green: 243.0 / 255.0, blue: 223.0 / 255.0)
    static let paperLight = Color(red: 255.0 / 255.0, green: 253.0 / 255.0, blue: 242.0 / 255.0)
    static let mintWash = Color(red: 230.0 / 255.0, green: 249.0 / 255.0, blue: 246.0 / 255.0)
    static let sky = Color(red: 183.0 / 255.0, green: 198.0 / 255.0, blue: 229.0 / 255.0)
    static let mint = Color(red: 25.0 / 255.0, green: 200.0 / 255.0, blue: 185.0 / 255.0)
    static let mintHover = Color(red: 61.0 / 255.0, green: 212.0 / 255.0, blue: 198.0 / 255.0)
    static let mintLight = Color(red: 230.0 / 255.0, green: 249.0 / 255.0, blue: 246.0 / 255.0)
    static let mintShadow = Color(red: 17.0 / 255.0, green: 168.0 / 255.0, blue: 155.0 / 255.0)
    static let blue = Color(red: 58.0 / 255.0, green: 134.0 / 255.0, blue: 255.0 / 255.0)
    static let blueLight = Color(red: 227.0 / 255.0, green: 239.0 / 255.0, blue: 255.0 / 255.0)
    static let coral = Color(red: 255.0 / 255.0, green: 118.0 / 255.0, blue: 96.0 / 255.0)
    static let coralLight = Color(red: 255.0 / 255.0, green: 233.0 / 255.0, blue: 227.0 / 255.0)
    static let honey = Color(red: 224.0 / 255.0, green: 161.0 / 255.0, blue: 39.0 / 255.0)
    static let honeyLight = Color(red: 255.0 / 255.0, green: 242.0 / 255.0, blue: 202.0 / 255.0)
    static let leaf = Color(red: 83.0 / 255.0, green: 168.0 / 255.0, blue: 99.0 / 255.0)
    static let leafLight = Color(red: 230.0 / 255.0, green: 246.0 / 255.0, blue: 227.0 / 255.0)
    static let skyDeep = Color(red: 84.0 / 255.0, green: 129.0 / 255.0, blue: 198.0 / 255.0)
    static let skyLight = Color(red: 228.0 / 255.0, green: 238.0 / 255.0, blue: 252.0 / 255.0)
    static let violet = Color(red: 144.0 / 255.0, green: 104.0 / 255.0, blue: 205.0 / 255.0)
    static let violetLight = Color(red: 242.0 / 255.0, green: 232.0 / 255.0, blue: 255.0 / 255.0)
    static let text = Color(red: 114.0 / 255.0, green: 93.0 / 255.0, blue: 66.0 / 255.0)
    static let textSecondary = Color(red: 138.0 / 255.0, green: 123.0 / 255.0, blue: 102.0 / 255.0)
    static let border = Color(red: 159.0 / 255.0, green: 146.0 / 255.0, blue: 125.0 / 255.0)
    static let inputShadow = Color(red: 212.0 / 255.0, green: 201.0 / 255.0, blue: 180.0 / 255.0)
    static let focus = Color(red: 255.0 / 255.0, green: 204.0 / 255.0, blue: 0.0 / 255.0)
    static let focusShadow = Color(red: 224.0 / 255.0, green: 184.0 / 255.0, blue: 0.0 / 255.0)
    static let keycap = Color(red: 247.0 / 255.0, green: 205.0 / 255.0, blue: 103.0 / 255.0).opacity(0.78)
    static let selectedText = Color.white
    static let selectedStroke = Color.white.opacity(0.38)
}

#Preview {
    PaletteView(
        viewModel: PaletteViewModel(commands: [
            Command(
                id: "preview.copy",
                source: .menu,
                appScope: "com.apple.finder",
                title: "Copy",
                subtitle: "Edit",
                menuPath: ["Edit", "Copy"],
                shortcut: "⌘C",
                aliases: [],
                searchTokens: ["Edit", "Copy"],
                isEnabled: true,
                isChecked: false,
                rankSignals: CommandRankSignals(),
                action: .menu(path: ["Edit", "Copy"])
            )
        ]),
        settingsStore: PaletteSettingsStore(),
        onExecute: { _ in },
        onDismiss: {}
    )
}
