//
//  SavedPlace.swift
//  CarPlay_Map_Prototypee
//

import Foundation
import SwiftData
import CoreLocation

@Model
final class SavedPlace {
    var name: String
    var address: String?
    var latitude: Double
    var longitude: Double
    /// Apple's stable Place ID (MKMapItem.Identifier) when the place came from Maps data,
    /// so fresh details (hours, phone, Look Around) can be refetched later.
    var placeID: String?
    var createdAt: Date

    init(name: String, address: String?, coordinate: CLLocationCoordinate2D, placeID: String?) {
        self.name = name
        self.address = address
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.placeID = placeID
        self.createdAt = .now
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
