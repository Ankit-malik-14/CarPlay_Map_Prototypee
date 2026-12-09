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

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 16) {
            PanelHeader(title: "Directions",
                        subtitle: "From My Location to \(model.place?.name ?? "destination")",
                        onClose: model.closeDirections)

            HStack(spacing: 8) {
                Picker("Travel mode", selection: $model.transport) {
                    ForEach(TransportMode.allCases) { mode in
                        Label(mode.label, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if model.transport == .driving {
                    Menu {
                        Toggle("Avoid Tolls", isOn: $model.avoidTolls)
                        Toggle("Avoid Highways", isOn: $model.avoidHighways)
                    } label: {
                        Label("Route Options", systemImage: "slider.horizontal.3")
                            .labelStyle(.iconOnly)
                            .frame(width: 44, height: 32)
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.routeError {
            ContentUnavailableView {
                Label(error, systemImage: "point.topleft.down.to.point.bottomright.curvepath")
            } description: {
                Text(model.routeErrorHint ?? "")
            } actions: {
                Button("Try Again", action: model.requestRoutes)
                    .buttonStyle(.bordered)
            }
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
                .padding(.bottom, 24)
            }
        }
    }

    private func transitCard(eta: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Format.duration(eta))
                .font(.title.weight(.bold))
                .monospacedDigit()
            Text("Estimated by public transit. Step-by-step transit directions open in Apple Maps.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button(action: model.openInAppleMaps) {
                Label("Open in Apple Maps", systemImage: "map.fill")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .padding(.horizontal, 20)
    }
}

private struct RouteCard: View {
    let route: MKRoute
    let isSelected: Bool
    let isFastest: Bool
    let onSelect: () -> Void
    let onGo: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Format.duration(route.expectedTravelTime))
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                Text("\(Format.distance(route.distance)) · via \(route.name)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if isFastest {
                    Text("Fastest route")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                }
                if route.hasTolls {
                    Label("Tolls", systemImage: "dollarsign.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                ForEach(route.advisoryNotices, id: \.self) { notice in
                    Label(notice, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            Button("GO", action: onGo)
                .font(.headline)
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
        }
        .padding(16)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
        }
        .contentShape(.rect(cornerRadius: 16))
        .onTapGesture(perform: onSelect)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction(named: "Start navigation", onGo)
    }
}
