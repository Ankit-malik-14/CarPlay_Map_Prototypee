//
//  Clay.swift
//  CarPlay_Map_Prototypee
//
//  The app's design system: soft claymorphism that follows the map theme. Each theme gives
//  the interface ONE palette (`ClayPalette`): a pastel accent for the primary action and
//  selected states, a deep accent for accent text/icons, a faint wash for the sheet, and
//  theme-tinted text. Everything else is white. Button fills are limited to surface /
//  accent / destructive, and every size comes from `ClaySize`, so screens stay uniform.
//  Icons are Phosphor duotone (MIT, see SoftIcons-LICENSE-Phosphor.txt).
//

import SwiftUI
import UIKit

// MARK: - Palette (follows the map theme)

struct ClayPalette {
    let accent: Color     // pastel fill: primary action, selected state
    let accentInk: Color  // deep accent: accent text and icons, toggles
    let wash: Color       // sheet background, row bubbles
    let ink: Color        // text and icons
    let inkSoft: Color    // secondary text

    static let classic = ClayPalette(accent: (0xFFB8D4, 0x8C4568), accentInk: (0xB2386F, 0xFF9CC6),
                                     wash: (0xFFF4F8, 0x21151F), ink: (0x5B2A4A, 0xFBE7F1), inkSoft: (0x86506F, 0xD6B4C7))

    init(accent: (UInt32, UInt32), accentInk: (UInt32, UInt32), wash: (UInt32, UInt32),
         ink: (UInt32, UInt32), inkSoft: (UInt32, UInt32)) {
        self.accent = Clay.dynamic(light: accent.0, dark: accent.1)
        self.accentInk = Clay.dynamic(light: accentInk.0, dark: accentInk.1)
        self.wash = Clay.dynamic(light: wash.0, dark: wash.1)
        self.ink = Clay.dynamic(light: ink.0, dark: ink.1)
        self.inkSoft = Clay.dynamic(light: inkSoft.0, dark: inkSoft.1)
    }
}

extension MapTheme {
    /// The interface palette for this map theme (light, dark).
    var clay: ClayPalette {
        switch self {
        case .classic, .strawberry:
            .classic
        case .matcha:
            ClayPalette(accent: (0xCFE5B6, 0x4C6B3A), accentInk: (0x4A7A2E, 0xB9DE96),
                        wash: (0xF5F9EF, 0x171D14), ink: (0x2F4423, 0xE8F2DD), inkSoft: (0x5D7450, 0xB5C7A8))
        case .christmas:
            ClayPalette(accent: (0xC6E2CF, 0x2F5A3E), accentInk: (0x1F6B3A, 0x9FD7B0),
                        wash: (0xF4F9F6, 0x141C17), ink: (0x233B2B, 0xE4F1E8), inkSoft: (0x587061, 0xAFC4B6))
        case .halloween:
            ClayPalette(accent: (0xFFD3B3, 0x8A4A22), accentInk: (0xB9551B, 0xFFB98A),
                        wash: (0xFFF6EF, 0x1F1712), ink: (0x4A2A1A, 0xF7E7DC), inkSoft: (0x80583F, 0xCDB09C))
        case .diwali:
            ClayPalette(accent: (0xFFE2A0, 0x7A5A14), accentInk: (0x9A6206, 0xFFD27A),
                        wash: (0xFFF9EC, 0x1E1910), ink: (0x4A3410, 0xF8EED8), inkSoft: (0x80683A, 0xCFBE97))
        }
    }
}

extension EnvironmentValues {
    @Entry var clayPalette: ClayPalette = .classic
}

// MARK: - Sizes (one scale for every screen)

enum ClaySize {
    static let iconSmall: CGFloat = 16   // inline with caption text
    static let icon: CGFloat = 20        // in round buttons and rows
    static let iconLarge: CGFloat = 24   // in action tiles and map controls
    static let control: CGFloat = 48     // every round button (≥ 44 pt touch target)
    static let button: CGFloat = 48      // pill button height
    static let tile: CGFloat = 64        // action tile height (icon + label)
    static let bubble: CGFloat = 40      // row emoji bubble
    static let chip: CGFloat = 56        // category bubble
    static let controlRadius: CGFloat = 20
    static let cardRadius: CGFloat = 24
}

// MARK: - Fixed colors

enum Clay {
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x2B2129) // cards, neutral buttons
    static let destructive = dynamic(light: 0xFF9DB6, dark: 0xA8475F)

    fileprivate static let highlight = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, darkAlpha: 0.10)
    fileprivate static let shade = dynamic(light: 0xC9A0B4, dark: 0x000000)

    static func dynamic(light: UInt32, dark: UInt32, darkAlpha: CGFloat = 1) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark).withAlphaComponent(darkAlpha)
                : UIColor(hex: light)
        })
    }
}

// MARK: - Clay surface

private struct ClaySurface<S: Shape>: ViewModifier {
    let fill: Color
    let shape: S
    var depth: CGFloat = 1
    var isPressed = false

    func body(content: Content) -> some View {
        content.background {
            shape
                .fill(fill
                    .shadow(.inner(color: Clay.highlight.opacity(0.8), radius: 3 * depth, x: -2 * depth, y: -2 * depth))
                    .shadow(.inner(color: Clay.shade.opacity(0.25), radius: 5 * depth, x: 2 * depth, y: 3 * depth)))
                .shadow(color: Clay.shade.opacity(isPressed ? 0.12 : 0.24),
                        radius: (isPressed ? 3 : 10) * depth, x: 0, y: (isPressed ? 1 : 6) * depth)
        }
    }
}

extension View {
    /// A puffy clay card. `depth` < 1 for small or nested pieces.
    func clay(_ fill: Color = Clay.surface, cornerRadius: CGFloat = ClaySize.cardRadius, depth: CGFloat = 1) -> some View {
        modifier(ClaySurface(fill: fill, shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), depth: depth))
    }

    func clayCircle(_ fill: Color = Clay.surface, depth: CGFloat = 1) -> some View {
        modifier(ClaySurface(fill: fill, shape: Circle(), depth: depth))
    }

    /// Pressed-in clay, for inputs (the search field): inner shadows only, no lift.
    func clayInset(_ fill: Color = Clay.surface, cornerRadius: CGFloat = ClaySize.controlRadius) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(fill
                    .shadow(.inner(color: Clay.shade.opacity(0.3), radius: 4, x: 2, y: 2))
                    .shadow(.inner(color: Clay.highlight.opacity(0.9), radius: 3, x: -2, y: -2)))
        }
    }
}

// MARK: - Buttons

/// Squishy clay button. Fill is a role, not a color, so the palette stays small.
struct ClayButtonStyle: ButtonStyle {
    enum Fill { case surface, accent, destructive }
    enum Shape { case capsule, circle, rounded }

    var fill: Fill = .surface
    var shape: Shape = .capsule

    func makeBody(configuration: Configuration) -> some View {
        ClayButtonBody(configuration: configuration, fill: fill, shape: shape)
    }
}

private struct ClayButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let fill: ClayButtonStyle.Fill
    let shape: ClayButtonStyle.Shape
    @Environment(\.clayPalette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let pressed = configuration.isPressed
        let color: Color = switch fill {
        case .surface: Clay.surface
        case .accent: palette.accent
        case .destructive: Clay.destructive
        }
        let depth: CGFloat = fill == .surface ? 0.6 : 0.8
        let label = configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(palette.ink)
        Group {
            switch shape {
            case .capsule:
                label.modifier(ClaySurface(fill: color, shape: Capsule(), depth: depth, isPressed: pressed))
            case .circle:
                label.modifier(ClaySurface(fill: color, shape: Circle(), depth: depth, isPressed: pressed))
            case .rounded:
                label.modifier(ClaySurface(fill: color, shape: RoundedRectangle(cornerRadius: ClaySize.controlRadius, style: .continuous),
                                           depth: depth, isPressed: pressed))
            }
        }
        .opacity(isEnabled ? 1 : 0.45)
        .scaleEffect(pressed ? 0.94 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: pressed)
    }
}

extension ButtonStyle where Self == ClayButtonStyle {
    static func clay(_ fill: ClayButtonStyle.Fill = .surface, shape: ClayButtonStyle.Shape = .capsule) -> ClayButtonStyle {
        ClayButtonStyle(fill: fill, shape: shape)
    }
}

/// Scale-only press feedback for content that already draws its own clay.
struct SquishStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

// MARK: - Icons & marks

/// A soft, rounded Phosphor duotone icon from the asset catalog ("soft-<name>"), tinted by
/// the foreground style and scaled with the user's text size.
struct SoftIcon: View {
    let name: String
    var size: CGFloat = ClaySize.icon
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    init(_ name: String, size: CGFloat = ClaySize.icon) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image("soft-\(name)")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size * scale, height: size * scale)
            .accessibilityHidden(true)
    }
}

/// A label with a soft icon: works with `.labelStyle(.iconOnly)` like SF Symbol labels.
struct SoftLabel: View {
    let title: String
    let icon: String
    var size: CGFloat = ClaySize.icon

    init(_ title: String, icon: String, size: CGFloat = ClaySize.icon) {
        self.title = title
        self.icon = icon
        self.size = size
    }

    var body: some View {
        Label { Text(title) } icon: { SoftIcon(icon, size: size) }
    }
}

/// A round icon-only clay button: the one size used for every round control.
struct ClayIconButton: View {
    let title: String
    let icon: String
    var fill: ClayButtonStyle.Fill = .surface
    let action: () -> Void

    init(_ title: String, icon: String, fill: ClayButtonStyle.Fill = .surface, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.fill = fill
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            SoftLabel(title, icon: icon)
                .labelStyle(.iconOnly)
                .frame(width: ClaySize.control, height: ClaySize.control)
        }
        .buttonStyle(.clay(fill, shape: .circle))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // fixed-size circle
    }
}

/// An emoji in a soft bubble tinted with the theme wash: the leading mark for list rows.
struct EmojiBubble: View {
    let emoji: String
    @Environment(\.clayPalette) private var palette

    var body: some View {
        Text(emoji)
            .font(.title3)
            .frame(width: ClaySize.bubble, height: ClaySize.bubble)
            .clayCircle(palette.wash, depth: 0.4)
            .accessibilityHidden(true)
    }
}

/// A soft icon in the same bubble as `EmojiBubble`: for interface rows (saved, alerts),
/// so emoji stay reserved for places.
struct IconBubble: View {
    let icon: String
    var size: CGFloat = ClaySize.bubble
    @Environment(\.clayPalette) private var palette

    var body: some View {
        SoftIcon(icon, size: size * 0.5)
            .foregroundStyle(palette.accentInk)
            .frame(width: size, height: size)
            .clayCircle(palette.wash, depth: 0.4)
    }
}
