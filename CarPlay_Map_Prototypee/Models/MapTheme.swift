//
//  MapTheme.swift
//  CarPlay_Map_Prototypee
//
//  Map themes. Each theme sets the map's own colors and label font through Mapbox's
//  Standard style (land, roads, water, parks, labels), so it can do what a color filter
//  can't: roads tinted darker than the land, two-color festive palettes, serif labels.
//  Place emoji per theme come from `PlaceIcons`.
//

import SwiftUI
import UIKit
import MapboxMaps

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

    /// Festive themes are listed in their own picker section and swap in festive emoji.
    var isFestive: Bool { [.christmas, .halloween, .diwali].contains(self) }

    /// The theme's signature color: icon badges, label text and the picker swatch.
    var hue: Color? {
        guard let palette else { return nil }
        return Color(uiColor: palette.accent)
    }

    /// Light-mode map colors. Land stays near-white; roads and labels carry the theme, like a
    /// printed city map. `nil` for Classic keeps Mapbox's own colors.
    var palette: Palette? {
        switch self {
        case .classic:
            nil
        case .matcha:
            Palette(land: 0xF5F8EF, buildings: 0xE9EFDF, greenspace: 0xDCE9C8, water: 0xD9E8E1,
                    roads: 0xDCE7C6, trunks: 0xC4D8A6, motorways: 0xA7C585,
                    roadLabels: 0x5E7D45, placeLabels: 0x3E5A2C, accent: 0x4F8A35, font: .ebGaramond)
        case .strawberry:
            Palette(land: 0xFDF4F7, buildings: 0xF8E5EC, greenspace: 0xF6DCE6, water: 0xEBDDF1,
                    roads: 0xF6CADA, trunks: 0xF1B2C9, motorways: 0xEC97B6,
                    roadLabels: 0xB0577F, placeLabels: 0x8B2E5A, accent: 0xC8336A, font: .frankRuhlLibre)
        case .christmas:
            // Snow land, candy-cane roads, pine parks and labels: red AND green.
            Palette(land: 0xF8FBF9, buildings: 0xECF1EE, greenspace: 0xCFE3D4, water: 0xDCEAF2,
                    roads: 0xF5D0D0, trunks: 0xEBA3A3, motorways: 0xD9534F,
                    roadLabels: 0xA8323E, placeLabels: 0x1F6B3A, accent: 0x1F6B3A, font: .alegreya)
        case .halloween:
            // Parchment land, pumpkin roads, misty purple water and witchy purple labels.
            Palette(land: 0xF7F0E6, buildings: 0xEDE2D3, greenspace: 0xE4DCC9, water: 0xDCD5E8,
                    roads: 0xF4CDA6, trunks: 0xEDAA6C, motorways: 0xE07A2B,
                    roadLabels: 0xB45A1C, placeLabels: 0x4B2A5E, accent: 0xE0651B, font: .faustina)
        case .diwali:
            // Warm ivory land, marigold roads, rose water, deep maroon labels.
            Palette(land: 0xFFF8EC, buildings: 0xFBEDD5, greenspace: 0xF2E4B9, water: 0xF6DDD0,
                    roads: 0xF8DA95, trunks: 0xF3BE52, motorways: 0xEBA21C,
                    roadLabels: 0xA9661A, placeLabels: 0x8A3B12, accent: 0xE39B0B, font: .spectral)
        }
    }

    /// The Mapbox style for this theme. Mapbox's own place labels are always off: the app
    /// draws its own place icons on every theme.
    func mapStyle(type: MapType, isDark: Bool, shows3D: Bool) -> MapboxMaps.MapStyle {
        let light: StandardLightPreset = isDark ? .night : .day
        let font = palette?.font
        switch type {
        case .satellite:
            return .standardSatellite(lightPreset: light, font: font, showPointOfInterestLabels: false,
                                      showRoadsAndTransit: false)
        case .hybrid:
            return .standardSatellite(lightPreset: light, font: font, showPointOfInterestLabels: false)
        case .standard, .muted:
            let theme: StandardTheme = type == .muted ? .faded : .default
            guard let palette else {
                return .standard(theme: theme, lightPreset: light, showPointOfInterestLabels: false, show3dObjects: shows3D)
            }
            return .standard(
                theme: theme, lightPreset: light, font: palette.font,
                showPointOfInterestLabels: false, show3dObjects: shows3D,
                colorBuildings: StyleColor(palette.buildings),
                colorGreenspace: StyleColor(palette.greenspace),
                colorLand: StyleColor(palette.land),
                colorMotorways: StyleColor(palette.motorways),
                colorPlaceLabels: StyleColor(palette.placeLabels),
                colorRoadLabels: StyleColor(palette.roadLabels),
                colorRoads: StyleColor(palette.roads),
                colorTrunks: StyleColor(palette.trunks),
                colorWater: StyleColor(palette.water)
            )
        }
    }
}

struct Palette {
    let land, buildings, greenspace, water, roads, trunks, motorways, roadLabels, placeLabels, accent: UIColor
    let font: StandardFont

    init(land: UInt32, buildings: UInt32, greenspace: UInt32, water: UInt32, roads: UInt32, trunks: UInt32,
         motorways: UInt32, roadLabels: UInt32, placeLabels: UInt32, accent: UInt32, font: StandardFont) {
        self.land = UIColor(hex: land)
        self.buildings = UIColor(hex: buildings)
        self.greenspace = UIColor(hex: greenspace)
        self.water = UIColor(hex: water)
        self.roads = UIColor(hex: roads)
        self.trunks = UIColor(hex: trunks)
        self.motorways = UIColor(hex: motorways)
        self.roadLabels = UIColor(hex: roadLabels)
        self.placeLabels = UIColor(hex: placeLabels)
        self.accent = UIColor(hex: accent)
        self.font = font
    }
}

/// How a pin's badge is drawn.
enum PlaceGlyph: Equatable {
    case symbol(String)  // SF Symbol, white on the tint
    case emoji(String)   // full-color emoji on a white badge
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }
}
