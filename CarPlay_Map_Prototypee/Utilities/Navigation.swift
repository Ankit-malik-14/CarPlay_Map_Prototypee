//
//  Navigation.swift
//  CarPlay_Map_Prototypee
//
//  Pure helpers (no UI state) for turn-by-turn, measuring and formatting.
//

import Foundation
import MapKit

enum Navigation {
    /// Generous enough to tolerate GPS drift without skipping a maneuver early.
    static let advanceThreshold: CLLocationDistance = 40
    static let arrivalThreshold: CLLocationDistance = 30
    /// Standing still this long beside the place means parked, not a short stop in traffic.
    static let parkedAfter: TimeInterval = 15
    /// Wider than GPS drift plus a big junction, so only a real wrong turn counts as off route.
    static let offRouteThreshold: CLLocationDistance = 50
    /// This close to the place, leaving the route is usually parking, not a wrong turn.
    static let nearDestination: CLLocationDistance = 150

    /// Advances past every step whose end point is within the threshold. Never moves
    /// backwards, so passing near an earlier step's end (loop / U-turn) can't reset it.
    static func advancedStepIndex(_ index: Int, location: CLLocation, endpoints: [CLLocationCoordinate2D]) -> Int {
        var index = index
        while index < endpoints.count - 1, location.distance(from: CLLocation(endpoints[index])) <= advanceThreshold {
            index += 1
        }
        return index
    }

    /// Being near the place isn't enough: the route may pass it on the far side of the road first.
    /// So the driver must be on the last step, or have parked beside the place. On the last step
    /// the route's end counts too, since a big venue's pin can be far from the road.
    static func hasArrived(toPlace: CLLocationDistance, toRouteEnd: CLLocationDistance,
                           onLastStep: Bool, stoppedFor: TimeInterval) -> Bool {
        if onLastStep { return min(toPlace, toRouteEnd) < arrivalThreshold }
        return toPlace < arrivalThreshold && stoppedFor >= parkedAfter
    }

    /// Shortest distance from `location` to the line through `path`.
    static func distance(from location: CLLocation, to path: [CLLocationCoordinate2D]) -> CLLocationDistance {
        let point = MKMapPoint(location.coordinate)
        let points = path.map(MKMapPoint.init)
        guard points.count > 1 else { return points.first?.distance(to: point) ?? .infinity }
        return zip(points, points.dropFirst()).map { a, b in
            let dx = b.x - a.x, dy = b.y - a.y
            let length = dx * dx + dy * dy
            let t = length > 0 ? min(max(((point.x - a.x) * dx + (point.y - a.y) * dy) / length, 0), 1) : 0
            return MKMapPoint(x: a.x + t * dx, y: a.y + t * dy).distance(to: point)
        }.min() ?? .infinity
    }

    /// The first step from `index` on that `location` is actually on, for joining a route partway.
    /// Stays at `index` when none is close.
    static func joinedStepIndex(_ index: Int, location: CLLocation, steps: [[CLLocationCoordinate2D]]) -> Int {
        steps.indices.dropFirst(index).first { distance(from: location, to: steps[$0]) <= offRouteThreshold } ?? index
    }

    // shortcut: guesses the arrow (a soft icon name) from English instruction text; use step
    // geometry for real turn icons.
    static func symbol(for instruction: String) -> String {
        let text = instruction.lowercased()
        if text.contains("arrive") || text.contains("destination") { return "flag-checkered" }
        if text.contains("u-turn") { return "arrow-u-up-left" }
        if text.contains("roundabout") { return "arrows-clockwise" }
        if text.contains("slight left") || text.contains("keep left") { return "arrow-up-left" }
        if text.contains("slight right") || text.contains("keep right") { return "arrow-up-right" }
        if text.contains("left") { return "arrow-bend-up-left" }
        if text.contains("right") { return "arrow-bend-up-right" }
        return "arrow-up"
    }

    #if DEBUG
    static func selfCheck() {
        let points = [CLLocationCoordinate2D(latitude: 0, longitude: 0.0003),
                      CLLocationCoordinate2D(latitude: 0, longitude: 0.0007),
                      CLLocationCoordinate2D(latitude: 0, longitude: 0.01)]
        assert(advancedStepIndex(0, location: CLLocation(latitude: 0, longitude: 0.0005), endpoints: points) == 2)
        assert(advancedStepIndex(1, location: CLLocation(latitude: 0, longitude: 0.0003), endpoints: points) == 1, "must not go backwards")
        assert(advancedStepIndex(0, location: CLLocation(latitude: 1, longitude: 1), endpoints: points) == 0)
        assert(advancedStepIndex(0, location: CLLocation(latitude: 0, longitude: 0), endpoints: []) == 0)
        assert(!hasArrived(toPlace: 10, toRouteEnd: 10, onLastStep: false, stoppedFor: 0), "passing the place before the final U-turn")
        assert(hasArrived(toPlace: 10, toRouteEnd: 10, onLastStep: true, stoppedFor: 0))
        assert(hasArrived(toPlace: 200, toRouteEnd: 10, onLastStep: true, stoppedFor: 0), "pin far from the road")
        assert(hasArrived(toPlace: 10, toRouteEnd: 10, onLastStep: false, stoppedFor: 15), "parked early")
        assert(!hasArrived(toPlace: 60, toRouteEnd: 60, onLastStep: true, stoppedFor: 60), "waiting short of the place")

        // 0.001° ≈ 111 m at the equator.
        let east = [CLLocationCoordinate2D(latitude: 0, longitude: 0), .init(latitude: 0, longitude: 0.01)]
        let north = [CLLocationCoordinate2D(latitude: 0, longitude: 0.01), .init(latitude: 0.01, longitude: 0.01)]
        assert(abs(distance(from: CLLocation(latitude: 0.001, longitude: 0.005), to: east) - 111) < 2, "middle of a long segment")
        assert(abs(distance(from: CLLocation(latitude: 0, longitude: 0.011), to: east) - 111) < 2, "past the end")
        assert(distance(from: CLLocation(latitude: 0, longitude: 0), to: []) == .infinity)
        assert(joinedStepIndex(0, location: CLLocation(latitude: 0.005, longitude: 0.01), steps: [east, north]) == 1)
        assert(joinedStepIndex(1, location: CLLocation(latitude: 0, longitude: 0.005), steps: [east, north]) == 1, "must not go backwards")
        assert(joinedStepIndex(0, location: CLLocation(latitude: 1, longitude: 1), steps: [east, north]) == 0)
        assert(symbol(for: "Turn right onto Main St") == "arrow-bend-up-right")
        assert(symbol(for: "Keep left at the fork") == "arrow-up-left")

        // ~111 m square at the equator ≈ 12,300 m².
        let square = [CLLocationCoordinate2D(latitude: 0, longitude: 0), .init(latitude: 0, longitude: 0.001),
                      .init(latitude: 0.001, longitude: 0.001), .init(latitude: 0.001, longitude: 0)]
        assert(abs(Geo.area(of: square) - 12_364) < 250)
        assert(Geo.area(of: Array(square.prefix(2))) == 0)
        assert(abs(Geo.pathLength(square) - 333) < 5)

        let view = MKCoordinateRegion(center: .init(latitude: 37, longitude: -122),
                                      span: .init(latitudeDelta: 0.02, longitudeDelta: 0.02))
        assert(Geo.needsRefetch(last: nil, new: view))
        assert(!Geo.needsRefetch(last: view, new: view), "same view must not refetch")
        var nudged = view; nudged.center.latitude += 0.004 // a fifth of the view
        assert(!Geo.needsRefetch(last: view, new: nudged), "small pan must not refetch")
        var panned = view; panned.center.longitude += 0.006 // over a quarter
        assert(Geo.needsRefetch(last: view, new: panned))
        var zoomedIn = view; zoomedIn.span = .init(latitudeDelta: 0.01, longitudeDelta: 0.01)
        assert(Geo.needsRefetch(last: view, new: zoomedIn))
        assert(Geo.region(view, contains: view.center))
        assert(!Geo.region(view, contains: .init(latitude: 37.02, longitude: -122)))
        assert(Geo.region(view, contains: .init(latitude: 37.015, longitude: -122), scale: 2))
    }
    #endif
}

enum Geo {
    /// Above this zoom (≈5 km tall) the map is too far out for place icons, like Apple Maps.
    static let maxPlacesSpan: CLLocationDegrees = 0.05

    /// Apple throttles MKLocalSearch, so only refetch when the view moved or zoomed meaningfully:
    /// center shifted more than a quarter of the last view, or zoom changed by more than ~1.6x.
    static func needsRefetch(last: MKCoordinateRegion?, new: MKCoordinateRegion) -> Bool {
        guard let last else { return true }
        let moved = abs(new.center.latitude - last.center.latitude) > last.span.latitudeDelta / 4
            || abs(new.center.longitude - last.center.longitude) > last.span.longitudeDelta / 4
        let zoom = new.span.latitudeDelta / max(last.span.latitudeDelta, .ulpOfOne)
        return moved || zoom < 0.6 || zoom > 1.6
    }

    /// True when `coordinate` lies inside `region` grown by `scale` (1 = the region itself).
    static func region(_ region: MKCoordinateRegion, contains coordinate: CLLocationCoordinate2D, scale: Double = 1) -> Bool {
        abs(coordinate.latitude - region.center.latitude) <= region.span.latitudeDelta * scale / 2
            && abs(coordinate.longitude - region.center.longitude) <= region.span.longitudeDelta * scale / 2
    }

    static func pathLength(_ coordinates: [CLLocationCoordinate2D]) -> CLLocationDistance {
        zip(coordinates, coordinates.dropFirst()).reduce(0) { $0 + CLLocation($1.0).distance(from: CLLocation($1.1)) }
    }

    /// Shoelace area in map points, scaled to m² at the mean latitude. Fine for city-scale shapes.
    static func area(of coordinates: [CLLocationCoordinate2D]) -> Double {
        guard coordinates.count >= 3 else { return 0 }
        let points = coordinates.map(MKMapPoint.init)
        let doubled = zip(points, Array(points.dropFirst()) + [points[0]]).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }
        let meanLatitude = coordinates.map(\.latitude).reduce(0, +) / Double(coordinates.count)
        let metersPerPoint = MKMetersPerMapPointAtLatitude(meanLatitude)
        return abs(doubled) / 2 * metersPerPoint * metersPerPoint
    }
}

enum Format {
    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func distance(_ meters: CLLocationDistance) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    /// Written out in full ("200 meters", not "200 m") so speech never reads "m" as minutes.
    static func spokenDistance(_ meters: CLLocationDistance) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .wide, usage: .road))
    }

    static func area(_ squareMeters: Double) -> String {
        let unit: UnitArea = squareMeters >= 1_000_000 ? .squareKilometers : .squareMeters
        return Measurement(value: squareMeters, unit: UnitArea.squareMeters).converted(to: unit)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...2))))
    }

    static func address(of item: MKMapItem) -> String? {
        item.address?.shortAddress ?? item.address?.fullAddress
    }
}

extension CLLocation {
    convenience init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}

extension MKPolyline {
    var coordinates: [CLLocationCoordinate2D] {
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: pointCount)
        getCoordinates(&coords, range: NSRange(location: 0, length: pointCount))
        return coords
    }
}
