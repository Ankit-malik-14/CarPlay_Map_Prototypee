//
//  DirectionsPanel.swift
//  CarPlay_Map_Prototypee
//
//  Travel mode, route options (avoid tolls / highways) and alternate routes.
//

import SwiftUI
import MapKit

struct DirectionsPanel: View {
    @Environment(MapModel.self) private var model
    @Environment(\.clayPalette) private var palette

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 18) {
            PanelHeader(title: "Directions",
                        subtitle: "From you to \(model.place?.name ?? "destination") 💫",
                        onClose: model.closeDirections)

            HStack(spacing: 8) {
                ForEach(TransportMode.allCases) { mode in
                    ModeTile(mode: mode, isSelected: model.transport == mode) { model.transport = mode }
                }
                if model.transport == .driving {
                    Menu {
                        Toggle("Avoid Tolls", isOn: $model.avoidTolls)
                        Toggle("Avoid Highways", isOn: $model.avoidHighways)
                    } label: {
                        SoftLabel("Route Options", icon: "sliders-horizontal")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(palette.ink)
                            .frame(width: ClaySize.control, height: ClaySize.control)
                            .clayCircle(depth: 0.6)
                    }
                    .menuActionDismissBehavior(.disabled)
                }
            }
            .padding(.horizontal, 20)

            content
        }
        .onChange(of: model.transport) { model.requestRoutes() }
        .onChange(of: model.avoidTolls) { model.requestRoutes() }
        .onChange(of: model.avoidHighways) { model.requestRoutes() }
    }

    @ViewBuilder
    private var content: some View {
        if model.isRouting {
            ProgressView()
                .tint(palette.accentInk)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.routeError {
            ClayEmptyState(icon: "path", title: error, message: model.routeErrorHint ?? "",
                           action: ("Try again", model.requestRoutes))
        } else if let eta = model.transitETA {
            transitCard(eta: eta)
        } else {
            // unslop-anything-ignore unvirtualized-list -- MapKit returns at most ~3 alternate routes.
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(Array(model.routes.enumerated()), id: \.offset) { index, route in
                        RouteCard(route: route,
                                  isSelected: index == model.selectedRouteIndex,
                                  isFastest: index == 0 && model.routes.count > 1,
                                  onSelect: { model.selectedRouteIndex = index },
                                  onGo: {
                                      model.selectedRouteIndex = index
                                      model.startNavigation()
                                  })
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
                .padding(.bottom, 24)
            }
        }
    }

    private func transitCard(eta: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Format.duration(eta))
                .font(.title.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(palette.ink)
            Text("Estimated by public transit 🚋 Step-by-step transit directions open in Apple Maps.")
                .font(.subheadline)
                .foregroundStyle(palette.inkSoft)
            Button(action: model.openInAppleMaps) {
                SoftLabel("Open in Apple Maps", icon: "map-trifold")
                    .frame(maxWidth: .infinity)
                    .frame(height: ClaySize.button)
            }
            .buttonStyle(.clay(.accent))
        }
        .padding(18)
        .clay()
        .padding(.horizontal, 20)
    }
}

/// One travel mode; the chosen one takes the theme accent.
private struct ModeTile: View {
    let mode: TransportMode
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                SoftIcon(mode.symbol)
                Text(mode.label).font(.caption2.weight(.bold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: ClaySize.chip)
        }
        .buttonStyle(.clay(isSelected ? .accent : .surface, shape: .rounded))
        .accessibilityLabel(mode.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct RouteCard: View {
    let route: MKRoute
    let isSelected: Bool
    let isFastest: Bool
    let onSelect: () -> Void
    let onGo: () -> Void
    @Environment(\.clayPalette) private var palette

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Format.duration(route.expectedTravelTime))
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
                Text("\(Format.distance(route.distance)) · via \(route.name)")
                    .font(.subheadline)
                    .foregroundStyle(palette.inkSoft)
                    .lineLimit(1)
                if isFastest {
                    Text("Fastest route ⚡️")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.accentInk)
                }
                if route.hasTolls {
                    SoftLabel("Tolls", icon: "currency-circle-dollar", size: ClaySize.iconSmall)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.inkSoft)
                }
                ForEach(route.advisoryNotices, id: \.self) { notice in
                    SoftLabel(notice, icon: "warning", size: ClaySize.iconSmall)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.inkSoft)
                }
            }
            Spacer(minLength: 0)
            Button(action: onGo) {
                Text("GO")
                    .font(.headline.weight(.heavy))
                    .frame(width: 64, height: ClaySize.button)
            }
            .buttonStyle(.clay(.accent))
        }
        .padding(16)
        .clay()
        .overlay {
            RoundedRectangle(cornerRadius: ClaySize.cardRadius, style: .continuous)
                .strokeBorder(isSelected ? palette.accent : .clear, lineWidth: 3)
        }
        .contentShape(.rect(cornerRadius: ClaySize.cardRadius))
        .onTapGesture(perform: onSelect)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction(named: "Start navigation", onGo)
    }
}
