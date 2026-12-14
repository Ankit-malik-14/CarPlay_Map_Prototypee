//
//  LocationSearchCompleter.swift
//  CarPlay_Map_Prototypee (copied from GPS Coordinates AppVersal)
//
//  App Store parity: wraps MKLocalSearchCompleter for the map search
//  screen's live autocomplete. Search queries go to Apple's Maps service
//  (the same as CLGeocoder already relied on for FR-2's reverse geocoding)
//  — this is place-name lookup, not a live location feed off the device.
//

import MapKit
import Observation

@Observable
final class LocationSearchCompleter: NSObject {
    var queryFragment: String = "" {
        didSet {
            guard queryFragment != oldValue else { return }
            pendingQuery?.cancel()
            guard !queryFragment.isEmpty else {
                completer.cancel()
                completer.queryFragment = ""
                results = []
                return
            }
            // Apple allows about 100 autocomplete requests a minute, so wait for a typing pause.
            pendingQuery = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, let self else { return }
                completer.queryFragment = queryFragment
            }
        }
    }
    private(set) var results: [MKLocalSearchCompletion] = []

    @ObservationIgnored private let completer = MKLocalSearchCompleter()
    @ObservationIgnored private var pendingQuery: Task<Void, Never>?

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    /// Biases results toward the user's current area, when known, so
    /// searching "Main St" surfaces the nearby one first.
    func setBiasRegion(center: CLLocationCoordinate2D) {
        completer.region = MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)
        )
    }

    func resolve(_ completion: MKLocalSearchCompletion) async -> (name: String, coordinate: CLLocationCoordinate2D)? {
        let request = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: request)
        guard let response = try? await search.start(), let item = response.mapItems.first else {
            return nil
        }
        let name = item.name ?? completion.title
        return (name, item.location.coordinate)
    }
}

extension LocationSearchCompleter: MKLocalSearchCompleterDelegate {
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        results = completer.results
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        // Throttled or offline: keep the last suggestions; "no matches" really is empty.
        if (error as? MKError)?.code == .placemarkNotFound { results = [] }
    }
}
