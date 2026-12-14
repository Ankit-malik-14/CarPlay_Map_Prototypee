//
//  MapScreen.swift
//  CarPlay_Map_Prototypee
//
//  The one screen: a full-bleed Mapbox map with a persistent bottom sheet, like Apple Maps.
//  Mapbox draws the map (themes set its real colors) and places our own pins as view
//  annotations; Apple MapKit still provides search, directions, Look Around and place details.
//  Gestures: tap a pin to open it, long-press to drop a pin, tap to add points while measuring.
//

import SwiftUI
import SwiftData
import MapKit
import MapboxMaps

struct MapScreen: View {
    @Environment(MapModel.self) private var model
    @Environment(GeofenceMonitor.self) private var geofences
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \SavedPlace.createdAt, order: .reverse) private var savedPlaces: [SavedPlace]
    @AppStorage("mapTheme") private var theme: MapTheme = .classic
    @Environment(\.clayPalette) private var palette

    private var showsPlaceIcons: Bool {
        model.showsPointsOfInterest && model.mapType != .satellite
    }

    var body: some View {
        @Bindable var model = model
        MapReader { proxy in
            MapboxMaps.Map(viewport: $model.viewport) {
                Puck2D(bearing: .heading)
                mapContent
                // Returning false lets the gesture fall through to the map (pan, pin taps).
                TapInteraction { context in
                    guard model.isMeasuring else { return false }
                    model.measurePoints.append(context.coordinate)
                    return true
                }
                LongPressInteraction { context in
                    guard !model.isMeasuring, model.panel != .navigating else { return false }
                    model.dropPin(at: context.coordinate)
                    return true
                }
            }
            .mapStyle(theme.mapStyle(type: model.mapType, isDark: colorScheme == .dark, shows3D: model.shows3D))
            .ornamentOptions(ornaments)
            .onCameraChanged { event in
                // Everything written here lives on the model: Mapbox keeps this closure from the
                // first render, and @State written through that stale copy never reaches the view.
                let camera = event.cameraState
                model.camera = camera
                if (camera.pitch > 5) != model.isPitched { model.isPitched = camera.pitch > 5 }
                if (camera.zoom >= 15.5) != model.showsPlaceLabels { model.showsPlaceLabels = camera.zoom >= 15.5 }
                model.cameraMoved { settled(proxy) }
            }
            .ignoresSafeArea()
        }
        .overlay(alignment: .bottomTrailing) { MapControls() }
        .overlay(alignment: .top) { topOverlay }
        .sheet(isPresented: .constant(true)) {
            PanelHost()
                .presentationBackground(palette.wash)
                .presentationCornerRadius(38)
                .presentationDetents(model.detents, selection: $model.detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                // Swipes resize the sheet first; content scrolls only once it is fully open.
                .presentationContentInteraction(.resizes)
                .interactiveDismissDisabled()
        }
        .task { await geofences.run() }
        .onChange(of: showsPlaceIcons) { _, enabled in
            model.refreshThemedPlaces(in: model.visibleRegion, enabled: enabled)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: model.droppedPin?.latitude)
        .onChange(of: geofences.arrivalMessage) { _, message in
            if let message { model.toast = message }
        }
    }

    /// The camera came to rest: record the visible region and load place icons for it.
    private func settled(_ proxy: MapboxMaps.MapProxy) {
        guard let map = proxy.map else { return }
        let bounds = map.coordinateBounds(for: CameraOptions(cameraState: map.cameraState))
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (bounds.north + bounds.south) / 2,
                                           longitude: (bounds.east + bounds.west) / 2),
            span: MKCoordinateSpan(latitudeDelta: bounds.north - bounds.south,
                                   longitudeDelta: bounds.east - bounds.west))
        model.visibleRegion = region
        model.refreshThemedPlaces(in: region, enabled: showsPlaceIcons)
    }

    // MARK: - Map content

    private var accent: UIColor { UIColor(theme.hue ?? .accentColor) }

    @MapboxMaps.MapContentBuilder
    private var mapContent: some MapboxMaps.MapContent {
        ForEvery(geofences.geofences) { fence in
            PolygonAnnotation(polygon: Polygon(center: fence.center, radius: fence.radius, vertices: 64))
                .fillColor(accent)
                .fillOpacity(0.15)
                .fillOutlineColor(accent)
        }

        // The selected route sorts above the alternates.
        ForEvery(Array(model.routes.enumerated()), id: \.offset) { index, route in
            let isSelected = index == model.selectedRouteIndex
            PolylineAnnotation(lineCoordinates: route.polyline.coordinates)
                .lineColor(isSelected ? .systemBlue : .systemGray)
                .lineOpacity(isSelected ? 1 : 0.6)
                .lineWidth(isSelected ? 7 : 6)
                .lineSortKey(isSelected ? 1 : 0)
                .onTapGesture { model.selectedRouteIndex = index }
        }

        if model.isMeasuring {
            if model.measurePoints.count >= 3 {
                PolygonAnnotation(polygon: Polygon([model.measurePoints + [model.measurePoints[0]]]))
                    .fillColor(.systemOrange)
                    .fillOpacity(0.18)
            }
            if model.measurePoints.count >= 2 {
                PolylineAnnotation(lineCoordinates: model.measurePoints)
                    .lineColor(.systemOrange)
                    .lineWidth(3)
            }
        }

        if model.isMeasuring {
            ForEvery(Array(model.measurePoints.enumerated()), id: \.offset) { _, point in
                MapViewAnnotation(coordinate: point) { MeasureDot() }
                    .allowOverlap(true)
            }
        }

        // Nearby places, in the theme's icon style. Mapbox hides ones that would collide.
        // The id carries the label/selection state: Mapbox doesn't redraw a view annotation's
        // content when outside state changes, so a change must replace the annotation.
        ForEvery(showsPlaceIcons ? model.themedPlaces.map { pinState($0.item, id: $0.id, label: model.showsPlaceLabels) } : [],
                 id: \.key) { state in
            pin(state)
                .allowOverlap(false)
                .priority(0)
        }

        ForEvery(model.searchResults.enumerated().map { pinState($1, id: "result-\($0)", label: true) }, id: \.key) { state in
            pin(state)
                .allowOverlap(true)
                .priority(10)
        }

        ForEvery(savedPlaces) { saved in
            MapViewAnnotation(coordinate: saved.coordinate) {
                PlacePin(glyph: .symbol("star-fill"), name: saved.name, accessibilityCategory: "Saved place",
                         tint: palette.accent, showsLabel: true)
                    .onTapGesture { Task { await model.open(saved) } }
            }
            .variableAnchors(Self.iconCentered)
            .allowOverlap(true)
            .priority(20)
        }

        if let pin = model.droppedPin {
            MapViewAnnotation(coordinate: pin) {
                PlacePin(glyph: .symbol("map-pin"), name: "Dropped Pin", accessibilityCategory: "Dropped pin",
                         tint: palette.accent, isSelected: true)
            }
            .variableAnchors(Self.iconCentered)
            .allowOverlap(true)
            .priority(30)
        }
    }

    /// Pin anchored by its icon's center (top edge + half the icon), so a label below it
    /// doesn't shift where it points.
    private static let iconCentered = [ViewAnnotationAnchorConfig(anchor: .top, offsetY: -PlacePin.size / 2)]

    /// What a pin shows. `key` changes whenever the look does, so Mapbox swaps the annotation.
    private struct PinState {
        let id: String
        let item: MKMapItem
        let showsLabel: Bool
        let isSelected: Bool
        var key: String { "\(id)|\(showsLabel)|\(isSelected)" }
    }

    private func pinState(_ item: MKMapItem, id: String, label: Bool) -> PinState {
        PinState(id: id, item: item, showsLabel: label,
                 isSelected: item.identifier != nil && model.place?.identifier == item.identifier)
    }

    /// An emoji pin: the dish from the name if known (🍔, 🍕, 🫖 ...), else the place type.
    private func pin(_ state: PinState) -> MapViewAnnotation {
        let label = PlaceIcons.label(for: state.item)
        return MapViewAnnotation(coordinate: state.item.location.coordinate) {
            PlacePin(glyph: .emoji(PlaceIcons.emoji(for: state.item, theme: theme)),
                     name: state.item.name ?? label, accessibilityCategory: label,
                     tint: theme.hue ?? Color(.systemGray3), showsLabel: state.showsLabel, isSelected: state.isSelected)
                .onTapGesture { model.show(state.item) }
        }
        .variableAnchors(Self.iconCentered)
    }

    /// Mapbox requires its logo and attribution to stay visible: keep them above the
    /// collapsed sheet. No scale bar; the compass (shown only when rotated) sits top-left.
    private var ornaments: OrnamentOptions {
        OrnamentOptions(
            scaleBar: ScaleBarViewOptions(visibility: .hidden),
            compass: CompassViewOptions(position: .topLeading, margins: CGPoint(x: 16, y: 8)),
            logo: LogoViewOptions(position: .bottomLeading, margins: CGPoint(x: 20, y: 100)),
            attributionButton: AttributionButtonOptions(position: .bottomTrailing, margins: CGPoint(x: 20, y: 100))
        )
    }

    @ViewBuilder
    private var topOverlay: some View {
        VStack(spacing: 12) {
            if model.panel == .navigating {
                ManeuverBanner()
            } else if model.isMeasuring {
                MeasureHUD()
            }
            if let toast = model.toast {
                Text(toast)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 18)
                    .frame(minHeight: ClaySize.button)
                    .clay(cornerRadius: ClaySize.button / 2, depth: 0.8)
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

// MARK: - Floating controls

/// Its own view because sheetHeight changes every frame of a sheet drag: only these buttons
/// re-render, not the whole map.
private struct MapControls: View {
    @Environment(MapModel.self) private var model

    var body: some View {
        // Rides just above the sheet; hidden when the sheet covers the map.
        if model.panel != .navigating, model.detent != .large {
            buttons
                .padding(.bottom, model.sheetHeight + 12)
                .animation(.smooth, value: model.sheetHeight)
        }
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            ClayIconButton("Map Options", icon: model.mapType.symbol) { model.isShowingSettings = true }
            ClayIconButton("Show My Location", icon: "navigation-arrow", action: model.followUser)
            // Shows the mode it switches to, so it can't be confused with Map Options.
            Button(action: model.togglePitch) {
                Text(model.isPitched ? "2D" : "3D")
                    .font(.headline.weight(.heavy))
                    .frame(width: ClaySize.control, height: ClaySize.control)
            }
            .buttonStyle(.clay(.surface, shape: .circle))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityLabel(model.isPitched ? "Flat Map" : "3D Map")
            ClayIconButton(model.isMeasuring ? "Stop Measuring" : "Measure", icon: "ruler",
                           fill: model.isMeasuring ? .accent : .surface, action: model.toggleMeasuring)
        }
        .padding(.trailing, 16)
    }
}

// MARK: - Sheet content

private struct PanelHost: View {
    @Environment(MapModel.self) private var model
    @Environment(\.clayPalette) private var palette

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
        // Collapsed shows only the title: no scrolling inside, and a tap opens the sheet.
        .scrollDisabled(isCollapsed)
        .overlay {
            if isCollapsed, model.panel != .home { // Home's search field opens it itself
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { model.detent = .medium }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Expand")
                    .padding(.trailing, ClaySize.control + 20) // leaves PanelHeader's Close button tappable
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.sheetHeight = $0 }
        .sheet(isPresented: $model.isShowingSettings) {
            MapSettingsView()
                .presentationBackground(palette.wash)
                .presentationCornerRadius(38)
                .presentationDetents([.medium, .large])
        }
    }

    private var isCollapsed: Bool { model.detent == MapModel.collapsedDetent }
}

// MARK: - Measure HUD

private struct MeasureHUD: View {
    @Environment(MapModel.self) private var model
    @Environment(\.clayPalette) private var palette

    var body: some View {
        let points = model.measurePoints
        VStack(alignment: .leading, spacing: 12) {
            if points.count < 2 {
                SoftLabel("Tap the map to add points", icon: "hand-tap")
                    .font(.subheadline.weight(.bold))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 18) {
                    measurement("Distance", Format.distance(Geo.pathLength(points)))
                    if points.count >= 3 {
                        measurement("Area", Format.area(Geo.area(of: points)))
                    }
                }
            }
            HStack(spacing: 10) {
                ClayIconButton("Undo", icon: "arrow-counter-clockwise") { model.measurePoints.removeLast() }
                    .disabled(points.isEmpty)
                ClayIconButton("Clear", icon: "trash") { model.measurePoints.removeAll() }
                    .disabled(points.isEmpty)
                Spacer(minLength: 0)
                Button { model.toggleMeasuring() } label: {
                    Text("Done").padding(.horizontal, 20).frame(height: ClaySize.button)
                }
                .buttonStyle(.clay(.accent))
            }
        }
        .foregroundStyle(palette.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clay()
    }

    private func measurement(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(palette.inkSoft)
            Text(value).font(.title3.weight(.heavy)).monospacedDigit().foregroundStyle(palette.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let location = LocationService()
    let voice = VoiceGuide()
    MapScreen()
        .environment(MapModel(location: location, voice: voice))
        .environment(location)
        .environment(GeofenceMonitor())
        .environment(voice)
        .modelContainer(for: SavedPlace.self, inMemory: true)
}
