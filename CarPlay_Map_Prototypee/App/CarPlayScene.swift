//
//  CarPlayScene.swift
//  CarPlay_Map_Prototypee
//
//  CarPlay: the themed Mapbox map plus turn-by-turn, driven by the same MapModel as the phone,
//  so a trip started on either screen shows on both.
//  Car flow: Places → category → place → route preview → Go → maneuvers → End.
//  shortcut: no keyboard search or saved places on the car screen; add a CPSearchTemplate
//  when typed destinations are needed.
//

import CarPlay
import SwiftUI
import MapKit
import MapboxMaps

/// Routes the CarPlay connection to CarPlaySceneDelegate; the phone scene stays with SwiftUI.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        if session.role == .carTemplateApplication {
            config.delegateClass = CarPlaySceneDelegate.self
        }
        return config
    }
}

final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate, CPMapTemplateDelegate {
    /// Set by the app at launch, before any scene connects.
    static var model: MapModel!
    static var location: LocationService!

    private var model: MapModel { Self.model }
    private var window: CPWindow?
    private var interface: CPInterfaceController?
    private let mapTemplate = CPMapTemplate()
    private let camera = CarPlayCamera()

    private var previewedRoutes: [MKRoute] = []
    private var trip: CPTrip?
    private var session: CPNavigationSession?
    /// One per route step, same order, so `model.stepIndex` picks the current one.
    private var maneuvers: [CPManeuver] = []
    private var shownStep = -1
    /// The route `maneuvers` was built from; a reroute replaces it mid-trip.
    private var shownRoute: MKRoute?
    private var isPaused = false
    private var didFinishTrip = false

    // MARK: Scene

    func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController,
                                  to window: CPWindow) {
        self.window = window
        interface = interfaceController
        window.rootViewController = UIHostingController(
            rootView: CarPlayMap(model: model, camera: camera))

        mapTemplate.mapDelegate = self
        mapTemplate.mapButtons = [
            mapButton("plus") { [camera] in camera.zoom(by: 1) },
            mapButton("minus") { [camera] in camera.zoom(by: -1) },
        ]
        interfaceController.setRootTemplate(mapTemplate, animated: false, completion: nil)
        observe()
    }

    func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                  didDisconnect interfaceController: CPInterfaceController,
                                  from window: CPWindow) {
        session?.cancelTrip()
        session = nil
        interface = nil
        self.window = nil
    }

    // MARK: Following the shared model

    /// Re-runs sync() whenever anything it reads changes (panel, routes, step, location).
    private func observe() {
        guard window != nil else { return }
        withObservationTracking { sync() } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func sync() {
        let navigating = model.panel == .navigating
        let routes = model.panel == .directions ? model.routes : []
        _ = model.selectedRouteIndex // re-sync when the route choice changes on the phone
        camera.setRoute(model.selectedRoute, navigating: navigating, routes: routes)

        if navigating {
            if didFinishTrip, !model.hasArrived { session = nil } // drove on after a stop: guide again
            if session == nil { startSession() }
            updateSession()
        } else {
            if let session {
                if !didFinishTrip { session.cancelTrip() }
                self.session = nil
            }
            showPreviews(routes)
        }
        updateButtons(navigating: navigating, previewing: !routes.isEmpty)
    }

    private func showPreviews(_ routes: [MKRoute]) {
        guard routes != previewedRoutes else { return }
        previewedRoutes = routes
        guard !routes.isEmpty, let destination = model.place else {
            mapTemplate.hideTripPreviews()
            trip = nil
            return
        }
        let choices = routes.enumerated().map { index, route in
            let choice = CPRouteChoice(
                summaryVariants: [route.name.isEmpty ? "Route \(index + 1)" : route.name],
                additionalInformationVariants: ["\(Format.duration(route.expectedTravelTime)) · \(Format.distance(route.distance))"],
                selectionSummaryVariants: [Format.duration(route.expectedTravelTime)])
            choice.userInfo = index
            return choice
        }
        let trip = CPTrip(origin: MKMapItem.forCurrentLocation(), destination: destination, routeChoices: choices)
        self.trip = trip
        mapTemplate.showTripPreviews([trip], textConfiguration: CPTripPreviewTextConfiguration(
            startButtonTitle: "Go", additionalRoutesButtonTitle: "Routes", overviewButtonTitle: "Overview"))
    }

    private func startSession() {
        mapTemplate.hideTripPreviews()
        previewedRoutes = []
        if trip == nil, let route = model.selectedRoute, let destination = model.place {
            // Navigation was started on the phone: build the trip CarPlay needs from its route.
            trip = CPTrip(origin: MKMapItem.forCurrentLocation(), destination: destination,
                          routeChoices: [CPRouteChoice(summaryVariants: [route.name], additionalInformationVariants: [],
                                                       selectionSummaryVariants: [])])
        }
        guard let trip else { return }
        let session = mapTemplate.startNavigationSession(for: trip)
        loadManeuvers()
        session.add(maneuvers)
        self.session = session
        isPaused = false
        didFinishTrip = false
    }

    private func loadManeuvers() {
        let trafficSide = RouteMetadata.trafficSide(in: model.place?.addressRepresentations?.region)
        shownRoute = model.selectedRoute
        maneuvers = (shownRoute?.steps ?? []).map { maneuver(for: $0, trafficSide: trafficSide) }
        shownStep = -1
    }

    /// Ends the "rerouting" pause with the new route, or the old one if the driver rejoined it.
    private func resume(_ session: CPNavigationSession) {
        loadManeuvers()
        isPaused = false
        session.resumeTrip(updatedRouteInformation: CPRouteInformation(
            maneuvers: maneuvers, laneGuidances: [],
            currentManeuvers: Array(maneuvers.dropFirst(model.stepIndex).prefix(2)),
            currentLaneGuidance: CPLaneGuidance(),
            trip: estimates(model.remainingDistance ?? 0, time: model.remainingTime),
            maneuverTravelEstimates: estimates(model.distanceToNextManeuver ?? 0, time: nil)))
    }

    private func updateSession() {
        guard let session, let trip else { return }
        if model.isRerouting {
            if !isPaused {
                isPaused = true
                session.pauseTrip(for: .rerouting, description: nil)
            }
            return
        }
        if isPaused || model.selectedRoute !== shownRoute { resume(session) }
        if model.stepIndex != shownStep {
            shownStep = model.stepIndex
            session.upcomingManeuvers = Array(maneuvers.dropFirst(shownStep).prefix(2))
            // The road being driven is the one the previous maneuver turned onto.
            let previous = maneuvers.indices.contains(shownStep - 1) ? maneuvers[shownStep - 1] : nil
            session.currentRoadNameVariants = previous?.roadFollowingManeuverVariants ?? []
        }
        if let distance = model.distanceToNextManeuver, let current = session.upcomingManeuvers.first {
            session.updateEstimates(estimates(distance, time: nil), for: current)
            session.maneuverState = RouteMetadata.state(at: distance)
        }
        if let distance = model.remainingDistance {
            mapTemplate.update(estimates(distance, time: model.remainingTime), for: trip, with: .default)
        }
        if model.hasArrived, !didFinishTrip {
            didFinishTrip = true
            session.finishTrip()
        }
    }

    private func maneuver(for step: MKRoute.Step, trafficSide: CPTrafficSide) -> CPManeuver {
        let instruction = step.instructions.isEmpty ? "Continue on route" : step.instructions
        let maneuver = CPManeuver()
        maneuver.instructionVariants = [instruction]
        maneuver.symbolImage = UIImage(named: "soft-\(Navigation.symbol(for: instruction))") // same arrows as the phone banner
        maneuver.initialTravelEstimates = estimates(step.distance, time: nil)
        // Structured metadata for the instrument cluster and head-up display.
        maneuver.maneuverType = RouteMetadata.maneuverType(for: instruction)
        maneuver.junctionType = instruction.localizedCaseInsensitiveContains("roundabout") ? .roundabout : .intersection
        maneuver.trafficSide = trafficSide
        if let road = RouteMetadata.roadName(in: instruction) { maneuver.roadFollowingManeuverVariants = [road] }
        if let exit = RouteMetadata.exitLabel(in: instruction) { maneuver.highwayExitLabel = exit }
        return maneuver
    }

    private func estimates(_ meters: CLLocationDistance, time: TimeInterval?) -> CPTravelEstimates {
        CPTravelEstimates(distanceRemaining: Measurement(value: meters, unit: .meters), timeRemaining: time ?? 0)
    }

    // MARK: Buttons and lists

    private func updateButtons(navigating: Bool, previewing: Bool) {
        if navigating {
            mapTemplate.leadingNavigationBarButtons = []
            mapTemplate.trailingNavigationBarButtons = [barButton("End") { [model] in model.endNavigation() }]
        } else if previewing {
            mapTemplate.leadingNavigationBarButtons = []
            mapTemplate.trailingNavigationBarButtons = [barButton("Cancel") { [model] in model.closePlace() }]
        } else {
            mapTemplate.leadingNavigationBarButtons = [barButton("Places") { [weak self] in self?.showCategories() }]
            mapTemplate.trailingNavigationBarButtons = []
        }
    }

    private func showCategories() {
        let items = PlaceCategory.allCases.map { category in
            let item = CPListItem(text: "\(category.emoji)  \(category.label)", detailText: nil)
            item.handler = { [weak self] _, done in
                self?.search(category) { done() }
            }
            return item
        }
        interface?.pushTemplate(CPListTemplate(title: "Places", sections: [CPListSection(items: items)]),
                                animated: true, completion: nil)
    }

    private func search(_ category: PlaceCategory, done: @escaping () -> Void) {
        guard let center = Self.location.location?.coordinate else { return done() }
        let request = MKLocalPointsOfInterestRequest(center: center, radius: 3_000)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [category.mkCategory])
        Task {
            let places = (try? await MKLocalSearch(request: request).start().mapItems) ?? []
            done()
            let items = places.prefix(CPListTemplate.maximumItemCount).map { place in
                let item = CPListItem(text: place.name, detailText: place.address?.shortAddress)
                item.handler = { [weak self] _, done in
                    self?.model.show(place)
                    self?.model.showDirections()
                    self?.interface?.popToRootTemplate(animated: true, completion: nil)
                    done()
                }
                return item
            }
            let list = CPListTemplate(title: category.label, sections: [CPListSection(items: Array(items))])
            list.emptyViewTitleVariants = ["Nothing nearby"]
            interface?.pushTemplate(list, animated: true, completion: nil)
        }
    }

    private func mapButton(_ symbol: String, action: @escaping () -> Void) -> CPMapButton {
        let button = CPMapButton { _ in action() }
        button.image = UIImage(systemName: symbol)
        return button
    }

    private func barButton(_ title: String, action: @escaping () -> Void) -> CPBarButton {
        CPBarButton(title: title) { _ in action() }
    }

    // MARK: CPMapTemplateDelegate

    func mapTemplateShouldProvideNavigationMetadata(_ mapTemplate: CPMapTemplate) -> Bool { true }

    func mapTemplate(_ mapTemplate: CPMapTemplate, selectedPreviewFor trip: CPTrip, using routeChoice: CPRouteChoice) {
        if let index = routeChoice.userInfo as? Int { model.selectedRouteIndex = index }
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, startedTrip trip: CPTrip, using routeChoice: CPRouteChoice) {
        if let index = routeChoice.userInfo as? Int { model.selectedRouteIndex = index }
        model.startNavigation()
    }

    func mapTemplateDidCancelNavigation(_ mapTemplate: CPMapTemplate) {
        session = nil // the system already ended it, e.g. another app started navigating
        if model.panel == .navigating { model.endNavigation() }
    }
}

/// Turns a MapKit step into the structured fields CarPlay sends to the car.
// shortcut: MapKit gives no maneuver type or lanes, so this reads the English instruction text;
// switch to a routing API with typed maneuvers for other languages and lane guidance.
enum RouteMetadata {
    static func maneuverType(for instruction: String) -> CPManeuverType {
        let text = instruction.lowercased()
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        if has("arrive", "destination") {
            return has("on your left") ? .arriveAtDestinationLeft : has("on your right") ? .arriveAtDestinationRight : .arriveAtDestination
        }
        if has("roundabout") {
            let ordinals = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth"]
            if let exit = ordinals.firstIndex(where: { text.contains("\($0) exit") }) {
                return CPManeuverType(rawValue: CPManeuverType.roundaboutExit1.rawValue + UInt(exit)) ?? .enterRoundabout
            }
            return has("u-turn") ? .uTurnAtRoundabout : .enterRoundabout
        }
        if has("u-turn") { return .uTurn }
        if has("take exit", "take the exit") {
            return has("on the left") ? .highwayOffRampLeft : has("on the right") ? .highwayOffRampRight : .offRamp
        }
        if has("keep left") { return .keepLeft }
        if has("keep right") { return .keepRight }
        if has("slight left") { return .slightLeftTurn }
        if has("slight right") { return .slightRightTurn }
        if has("sharp left") { return .sharpLeftTurn }
        if has("sharp right") { return .sharpRightTurn }
        if has("turn left", "take a left") { return .leftTurn }
        if has("turn right", "take a right") { return .rightTurn }
        if has("merge") { return .onRamp }
        return has("continue") ? .followRoad : .noTurn
    }

    /// "Turn left onto Oregon Expwy toward Embarcadero Rd" → "Oregon Expwy"
    static func roadName(in instruction: String) -> String? {
        guard let onto = instruction.range(of: " onto ") else { return nil }
        return instruction[onto.upperBound...].components(separatedBy: " toward ").first
    }

    /// "Take exit 12A to merge onto ..." → "12A"
    static func exitLabel(in instruction: String) -> String? {
        instruction.firstMatch(of: /[Ee]xit (\d+[A-Z]?)\b/).map { String($0.1) }
    }

    static func state(at distance: CLLocationDistance) -> CPManeuverState {
        distance < 50 ? .execute : distance < 400 ? .prepare : distance < 1_500 ? .initial : .continue
    }

    static func trafficSide(in region: Locale.Region?) -> CPTrafficSide {
        let leftHand: Set = ["AU", "BD", "BT", "CY", "GB", "HK", "ID", "IE", "IN", "JM", "JP", "KE", "LK", "MO", "MT",
                             "MU", "MY", "MZ", "NA", "NP", "NZ", "PK", "SG", "TH", "TZ", "UG", "ZA", "ZM", "ZW"]
        return leftHand.contains((region ?? Locale.current.region)?.identifier ?? "") ? .left : .right
    }

    #if DEBUG
    static func selfCheck() {
        assert(maneuverType(for: "Turn right onto Stevens Creek Blvd") == .rightTurn)
        assert(maneuverType(for: "Take exit 24B on the left to merge onto US-101 North") == .highwayOffRampLeft)
        assert(maneuverType(for: "At the roundabout, take the third exit at Masjid Chowk") == .roundaboutExit3)
        assert(maneuverType(for: "Take a slight right turn") == .slightRightTurn)
        assert(maneuverType(for: "The destination is on your left") == .arriveAtDestinationLeft)
        assert(roadName(in: "Take exit 402 onto Oregon Expwy toward Embarcadero Rd") == "Oregon Expwy")
        assert(roadName(in: "Keep left toward Stanford Univ") == nil)
        assert(exitLabel(in: "Take exit 12A to merge onto CA-85 North") == "12A")
    }
    #endif
}

@Observable
final class CarPlayCamera {
    private(set) var zoomLevel = 15.0
    var viewport: Viewport = .followPuck(zoom: 15)
    private var navigating = false
    private var framedRoutes: [MKRoute] = []

    func zoom(by step: Double) {
        zoomLevel = min(max(zoomLevel + step, 3), 20)
        follow()
    }

    /// Follows the driver while navigating, frames the routes while previewing.
    func setRoute(_ route: MKRoute?, navigating: Bool, routes: [MKRoute]) {
        guard navigating != self.navigating || routes != framedRoutes else { return }
        self.navigating = navigating
        framedRoutes = routes
        if navigating {
            zoomLevel = 17
            follow()
        } else if !routes.isEmpty {
            let line = LineString(routes.flatMap(\.polyline.coordinates))
            withViewportAnimation(.default(maxDuration: 1)) {
                viewport = .overview(geometry: line, geometryPadding: .init(top: 40, leading: 40, bottom: 40, trailing: 40))
            }
        } else {
            zoomLevel = 15
            follow()
        }
    }

    private func follow() {
        withViewportAnimation(.easeOut(duration: 0.3)) {
            viewport = navigating
                ? .followPuck(zoom: zoomLevel, bearing: .heading, pitch: 50)
                : .followPuck(zoom: zoomLevel)
        }
    }
}

private struct CarPlayMap: View {
    let model: MapModel
    let camera: CarPlayCamera
    @AppStorage("mapTheme") private var theme: MapTheme = .classic
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var camera = camera
        MapboxMaps.Map(viewport: $camera.viewport) {
            Puck2D(bearing: .heading)
            if model.panel == .directions || model.panel == .navigating, let route = model.selectedRoute {
                PolylineAnnotation(lineCoordinates: route.polyline.coordinates)
                    .lineColor(.systemBlue)
                    .lineWidth(8)
            }
        }
        .mapStyle(theme.mapStyle(type: .standard, isDark: colorScheme == .dark, shows3D: true))
        .ignoresSafeArea()
    }
}
