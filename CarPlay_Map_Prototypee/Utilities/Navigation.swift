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

    /// Advances past every step whose end point is within the threshold. Never moves
    /// backwards, so passing near an earlier step's end (loop / U-turn) can't reset it.
    static func advancedStepIndex(_ index: Int, location: CLLocation, endpoints: [CLLocationCoordinate2D]) -> Int {
        var index = index
        while index < endpoints.count - 1, location.distance(from: CLLocation(endpoints[index])) <= advanceThreshold {
            index += 1
        }
        return index
    }

    // shortcut: guesses the arrow from English instruction text; use step geometry for real turn icons.
    static func symbol(for instruction: String) -> String {
        let text = instruction.lowercased()
        if text.contains("arrive") || text.contains("destination") { return "flag.checkered" }
        if text.contains("u-turn") { return "arrow.uturn.left" }
        if text.contains("roundabout") { return "arrow.triangle.turn.up.right.circle" }
        if text.contains("slight left") || text.contains("keep left") { return "arrow.up.left" }
        if text.contains("slight right") || text.contains("keep right") { return "arrow.up.right" }
        if text.contains("left") { return "arrow.turn.up.left" }
        if text.contains("right") { return "arrow.turn.up.right" }
        return "arrow.up"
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
        assert(symbol(for: "Turn right onto Main St") == "arrow.turn.up.right")
        assert(symbol(for: "Keep left at the fork") == "arrow.up.left")

        // ~111 m square at the equator ≈ 12,300 m².
        let square = [CLLocationCoordinate2D(latitude: 0, longitude: 0), .init(latitude: 0, longitude: 0.001),
                      .init(latitude: 0.001, longitude: 0.001), .init(latitude: 0.001, longitude: 0)]
        assert(abs(Geo.area(of: square) - 12_364) < 250)
        assert(Geo.area(of: Array(square.prefix(2))) == 0)
        assert(abs(Geo.pathLength(square) - 333) < 5)
    }
    #endif
}

enum Geo {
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
