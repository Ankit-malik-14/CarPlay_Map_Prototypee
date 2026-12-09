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

enum Panel: Equatable {
    case home, results, place, directions, navigating
}

@Observable
final class MapModel {
    /// Just the search field; the rest of Home is one drag away.
    static let collapsedDetent = PresentationDetent.height(88)
    static let navigationDetent = PresentationDetent.height(130)

    // MARK: Camera & selection
    var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    var visibleRegion: MKCoordinateRegion?
    var selection: MapSelection<PinID>?
    var flyoverTrigger = 0
    private(set) var flyoverCenter = CLLocationCoordinate2D()

    // MARK: Sheet
    var panel: Panel = .home
    var detent: PresentationDetent = MapModel.collapsedDetent
    var isShowingSettings = false
    var appleDetailItem: MKMapItem?
    var toast: String?

    var detents: Set<PresentationDetent> {
        panel == .navigating ? [Self.navigationDetent] : [Self.collapsedDetent, .medium, .large]
    }

    // MARK: Appearance
    var mapType: MapType = .standard
    var realisticElevation = false
    var showsTraffic = false
    var showsPointsOfInterest = true

    var mapStyle: MapStyle {
        let elevation: MapStyle.Elevation = realisticElevation ? .realistic : .flat
        let pois: PointOfInterestCategories = showsPointsOfInterest ? .all : .excludingAll
        switch mapType {
        case .standard: return .standard(elevation: elevation, pointsOfInterest: pois, showsTraffic: showsTraffic)
        case .muted: return .standard(elevation: elevation, emphasis: .muted, pointsOfInterest: pois, showsTraffic: showsTraffic)
        case .hybrid: return .hybrid(elevation: elevation, pointsOfInterest: pois, showsTraffic: showsTraffic)
        case .satellite: return .imagery(elevation: elevation)
        }
    }

    // MARK: Search
    private(set) var searchResults: [MKMapItem] = []
    private(set) var resultsTitle = ""
    private(set) var isSearching = false
    /// True when the request failed (offline, throttled), as opposed to a search with no matches.
    private(set) var searchFailed = false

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

    // MARK: Measure
    var isMeasuring = false
    var measurePoints: [CLLocationCoordinate2D] = []

    @ObservationIgnored let location: LocationManager
    @ObservationIgnored let voice: VoiceGuide
    @ObservationIgnored private var stepEndpoints: [CLLocationCoordinate2D] = []
    @ObservationIgnored private var didAnnounceArrival = false
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var repeatLastSearch: (() -> Void)?
    @ObservationIgnored private var placeTask: Task<Void, Never>?
    @ObservationIgnored private var routeTask: Task<Void, Never>?
    /// Held until the next snapshot replaces it. Releasing a snapshotter as soon as start() returns
    /// can free Metal buffers its last command buffer still uses (Metal API Validation assertion).
    @ObservationIgnored private var snapshotter: MKMapSnapshotter?

    init(location: LocationManager, voice: VoiceGuide) {
        self.location = location
        self.voice = voice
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
            if let rect = items.map({ MKMapRect(origin: MKMapPoint($0.location.coordinate), size: MKMapSize()) })
                .reduce(nil, { $0?.union($1) ?? $1 }) {
                frame(rect)
            }
        }
    }

    func clearResults() {
        searchTask?.cancel()
        searchResults = []
        selection = nil
        panel = .home
        detent = Self.collapsedDetent
    }

    // MARK: - Selection

    func handle(_ selection: MapSelection<PinID>?, saved: [SavedPlace]) async {
        guard let selection else { return }
        if let feature = selection.feature {
            if let item = try? await MKMapItemRequest(feature: feature).mapItem {
                show(item)
            } else {
                toast = "Couldn't load that place. Try again."
            }
            return
        }
        switch selection.value {
        case .result(let index) where searchResults.indices.contains(index):
            show(searchResults[index])
        case .saved(let id):
            if let place = saved.first(where: { $0.persistentModelID == id }) { await open(place) }
        default:
            break
        }
    }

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
        selection = MapSelection(.dropped)
        Task {
            let location = CLLocation(coordinate)
            let geocoded = try? await MKReverseGeocodingRequest(location: location)?.mapItems.first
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
        frame(item.location.coordinate)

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
        selection = nil
        panel = searchResults.isEmpty ? .home : .results
        detent = searchResults.isEmpty ? Self.collapsedDetent : .medium
    }

    func startFlyover() {
        guard let place else { return }
        flyoverCenter = place.location.coordinate
        detent = Self.collapsedDetent
        flyoverTrigger += 1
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
        if let place { frame(place.location.coordinate) }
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

        let request = MKDirections.Request()
        request.source = MKMapItem(location: here, address: nil)
        request.destination = place
        request.transportType = transport.transportType
        request.requestsAlternateRoutes = true
        request.tollPreference = avoidTolls ? .avoid : .any
        request.highwayPreference = avoidHighways ? .avoid : .any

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
            if let rect = routes.map(\.polyline.boundingMapRect).reduce(nil, { $0?.union($1) ?? $1 }) { frame(rect) }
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

    private func setNoRouteError() {
        routeError = "No \(transport.label.lowercased()) route found"
        routeErrorHint = "Try another travel mode, or open the trip in Apple Maps."
    }

    private func cancelRouting() {
        routeTask?.cancel()
        routes = []
        transitETA = nil
        routeError = nil
        routeErrorHint = nil
        isRouting = false
    }

    // MARK: - Turn-by-turn

    func startNavigation() {
        guard let route = selectedRoute else { return }
        stepEndpoints = route.steps.map { $0.polyline.coordinates.last ?? $0.polyline.coordinate }
        didAnnounceArrival = false
        stepIndex = location.location.map { Navigation.advancedStepIndex(0, location: $0, endpoints: stepEndpoints) } ?? 0
        detent = Self.navigationDetent
        panel = .navigating
        UIApplication.shared.isIdleTimerDisabled = true
        withAnimation { cameraPosition = .userLocation(followsHeading: true, fallback: .automatic) }
        if voiceGuidance {
            // The first maneuver is the next step's instruction, at the end of the current step.
            voice.speak(.started(next: nextInstruction,
                                 distance: distanceToNextManeuver.map(Format.spokenDistance)))
        }
    }

    func endNavigation() {
        voice.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        panel = .directions
        detent = .medium
        if let route = selectedRoute { frame(route.polyline.boundingMapRect) }
    }

    func recenterNavigation() {
        withAnimation { cameraPosition = .userLocation(followsHeading: true, fallback: .automatic) }
    }

    func locationDidUpdate(_ location: CLLocation?) {
        guard panel == .navigating, let location else { return }
        let next = Navigation.advancedStepIndex(stepIndex, location: location, endpoints: stepEndpoints)
        if next != stepIndex {
            stepIndex = next
            announce()
        }
        if hasArrived, !didAnnounceArrival {
            didAnnounceArrival = true
            if voiceGuidance { voice.speak(.arrived) }
        }
    }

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

    var hasArrived: Bool {
        guard let here = location.location, let place else { return false }
        return here.distance(from: place.location) < Navigation.arrivalThreshold
    }

    private func announce() {
        guard voiceGuidance, !currentInstruction.isEmpty else { return }
        voice.speak(.maneuver(currentInstruction))
    }

    // MARK: - Measure

    func toggleMeasuring() {
        isMeasuring.toggle()
        measurePoints = []
        if isMeasuring {
            selection = nil
            detent = Self.collapsedDetent
        }
    }

    // MARK: - Camera

    /// The sheet covers roughly the bottom half at the medium detent, so frame content into the top half.
    private func frame(_ rect: MKMapRect) {
        let minimum = 1_000 * MKMapPointsPerMeterAtLatitude(rect.origin.coordinate.latitude)
        let width = max(rect.width, minimum), height = max(rect.height, minimum)
        let padded = MKMapRect(x: rect.midX - width * 0.7, y: rect.midY - height * 0.8,
                               width: width * 1.4, height: height * 2.6)
        withAnimation(.smooth) { cameraPosition = .rect(padded) }
    }

    private func frame(_ coordinate: CLLocationCoordinate2D) {
        frame(MKMapRect(origin: MKMapPoint(coordinate), size: MKMapSize()))
    }
}
