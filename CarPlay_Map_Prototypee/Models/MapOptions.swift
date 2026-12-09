//
//  MapOptions.swift
//  CarPlay_Map_Prototypee
//
//  Small value types the map, search and directions features share.
//

import SwiftUI
import MapKit
import SwiftData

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
        case .standard: "map"
        case .muted: "map.circle"
        case .hybrid: "square.2.layers.3d"
        case .satellite: "globe.americas.fill"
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
        case .driving: "car.fill"
        case .walking: "figure.walk"
        case .cycling: "bicycle"
        case .transit: "tram.fill"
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
    case restaurant, cafe, gasStation, evCharger, parking, hotel, grocery, pharmacy, hospital, atm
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
        }
    }

    var symbol: String {
        switch self {
        case .restaurant: "fork.knife"
        case .cafe: "cup.and.saucer.fill"
        case .gasStation: "fuelpump.fill"
        case .evCharger: "bolt.car.fill"
        case .parking: "parkingsign"
        case .hotel: "bed.double.fill"
        case .grocery: "cart.fill"
        case .pharmacy: "pills.fill"
        case .hospital: "cross.fill"
        case .atm: "banknote.fill"
        }
    }

    /// Mirrors the hues Apple Maps uses for these categories, so pins and rows read the same.
    var color: Color {
        switch self {
        case .restaurant, .cafe: .orange
        case .gasStation, .parking: .blue
        case .evCharger, .atm: .green
        case .hotel: .purple
        case .grocery: .yellow
        case .pharmacy, .hospital: .red
        }
    }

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
        }
    }

    init?(_ category: MKPointOfInterestCategory?) {
        guard let match = Self.allCases.first(where: { $0.mkCategory == category }) else { return nil }
        self = match
    }
}

/// Map selection tag: results and saved places are our own markers; POIs come through as MapFeature.
enum PinID: Hashable {
    case result(Int)
    case saved(PersistentIdentifier)
    case dropped
}
