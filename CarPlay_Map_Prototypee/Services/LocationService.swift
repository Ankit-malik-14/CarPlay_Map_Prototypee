//
//  LocationService.swift
//  CarPlay_Map_Prototypee
//
//  Slimmed from GPS Coordinates AppVersal's LocationService: when-in-use
//  location + heading, kept running in the background only during navigation.
//

import CoreLocation
import Observation

@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private(set) var location: CLLocation?
    private(set) var isDenied = false

    /// Called directly for every fix: SwiftUI's onChange doesn't run while the phone is locked.
    @ObservationIgnored var onUpdate: ((CLLocation) -> Void)?

    /// Needs the "location" background mode in the Info.plist; CoreLocation crashes without it.
    @ObservationIgnored var runsInBackground = false {
        didSet {
            manager.allowsBackgroundLocationUpdates = runsInBackground
            manager.showsBackgroundLocationIndicator = runsInBackground
            manager.pausesLocationUpdatesAutomatically = !runsInBackground
        }
    }

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.requestWhenInUseAuthorization()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            isDenied = false
            manager.startUpdatingLocation()
        case .denied, .restricted:
            isDenied = true
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        location = latest
        onUpdate?(latest)
    }
}
