//
//  CarPlay_Map_PrototypeeApp.swift
//  CarPlay_Map_Prototypee
//
//  Created by Ankit Malik on 2026-12-09.
//

import SwiftUI
import SwiftData

@main
struct CarPlay_Map_PrototypeeApp: App {
    @State private var location: LocationManager
    @State private var model: MapModel
    @State private var geofences = GeofenceMonitor()

    init() {
        let location = LocationManager()
        _location = State(initialValue: location)
        _model = State(initialValue: MapModel(location: location))
        #if DEBUG
        Navigation.selfCheck()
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
