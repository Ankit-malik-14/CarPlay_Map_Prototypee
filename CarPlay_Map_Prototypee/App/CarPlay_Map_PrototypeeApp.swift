//
//  CarPlay_Map_PrototypeeApp.swift
//  CarPlay_Map_Prototypee
//
//  Created by Ankit Malik on 2026-12-09.
//

import SwiftUI
import SwiftData
import MapboxMaps

@main
struct CarPlay_Map_PrototypeeApp: App {
    @State private var location: LocationService
    @State private var model: MapModel
    @State private var geofences = GeofenceMonitor()

    init() {
        MapboxOptions.accessToken = MapboxToken.value
        let location = LocationService()
        _location = State(initialValue: location)
        _model = State(initialValue: MapModel(location: location))
        #if DEBUG
        Navigation.selfCheck()
        PlaceIcons.selfCheck()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            MapScreen()
                .environment(model)
                .environment(location)
                .environment(geofences)
        }
        .modelContainer(for: SavedPlace.self)
    }
}
