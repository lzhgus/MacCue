import Foundation

/// `maccue://` deep links for Shortcuts, scripts and automation.
///
/// - `maccue://palette`, `maccue://open` — show the command palette
/// - `maccue://settings[?tab=general|appearance|applications|commands|searchHistory|about]`
enum MacCueURLRoute: Equatable {
    case palette
    case settings(SettingsTab)

    static let scheme = "maccue"

    /// `nil` for other schemes and unknown destinations. Matching is case-insensitive; an
    /// unknown or missing tab opens General.
    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else {
            return nil
        }

        // `maccue://settings` puts the destination in the host; `maccue:settings` and
        // `maccue:///settings` put it in the path.
        let destination = (components.host?.isEmpty == false ? components.host! : components.path)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .lowercased()

        switch destination {
        case "palette", "open":
            self = .palette
        case "settings", "preferences":
            let tabName = components.queryItems?.first { $0.name.lowercased() == "tab" }?.value
            self = .settings(tabName.flatMap(Self.tab(named:)) ?? .general)
        default:
            return nil
        }
    }

    static func tab(named name: String) -> SettingsTab? {
        let normalized = name.lowercased().filter { $0.isLetter }
        return SettingsTab.allCases.first { $0.rawValue.lowercased() == normalized }
            ?? (normalized == "history" || normalized == "search" ? .searchHistory : nil)
    }
}
