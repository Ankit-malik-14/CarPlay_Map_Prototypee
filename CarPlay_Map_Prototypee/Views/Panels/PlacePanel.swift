//
//  PlacePanel.swift
//  CarPlay_Map_Prototypee
//
//  Place card: actions, Look Around, contact details, Apple's own place card,
//  3D flyover, sharing (with a map snapshot) and arrival alerts.
//

import SwiftUI
import SwiftData
import MapKit

struct PlacePanel: View {
    @Environment(MapModel.self) private var model
    @Environment(LocationService.self) private var location
    @Environment(GeofenceMonitor.self) private var geofences
    @Environment(\.modelContext) private var modelContext
    @Query private var savedPlaces: [SavedPlace]

    var body: some View {
        if let place = model.place {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PanelHeader(title: place.name ?? "Place", subtitle: subtitle(for: place), onClose: model.closePlace)
                    actions(for: place)
                        .padding(.horizontal, 20)
                    lookAround
                    details(for: place)
                        .padding(.horizontal, 20)
                    more(for: place)
                        .padding(.horizontal, 20)
                }
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func subtitle(for place: MKMapItem) -> String {
        let category = PlaceCategory(place.pointOfInterestCategory)?.label
        let distance = location.location.map { "\(Format.distance($0.distance(from: place.location))) away" }
        return [category, distance].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Actions

    private func actions(for place: MKMapItem) -> some View {
        let saved = savedMatch(for: place)
        let name = place.name ?? "Pin"
        let alertOn = geofences.contains(name)
        return HStack(spacing: 8) {
            Button(action: model.showDirections) {
                ActionLabel(title: "Directions", symbol: "arrow.triangle.turn.up.right.diamond.fill")
            }
            .buttonStyle(.borderedProminent)

            Button {
                toggleSaved(place, existing: saved)
            } label: {
                ActionLabel(title: saved == nil ? "Save" : "Saved", symbol: saved == nil ? "star" : "star.fill")
            }
            .buttonStyle(.bordered)

            Button {
                Task {
                    if alertOn {
                        await geofences.remove(name)
                    } else {
                        await geofences.add(name: name, center: place.location.coordinate)
                        model.toast = "Arrival alert on while the app is open"
                    }
                }
            } label: {
                ActionLabel(title: alertOn ? "Alert On" : "Alert", symbol: alertOn ? "bell.fill" : "bell")
            }
            .buttonStyle(.bordered)

            if let url = model.shareURL {
                ShareLink(item: url,
                          subject: Text(name),
                          message: Text(Format.address(of: place) ?? name),
                          preview: SharePreview(name, image: model.snapshot ?? Image(systemName: "map"))) {
                    ActionLabel(title: "Share", symbol: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }
        }
        .buttonBorderShape(.roundedRectangle(radius: 12))
        .controlSize(.large)
        .sensoryFeedback(.success, trigger: saved != nil) { _, isSaved in isSaved }
    }

    private func savedMatch(for place: MKMapItem) -> SavedPlace? {
        let id = place.identifier?.rawValue
        return savedPlaces.first { saved in
            (id != nil && saved.placeID == id) || CLLocation(saved.coordinate).distance(from: place.location) < 15
        }
    }

    private func toggleSaved(_ place: MKMapItem, existing: SavedPlace?) {
        if let existing {
            modelContext.delete(existing)
            return
        }
        modelContext.insert(SavedPlace(name: place.name ?? "Dropped Pin",
                                       address: Format.address(of: place),
                                       coordinate: place.location.coordinate,
                                       placeID: place.identifier?.rawValue))
        model.toast = "Saved to your places"
    }

    // MARK: Look Around

    @ViewBuilder
    private var lookAround: some View {
        if let scene = model.lookAroundScene {
            LookAroundPreview(initialScene: scene)
                .frame(height: 180)
                .clipShape(.rect(cornerRadius: 16))
                .overlay(alignment: .bottomLeading) {
                    Label("Look Around", systemImage: "binoculars.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: .capsule)
                        .padding(12)
                        .allowsHitTesting(false)
                }
                .padding(.horizontal, 20)
        }
    }

    // MARK: Details

    private func details(for place: MKMapItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let address = place.address?.fullAddress {
                DetailRow(title: "Address", value: address)
            }
            if let phone = place.phoneNumber, let url = URL(string: "tel:\(phone.filter { !$0.isWhitespace })") {
                Divider()
                DetailRow(title: "Phone", value: phone, url: url)
            }
            if let website = place.url {
                Divider()
                DetailRow(title: "Website", value: website.host() ?? website.absoluteString, url: website)
            }
            Divider()
            let coordinate = place.location.coordinate
            DetailRow(title: "Coordinates",
                      value: "\(coordinate.latitude.formatted(.number.precision(.fractionLength(5)))), \(coordinate.longitude.formatted(.number.precision(.fractionLength(5))))")
                .textSelection(.enabled)
        }
        .padding(.horizontal, 16)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
    }

    private func more(for place: MKMapItem) -> some View {
        VStack(spacing: 0) {
            MoreRow(title: "3D Flyover", symbol: "rotate.3d", action: model.startFlyover)
            Divider().padding(.leading, 52)
            if place.identifier != nil {
                MoreRow(title: "Apple Place Card", symbol: "info.circle") { model.appleDetailItem = place }
                Divider().padding(.leading, 52)
            }
            MoreRow(title: "Open in Apple Maps", symbol: "map", action: model.openInAppleMaps)
        }
        .background(.background.secondary, in: .rect(cornerRadius: 16))
    }
}

private struct ActionLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.body.weight(.semibold))
            Text(title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }
}

private struct DetailRow: View {
    let title: String
    let value: String
    var url: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            if let url {
                Link(value, destination: url)
            } else {
                Text(value)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

private struct MoreRow: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.tint)
                    .frame(width: 24)
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
