import SwiftUI

struct OnboardingView: View {
    @ObservedObject var viewModel: OnboardingViewModel
    let onOpenAccessibilitySettings: () -> Void
    let onSetUpLater: () -> Void
    let onTryMacCue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch viewModel.step {
            case .needsAccessibility:
                permissionStep
            case .ready:
                readyStep
            }
        }
        .padding(32)
        .frame(width: 440, height: 420)
        .background(MacCueTheme.canvas)
        .foregroundStyle(MacCueTheme.textPrimary)
    }

    private var permissionStep: some View {
        VStack(spacing: 16) {
            Image("SettingsAppIcon")
                .resizable()
                .frame(width: 84, height: 84)
                .accessibilityHidden(true)

            Text("Welcome to MacCue")
                .font(.system(size: 22, weight: .semibold))

            Text("MacCue reads the menu bar of the app you're using so you can search and run any command from the keyboard. macOS needs your permission for that in Accessibility settings.")
                .font(.system(size: 13))
                .foregroundStyle(MacCueTheme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Label("Menus are read on demand and never leave your Mac.", systemImage: "lock")
                .font(.system(size: 12))
                .foregroundStyle(MacCueTheme.textTertiary)

            Spacer(minLength: 0)

            Button(action: onOpenAccessibilitySettings) {
                Text("Open Accessibility Settings")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(MacCueTheme.accent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)

            Button("Set Up Later", action: onSetUpLater)
                .buttonStyle(.plain)
                .foregroundStyle(MacCueTheme.textSecondary)

            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Waiting for permission…")
            }
            .font(.system(size: 11))
            .foregroundStyle(MacCueTheme.textTertiary)
        }
    }

    private var readyStep: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(MacCueTheme.success)
                .accessibilityHidden(true)

            Text("You're ready")
                .font(.system(size: 22, weight: .semibold))

            Text("Press this shortcut in any app to open its command palette.")
                .font(.system(size: 13))
                .foregroundStyle(MacCueTheme.textSecondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                ForEach(Array(viewModel.hotKeyKeycaps.enumerated()), id: \.offset) { _, token in
                    Keycap(token, size: 44)
                }
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.hotKeyDescription ?? "Shift Command P")

            Toggle("Launch MacCue at login", isOn: Binding(
                get: { viewModel.launchAtLoginEnabled },
                set: { viewModel.setLaunchAtLogin($0) }
            ))
            .toggleStyle(.checkbox)

            if let error = viewModel.launchAtLoginError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(MacCueTheme.danger)
            }

            Spacer(minLength: 0)

            Button(action: onTryMacCue) {
                Text("Try MacCue")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(MacCueTheme.accent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
    }
}
