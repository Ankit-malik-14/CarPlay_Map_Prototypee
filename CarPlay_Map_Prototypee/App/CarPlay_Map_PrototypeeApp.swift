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
    @State private var voice: VoiceGuide

    init() {
        let location = LocationManager()
        let voice = VoiceGuide()
        _location = State(initialValue: location)
        _voice = State(initialValue: voice)
        _model = State(initialValue: MapModel(location: location, voice: voice))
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
                .environment(voice)
                .task { await voice.prepare() }
        }
        .modelContainer(for: SavedPlace.self)
    }
}
