//
//  MapOptions.swift
//  CarPlay_Map_Prototypee
//
//  Small value types the map, search and directions features share.
//

import SwiftUI
import MapKit

enum MapType: String, CaseIterable, Identifiable {
    case standard, muted, hybrid, satellite
    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: "Explore"
        case .muted: "Muted"
        case .hybrid: "Hybrid"
        case .satellite: "Satellite"
        }
    }

    var symbol: String {
        switch self {
        case .standard: "map-trifold"
        case .muted: "circle-half"
        case .hybrid: "stack"
        case .satellite: "globe-hemisphere-west"
        }
    }
}

/// Every MKDirectionsTransportType MapKit offers. Transit is ETA-only in MapKit (no in-app route).
enum TransportMode: String, CaseIterable, Identifiable {
    case driving, walking, cycling, transit
    var id: String { rawValue }

    var label: String {
        switch self {
        case .driving: "Drive"
        case .walking: "Walk"
        case .cycling: "Cycle"
        case .transit: "Transit"
        }
    }

    var symbol: String {
        switch self {
        case .driving: "car"
        case .walking: "person-simple-walk"
        case .cycling: "bicycle"
        case .transit: "tram"
        }
    }

    var transportType: MKDirectionsTransportType {
        switch self {
        case .driving: .automobile
        case .walking: .walking
        case .cycling: .cycling
        case .transit: .transit
        }
    }

    var mapsLaunchMode: String {
        switch self {
        case .driving: MKLaunchOptionsDirectionsModeDriving
        case .walking: MKLaunchOptionsDirectionsModeWalking
        case .cycling: MKLaunchOptionsDirectionsModeCycling
        case .transit: MKLaunchOptionsDirectionsModeTransit
        }
    }
}

/// Quick category searches, backed by MKLocalPointsOfInterestRequest.
enum PlaceCategory: String, CaseIterable, Identifiable {
    case restaurant, cafe, gasStation, evCharger, parking, hotel, grocery, pharmacy, hospital, atm, park
    var id: String { rawValue }

    var label: String {
        switch self {
        case .restaurant: "Restaurants"
        case .cafe: "Coffee"
        case .gasStation: "Gas"
        case .evCharger: "EV Charging"
        case .parking: "Parking"
        case .hotel: "Hotels"
        case .grocery: "Groceries"
        case .pharmacy: "Pharmacies"
        case .hospital: "Hospitals"
        case .atm: "ATMs"
        case .park: "Parks"
        }
    }

    /// Same emoji the map shows for this kind of place.
    var emoji: String { PlaceIcons.kinds[mkCategory]?.emoji ?? "📍" }

    var mkCategory: MKPointOfInterestCategory {
        switch self {
        case .restaurant: .restaurant
        case .cafe: .cafe
        case .gasStation: .gasStation
        case .evCharger: .evCharger
        case .parking: .parking
        case .hotel: .hotel
        case .grocery: .foodMarket
        case .pharmacy: .pharmacy
        case .hospital: .hospital
        case .atm: .atm
        case .park: .park
        }
    }

    init?(_ category: MKPointOfInterestCategory?) {
        guard let match = Self.allCases.first(where: { $0.mkCategory == category }) else { return nil }
        self = match
    }
}
