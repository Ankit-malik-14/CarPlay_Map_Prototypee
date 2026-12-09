//
//  MapTheme.swift
//  CarPlay_Map_Prototypee
//
//  Color themes for the map. MapKit has no custom map styling, so a theme recolors the
//  rendered map with three layers:
//    1. `.saturation` blend with gray: strips Apple's beige land, green parks and blue water
//       down to neutral grays, so the theme isn't fighting the base palette.
//    2. `.color` blend with `hue`: gives the grays the theme's hue while keeping each pixel's
//       lightness. Whites stay white, light grays get a faint undertone, dark labels turn deep.
//    3. A light white veil (light mode): lifts everything toward paper so the result reads as
//       an undertone, not a colored wash.
//

import SwiftUI

enum MapTheme: String, CaseIterable, Identifiable {
    case classic, matcha, strawberry, christmas, halloween, diwali
    var id: String { rawValue }

    var label: String {
        switch self {
        case .classic: "Classic"
        case .matcha: "Matcha"
        case .strawberry: "Strawberry"
        case .christmas: "Christmas"
        case .halloween: "Halloween"
        case .diwali: "Diwali"
        }
    }

    /// Festive themes are listed in their own picker section.
    var isFestive: Bool { [.christmas, .halloween, .diwali].contains(self) }

    /// One hue per theme (the blend can't do two). Deep enough that labels, the darkest pixels,
    /// land on a readable shade of it.
    var hue: Color? {
        switch self {
        case .classic: nil
        case .matcha: Color(hex: 0x3F7F2E)     // leaf green
        case .strawberry: Color(hex: 0xC8336A) // raspberry
        case .christmas: Color(hex: 0x1F6B3A)  // pine
        case .halloween: Color(hex: 0xE0651B)  // pumpkin
        case .diwali: Color(hex: 0xE39B0B)     // marigold
        }
    }

    /// Tuned by simulating the blend on real map screenshots against a light, gray-based
    /// reference: an undertone over neutral grays, not a colored wash. Dark mode skips the veil
    /// (it would gray out the dark map) and keeps the hue faint; stronger reads as a saturated wash.
    func hueStrength(for scheme: ColorScheme) -> Double {
        switch (self, scheme) {
        case (_, .dark): 0.2
        case (.diwali, _): 0.65 // gold is pale; at 0.6 it reads as beige
        default: 0.6
        }
    }

    func veilStrength(for scheme: ColorScheme) -> Double {
        switch (self, scheme) {
        case (_, .dark): 0
        case (.christmas, _): 0.38 // extra white for a snowy base
        case (.diwali, _): 0.25
        default: 0.28
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// The recolor layers. Each is a separate overlay so its blend mode composites onto the map
/// beneath it (inside one ZStack they would only blend with each other).
struct MapThemeModifier: ViewModifier {
    let theme: MapTheme
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .overlay { if theme.hue != nil { layer(.gray, blend: .saturation) } }
            .overlay { if let hue = theme.hue { layer(hue, opacity: theme.hueStrength(for: colorScheme), blend: .color) } }
            .overlay { if theme.hue != nil { layer(.white, opacity: theme.veilStrength(for: colorScheme), blend: .normal) } }
            .animation(.smooth(duration: 0.4), value: theme)
    }

    private func layer(_ color: Color, opacity: Double = 1, blend: BlendMode) -> some View {
        Rectangle()
            .fill(color)
            .opacity(opacity)
            .blendMode(blend)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

extension View {
    func mapTheme(_ theme: MapTheme) -> some View {
        modifier(MapThemeModifier(theme: theme))
    }
}
