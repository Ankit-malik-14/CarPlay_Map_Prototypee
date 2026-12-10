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
    private var shownStep = -1
    private var didFinishTrip = false

    // MARK: Scene

    func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController,
                                  to window: CPWindow) {
        self.window = window
        interface = interfaceController
        window.rootViewController = UIHostingController(
            rootView: CarPlayMap(model: model, location: Self.location, camera: camera))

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
        session = mapTemplate.startNavigationSession(for: trip)
        shownStep = -1
        didFinishTrip = false
    }

    private func updateSession() {
        guard let session, let trip else { return }
        if model.stepIndex != shownStep {
            shownStep = model.stepIndex
            session.upcomingManeuvers = [maneuver(model.currentInstruction)]
                + (model.nextInstruction.map { [maneuver($0)] } ?? [])
        }
        if let distance = model.distanceToNextManeuver, let current = session.upcomingManeuvers.first {
            session.updateEstimates(estimates(distance, time: nil), for: current)
        }
        if let distance = model.remainingDistance {
            mapTemplate.update(estimates(distance, time: model.remainingTime), for: trip, with: .default)
        }
        if model.hasArrived, !didFinishTrip {
            didFinishTrip = true
            session.finishTrip()
        }
    }

    private func maneuver(_ instruction: String) -> CPManeuver {
        let maneuver = CPManeuver()
        maneuver.instructionVariants = [instruction]
        maneuver.symbolImage = UIImage(named: "soft-\(Navigation.symbol(for: instruction))") // same arrows as the phone banner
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
    let location: LocationService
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
        // The phone screen may not exist when the app runs only on CarPlay, so the car screen
        // also feeds location to navigation. Repeat calls with the same fix are harmless.
        .onChange(of: location.location) { _, newLocation in model.locationDidUpdate(newLocation) }
    }
}
