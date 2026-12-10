//
//  MapPins.swift
//  CarPlay_Map_Prototypee
//
//  The app's own pins: plain SwiftUI views that Mapbox places on the map as view
//  annotations (with collision hiding, so dense areas stay readable).
//

import SwiftUI

/// A place icon (restaurant, hospital, park ...) in the theme's style, with its name below
/// when zoomed in. The icon's center sits on the coordinate (see `MapScreen.iconCentered`).
struct PlacePin: View {
    let glyph: PlaceGlyph
    let name: String
    let accessibilityCategory: String
    let tint: Color
    var showsLabel = false
    var isSelected = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.clayPalette) private var palette

    static let size: CGFloat = 30

    var body: some View {
        VStack(spacing: 2) {
            badge
                .frame(width: Self.size, height: Self.size)
                .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                .scaleEffect(isSelected ? 1.3 : 1)
            if showsLabel {
                Text(name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(colorScheme == .dark ? .white : tint)
                    .lineLimit(1)
                    .frame(maxWidth: 120)
                    .shadow(color: colorScheme == .dark ? .black : .white, radius: 1)
                    .shadow(color: colorScheme == .dark ? .black : .white, radius: 1)
            }
        }
        .animation(.snappy, value: isSelected)
        .dynamicTypeSize(...DynamicTypeSize.large) // fixed-size map icon, like Apple's own
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(accessibilityCategory)")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var badge: some View {
        switch glyph {
        case .symbol(let name):
            // Soft icon (asset "soft-<name>") in a little clay bubble.
            Image("soft-\(name)")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .padding(7)
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clayCircle(tint, depth: 0.4)
        case .emoji(let emoji):
            // Bare emoji, no badge; the pin's shadow keeps it readable on any map color.
            Text(emoji)
                .font(.title2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Small dot for measuring points.
struct MeasureDot: View {
    @Environment(\.clayPalette) private var palette

    var body: some View {
        Circle()
            .fill(.white)
            .stroke(palette.accentInk, lineWidth: 3)
            .frame(width: 14, height: 14)
            .accessibilityHidden(true)
    }
}
