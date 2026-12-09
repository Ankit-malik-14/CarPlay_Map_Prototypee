//
//  MapSettingsView.swift
//  CarPlay_Map_Prototypee
//
//  Map style options: type, emphasis, realistic elevation (3D), traffic and POIs.
//

import SwiftUI

struct MapSettingsView: View {
    @Environment(MapModel.self) private var model
    @Environment(VoiceGuide.self) private var voice
    @Environment(\.dismiss) private var dismiss
    @AppStorage("mapTheme") private var theme: MapTheme = .classic

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        ForEach(MapType.allCases) { type in
                            MapTypeTile(type: type, isSelected: model.mapType == type) {
                                model.mapType = type
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                }

                Section("Theme") {
                    ForEach(MapTheme.allCases.filter { !$0.isFestive }) { option in
                        ThemeRow(theme: option, isSelected: theme == option) { theme = option }
                    }
                }

                Section("Festive") {
                    ForEach(MapTheme.allCases.filter(\.isFestive)) { option in
                        ThemeRow(theme: option, isSelected: theme == option) { theme = option }
                    }
                }

                Section {
                    ForEach(VoicePersona.allCases) { persona in
                        PersonaRow(persona: persona, isSelected: voice.persona == persona,
                                   isNatural: voice.naturalVoicesReady) {
                            voice.persona = persona
                            voice.preview(persona)
                        }
                    }
                } header: {
                    Text("Navigation Voice")
                } footer: {
                    Text(voice.naturalVoicesReady
                         ? "Tap a voice to hear it. Voices are generated on this iPhone, nothing is sent online."
                         : "Tap a voice to hear it. Natural voices are still loading, so the built-in voice is used for now.")
                }

                Section {
                    Toggle("3D Terrain & Buildings", isOn: $model.realisticElevation)
                    Toggle("Traffic", isOn: $model.showsTraffic)
                        .disabled(model.mapType == .satellite)
                    Toggle("Points of Interest", isOn: $model.showsPointsOfInterest)
                        .disabled(model.mapType == .satellite)
                } footer: {
                    Text("Satellite imagery has no traffic or place labels. Use Hybrid to see both.")
                }
            }
            .onDisappear { voice.stop() }
            .navigationTitle("Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct ThemeRow: View {
    let theme: MapTheme
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                swatch
                Text(theme.label).foregroundStyle(.primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The theme's undertone and its deep hue as a split disc; Classic shows the plain map paper.
    private var swatch: some View {
        ZStack {
            Circle().fill(.white)
            Circle().fill(theme.hue?.opacity(0.18) ?? Color(.systemGray5))
            Circle()
                .trim(from: 0.5, to: 1)
                .fill(theme.hue ?? Color(.systemGray3))
                .rotationEffect(.degrees(-45))
        }
        .frame(width: 36, height: 36)
        .overlay(Circle().strokeBorder(.separator, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

private struct PersonaRow: View {
    let persona: VoicePersona
    let isSelected: Bool
    let isNatural: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: persona.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(persona.label).foregroundStyle(.primary)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
            VStack(spacing: 8) {
                Image(systemName: type.symbol)
                    .font(.title2)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(isSelected ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.quaternary),
                                in: .rect(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
                    }
                Text(type.label)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
            }
            .foregroundStyle(isSelected ? Color.accentColor : .primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
