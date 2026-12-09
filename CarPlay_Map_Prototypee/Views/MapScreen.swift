//
//  MapScreen.swift
//  CarPlay_Map_Prototypee
//
//  The one screen: a full-bleed map with a persistent bottom sheet, like Apple Maps.
//  Map gestures: tap a POI or pin to open it, long-press to drop a pin, tap to add
//  points while measuring.
//

import SwiftUI
import SwiftData
import MapKit

struct MapScreen: View {
    @Environment(MapModel.self) private var model
    @Environment(LocationManager.self) private var location
    @Environment(GeofenceMonitor.self) private var geofences
    @Query(sort: \SavedPlace.createdAt, order: .reverse) private var savedPlaces: [SavedPlace]
    @Namespace private var mapScope
    @AppStorage("mapTheme") private var theme: MapTheme = .classic

    var body: some View {
        @Bindable var model = model
        MapReader { proxy in
            Map(position: $model.cameraPosition, selection: $model.selection, scope: mapScope) {
                mapContent
            }
            .mapStyle(model.mapStyle)
            .mapTheme(theme)
            .mapControls {
                MapScaleView()
            }
            .mapFeatureSelectionDisabled { _ in model.isMeasuring || model.panel == .navigating }
            .onMapCameraChange(frequency: .onEnd) { model.visibleRegion = $0.region }
            .mapCameraKeyframeAnimator(trigger: model.flyoverTrigger) { camera in
                KeyframeTrack(\MapCamera.centerCoordinate) {
                    CubicKeyframe(model.flyoverCenter, duration: 2)
                }
                KeyframeTrack(\MapCamera.distance) {
                    CubicKeyframe(700, duration: 2)
                    LinearKeyframe(700, duration: 14)
                }
                KeyframeTrack(\MapCamera.pitch) {
                    CubicKeyframe(70, duration: 2)
                    LinearKeyframe(70, duration: 14)
                }
                KeyframeTrack(\MapCamera.heading) {
                    CubicKeyframe(camera.heading, duration: 2)
                    LinearKeyframe(camera.heading + 120, duration: 14 / 3)
                    LinearKeyframe(camera.heading + 240, duration: 14 / 3)
                    LinearKeyframe(camera.heading + 360, duration: 14 / 3)
                }
            }
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                guard model.isMeasuring, let coordinate = proxy.convert(tap.location, from: .local) else { return }
                model.measurePoints.append(coordinate)
            })
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.5)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onEnded { value in
                        guard case .second(true, let drag?) = value, !model.isMeasuring, model.panel != .navigating,
                              let coordinate = proxy.convert(drag.location, from: .local) else { return }
                        model.dropPin(at: coordinate)
                    }
            )
        }
        .overlay(alignment: .topTrailing) {
            if model.panel != .navigating { controls }
        }
        .overlay(alignment: .top) { topOverlay }
        .mapScope(mapScope) // must wrap the overlays, or the scoped controls never link to the map
        .sheet(isPresented: .constant(true)) {
            PanelHost()
                .presentationDetents(model.detents, selection: $model.detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationContentInteraction(.scrolls)
                .interactiveDismissDisabled()
        }
        .task { await geofences.run() }
        .onChange(of: location.location) { _, newLocation in model.locationDidUpdate(newLocation) }
        .onChange(of: model.selection) { _, selection in
            Task { await model.handle(selection, saved: savedPlaces) }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: model.droppedPin?.latitude)
        .onChange(of: geofences.arrivalMessage) { _, message in
            if let message { model.toast = message }
        }
    }

    // MARK: - Map content

    @MapContentBuilder
    private var mapContent: some MapContent {
        UserAnnotation()

        ForEach(Array(model.searchResults.enumerated()), id: \.offset) { index, item in
            Marker(item: item)
                .tint(PlaceCategory(item.pointOfInterestCategory)?.color ?? .red)
                .tag(MapSelection(PinID.result(index)))
        }

        ForEach(savedPlaces) { place in
            Marker(place.name, systemImage: "star.fill", coordinate: place.coordinate)
                .tint(.yellow)
                .tag(MapSelection(PinID.saved(place.persistentModelID)))
        }

        if let pin = model.droppedPin {
            Marker("Dropped Pin", systemImage: "mappin", coordinate: pin)
                .tint(.red)
                .tag(MapSelection(PinID.dropped))
        }

        ForEach(geofences.geofences) { fence in
            MapCircle(center: fence.center, radius: fence.radius)
                .foregroundStyle(Color.accentColor.opacity(0.15))
                .stroke(Color.accentColor, lineWidth: 1.5)
        }

        // Alternates first so the selected route draws on top.
        ForEach(Array(model.routes.enumerated()), id: \.offset) { index, route in
            if index != model.selectedRouteIndex {
                MapPolyline(route.polyline)
                    .stroke(.gray.opacity(0.55), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            }
        }
        if let route = model.selectedRoute {
            MapPolyline(route.polyline)
                .stroke(.blue, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
        }

        if model.isMeasuring {
            if model.measurePoints.count >= 3 {
                MapPolygon(coordinates: model.measurePoints)
                    .foregroundStyle(.orange.opacity(0.18))
            }
            if model.measurePoints.count >= 2 {
                MapPolyline(coordinates: model.measurePoints)
                    .stroke(.orange, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [8, 6]))
            }
            ForEach(Array(model.measurePoints.enumerated()), id: \.offset) { _, point in
                Annotation("", coordinate: point) {
                    Circle()
                        .fill(.white)
                        .stroke(.orange, lineWidth: 3)
                        .frame(width: 14, height: 14)
                }
                .annotationTitles(.hidden)
            }
        }
    }

    // MARK: - Floating controls

    /// One column of matching glass circles: our buttons plus the scoped system controls.
    private var controls: some View {
        VStack(spacing: 8) {
            Button("Map Options", systemImage: model.mapType.symbol) { model.isShowingSettings = true }
                .mapOverlayButton()
            // Scoped system controls draw no background outside the Map, so they get the same glass circle.
            MapUserLocationButton(scope: mapScope)
                .mapOverlayCircle()
            MapPitchToggle(scope: mapScope)
                .mapOverlayCircle()
            Button(model.isMeasuring ? "Stop Measuring" : "Measure", systemImage: "ruler", action: model.toggleMeasuring)
                .mapOverlayButton(activeTint: model.isMeasuring ? .orange : nil)
            MapCompass(scope: mapScope)
        }
        .padding(.trailing, 16)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var topOverlay: some View {
        VStack(spacing: 12) {
            if model.panel == .navigating {
                ManeuverBanner()
            } else if model.isMeasuring {
                MeasureHUD()
                    .padding(.trailing, 72) // clear the control column
            }
            if let toast = model.toast {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .glassEffect(in: .capsule)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: toast) {
                        try? await Task.sleep(for: .seconds(3))
                        withAnimation { model.toast = nil }
                    }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .animation(.smooth, value: model.toast)
    }
}

private extension View {
    func mapOverlayCircle(activeTint: Color? = nil) -> some View {
        frame(width: 50, height: 50)
            .glassEffect(activeTint.map { .regular.tint($0).interactive() } ?? .regular.interactive(), in: .circle)
    }

    func mapOverlayButton(activeTint: Color? = nil) -> some View {
        labelStyle(.iconOnly)
            .font(.title3)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // fixed-size circle; system map controls cap the same way
            .foregroundStyle(activeTint == nil ? Color.primary : .white)
            .buttonStyle(.plain)
            .mapOverlayCircle(activeTint: activeTint)
            .contentShape(.circle)
    }
}

// MARK: - Sheet content

private struct PanelHost: View {
    @Environment(MapModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.panel {
            case .home: HomePanel()
            case .results: ResultsPanel()
            case .place: PlacePanel()
            case .directions: DirectionsPanel()
            case .navigating: NavigationPanel()
            }
        }
        .animation(.smooth, value: model.panel)
        .sheet(isPresented: $model.isShowingSettings) {
            MapSettingsView()
                .presentationDetents([.medium, .large])
        }
        .mapItemDetailSheet(item: $model.appleDetailItem)
    }
}

// MARK: - Measure HUD

private struct MeasureHUD: View {
    @Environment(MapModel.self) private var model

    var body: some View {
        let points = model.measurePoints
        VStack(alignment: .leading, spacing: 8) {
            if points.count < 2 {
                Label("Tap the map to add points", systemImage: "hand.tap")
                    .font(.subheadline.weight(.semibold))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    measurement("Distance", Format.distance(Geo.pathLength(points)))
                    if points.count >= 3 {
                        measurement("Area", Format.area(Geo.area(of: points)))
                    }
                }
            }
            HStack(spacing: 8) {
                Button("Undo", systemImage: "arrow.uturn.backward") { model.measurePoints.removeLast() }
                    .disabled(points.isEmpty)
                Button("Clear", systemImage: "trash") { model.measurePoints.removeAll() }
                    .disabled(points.isEmpty)
                Spacer(minLength: 0)
                Button("Done") { model.toggleMeasuring() }
                    .buttonStyle(.glassProminent)
                    .tint(.orange)
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 24))
    }

    private func measurement(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let location = LocationManager()
    let voice = VoiceGuide()
    MapScreen()
        .environment(MapModel(location: location, voice: voice))
        .environment(location)
        .environment(GeofenceMonitor())
        .environment(voice)
        .modelContainer(for: SavedPlace.self, inMemory: true)
}
