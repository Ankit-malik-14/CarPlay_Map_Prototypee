//
//  MapModel.swift
//  CarPlay_Map_Prototypee
//
//  App state for the single map screen: camera, the bottom sheet's current panel,
//  search, the selected place, routing and turn-by-turn. Views stay declarative.
//

import SwiftUI
import MapKit
import SwiftData
import UIKit
import MapboxMaps

struct ThemedPlace: Identifiable {
    let id: String
    let item: MKMapItem
}

enum Panel: Equatable {
    case home, results, place, directions, navigating
}

@Observable
final class MapModel {
    /// Just the search field; the rest of Home is one drag away.
    static let collapsedDetent = PresentationDetent.height(88)
    static let navigationDetent = PresentationDetent.height(130)

    // MARK: Camera
    var viewport: Viewport = .followPuck(zoom: 15)
    /// Live camera, written every frame by the map; ignored by observation so it re-renders nothing.
    @ObservationIgnored var camera: CameraState?
    var visibleRegion: MKCoordinateRegion?
    /// Only flips when the map crosses the threshold, so the 2D/3D button re-renders rarely.
    var isPitched = false
    /// Place names show at street zoom; likewise only flips at the threshold.
    var showsPlaceLabels = false

    // MARK: Sheet
    var panel: Panel = .home
    var detent: PresentationDetent = MapModel.collapsedDetent
    var isShowingSettings = false
    /// Height of the sheet as it sits now, so the map controls can ride just above it.
    var sheetHeight: CGFloat = 0
    var toast: String?

    var detents: Set<PresentationDetent> {
        panel == .navigating ? [Self.navigationDetent] : [Self.collapsedDetent, .medium, .large]
    }

    // MARK: Appearance
    var mapType: MapType = .standard
    var shows3D = true // 3D buildings and landmarks make the default flyover worth it
    var showsPointsOfInterest = true

    // MARK: Search
    private(set) var searchResults: [MKMapItem] = []
    private(set) var resultsTitle = ""
    private(set) var isSearching = false
    /// True when the request failed (offline, throttled), as opposed to a search with no matches.
    private(set) var searchFailed = false

    // MARK: Themed places (our own icons for nearby restaurants, hospitals, ...)
    private(set) var themedPlaces: [ThemedPlace] = []

    // MARK: Place
    private(set) var place: MKMapItem?
    private(set) var lookAroundScene: MKLookAroundScene?
    private(set) var snapshot: Image?
    private(set) var droppedPin: CLLocationCoordinate2D?

    // MARK: Directions
    var transport: TransportMode = .driving
    var avoidTolls = false
    var avoidHighways = false
    var selectedRouteIndex = 0
    private(set) var routes: [MKRoute] = []
    private(set) var transitETA: TimeInterval?
    private(set) var isRouting = false
    private(set) var routeError: String?
    private(set) var routeErrorHint: String?

    var selectedRoute: MKRoute? {
        routes.indices.contains(selectedRouteIndex) ? routes[selectedRouteIndex] : nil
    }

    // MARK: Navigation
    var voiceGuidance = true {
        didSet { if !voiceGuidance { voice.stop() } }
    }
    private(set) var stepIndex = 0
    /// The driver left the route and no replacement has arrived yet.
    private(set) var isRerouting = false
    private(set) var hasArrived = false

    // MARK: Measure
    var isMeasuring = false
    var measurePoints: [CLLocationCoordinate2D] = []

    @ObservationIgnored let location: LocationService
    @ObservationIgnored let voice: VoiceGuide
    @ObservationIgnored private var stepEndpoints: [CLLocationCoordinate2D] = []
    @ObservationIgnored private var stoppedSince: Date?
    /// The current turn's "now" prompt has played.
    @ObservationIgnored private var didAnnounceTurn = false
    @ObservationIgnored private var rerouteTask: Task<Void, Never>?
    @ObservationIgnored private var lastReroute = Date.distantPast
    @ObservationIgnored private var offRouteFixes = 0
    /// Closest the driver has been to the route. Trips often start off it (a car park), so
    /// "off route" means clearly farther away than this.
    @ObservationIgnored private var closestToRoute = CLLocationDistance.infinity
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var repeatLastSearch: (() -> Void)?
    @ObservationIgnored private var placeTask: Task<Void, Never>?
    @ObservationIgnored private var routeTask: Task<Void, Never>?
    @ObservationIgnored private var placesTask: Task<Void, Never>?
    @ObservationIgnored private var placesFetchedRegion: MKCoordinateRegion?
    /// Held until the next snapshot replaces it. Releasing a snapshotter as soon as start() returns
    /// can free Metal buffers its last command buffer still uses (Metal API Validation assertion).
    @ObservationIgnored private var snapshotter: MKMapSnapshotter?

    init(location: LocationService, voice: VoiceGuide) {
        self.location = location
        self.voice = voice
        location.onUpdate = { [weak self] in self?.locationDidUpdate($0) }
    }

    // MARK: - Search

    func search(text: String) {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        if let visibleRegion { request.region = visibleRegion }
        repeatLastSearch = { [unowned self] in run(MKLocalSearch(request: request), title: text) }
        repeatLastSearch?()
    }

    func search(category: PlaceCategory) {
        guard let center = visibleRegion?.center ?? location.location?.coordinate else {
            toast = "Waiting for your location"
            return
        }
        let request = MKLocalPointsOfInterestRequest(center: center, radius: 3_000)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [category.mkCategory])
        repeatLastSearch = { [unowned self] in run(MKLocalSearch(request: request), title: category.label) }
        repeatLastSearch?()
    }

    func retrySearch() {
        repeatLastSearch?()
    }

    func select(_ completion: MKLocalSearchCompletion) {
        searchTask?.cancel()
        searchTask = Task {
            let item = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start().mapItems.first
            guard !Task.isCancelled else { return }
            if let item { show(item) } else { toast = "Couldn't load that place. Try again." }
        }
    }

    private func run(_ search: MKLocalSearch, title: String) {
        searchTask?.cancel()
        resultsTitle = title
        searchResults = []
        isSearching = true
        searchFailed = false
        panel = .results
        detent = .medium
        searchTask = Task {
            var items: [MKMapItem] = []
            var failed = false
            do {
                items = try await search.start().mapItems
            } catch {
                // MapKit reports "no matches" as placemarkNotFound; anything else is a real failure.
                failed = (error as? MKError)?.code != .placemarkNotFound
            }
            guard !Task.isCancelled else { return }
            searchResults = items
            searchFailed = failed
            isSearching = false
            frame(items.map(\.location.coordinate))
        }
    }

    func clearResults() {
        searchTask?.cancel()
        searchResults = []
        panel = .home
        detent = Self.collapsedDetent
    }

    // MARK: - Opening places

    /// Prefers refetching by Place ID so a saved place shows today's details, not a stale copy.
    func open(_ saved: SavedPlace) async {
        if let raw = saved.placeID, let id = MKMapItem.Identifier(rawValue: raw),
           let item = try? await MKMapItemRequest(mapItemIdentifier: id).mapItem {
            show(item)
            return
        }
        let item = MKMapItem(location: CLLocation(saved.coordinate),
                             address: saved.address.flatMap { MKAddress(fullAddress: $0, shortAddress: nil) })
        item.name = saved.name
        show(item)
    }

    func dropPin(at coordinate: CLLocationCoordinate2D) {
        droppedPin = coordinate
        Task {
            let location = CLLocation(coordinate)
            let geocoded = try? await MKReverseGeocodingRequest(location: location)?.mapItems.first
            // A newer pin replaced this one while geocoding.
            guard droppedPin?.latitude == coordinate.latitude, droppedPin?.longitude == coordinate.longitude else { return }
            let item = MKMapItem(location: location, address: geocoded?.address)
            item.name = "Dropped Pin"
            show(item, keepPin: true)
        }
    }

    // MARK: - Place

    func show(_ item: MKMapItem, keepPin: Bool = false) {
        if !keepPin { droppedPin = nil }
        cancelRouting()
        place = item
        lookAroundScene = nil
        snapshot = nil
        panel = .place
        detent = .medium
        flyover(to: item.location.coordinate, orbit: true)

        placeTask?.cancel()
        placeTask = Task {
            let scene = try? await MKLookAroundSceneRequest(mapItem: item).scene
            guard !Task.isCancelled else { return }
            lookAroundScene = scene

            // Only snapshot a place the user stays on, so fast switching never spins up a snapshotter.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let image = await makeSnapshot(of: item)
            guard !Task.isCancelled else { return }
            snapshot = image
        }
    }

    func closePlace() {
        placeTask?.cancel()
        cancelRouting()
        place = nil
        droppedPin = nil
        panel = searchResults.isEmpty ? .home : .results
        detent = searchResults.isEmpty ? Self.collapsedDetent : .medium
    }

    /// Re-runs the 3D flyover around the open place (the "3D Flyover" row).
    func startFlyover() {
        guard let place else { return }
        detent = Self.collapsedDetent
        flyover(to: place.location.coordinate, orbit: true)
    }

    /// Every opened place gets this: fly in, tilted over the 3D buildings, then (optionally)
    /// orbit it once. The sheet covers the bottom of the screen, so the place is centered in
    /// the visible area above it. Touching the map interrupts the animation and stops it.
    private func flyover(to center: CLLocationCoordinate2D, orbit: Bool) {
        let bearing = camera?.bearing ?? 0
        withViewportAnimation(.fly(duration: 2.2)) {
            viewport = Self.flyoverCamera(center, bearing: bearing)
        } completion: { [weak self] finished in
            if finished, orbit { self?.orbit(center, from: bearing, leg: 1) }
        }
    }

    private func orbit(_ center: CLLocationCoordinate2D, from bearing: CLLocationDirection, leg: Int) {
        guard leg <= 3, panel == .place else { return } // stop once the user moves on
        withViewportAnimation(.linear(duration: 8)) {
            viewport = Self.flyoverCamera(center, bearing: bearing + Double(leg) * 120)
        } completion: { [weak self] finished in
            if finished { self?.orbit(center, from: bearing, leg: leg + 1) }
        }
    }

    private static func flyoverCamera(_ center: CLLocationCoordinate2D, bearing: CLLocationDirection) -> Viewport {
        Viewport.camera(center: center, zoom: 16.8, bearing: bearing, pitch: 62)
            .padding(.bottom, 380)
    }

    func openInAppleMaps() {
        guard let place else { return }
        place.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: transport.mapsLaunchMode])
    }

    var shareURL: URL? {
        guard let place else { return nil }
        var components = URLComponents(string: "https://maps.apple.com/")
        let coordinate = place.location.coordinate
        components?.queryItems = [URLQueryItem(name: "ll", value: "\(coordinate.latitude),\(coordinate.longitude)"),
                                  URLQueryItem(name: "q", value: place.name ?? "Pin")]
        return components?.url
    }

    private func makeSnapshot(of item: MKMapItem) async -> Image? {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: item.location.coordinate, latitudinalMeters: 600, longitudinalMeters: 600)
        options.size = CGSize(width: 600, height: 400)
        let snapshotter = MKMapSnapshotter(options: options)
        self.snapshotter = snapshotter
        guard let shot = try? await snapshotter.start() else { return nil }
        return Image(uiImage: shot.image)
    }

    // MARK: - Directions

    func showDirections() {
        panel = .directions
        detent = .medium
        requestRoutes()
    }

    func closeDirections() {
        cancelRouting()
        panel = .place
        if let place { flyover(to: place.location.coordinate, orbit: false) }
    }

    /// Cancels any in-flight request so a slow older response can't overwrite a newer mode or option.
    func requestRoutes() {
        routeTask?.cancel()
        routeTask = Task { await calculateRoutes() }
    }

    private func calculateRoutes() async {
        guard let place else { return }
        guard let here = location.location else {
            routeError = "Waiting for your location"
            routeErrorHint = "Directions start from where you are. Check that location is turned on."
            return
        }
        isRouting = true
        routeError = nil
        routeErrorHint = nil
        defer { if !Task.isCancelled { isRouting = false } }

        let request = directionsRequest(from: here, to: place)
        request.requestsAlternateRoutes = true

        do {
            if transport == .transit {
                // calculate() never returns transit routes; MapKit only exposes the ETA in-app.
                let eta = try await MKDirections(request: request).calculateETA()
                guard !Task.isCancelled else { return }
                routes = []
                transitETA = eta.expectedTravelTime
                return
            }
            let response = try await MKDirections(request: request).calculate()
            guard !Task.isCancelled else { return }
            transitETA = nil
            routes = response.routes
            selectedRouteIndex = 0
            frame(routes.flatMap(\.polyline.coordinates))
            if routes.isEmpty { setNoRouteError() }
        } catch {
            guard !Task.isCancelled else { return }
            routes = []
            transitETA = nil
            if (error as? MKError)?.code == .directionsNotFound {
                setNoRouteError()
            } else {
                routeError = "Couldn't get directions"
                routeErrorHint = "Check your connection, then try again."
            }
        }
    }

    private func directionsRequest(from here: CLLocation, to place: MKMapItem) -> MKDirections.Request {
        let request = MKDirections.Request()
        request.source = MKMapItem(location: here, address: nil)
        request.destination = place
        request.transportType = transport.transportType
        request.tollPreference = avoidTolls ? .avoid : .any
        request.highwayPreference = avoidHighways ? .avoid : .any
        return request
    }

    private func setNoRouteError() {
        routeError = "No \(transport.label.lowercased()) route found"
        routeErrorHint = "Try another travel mode, or open the trip in Apple Maps."
    }

    private func cancelRouting() {
        routeTask?.cancel()
        stopRerouting()
        routes = []
        transitETA = nil
        routeError = nil
        routeErrorHint = nil
        isRouting = false
    }

    // MARK: - Turn-by-turn

    func startNavigation() {
        guard let route = selectedRoute else { return }
        hasArrived = false
        stoppedSince = nil
        follow(route)
        detent = Self.navigationDetent
        panel = .navigating
        UIApplication.shared.isIdleTimerDisabled = true
        location.runsInBackground = true
        recenterNavigation()
        if voiceGuidance {
            voice.speak(.started(next: currentInstruction,
                                 distance: distanceToNextManeuver.map(Format.spokenDistance)))
        }
    }

    /// Starts tracking `route` from wherever the driver is on it now.
    private func follow(_ route: MKRoute) {
        stepEndpoints = route.steps.map { $0.polyline.coordinates.last ?? $0.polyline.coordinate }
        stepIndex = 0
        offRouteFixes = 0
        closestToRoute = .infinity
        joinRoute(route)
    }

    private func joinRoute(_ route: MKRoute) {
        guard let here = location.location else { return }
        let joined = Navigation.joinedStepIndex(stepIndex, location: here, steps: route.steps.map(\.polyline.coordinates))
        stepIndex = Navigation.advancedStepIndex(joined, location: here, endpoints: stepEndpoints)
        didAnnounceTurn = isNearTurn // the prompt that follows joining already names this turn
    }

    func endNavigation() {
        stopRerouting()
        voice.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        location.runsInBackground = false
        panel = .directions
        detent = .medium
        if let route = selectedRoute { frame(route.polyline.coordinates) }
    }

    func recenterNavigation() {
        withViewportAnimation(.default(maxDuration: 1)) {
            viewport = .followPuck(zoom: 17, bearing: .heading, pitch: 50)
        }
    }

    func followUser() {
        withViewportAnimation(.default(maxDuration: 1)) { viewport = .followPuck(zoom: 15) }
    }

    /// Tilts the current view to 3D (60°) or back to flat, keeping center, zoom and heading.
    func togglePitch() {
        guard let camera else { return }
        withViewportAnimation(.easeInOut(duration: 0.6)) {
            viewport = .camera(center: camera.center, zoom: camera.zoom, bearing: camera.bearing,
                               pitch: camera.pitch > 5 ? 0 : 60)
        }
    }

    private func locationDidUpdate(_ location: CLLocation) {
        guard panel == .navigating else { return }
        checkArrival(location)
        guard !hasArrived else { return }
        checkOffRoute(location)
        guard !isRerouting else { return } // the old route's turns no longer apply
        let next = Navigation.advancedStepIndex(stepIndex, location: location, endpoints: stepEndpoints)
        if next != stepIndex {
            stepIndex = next
            didAnnounceTurn = false
            if !isNearTurn { announceUpcoming() }
        }
        // The last step ends at the place, where the arrival prompt takes over.
        if !didAnnounceTurn, isNearTurn, stepIndex < stepEndpoints.count - 1 {
            didAnnounceTurn = true
            if voiceGuidance { voice.speak(.maneuver(currentInstruction)) }
        }
    }

    /// About 8 seconds from the turn, and never less than 60 m.
    private var isNearTurn: Bool {
        guard let distanceToNextManeuver else { return false }
        return distanceToNextManeuver < max(60, (location.location?.speed ?? 0) * 8)
    }

    private func checkArrival(_ here: CLLocation) {
        guard let place else { return }
        stoppedSince = here.speed < 1 ? stoppedSince ?? here.timestamp : nil
        let toPlace = here.distance(from: place.location)
        let onLastStep = stepIndex >= stepEndpoints.count - 1
        if hasArrived {
            // Stopped beside the place but drove on: it was a red light, so guidance continues.
            if !onLastStep, toPlace > 2 * Navigation.arrivalThreshold { hasArrived = false }
            return
        }
        guard Navigation.hasArrived(toPlace: toPlace,
                                    toRouteEnd: stepEndpoints.last.map { here.distance(from: CLLocation($0)) } ?? .infinity,
                                    onLastStep: onLastStep,
                                    stoppedFor: stoppedSince.map { here.timestamp.timeIntervalSince($0) } ?? 0) else { return }
        hasArrived = true
        stopRerouting()
        if voiceGuidance { voice.speak(.arrived) }
    }

    // MARK: Rerouting

    private func checkOffRoute(_ here: CLLocation) {
        guard let route = selectedRoute, let place,
              here.distance(from: place.location) > Navigation.nearDestination,
              // A vague fix (tunnel, tall buildings) proves nothing either way.
              (0...Navigation.offRouteThreshold).contains(here.horizontalAccuracy) else { return }
        let distance = Navigation.distance(from: here, to: route.polyline.coordinates)
        closestToRoute = min(closestToRoute, distance)
        guard distance > closestToRoute + Navigation.offRouteThreshold else {
            offRouteFixes = 0
            if isRerouting { // the driver found the way back before a new route arrived
                stopRerouting()
                joinRoute(route)
            }
            return
        }
        offRouteFixes += 1
        guard offRouteFixes >= 3 else { return } // one stray fix isn't a wrong turn
        if !isRerouting {
            isRerouting = true
            if voiceGuidance { voice.speak(.rerouting) }
        }
        // Also the retry after a failed request; spaced out because Apple throttles directions.
        guard rerouteTask == nil, Date.now.timeIntervalSince(lastReroute) >= 10 else { return }
        lastReroute = .now
        rerouteTask = Task { await reroute(from: here, to: place) }
    }

    private func reroute(from here: CLLocation, to place: MKMapItem) async {
        let response = try? await MKDirections(request: directionsRequest(from: here, to: place)).calculate()
        guard !Task.isCancelled else { return }
        rerouteTask = nil
        guard let route = response?.routes.first else { return } // the next off-route fix tries again
        routes = [route]
        selectedRouteIndex = 0
        follow(route)
        isRerouting = false
        announceUpcoming()
    }

    private func stopRerouting() {
        rerouteTask?.cancel()
        rerouteTask = nil
        offRouteFixes = 0
        isRerouting = false
    }

    /// MapKit's instruction belongs to the end of its step: "Turn left" is where the step finishes.
    var currentInstruction: String {
        guard let route = selectedRoute, route.steps.indices.contains(stepIndex) else { return "" }
        let text = route.steps[stepIndex].instructions
        return text.isEmpty ? "Continue on route" : text
    }

    var nextInstruction: String? {
        guard let route = selectedRoute, route.steps.indices.contains(stepIndex + 1) else { return nil }
        let text = route.steps[stepIndex + 1].instructions
        return text.isEmpty ? nil : text
    }

    var distanceToNextManeuver: CLLocationDistance? {
        guard let here = location.location, stepEndpoints.indices.contains(stepIndex) else { return nil }
        return here.distance(from: CLLocation(stepEndpoints[stepIndex]))
    }

    var remainingDistance: CLLocationDistance? {
        guard let route = selectedRoute, let distanceToNextManeuver else { return nil }
        return distanceToNextManeuver + route.steps.dropFirst(stepIndex + 1).reduce(0) { $0 + $1.distance }
    }

    var remainingTime: TimeInterval? {
        guard let route = selectedRoute, let remainingDistance, route.distance > 0 else { return nil }
        return route.expectedTravelTime * remainingDistance / route.distance
    }

    private func announceUpcoming() {
        guard voiceGuidance else { return }
        voice.speak(.upcoming(currentInstruction, distance: distanceToNextManeuver.map { Format.spokenDistance($0) }))
    }

    // MARK: - Camera settling

    @ObservationIgnored private var settleTask: Task<Void, Never>?

    /// Called on every camera frame; runs `action` once the camera has been still for 0.4 s.
    /// (Mapbox's onMapIdle never fires while the location puck pulses.)
    func cameraMoved(settled action: @escaping () -> Void) {
        settleTask?.cancel()
        settleTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            action()
        }
    }

    // MARK: - Themed places

    /// Fetches places in view for our own icons. Called when the map stops moving; skips work when
    /// zoomed out or when the view barely moved, since Apple throttles MKLocalSearch.
    func refreshThemedPlaces(in region: MKCoordinateRegion?, enabled: Bool) {
        guard enabled, let region, region.span.latitudeDelta <= Geo.maxPlacesSpan else {
            placesTask?.cancel()
            themedPlaces = []
            placesFetchedRegion = nil
            return
        }
        guard Geo.needsRefetch(last: placesFetchedRegion, new: region) else { return }
        placesTask?.cancel()
        placesTask = Task {
            let request = MKLocalPointsOfInterestRequest(coordinateRegion: region)
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: Array(PlaceIcons.kinds.keys))
            // Offline or throttled: keep the icons we already have; the next camera move retries.
            guard let items = try? await MKLocalSearch(request: request).start().mapItems,
                  !Task.isCancelled else { return }
            placesFetchedRegion = region

            // Merge so panning doesn't blink icons away; drop ones far outside the view.
            var merged: [String: ThemedPlace] = [:]
            for place in themedPlaces where Geo.region(region, contains: place.item.location.coordinate, scale: 2) {
                merged[place.id] = place
            }
            for item in items {
                guard item.pointOfInterestCategory != nil else { continue }
                let coordinate = item.location.coordinate
                let id = item.identifier?.rawValue ?? "\(item.name ?? "")@\(coordinate.latitude),\(coordinate.longitude)"
                merged[id] = ThemedPlace(id: id, item: item)
            }
            themedPlaces = merged.values.sorted { $0.id < $1.id } // stable order keeps decluttering steady
        }
    }

    // MARK: - Measure

    func toggleMeasuring() {
        isMeasuring.toggle()
        measurePoints = []
        if isMeasuring { detent = Self.collapsedDetent }
    }

    // MARK: - Camera

    /// Frames coordinates in the part of the map the bottom sheet (medium detent) leaves visible.
    private func frame(_ coordinates: [CLLocationCoordinate2D]) {
        guard !coordinates.isEmpty else { return }
        withViewportAnimation(.default(maxDuration: 1)) {
            viewport = .overview(geometry: MultiPoint(coordinates),
                                 geometryPadding: EdgeInsets(top: 100, leading: 40, bottom: 400, trailing: 80),
                                 maxZoom: 16)
        }
    }
}
