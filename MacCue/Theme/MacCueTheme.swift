import AppKit
import SwiftUI

/// Graphite & Vermilion design tokens. Every color is dynamic: it resolves per appearance
/// (light, dark and their Increased Contrast variants), so views never branch on color scheme.
enum MacCueTheme {
    // MARK: Surfaces

    static let canvas = dynamic(light: 0xF5F5F4, dark: 0x191A1C)
    static let surface = dynamic(light: 0xFCFCFB, dark: 0x242527)
    static let surfaceElevated = dynamic(light: 0xFFFFFF, dark: 0x303134)

    // MARK: Text

    static let textPrimary = dynamic(light: 0x1C1D1F, dark: 0xF2F2F3, highContrastLight: 0x000000, highContrastDark: 0xFFFFFF)
    static let textSecondary = dynamic(light: 0x626367, dark: 0xB1B2B6, highContrastLight: 0x45464A, highContrastDark: 0xD4D5D8)
    static let textTertiary = dynamic(light: 0x737478, dark: 0x98999E, highContrastLight: 0x56575B, highContrastDark: 0xC0C1C5)

    // MARK: Accent

    static let accent = dynamic(light: 0xD94A2B, dark: 0xFF795C, highContrastLight: 0xB9361B, highContrastDark: 0xFF9178)
    static let accentReadable = dynamic(light: 0xB9361B, dark: 0xFF9178, highContrastLight: 0x9A2A12, highContrastDark: 0xFFA894)
    static let selectionFill = dynamic(light: 0xFBE7E1, dark: 0x492E29)

    // MARK: Translucent fills

    static let hoverFill = dynamic(light: .black, lightAlpha: 0.04, dark: .white, darkAlpha: 0.06)
    static let divider = dynamic(light: .black, lightAlpha: 0.09, dark: .white, darkAlpha: 0.10, highContrastBoost: 2)
    static let keycapFill = dynamic(light: .black, lightAlpha: 0.05, dark: .white, darkAlpha: 0.08)
    static let keycapBorder = dynamic(light: .black, lightAlpha: 0.09, dark: .white, darkAlpha: 0.12, highContrastBoost: 2)

    /// Tint laid over the palette's blur. Light mode stays mostly opaque so a dark wallpaper
    /// cannot turn the panel gray; dark mode lets more of the desktop through.
    static let paletteBackdropTint = dynamic(
        light: NSColor(hex: 0xFCFCFB), lightAlpha: 0.82,
        dark: NSColor(hex: 0x191A1C), darkAlpha: 0.58,
        highContrastBoost: 1.25
    )

    /// 0.5pt top-lit rim for floating surfaces.
    static let edgeHighlight = LinearGradient(
        colors: [
            dynamic(light: .white, lightAlpha: 0.80, dark: .white, darkAlpha: 0.18),
            dynamic(light: .white, lightAlpha: 0.10, dark: .white, darkAlpha: 0.04),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    // MARK: Status

    static let danger = Color.red
    static let success = Color.green
    static let warning = Color.orange

    // MARK: Typography (SF Pro / SF Mono)

    enum Font {
        static let searchField = SwiftUI.Font.system(size: 20, weight: .regular)
        static let subtitle = SwiftUI.Font.system(size: 12, weight: .regular)
        static let keycap = SwiftUI.Font.system(size: 11.5, weight: .medium, design: .monospaced)
        static let sectionHeader = SwiftUI.Font.system(size: 11, weight: .semibold)
        static let footer = SwiftUI.Font.system(size: 11, weight: .medium)

        static func commandTitle(_ density: PaletteDensity) -> SwiftUI.Font {
            .system(size: density == .compact ? 13 : 14, weight: .medium)
        }
    }

    // MARK: Metrics

    enum Metrics {
        static let paletteWidth: CGFloat = 660
        static let paletteCornerRadius: CGFloat = 18
        static let rowCornerRadius: CGFloat = 8
        static let keycapCornerRadius: CGFloat = 4
    }

    // MARK: Appearance

    /// `nil` follows the system appearance.
    static func nsAppearance(for mode: PaletteAppearanceMode) -> NSAppearance? {
        switch mode {
        case .system:
            return nil
        case .light:
            return NSAppearance(named: .aqua)
        case .dark:
            return NSAppearance(named: .darkAqua)
        }
    }

    // MARK: - Dynamic color construction

    private static func dynamic(
        light: UInt32,
        dark: UInt32,
        highContrastLight: UInt32? = nil,
        highContrastDark: UInt32? = nil
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            switch variant(of: appearance) {
            case .light: return NSColor(hex: light)
            case .dark: return NSColor(hex: dark)
            case .highContrastLight: return NSColor(hex: highContrastLight ?? light)
            case .highContrastDark: return NSColor(hex: highContrastDark ?? dark)
            }
        })
    }

    private static func dynamic(
        light: NSColor,
        lightAlpha: CGFloat,
        dark: NSColor,
        darkAlpha: CGFloat,
        highContrastBoost: CGFloat = 1
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            switch variant(of: appearance) {
            case .light: return light.withAlphaComponent(lightAlpha)
            case .dark: return dark.withAlphaComponent(darkAlpha)
            case .highContrastLight: return light.withAlphaComponent(min(lightAlpha * highContrastBoost, 1))
            case .highContrastDark: return dark.withAlphaComponent(min(darkAlpha * highContrastBoost, 1))
            }
        })
    }

    enum AppearanceVariant {
        case light, dark, highContrastLight, highContrastDark
    }

    static func variant(of appearance: NSAppearance) -> AppearanceVariant {
        let match = appearance.bestMatch(from: [
            .aqua,
            .darkAqua,
            .accessibilityHighContrastAqua,
            .accessibilityHighContrastDarkAqua,
        ])

        switch match {
        case .darkAqua: return .dark
        case .accessibilityHighContrastAqua: return .highContrastLight
        case .accessibilityHighContrastDarkAqua: return .highContrastDark
        default: return .light
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - Window material

/// Native translucent palette backdrop: Liquid Glass on macOS 26+, a popover
/// `NSVisualEffectView` on 14/15, and an opaque surface when Reduce Transparency is on.
struct PaletteVisualEffectBackground: View {
    var cornerRadius: CGFloat = MacCueTheme.Metrics.paletteCornerRadius

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        Group {
            if reduceTransparency {
                shape.fill(MacCueTheme.surface)
            } else {
                material(in: shape)
            }
        }
        .overlay {
            shape.strokeBorder(MacCueTheme.edgeHighlight, lineWidth: 0.5)
        }
    }

    @ViewBuilder
    private func material(in shape: RoundedRectangle) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            shape
                .fill(MacCueTheme.paletteBackdropTint)
                .glassEffect(.regular, in: shape)
        } else {
            legacyMaterial(in: shape)
        }
#else
        legacyMaterial(in: shape)
#endif
    }

    private func legacyMaterial(in shape: RoundedRectangle) -> some View {
        VisualEffectView(material: .popover)
            .overlay(MacCueTheme.paletteBackdropTint)
            .clipShape(shape)
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}

// MARK: - Shared components

/// Low-contrast SF Mono keycaps for a formatted shortcut such as "⌘⇧N".
struct KeycapRow: View {
    let shortcut: String
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(MenuShortcutFormatter.displayTokens(for: shortcut).enumerated()), id: \.offset) { _, token in
                Keycap(token, size: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shortcut)
    }
}

struct Keycap: View {
    let token: String
    var size: CGFloat

    init(_ token: String, size: CGFloat = 18) {
        self.token = token
        self.size = size
    }

    var body: some View {
        Text(token)
            .font(size > 24 ? .system(size: size * 0.5, weight: .medium, design: .monospaced) : MacCueTheme.Font.keycap)
            .foregroundStyle(MacCueTheme.textSecondary)
            .padding(.horizontal, token.count > 1 ? 5 : 0)
            .frame(minWidth: size, minHeight: size)
            .background(
                RoundedRectangle(cornerRadius: MacCueTheme.Metrics.keycapCornerRadius, style: .continuous)
                    .fill(MacCueTheme.keycapFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MacCueTheme.Metrics.keycapCornerRadius, style: .continuous)
                    .strokeBorder(MacCueTheme.keycapBorder, lineWidth: 0.5)
            )
    }
}
