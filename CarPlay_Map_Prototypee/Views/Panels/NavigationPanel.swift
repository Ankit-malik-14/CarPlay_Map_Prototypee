//
//  NavigationPanel.swift
//  CarPlay_Map_Prototypee
//
//  Turn-by-turn: the maneuver banner (top of the map) and the trip bar (sheet).
//

import SwiftUI

/// The screen's signature element: one large, glanceable instruction on the accent card.
struct ManeuverBanner: View {
    @Environment(MapModel.self) private var model
    @Environment(\.clayPalette) private var palette

    var body: some View {
        let arrived = model.hasArrived
        let rerouting = model.isRerouting && !arrived
        let icon = arrived ? "flag-checkered" : rerouting ? "arrows-clockwise" : Navigation.symbol(for: model.currentInstruction)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 16) {
                SoftIcon(icon, size: 36)
                    .frame(width: ClaySize.tile, height: ClaySize.tile)
                    .clayCircle(depth: 0.6)
                VStack(alignment: .leading, spacing: 2) {
                    if !arrived, !rerouting, let distance = model.distanceToNextManeuver {
                        Text(Format.distance(distance))
                            .font(.largeTitle.weight(.heavy))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    Text(arrived ? "You made it! 🎉" : rerouting ? "Finding a new route…" : model.currentInstruction)
                        .font(.title3.weight(.bold))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            if !arrived, !rerouting, let next = model.nextInstruction {
                HStack(spacing: 8) {
                    Text("Then")
                    SoftIcon(Navigation.symbol(for: next), size: ClaySize.iconSmall)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.inkSoft)
            }
        }
        .foregroundStyle(palette.ink)
        .padding(16)
        .clay(palette.accent, cornerRadius: 28)
        .animation(.smooth, value: model.stepIndex)
        .animation(.smooth, value: rerouting)
        .accessibilityElement(children: .combine)
    }
}

struct NavigationPanel: View {
    @Environment(MapModel.self) private var model
    @Environment(\.clayPalette) private var palette

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                if let time = model.remainingTime {
                    Text(Date.now.addingTimeInterval(time), format: .dateTime.hour().minute())
                        .font(.title2.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    Text("arrival")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.inkSoft)
                }
            }
            if let time = model.remainingTime, let distance = model.remainingDistance {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.duration(time)).font(.headline).monospacedDigit().foregroundStyle(palette.ink)
                    Text(Format.distance(distance)).font(.caption.weight(.semibold)).foregroundStyle(palette.inkSoft)
                }
            }
            Spacer(minLength: 0)

            ClayIconButton(model.voiceGuidance ? "Mute Voice" : "Unmute Voice",
                           icon: model.voiceGuidance ? "speaker-high" : "speaker-slash") {
                model.voiceGuidance.toggle()
            }
            ClayIconButton("Recenter", icon: "navigation-arrow", action: model.recenterNavigation)

            Button(action: model.endNavigation) {
                Text("End")
                    .font(.headline.weight(.heavy))
                    .frame(width: 64, height: ClaySize.button)
            }
            .buttonStyle(.clay(.destructive))
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
