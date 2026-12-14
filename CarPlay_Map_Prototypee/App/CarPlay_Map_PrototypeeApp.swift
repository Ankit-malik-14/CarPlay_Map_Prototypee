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
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var location: LocationService
    @State private var model: MapModel
    @State private var geofences = GeofenceMonitor()
    @AppStorage("mapTheme") private var theme: MapTheme = .classic
    @State private var voice: VoiceGuide

    init() {
        MapboxOptions.accessToken = MapboxToken.value
        let location = LocationService()
        let voice = VoiceGuide()
        _location = State(initialValue: location)
        _voice = State(initialValue: voice)
        let model = MapModel(location: location, voice: voice)
        _model = State(initialValue: model)
        CarPlaySceneDelegate.model = model
        CarPlaySceneDelegate.location = location
        #if DEBUG
        Navigation.selfCheck()
        PlaceIcons.selfCheck()
        RouteMetadata.selfCheck()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            MapScreen()
                .environment(model)
                .environment(location)
                .environment(geofences)
                .fontDesign(.rounded) // soft, bubbly type everywhere
                .environment(\.clayPalette, theme.clay) // the interface follows the map theme
                .tint(theme.clay.accentInk)
                .environment(voice)
                .task { await voice.prepare() }
        }
        .modelContainer(for: SavedPlace.self)
    }
}
