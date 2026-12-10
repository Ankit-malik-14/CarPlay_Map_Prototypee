//
//  MapSettingsView.swift
//  CarPlay_Map_Prototypee
//
//  Map options: map type, theme, 3D buildings and place icons.
//

import SwiftUI

struct MapSettingsView: View {
    @Environment(MapModel.self) private var model
    @Environment(VoiceGuide.self) private var voice
    @Environment(\.dismiss) private var dismiss
    @Environment(\.clayPalette) private var palette
    @AppStorage("mapTheme") private var theme: MapTheme = .classic

    var body: some View {
        @Bindable var model = model
        // unslop-anything-ignore unvirtualized-list -- a fixed handful of options, not a data list.
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text("Your map 🎀")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(palette.ink)
                    Spacer()
                    Button { dismiss() } label: {
                        Text("Done").padding(.horizontal, 20).frame(height: ClaySize.button)
                    }
                    .buttonStyle(.clay(.accent))
                }

                HStack(spacing: 8) {
                    ForEach(MapType.allCases) { type in
                        MapTypeTile(type: type, isSelected: model.mapType == type) { model.mapType = type }
                    }
                }

                section("Theme") {
                    ForEach(MapTheme.allCases.filter { !$0.isFestive }) { option in
                        ThemeRow(theme: option, isSelected: theme == option) { theme = option }
                    }
                }

                section("Festive ✨") {
                    ForEach(MapTheme.allCases.filter(\.isFestive)) { option in
                        ThemeRow(theme: option, isSelected: theme == option) { theme = option }
                    }
                }

                section("Navigation voice") {
                    ForEach(VoicePersona.allCases) { persona in
                        PersonaRow(persona: persona, isSelected: voice.persona == persona,
                                   isNatural: voice.naturalVoicesReady) {
                            voice.persona = persona
                            voice.preview(persona)
                        }
                    }
                    Text(voice.naturalVoicesReady
                         ? "Tap a voice to hear it. Voices are generated on this iPhone, nothing is sent online."
                         : "Tap a voice to hear it. Natural voices are still loading, so the built-in voice is used for now.")
                        .font(.footnote)
                        .foregroundStyle(palette.inkSoft)
                        .padding(.horizontal, 4)
                }

                section("Details") {
                    Toggle("3D buildings & landmarks", isOn: $model.shows3D)
                        .disabled(model.mapType == .satellite || model.mapType == .hybrid)
                        .clayToggleRow(palette)
                    Toggle("Place emoji", isOn: $model.showsPointsOfInterest)
                        .disabled(model.mapType == .satellite)
                        .clayToggleRow(palette)
                    Text("Satellite imagery has no labels or place emoji. Use Hybrid to see both.")
                        .font(.footnote)
                        .foregroundStyle(palette.inkSoft)
                        .padding(.horizontal, 4)
                }
            }
            .padding(20)
        }
        .background(palette.wash)
        .onDisappear { voice.stop() }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 4)
            content()
        }
    }
}

private extension View {
    func clayToggleRow(_ palette: ClayPalette) -> some View {
        font(.body.weight(.semibold))
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: ClaySize.tile)
            .clay(cornerRadius: ClaySize.controlRadius, depth: 0.6)
    }
}

private struct ThemeRow: View {
    let theme: MapTheme
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.clayPalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                swatch
                Text(theme.label).font(.body.weight(.semibold))
                Spacer()
                if isSelected {
                    SoftIcon("check").foregroundStyle(palette.accentInk)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: ClaySize.tile)
        }
        .buttonStyle(.clay(isSelected ? .accent : .surface, shape: .rounded))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// A preview of that theme's own accent, so each row shows what you'll get.
    private var swatch: some View {
        Circle()
            .fill(theme.clay.accent)
            .overlay(Circle().fill(theme.clay.accentInk).padding(11))
            .frame(width: ClaySize.bubble, height: ClaySize.bubble)
            .accessibilityHidden(true)
    }
}

private struct PersonaRow: View {
    let persona: VoicePersona
    let isSelected: Bool
    let isNatural: Bool
    let action: () -> Void
    @Environment(\.clayPalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: persona.symbol)
                    .font(.body.weight(.semibold))
                    .frame(width: ClaySize.bubble)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(persona.label).font(.body.weight(.semibold))
                    Text(detail).font(.subheadline).opacity(0.75)
                }
                Spacer()
                if isSelected {
                    SoftIcon("check").foregroundStyle(palette.accentInk)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: ClaySize.tile)
        }
        .buttonStyle(.clay(isSelected ? .accent : .surface, shape: .rounded))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Plays a sample")
    }

    /// The summary plus the voice actually speaking, so two personas sharing a voice is visible.
    private var detail: String {
        if isNatural { return "\(persona.summary) · \(persona.naturalVoiceName)" }
        guard let name = persona.voiceName else { return persona.summary }
        return "\(persona.summary) · \(name)"
    }
}

private struct MapTypeTile: View {
    let type: MapType
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                SoftIcon(type.symbol, size: ClaySize.iconLarge)
                Text(type.label).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(height: ClaySize.tile + 8)
        }
        .buttonStyle(.clay(isSelected ? .accent : .surface, shape: .rounded))
        .accessibilityLabel(type.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
