import SwiftUI
import UniformTypeIdentifiers

struct ApplicationsSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var selectedMenuCandidateID = ""
    @State private var blacklistMode: MenuBlacklistMode = .excludeSelf

    private let behaviors: [AppBehaviorRule] = [.enabled, .auto, .disabled]

    var body: some View {
        Form {
            currentApplicationSection
            savedRulesSection
            menuFilterSection
        }
        .formStyle(.grouped)
        .onAppear(perform: selectDefaultCandidate)
        .onChange(of: viewModel.menuRuleCandidates) { _, _ in selectDefaultCandidate() }
    }

    // MARK: Current app

    @ViewBuilder
    private var currentApplicationSection: some View {
        Section("Current App") {
            if let app = viewModel.currentApplication {
                HStack(spacing: 12) {
                    if let icon = SettingsFormatting.appIcon(for: app.bundleID) {
                        Image(nsImage: icon).resizable().frame(width: 32, height: 32)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).font(.headline)
                        Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Picker("Behavior", selection: .deferred(
                    get: { viewModel.currentBehavior },
                    set: { viewModel.setBehaviorForCurrentApplication($0) }
                )) {
                    ForEach(behaviors, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(viewModel.currentBehavior.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if !viewModel.hotKeyConflicts.isEmpty {
                    Label(
                        "This app also uses the palette shortcut (\(viewModel.hotKeyConflicts.joined(separator: ", "))).",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.callout)
                    .foregroundStyle(MacCueTheme.warning)
                }
            } else {
                Text("Open Settings from the palette in an app to configure it here.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Saved rules

    private var savedRulesSection: some View {
        Section {
            if viewModel.appBehaviorSettings.isEmpty {
                Text("No per-app rules yet. Apps use the default behavior.")
                    .foregroundStyle(.secondary)
            }
            ForEach(viewModel.appBehaviorSettings) { setting in
                HStack {
                    if let icon = SettingsFormatting.appIcon(for: setting.bundleID) {
                        Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                    }
                    Text(SettingsFormatting.appName(for: setting.bundleID))
                    Spacer()
                    Picker("", selection: .deferred(
                        get: { setting.behavior },
                        set: { viewModel.setBehavior($0, for: setting.bundleID) }
                    )) {
                        ForEach(behaviors, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Button {
                        viewModel.removeBehavior(for: setting.bundleID)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove rule")
                }
            }
        } header: {
            HStack {
                Text("App Rules")
                Spacer()
                Button("Add App…", action: chooseApplication)
                    .buttonStyle(.borderless)
            }
        }
    }

    // MARK: Menu filter

    @ViewBuilder
    private var menuFilterSection: some View {
        Section {
            if viewModel.currentApplication == nil {
                Text("Menu filters apply to the current app.").foregroundStyle(.secondary)
            } else if viewModel.menuRuleCandidates.isEmpty {
                Text("No menus loaded for this app yet.").foregroundStyle(.secondary)
            } else {
                Picker("Menu item", selection: $selectedMenuCandidateID) {
                    ForEach(viewModel.menuRuleCandidates) { candidate in
                        Text(candidate.title).tag(candidate.id)
                    }
                }
                Picker("Mode", selection: $blacklistMode) {
                    ForEach(MenuBlacklistMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Button("Hide") {
                    viewModel.addBlacklistRuleForCurrentApplication(candidateID: selectedMenuCandidateID, mode: blacklistMode)
                }
                .disabled(selectedMenuCandidateID.isEmpty)
            }

            ForEach(viewModel.menuBlacklistRules) { rule in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.targetPath.joined(separator: " › "))
                        Text("\(rule.appScope.map(SettingsFormatting.appName(for:)) ?? "All apps") · \(rule.mode.displayName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        viewModel.removeBlacklistRule(id: rule.id)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Show again")
                }
            }
        } header: {
            Text("Menu Filter")
        } footer: {
            Text("Hidden menu items never appear in the palette.")
        }
    }

    private func selectDefaultCandidate() {
        if !viewModel.menuRuleCandidates.contains(where: { $0.id == selectedMenuCandidateID }) {
            selectedMenuCandidateID = viewModel.menuRuleCandidates.first?.id ?? ""
        }
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.title = "Choose Application"
        panel.prompt = "Add"
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        guard panel.runModal() == .OK,
              let url = panel.url,
              let application = ApplicationBundleInspector().application(at: url)
        else {
            return
        }
        viewModel.setBehavior(.disabled, for: application.bundleID)
    }
}
