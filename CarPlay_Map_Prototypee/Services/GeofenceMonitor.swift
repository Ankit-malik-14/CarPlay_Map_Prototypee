//
//  GeofenceMonitor.swift
//  CarPlay_Map_Prototypee
//
//  "Notify me when I arrive" place alerts, built on CLMonitor (iOS 17+).
//  CLMonitor persists its conditions across launches, so it is the only store.
//

import CoreLocation
import Observation

struct Geofence: Identifiable {
    let id: String
    let center: CLLocationCoordinate2D
    let radius: CLLocationDistance
}

@Observable
final class GeofenceMonitor {
    static let defaultRadius: CLLocationDistance = 150

    private(set) var geofences: [Geofence] = []
    var arrivalMessage: String?

    @ObservationIgnored private var monitor: CLMonitor?

    /// Opens the monitor, restores saved alerts, then listens for arrivals. Runs for the view's lifetime.
    func run() async {
        guard monitor == nil else { return }
        let monitor = await CLMonitor("PlaceAlerts")
        self.monitor = monitor

        var restored: [Geofence] = []
        for id in await monitor.identifiers {
            if let circle = await monitor.record(for: id)?.condition as? CLMonitor.CircularGeographicCondition {
                restored.append(Geofence(id: id, center: circle.center, radius: circle.radius))
            }
        }
        geofences = restored

        do {
            for try await event in await monitor.events where event.state == .satisfied {
                arrivalMessage = "You've arrived at \(event.identifier)"
            }
        } catch {
            // The stream only ends on teardown; nothing to recover.
        }
    }

    func contains(_ name: String) -> Bool {
        geofences.contains { $0.id == name }
    }

    func add(name: String, center: CLLocationCoordinate2D) async {
        guard let monitor else { return }
        let condition = CLMonitor.CircularGeographicCondition(center: center, radius: Self.defaultRadius)
        await monitor.add(condition, identifier: name, assuming: .unsatisfied)
        geofences.removeAll { $0.id == name }
        geofences.append(Geofence(id: name, center: center, radius: Self.defaultRadius))
    }

    func remove(_ name: String) async {
        await monitor?.remove(name)
        geofences.removeAll { $0.id == name }
    }
}
