//
//  NavigationPanel.swift
//  CarPlay_Map_Prototypee
//
//  Turn-by-turn: the maneuver banner (top of the map) and the trip bar (sheet).
//

import SwiftUI

/// The screen's signature element: one large, glanceable instruction.
struct ManeuverBanner: View {
    @Environment(MapModel.self) private var model

    var body: some View {
        let arrived = model.hasArrived
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                Image(systemName: arrived ? "flag.checkered" : Navigation.symbol(for: model.currentInstruction))
                    .font(.largeTitle.weight(.bold))
                    .imageScale(.large)
                    .frame(minWidth: 56)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    if !arrived, let distance = model.distanceToNextManeuver {
                        Text(Format.distance(distance))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    Text(arrived ? "You have arrived" : model.currentInstruction)
                        .font(.title3.weight(.semibold))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(16)

            if !arrived, let next = model.nextInstruction {
                HStack(spacing: 8) {
                    Text("Then")
                    Image(systemName: Navigation.symbol(for: next))
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.2))
            }
        }
        .foregroundStyle(.white)
        .background(Color.accentColor.gradient, in: .rect(cornerRadius: 24))
        .clipShape(.rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .animation(.smooth, value: model.stepIndex)
        .accessibilityElement(children: .combine)
    }
}

struct NavigationPanel: View {
    @Environment(MapModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                if let time = model.remainingTime {
                    Text(Date.now.addingTimeInterval(time), format: .dateTime.hour().minute())
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                    Text("arrival")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let time = model.remainingTime, let distance = model.remainingDistance {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.duration(time)).font(.headline).monospacedDigit()
                    Text(Format.distance(distance)).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)

            Button(model.voiceGuidance ? "Mute Voice" : "Unmute Voice",
                   systemImage: model.voiceGuidance ? "speaker.wave.2.fill" : "speaker.slash.fill") {
                model.voiceGuidance.toggle()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .controlSize(.large)

            Button("Recenter", systemImage: "location.north.line.fill", action: model.recenterNavigation)
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .controlSize(.large)

            Button("End", action: model.endNavigation)
                .font(.headline)
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
