import SwiftUI

struct AboutSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    private static let repositoryURL = URL(string: "https://github.com/lzhgus/MacCue")!

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image("SettingsAppIcon")
                .resizable()
                .frame(width: 92, height: 92)
                .accessibilityHidden(true)
            Text("MacCue").font(.system(size: 22, weight: .semibold))
            Text("Every Mac app deserves a command palette.")
                .foregroundStyle(.secondary)
            Text(version)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            Button("Check for Updates…") { viewModel.checkForUpdates() }
                .disabled(!viewModel.canCheckForUpdates)

            HStack(spacing: 16) {
                Link("GitHub", destination: Self.repositoryURL)
                Link("Report an Issue", destination: Self.repositoryURL.appendingPathComponent("issues/new"))
                Link("MIT License", destination: Self.repositoryURL.appendingPathComponent("blob/main/LICENSE"))
            }
            .font(.callout)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
