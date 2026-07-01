import AppKit
import KeyboardShortcuts
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @StateObject private var viewModel: SettingsViewModel
    @State private var blacklistMode: MenuBlacklistMode = .excludeSelfAndChildren
    @State private var selectedMenuCandidateID = ""
    @State private var selectedMenuCommandSettingID = ""
    @State private var selectedTab: SettingsTab = .general
    @State private var newAppBehavior: AppBehaviorRule = .disabled
    @State private var customCommandTitle = ""
    @State private var customCommandKind: CustomCommandKind = .open
    @State private var customCommandPayload = ""
    @State private var customCommandAliases = ""
    @State private var customCommandUsesCurrentApp = false
    @State private var customCommandEnabled = true
    @State private var editingCustomCommandID: String?
    @State private var menuCommandAliases = ""
    @State private var menuCommandFavorite = false

    init(viewModel: SettingsViewModel = SettingsViewModel()) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            mainContent
        }
        .frame(minWidth: 920, minHeight: 620, alignment: .topLeading)
        .background(SettingsTheme.paper)
        .foregroundStyle(SettingsTheme.text)
        .font(.system(.body, design: .rounded).weight(.semibold))
        .onAppear {
            selectDefaultMenuCandidate()
            selectDefaultMenuCommandSetting()
        }
        .onChange(of: viewModel.menuRuleCandidates) { _, _ in
            selectDefaultMenuCandidate()
        }
        .onChange(of: viewModel.menuCommandSettings) { _, _ in
            selectDefaultMenuCommandSetting()
        }
        .onChange(of: selectedMenuCommandSettingID) { _, _ in
            syncMenuCommandFields()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .center, spacing: 9) {
                settingsAppIcon

                Text("MacCue")
                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                    .foregroundStyle(SettingsTheme.title)

                Text("Settings")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(SettingsTheme.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 28)

            VStack(spacing: 7) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    SettingsSidebarButton(
                        tab: tab,
                        isSelected: selectedTab == tab
                    ) {
                        selectedTab = tab
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            Button {
                viewModel.refresh()
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(IslandButtonStyle(role: .secondary, compact: true))
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .frame(width: 214)
        .background {
            LinearGradient(
                colors: [
                    SettingsTheme.paperWarm,
                    SettingsTheme.paper,
                    SettingsTheme.mintWash.opacity(0.72)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(SettingsTheme.border.opacity(0.24))
                .frame(width: 1)
        }
    }

    private var settingsAppIcon: some View {
        Image("SettingsAppIcon")
            .resizable()
            .scaledToFill()
            .frame(width: 92, height: 92)
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            pageHeader

            ScrollView {
                selectedTabContent
                    .padding(.horizontal, 28)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .background(SettingsBackground())
    }

    private var pageHeader: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(selectedTab.title)
                    .font(.system(size: 29, weight: .heavy, design: .rounded))
                    .foregroundStyle(SettingsTheme.title)
                Text(selectedTab.subtitle)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(SettingsTheme.secondary)
            }

            Spacer()

            Text(selectedTab.badge)
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(SettingsTheme.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(SettingsTheme.honeyLight))
                .overlay {
                    Capsule()
                        .stroke(SettingsTheme.border.opacity(0.38), lineWidth: 1.5)
                }
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var selectedTabContent: some View {
        switch selectedTab {
        case .general:
            generalTab
        case .appRules:
            appRulesTab
        case .menuRules:
            menuRulesTab
        case .commands:
            commandsTab
        case .search:
            searchTab
        }
    }

    private var generalTab: some View {
        settingsPage {
            section("Access", subtitle: "Allow MacCue to read app menus locally.") {
                VStack(alignment: .leading, spacing: 10) {
                    controlRow(
                        icon: viewModel.isAccessibilityTrusted ? "checkmark.seal.fill" : "lock.shield",
                        title: "Accessibility"
                    ) {
                        Text(viewModel.isAccessibilityTrusted ? "Ready" : "Needs Permission")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(viewModel.isAccessibilityTrusted ? SettingsTheme.mint : SettingsTheme.coral)
                    }

                    if !viewModel.isAccessibilityTrusted {
                        Text("Turn on MacCue in System Settings > Privacy & Security > Accessibility, then return and refresh.")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(SettingsTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Button {
                            openAccessibilitySettings()
                        } label: {
                            Label("Open Accessibility Settings", systemImage: "arrow.up.forward.app")
                        }
                        .buttonStyle(IslandButtonStyle(role: .primary, compact: true))
                    }
                }
            }

            section("Hotkey", subtitle: "Choose the global shortcut that opens MacCue.") {
                controlRow(icon: "keyboard", title: "Command Palette") {
                    KeyboardShortcuts.Recorder("", name: .togglePalette)
                        .labelsHidden()
                }
            }

            section("Display", subtitle: "Keep menu state visible when the front app exposes it.") {
                IslandToggle(
                    "Show checked status of menu items",
                    isOn: Binding(
                        get: { viewModel.showCheckedStatus },
                        set: { viewModel.setShowCheckedStatus($0) }
                    )
                )
            }
        }
    }

    private var appRulesTab: some View {
        settingsPage {
            section("Default Behavior", subtitle: "What MacCue does in apps with no saved rule.") {
                controlRow(icon: "sparkles", title: "Default") {
                    IslandSegmentedPicker(
                        visibleAppBehaviors,
                        selection: Binding(
                            get: { visibleBehaviorSelection(viewModel.defaultBehavior) },
                            set: { viewModel.setDefaultBehavior($0) }
                        )
                    ) { behavior in
                        Text(behavior.displayName)
                    }
                    .frame(width: 330)
                    .help(appBehaviorHelp)
                }
            }

            section("Add App Rule", subtitle: "Choose an app bundle and save an override.") {
                HStack(spacing: 12) {
                    IslandSegmentedPicker(visibleAppBehaviors, selection: $newAppBehavior) { behavior in
                        Text(behavior.displayName)
                    }
                    .frame(width: 330)
                    .help(appBehaviorHelp)

                    Button {
                        chooseApplicationForRule()
                    } label: {
                        Label("Choose Application", systemImage: "plus")
                    }
                    .buttonStyle(IslandButtonStyle(role: .primary))
                }
            }

            section("Current Application", subtitle: "Frontmost app. Changing this creates or updates its saved rule.") {
                if let application = viewModel.currentApplication {
                    VStack(spacing: 12) {
                        infoRow("Name", value: application.name, icon: "app")
                        infoRow("Bundle ID", value: application.bundleID, icon: "number")

                        controlRow(icon: "slider.horizontal.3", title: "Behavior") {
                            IslandSegmentedPicker(
                                visibleAppBehaviors,
                                selection: Binding(
                                    get: { visibleBehaviorSelection(viewModel.currentBehavior) },
                                    set: { viewModel.setBehaviorForCurrentApplication($0) }
                                )
                            ) { behavior in
                                Text(behavior.displayName)
                            }
                            .frame(width: 330)
                            .help(appBehaviorHelp)
                        }
                    }
                } else {
                    emptyState("No frontmost app found", icon: "macwindow")
                }
            }

            section("Saved App Rules", subtitle: "Apps with behavior different from the default.") {
                if viewModel.appBehaviorSettings.isEmpty {
                    emptyState("No saved app rules", icon: "tray")
                } else {
                    VStack(spacing: 8) {
                        ForEach(viewModel.appBehaviorSettings) { setting in
                            appBehaviorRow(setting)
                        }
                    }
                }
            }
        }
    }

    private var menuRulesTab: some View {
        settingsPage {
            section("Hide Menu Item", subtitle: "Choose a real menu command from the front app.") {
                VStack(alignment: .leading, spacing: 14) {
                    if viewModel.currentApplication == nil {
                        emptyState("No frontmost app found", icon: "macwindow")
                    } else if viewModel.menuRuleCandidates.isEmpty {
                        emptyState("No menu commands detected. Open the app you want to tune, then refresh.", icon: "line.3.horizontal.decrease.circle")
                    } else {
                        controlRow(icon: "list.bullet.rectangle", title: "Menu Item") {
                            Picker("Menu Item", selection: $selectedMenuCandidateID) {
                                ForEach(viewModel.menuRuleCandidates) { candidate in
                                    Text(candidate.title).tag(candidate.id)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }

                        controlRow(icon: "eye.slash", title: "Hide") {
                            Picker("Mode", selection: $blacklistMode) {
                                ForEach(MenuBlacklistMode.allCases, id: \.self) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 250)
                        }

                        HStack {
                            Spacer()

                            Button {
                                addBlacklistRule()
                            } label: {
                                Label("Hide Selected Item", systemImage: "plus")
                            }
                            .buttonStyle(IslandButtonStyle(role: .primary))
                            .disabled(!canAddBlacklistRule)
                        }
                    }
                }
            }

            section("Hidden Menu Items", subtitle: "These commands stay available in the app menu, just not in MacCue.") {
                if viewModel.menuBlacklistRules.isEmpty {
                    emptyState("No hidden menu items", icon: "line.3.horizontal.decrease.circle")
                } else {
                    VStack(spacing: 8) {
                        ForEach(viewModel.menuBlacklistRules) { rule in
                            ruleRow(
                                title: rule.targetPath.joined(separator: " > "),
                                subtitle: "\(rule.appScope ?? "All Apps") · \(rule.mode.displayName)"
                            ) {
                                viewModel.removeBlacklistRule(id: rule.id)
                            }
                        }
                    }
                }
            }
        }
    }

    private var commandsTab: some View {
        settingsPage {
            section(customCommandEditorTitle, subtitle: "Create local commands that appear beside app menu commands.") {
                VStack(alignment: .leading, spacing: 13) {
                    islandTextField("Title", text: $customCommandTitle)
                        .frame(maxWidth: 430)

                    IslandSegmentedPicker(CustomCommandKind.allCases, selection: $customCommandKind) { kind in
                        Text(kind.displayName)
                    }
                    .frame(maxWidth: 520)

                    islandTextField(customCommandPayloadPlaceholder, text: $customCommandPayload)
                        .frame(maxWidth: 520)

                    islandTextField("Aliases separated by commas", text: $customCommandAliases)
                        .frame(maxWidth: 520)

                    HStack(spacing: 14) {
                        IslandToggle(
                            customCommandScopeTitle,
                            isOn: $customCommandUsesCurrentApp
                        )
                        .disabled(viewModel.currentApplication == nil)

                        IslandToggle("Enabled", isOn: $customCommandEnabled)
                    }

                    HStack(spacing: 12) {
                        Button {
                            saveCustomCommandForm()
                        } label: {
                            Label(customCommandSaveTitle, systemImage: editingCustomCommandID == nil ? "plus" : "checkmark")
                        }
                        .buttonStyle(IslandButtonStyle(role: .primary))
                        .disabled(!canSaveCustomCommand)

                        if editingCustomCommandID != nil {
                            Button {
                                resetCustomCommandForm()
                            } label: {
                                Text("Cancel")
                            }
                            .buttonStyle(IslandButtonStyle(role: .secondary))
                        }
                    }
                }
            }

            section("Custom Commands", subtitle: "Local actions you have added to MacCue.") {
                if viewModel.customCommands.isEmpty {
                    emptyState("No custom commands", icon: "terminal")
                } else {
                    VStack(spacing: 8) {
                        ForEach(viewModel.customCommands) { command in
                            customCommandRow(command)
                        }
                    }
                }
            }
        }
    }

    private var searchTab: some View {
        settingsPage {
            section("Menu Search", subtitle: "Tune aliases and ranking for the front app.") {
                if viewModel.currentApplication == nil {
                    emptyState("No frontmost app found", icon: "macwindow")
                } else if viewModel.menuCommandSettings.isEmpty {
                    emptyState("No menu commands detected. Open the app you want to tune, then refresh.", icon: "magnifyingglass")
                } else {
                    VStack(alignment: .leading, spacing: 13) {
                        controlRow(icon: "list.bullet.rectangle", title: "Menu Command") {
                            Picker("Menu Command", selection: $selectedMenuCommandSettingID) {
                                ForEach(viewModel.menuCommandSettings) { setting in
                                    Text(setting.title).tag(setting.id)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }

                        islandTextField("Aliases separated by commas", text: $menuCommandAliases)
                            .frame(maxWidth: 520)

                        HStack(spacing: 14) {
                            IslandToggle("Favorite", isOn: $menuCommandFavorite)

                            Spacer()

                            Button {
                                saveMenuCommandSettings()
                            } label: {
                                Label("Save Search Rule", systemImage: "checkmark")
                            }
                            .buttonStyle(IslandButtonStyle(role: .primary))
                            .disabled(!canSaveMenuCommandSettings)
                        }
                    }
                }
            }

            section("Saved Ranking Data", subtitle: "Commands MacCue has learned from usage.") {
                if viewModel.commandHistoryEntries.isEmpty {
                    emptyState("No command usage recorded yet", icon: "clock")
                } else {
                    VStack(spacing: 8) {
                        ForEach(viewModel.commandHistoryEntries) { entry in
                            historyRow(entry)
                        }
                    }
                }
            }

            section("Reset", subtitle: "Remove local command usage data and learned ranking.") {
                Button {
                    viewModel.clearHistory()
                } label: {
                    Label("Clear History Records", systemImage: "trash")
                }
                .buttonStyle(IslandButtonStyle(role: .danger))
            }
        }
    }

    private func settingsPage<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func section<Content: View>(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(SettingsTheme.title)

                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(SettingsTheme.secondary)
                        .lineLimit(1)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .background(SettingsTheme.paperLight.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(SettingsTheme.border.opacity(0.38), lineWidth: 1.6)
        }
        .shadow(color: SettingsTheme.cardShadow.opacity(0.16), radius: 0, x: 0, y: 4)
    }

    private func controlRow<Content: View>(
        icon: String,
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            SettingsIcon(name: icon)

            Text(title)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(SettingsTheme.text)

            Spacer(minLength: 12)

            content()
        }
        .padding(12)
        .background(SettingsTheme.paperWarm.opacity(0.56))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func infoRow(_ title: String, value: String, icon: String) -> some View {
        controlRow(icon: icon, title: title) {
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(SettingsTheme.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func emptyState(_ text: String, icon: String) -> some View {
        HStack(spacing: 10) {
            SettingsIcon(name: icon)
            Text(text)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(SettingsTheme.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SettingsTheme.paperWarm.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func islandTextField(_ placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(placeholder)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(SettingsTheme.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(SettingsTheme.honeyLight.opacity(0.72))
                .clipShape(Capsule())
                .overlay {
                    Capsule()
                        .stroke(SettingsTheme.border.opacity(0.26), lineWidth: 1.2)
                }

            ZStack(alignment: .leading) {
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(SettingsTheme.placeholder)
                        .padding(.horizontal, 17)
                        .allowsHitTesting(false)
                }

                TextField("", text: text)
                    .textFieldStyle(.plain)
                    .accessibilityLabel(placeholder)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(SettingsTheme.text)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
            }
            .background(SettingsTheme.paperLight.opacity(0.98))
            .clipShape(Capsule())
            .overlay {
                Capsule()
                    .stroke(SettingsTheme.inputBorder.opacity(0.78), lineWidth: 2.5)
            }
            .shadow(color: SettingsTheme.inputShadow.opacity(0.82), radius: 0, x: 0, y: 3)
        }
    }

    private func ruleRow(title: String, subtitle: String, remove: @escaping () -> Void) -> some View {
        listRow(icon: "eye.slash", title: title, subtitle: subtitle, remove: remove)
    }

    private func appBehaviorRow(_ setting: AppBehaviorSetting) -> some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsIcon(name: "macwindow")

            VStack(alignment: .leading, spacing: 2) {
                Text(appName(for: setting.bundleID))
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(SettingsTheme.text)
                Text(setting.bundleID)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(SettingsTheme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 12)

            IslandSegmentedPicker(
                visibleAppBehaviors,
                selection: Binding(
                    get: { visibleBehaviorSelection(setting.behavior) },
                    set: { viewModel.setBehavior($0, for: setting.bundleID) }
                )
            ) { behavior in
                Text(behavior.displayName)
            }
            .frame(width: 330)
            .help(appBehaviorHelp)

            deleteButton {
                viewModel.removeBehavior(for: setting.bundleID)
            }
        }
        .padding(12)
        .background(SettingsTheme.paperWarm.opacity(0.58))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func customCommandRow(_ command: CustomCommand) -> some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsIcon(name: command.kind.iconName)

            VStack(alignment: .leading, spacing: 2) {
                Text(command.title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(SettingsTheme.text)
                    .lineLimit(1)
                Text(customCommandSubtitle(command))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(SettingsTheme.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            Button {
                editCustomCommand(command)
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(IslandIconButtonStyle(role: .secondary))
            .help("Edit")

            deleteButton {
                if editingCustomCommandID == command.id {
                    resetCustomCommandForm()
                }
                viewModel.removeCustomCommand(id: command.id)
            }
        }
        .padding(12)
        .background(SettingsTheme.paperWarm.opacity(0.58))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func historyRow(_ entry: CommandHistoryEntry) -> some View {
        listRow(
            icon: historyIconName(for: entry),
            title: historyTitle(for: entry),
            subtitle: historySubtitle(for: entry)
        )
    }

    private func listRow(
        icon: String,
        title: String,
        subtitle: String,
        remove: (() -> Void)? = nil
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsIcon(name: icon)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(SettingsTheme.text)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(SettingsTheme.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            if let remove {
                deleteButton(remove)
            }
        }
        .padding(12)
        .background(SettingsTheme.paperWarm.opacity(0.58))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func deleteButton(_ remove: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: remove) {
            Image(systemName: "trash")
        }
        .buttonStyle(IslandIconButtonStyle(role: .danger))
        .help("Remove")
    }

    private var canAddBlacklistRule: Bool {
        viewModel.currentApplication != nil && !selectedMenuCandidateID.isEmpty
    }

    private var canSaveCustomCommand: Bool {
        !customCommandTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !customCommandPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            (!customCommandUsesCurrentApp || viewModel.currentApplication != nil)
    }

    private var canSaveMenuCommandSettings: Bool {
        viewModel.menuCommandSettings.contains { setting in
            setting.id == selectedMenuCommandSettingID
        }
    }

    private func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }

        NSWorkspace.shared.open(url)
    }

    private var visibleAppBehaviors: [AppBehaviorRule] {
        [.enabled, .disabled]
    }

    private var customCommandPayloadPlaceholder: String {
        switch customCommandKind {
        case .shellScript:
            "Shell command or script path"
        case .appleScript:
            "AppleScript text or .scpt path"
        case .open:
            "App, file, folder, or URL"
        case .shortcut:
            "Shortcut name or URL"
        }
    }

    private var customCommandScopeTitle: String {
        guard let appName = viewModel.currentApplication?.name else {
            return "Only show for current app"
        }

        return "Only show in \(appName)"
    }

    private var customCommandEditorTitle: String {
        editingCustomCommandID == nil ? "Add Command" : "Edit Command"
    }

    private var customCommandSaveTitle: String {
        editingCustomCommandID == nil ? "Add Command" : "Save Changes"
    }

    private var appBehaviorHelp: String {
        "Enabled opens MacCue in this app. Disabled ignores the hotkey in this app."
    }

    private func visibleBehaviorSelection(_ behavior: AppBehaviorRule) -> AppBehaviorRule {
        behavior == .auto ? .enabled : behavior
    }

    private func addBlacklistRule() {
        viewModel.addBlacklistRuleForCurrentApplication(
            candidateID: selectedMenuCandidateID,
            mode: blacklistMode
        )
        selectedMenuCandidateID = ""
        selectDefaultMenuCandidate()
    }

    private func chooseApplicationForRule() {
        let panel = NSOpenPanel()
        panel.title = "Choose Application"
        panel.prompt = "Add"
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        guard panel.runModal() == .OK,
              let url = panel.url,
              let application = ApplicationBundleInspector().application(at: url)
        else {
            return
        }

        viewModel.setBehavior(newAppBehavior, for: application.bundleID)
    }

    private func selectDefaultMenuCandidate() {
        guard !viewModel.menuRuleCandidates.contains(where: { $0.id == selectedMenuCandidateID }) else {
            return
        }

        selectedMenuCandidateID = viewModel.menuRuleCandidates.first?.id ?? ""
    }

    private func selectDefaultMenuCommandSetting() {
        guard !viewModel.menuCommandSettings.isEmpty else {
            selectedMenuCommandSettingID = ""
            menuCommandAliases = ""
            menuCommandFavorite = false
            return
        }

        if !viewModel.menuCommandSettings.contains(where: { $0.id == selectedMenuCommandSettingID }) {
            selectedMenuCommandSettingID = viewModel.menuCommandSettings.first?.id ?? ""
        }

        syncMenuCommandFields()
    }

    private func syncMenuCommandFields() {
        guard let setting = viewModel.menuCommandSettings.first(where: { $0.id == selectedMenuCommandSettingID }) else {
            menuCommandAliases = ""
            menuCommandFavorite = false
            return
        }

        menuCommandAliases = setting.aliases.joined(separator: ", ")
        menuCommandFavorite = setting.isFavorite
    }

    private func saveMenuCommandSettings() {
        let aliases = menuCommandAliases
            .split(separator: ",")
            .map { alias in
                alias.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { alias in
                !alias.isEmpty
            }

        viewModel.setMenuCommandAliases(candidateID: selectedMenuCommandSettingID, aliases: aliases)
        viewModel.setMenuCommandFavorite(candidateID: selectedMenuCommandSettingID, isFavorite: menuCommandFavorite)
    }

    private func saveCustomCommandForm() {
        let aliases = customCommandAliases
            .split(separator: ",")
            .map { alias in
                alias.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { alias in
                !alias.isEmpty
            }
        let title = customCommandTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = customCommandPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let didSave: Bool

        if let editingCustomCommandID {
            didSave = viewModel.updateCustomCommand(
                id: editingCustomCommandID,
                title: title,
                kind: customCommandKind,
                payload: payload,
                aliases: aliases,
                usesCurrentApplication: customCommandUsesCurrentApp,
                isEnabled: customCommandEnabled
            )
        } else {
            didSave = viewModel.saveCustomCommand(
                title: title,
                kind: customCommandKind,
                payload: payload,
                aliases: aliases,
                usesCurrentApplication: customCommandUsesCurrentApp,
                isEnabled: customCommandEnabled
            )
        }

        guard didSave else {
            return
        }

        resetCustomCommandForm()
    }

    private func editCustomCommand(_ command: CustomCommand) {
        editingCustomCommandID = command.id
        customCommandTitle = command.title
        customCommandKind = command.kind
        customCommandPayload = command.payload
        customCommandAliases = command.aliases.joined(separator: ", ")
        customCommandUsesCurrentApp = command.appScope != nil
        customCommandEnabled = command.isEnabled
    }

    private func resetCustomCommandForm() {
        editingCustomCommandID = nil
        customCommandTitle = ""
        customCommandKind = .open
        customCommandPayload = ""
        customCommandAliases = ""
        customCommandUsesCurrentApp = false
        customCommandEnabled = true
    }

    private func customCommandSubtitle(_ command: CustomCommand) -> String {
        let scope = command.appScope ?? "All Apps"
        return "\(command.kind.displayName) · \(scope)"
    }

    private func historyIconName(for entry: CommandHistoryEntry) -> String {
        entry.commandID.hasPrefix("custom:") ? "terminal" : "clock.arrow.circlepath"
    }

    private func historyTitle(for entry: CommandHistoryEntry) -> String {
        if entry.commandID.hasPrefix("custom:"),
           let command = viewModel.customCommands.first(where: { "custom:\($0.id)" == entry.commandID }) {
            return command.title
        }

        if entry.commandID.hasPrefix("menu:") {
            let parts = entry.commandID.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
            if parts.count == 3 {
                return String(parts[2]).replacingOccurrences(of: "/", with: " > ")
            }
        }

        return entry.commandID
    }

    private func historySubtitle(for entry: CommandHistoryEntry) -> String {
        var parts = ["Used \(entry.usageCount) \(entry.usageCount == 1 ? "time" : "times")"]

        if let lastUsedAt = entry.lastUsedAt {
            parts.append("Last used \(Self.historyDateFormatter.string(from: lastUsedAt))")
        }

        if entry.isFavorite {
            parts.append("Favorite")
        }

        return parts.joined(separator: " · ")
    }

    private func appName(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
              let application = ApplicationBundleInspector().application(at: url)
        else {
            return bundleID
        }

        return application.name
    }

    private static let historyDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}

#Preview {
    SettingsView()
}

private enum SettingsTab: CaseIterable {
    case general
    case appRules
    case menuRules
    case commands
    case search

    var title: String {
        switch self {
        case .general:
            "General"
        case .appRules:
            "Apps"
        case .menuRules:
            "Menu Filter"
        case .commands:
            "Commands"
        case .search:
            "History"
        }
    }

    var subtitle: String {
        switch self {
        case .general:
            "Palette shortcuts and display"
        case .appRules:
            "Per-app behavior rules"
        case .menuRules:
            "Hide noisy menu commands"
        case .commands:
            "Local custom actions"
        case .search:
            "Usage and ranking"
        }
    }

    var badge: String {
        switch self {
        case .general:
            "Palette"
        case .appRules:
            "Rules"
        case .menuRules:
            "Clean Up"
        case .commands:
            "Local"
        case .search:
            "Local"
        }
    }

    var iconName: String {
        switch self {
        case .general:
            "gearshape.fill"
        case .appRules:
            "macwindow"
        case .menuRules:
            "line.3.horizontal.decrease.circle.fill"
        case .commands:
            "terminal.fill"
        case .search:
            "clock.arrow.circlepath"
        }
    }
}

private struct SettingsSidebarButton: View {
    let tab: SettingsTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Image(systemName: tab.iconName)
                        .font(.system(size: 15, weight: .heavy))
                }
                .frame(width: 22, height: 22, alignment: .center)

                Text(tab.title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                Spacer()
            }
            .foregroundStyle(isSelected ? Color.white : SettingsTheme.text)
            .padding(.horizontal, 13)
            .frame(height: 42)
            .background(isSelected ? SettingsTheme.sidebarSelected : SettingsTheme.paperLight.opacity(0.36))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? Color.white.opacity(0.35) : SettingsTheme.border.opacity(0.22), lineWidth: 1.4)
            }
            .shadow(color: isSelected ? SettingsTheme.inputShadow : .clear, radius: 0, x: 0, y: isSelected ? 3 : 0)
        }
        .buttonStyle(.plain)
    }
}

private struct SettingsIcon: View {
    let name: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(SettingsTheme.mintLight)

            Image(systemName: name)
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(SettingsTheme.mint)
                .frame(width: 18, height: 18, alignment: .center)
        }
        .frame(width: 30, height: 30, alignment: .center)
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(SettingsTheme.border.opacity(0.28), lineWidth: 1.2)
            }
    }
}

private struct IslandSegmentedPicker<Value: Hashable, Label: View>: View {
    let values: [Value]
    @Binding var selection: Value
    let label: (Value) -> Label

    init(
        _ values: [Value],
        selection: Binding<Value>,
        @ViewBuilder label: @escaping (Value) -> Label
    ) {
        self.values = values
        _selection = selection
        self.label = label
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(values, id: \.self) { value in
                Button {
                    selection = value
                } label: {
                    label(value)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .foregroundStyle(selection == value ? Color.white : SettingsTheme.text)
                        .background(selection == value ? SettingsTheme.mint : Color.clear)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(SettingsTheme.paper)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .stroke(SettingsTheme.border.opacity(0.36), lineWidth: 1.5)
        }
        .shadow(color: SettingsTheme.inputShadow, radius: 0, x: 0, y: 3)
    }
}

private struct IslandToggle: View {
    let title: String
    @Binding var isOn: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                switchBody

                Text(title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(SettingsTheme.text)
                    .lineLimit(1)

                Spacer(minLength: 8)
            }
            .padding(12)
            .background(SettingsTheme.paperWarm.opacity(0.58))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var switchBody: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? SettingsTheme.switchOn : SettingsTheme.switchOff)
                .frame(width: 52, height: 28)
                .overlay {
                    Capsule()
                        .stroke(isOn ? SettingsTheme.success : SettingsTheme.inputBorder, lineWidth: 2)
                }
                .shadow(color: isOn ? SettingsTheme.successDark : SettingsTheme.buttonShadow, radius: 0, x: 0, y: 3)

            Circle()
                .fill(SettingsTheme.paperLight)
                .frame(width: 21, height: 21)
                .padding(.horizontal, 4)
                .shadow(color: SettingsTheme.buttonShadow.opacity(0.7), radius: 0, x: 0, y: 2)
        }
        .frame(width: 52, height: 32)
    }
}

private struct IslandButtonStyle: ButtonStyle {
    enum Role {
        case primary
        case secondary
        case danger
    }

    @Environment(\.isEnabled) private var isEnabled
    let role: Role
    let compact: Bool

    init(role: Role, compact: Bool = false) {
        self.role = role
        self.compact = compact
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 14, weight: .heavy, design: .rounded))
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? 14 : 18)
            .frame(height: compact ? 34 : 42)
            .background(background)
            .clipShape(Capsule())
            .overlay {
                Capsule()
                    .stroke(border.opacity(isEnabled ? 0.7 : 0.25), lineWidth: 1.6)
            }
            .shadow(color: shadow.opacity(isEnabled ? 1 : 0.3), radius: 0, x: 0, y: configuration.isPressed ? 1 : 4)
            .offset(y: configuration.isPressed ? 2 : 0)
            .opacity(isEnabled ? 1 : 0.48)
    }

    private var background: Color {
        switch role {
        case .primary:
            SettingsTheme.honey
        case .secondary:
            SettingsTheme.paperLight
        case .danger:
            SettingsTheme.coralLight
        }
    }

    private var foreground: Color {
        switch role {
        case .primary, .secondary:
            SettingsTheme.text
        case .danger:
            SettingsTheme.coral
        }
    }

    private var border: Color {
        switch role {
        case .primary:
            SettingsTheme.honeyShadow
        case .secondary:
            SettingsTheme.border
        case .danger:
            SettingsTheme.coral
        }
    }

    private var shadow: Color {
        switch role {
        case .primary:
            SettingsTheme.honeyShadow
        case .secondary:
            SettingsTheme.buttonShadow
        case .danger:
            SettingsTheme.coralShadow
        }
    }
}

private struct IslandIconButtonStyle: ButtonStyle {
    enum Role {
        case secondary
        case danger
    }

    let role: Role

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(foreground)
            .frame(width: 32, height: 32)
            .background(background)
            .clipShape(Circle())
            .overlay {
                Circle()
                    .stroke(border.opacity(0.45), lineWidth: 1.4)
            }
            .shadow(color: shadow, radius: 0, x: 0, y: configuration.isPressed ? 1 : 3)
            .offset(y: configuration.isPressed ? 2 : 0)
    }

    private var foreground: Color {
        switch role {
        case .secondary:
            SettingsTheme.text
        case .danger:
            SettingsTheme.coral
        }
    }

    private var background: Color {
        switch role {
        case .secondary:
            SettingsTheme.paperLight
        case .danger:
            SettingsTheme.coralLight
        }
    }

    private var border: Color {
        switch role {
        case .secondary:
            SettingsTheme.border
        case .danger:
            SettingsTheme.coral
        }
    }

    private var shadow: Color {
        switch role {
        case .secondary:
            SettingsTheme.buttonShadow
        case .danger:
            SettingsTheme.coralShadow
        }
    }
}

private struct SettingsBackground: View {
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(
                colors: [
                    SettingsTheme.paper,
                    SettingsTheme.paperWarm,
                    SettingsTheme.mintWash
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: "leaf.fill")
                .font(.system(size: 130, weight: .bold))
                .foregroundStyle(SettingsTheme.mint.opacity(0.055))
                .rotationEffect(.degrees(-18))
                .offset(x: -38, y: -18)
        }
    }
}

private enum SettingsTheme {
    static let paper = Color(red: 248.0 / 255.0, green: 248.0 / 255.0, blue: 240.0 / 255.0)
    static let paperWarm = Color(red: 247.0 / 255.0, green: 243.0 / 255.0, blue: 223.0 / 255.0)
    static let paperLight = Color(red: 255.0 / 255.0, green: 253.0 / 255.0, blue: 242.0 / 255.0)
    static let mintWash = Color(red: 230.0 / 255.0, green: 249.0 / 255.0, blue: 246.0 / 255.0)
    static let title = Color(red: 121.0 / 255.0, green: 79.0 / 255.0, blue: 39.0 / 255.0)
    static let text = Color(red: 114.0 / 255.0, green: 93.0 / 255.0, blue: 66.0 / 255.0)
    static let secondary = Color(red: 138.0 / 255.0, green: 123.0 / 255.0, blue: 102.0 / 255.0)
    static let placeholder = Color(red: 142.0 / 255.0, green: 130.0 / 255.0, blue: 109.0 / 255.0)
    static let border = Color(red: 159.0 / 255.0, green: 146.0 / 255.0, blue: 125.0 / 255.0)
    static let inputBorder = Color(red: 196.0 / 255.0, green: 184.0 / 255.0, blue: 158.0 / 255.0)
    static let inputShadow = Color(red: 212.0 / 255.0, green: 201.0 / 255.0, blue: 180.0 / 255.0)
    static let buttonShadow = Color(red: 189.0 / 255.0, green: 174.0 / 255.0, blue: 160.0 / 255.0)
    static let cardShadow = Color(red: 107.0 / 255.0, green: 92.0 / 255.0, blue: 67.0 / 255.0)
    static let mint = Color(red: 25.0 / 255.0, green: 200.0 / 255.0, blue: 185.0 / 255.0)
    static let mintLight = Color(red: 230.0 / 255.0, green: 249.0 / 255.0, blue: 246.0 / 255.0)
    static let sidebarSelected = Color(red: 183.0 / 255.0, green: 198.0 / 255.0, blue: 229.0 / 255.0)
    static let honey = Color(red: 247.0 / 255.0, green: 205.0 / 255.0, blue: 103.0 / 255.0)
    static let honeyLight = Color(red: 255.0 / 255.0, green: 242.0 / 255.0, blue: 202.0 / 255.0)
    static let honeyShadow = Color(red: 224.0 / 255.0, green: 184.0 / 255.0, blue: 0.0 / 255.0)
    static let coral = Color(red: 224.0 / 255.0, green: 90.0 / 255.0, blue: 90.0 / 255.0)
    static let coralLight = Color(red: 255.0 / 255.0, green: 233.0 / 255.0, blue: 227.0 / 255.0)
    static let coralShadow = Color(red: 201.0 / 255.0, green: 68.0 / 255.0, blue: 68.0 / 255.0)
    static let switchOn = Color(red: 134.0 / 255.0, green: 214.0 / 255.0, blue: 122.0 / 255.0)
    static let switchOff = Color(red: 212.0 / 255.0, green: 201.0 / 255.0, blue: 180.0 / 255.0)
    static let success = Color(red: 111.0 / 255.0, green: 186.0 / 255.0, blue: 44.0 / 255.0)
    static let successDark = Color(red: 90.0 / 255.0, green: 158.0 / 255.0, blue: 30.0 / 255.0)
}

private extension AppBehaviorRule {
    var displayName: String {
        switch self {
        case .enabled:
            "Enabled"
        case .disabled:
            "Disabled"
        case .auto:
            "Auto"
        }
    }
}

private extension MenuBlacklistMode {
    var displayName: String {
        switch self {
        case .excludeSelf:
            "Hide Item Only"
        case .excludeChildren:
            "Hide Submenus"
        case .excludeSelfAndChildren:
            "Hide Item and Submenus"
        }
    }
}

private extension CustomCommandKind {
    var displayName: String {
        switch self {
        case .shellScript:
            "Shell"
        case .appleScript:
            "AppleScript"
        case .open:
            "Open"
        case .shortcut:
            "Shortcut"
        }
    }

    var iconName: String {
        switch self {
        case .shellScript:
            "terminal"
        case .appleScript:
            "scroll"
        case .open:
            "folder"
        case .shortcut:
            "bolt"
        }
    }
}
