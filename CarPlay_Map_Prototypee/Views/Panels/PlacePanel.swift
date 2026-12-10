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
    @Environment(\.clayPalette) private var palette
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
                .padding(.bottom, 28)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func subtitle(for place: MKMapItem) -> String {
        let kind = "\(PlaceIcons.emoji(for: place, theme: .classic)) \(PlaceIcons.label(for: place))"
        let distance = location.location.map { "\(Format.distance($0.distance(from: place.location))) away" }
        return [kind, distance].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Actions

    private func actions(for place: MKMapItem) -> some View {
        let saved = savedMatch(for: place)
        let name = place.name ?? "Pin"
        let alertOn = geofences.contains(name)
        return HStack(spacing: 10) {
            Button(action: model.showDirections) {
                ActionLabel(title: "Directions", icon: "signpost")
            }
            .buttonStyle(.clay(.accent, shape: .rounded))

            Button {
                toggleSaved(place, existing: saved)
            } label: {
                ActionLabel(title: saved == nil ? "Save" : "Saved", icon: saved == nil ? "star" : "star-fill",
                            isOn: saved != nil)
            }
            .buttonStyle(.clay(shape: .rounded))

            Button {
                Task {
                    if alertOn {
                        await geofences.remove(name)
                    } else {
                        await geofences.add(name: name, center: place.location.coordinate)
                        model.toast = "Arrival alert on while the app is open 🔔"
                    }
                }
            } label: {
                ActionLabel(title: alertOn ? "Alert on" : "Alert", icon: alertOn ? "bell-ringing" : "bell", isOn: alertOn)
            }
            .buttonStyle(.clay(shape: .rounded))

            if let url = model.shareURL {
                ShareLink(item: url,
                          subject: Text(name),
                          message: Text(Format.address(of: place) ?? name),
                          preview: SharePreview(name, image: model.snapshot ?? Image("soft-map-trifold"))) {
                    ActionLabel(title: "Share", icon: "export")
                }
                .buttonStyle(.clay(shape: .rounded))
            }
        }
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
        model.toast = "Saved to your places 💖"
    }

    // MARK: Look Around

    @ViewBuilder
    private var lookAround: some View {
        if let scene = model.lookAroundScene {
            LookAroundPreview(initialScene: scene)
                .frame(height: 180)
                .clipShape(.rect(cornerRadius: ClaySize.cardRadius, style: .continuous))
                .padding(5)
                .clay(cornerRadius: ClaySize.cardRadius + 5)
                .overlay(alignment: .bottomLeading) {
                    SoftLabel("Look Around", icon: "binoculars", size: ClaySize.iconSmall)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .clay(cornerRadius: 16, depth: 0.4)
                        .padding(16)
                        .allowsHitTesting(false)
                }
                .padding(.horizontal, 20)
        }
    }

    // MARK: Details

    private func details(for place: MKMapItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let address = place.address?.fullAddress {
                DetailRow(icon: "map-pin-area", title: "Address", value: address)
            }
            if let phone = place.phoneNumber, let url = URL(string: "tel:\(phone.filter { !$0.isWhitespace })") {
                DetailRow(icon: "phone", title: "Phone", value: phone, url: url)
            }
            if let website = place.url {
                DetailRow(icon: "globe-hemisphere-west", title: "Website", value: website.host() ?? website.absoluteString, url: website)
            }
            let coordinate = place.location.coordinate
            DetailRow(icon: "map-pin", title: "Coordinates",
                      value: "\(coordinate.latitude.formatted(.number.precision(.fractionLength(5)))), \(coordinate.longitude.formatted(.number.precision(.fractionLength(5))))")
                .textSelection(.enabled)
        }
        .padding(.vertical, 6)
        .clay()
    }

    private func more(for place: MKMapItem) -> some View {
        VStack(spacing: 10) {
            MoreRow(title: "3D Flyover", icon: "cube-focus", action: model.startFlyover)
            if place.identifier != nil {
                MoreRow(title: "Apple Place Card", icon: "info") { model.appleDetailItem = place }
            }
            MoreRow(title: "Open in Apple Maps", icon: "map-trifold", action: model.openInAppleMaps)
        }
    }
}

/// Icon over a short label, the content of every action tile.
private struct ActionLabel: View {
    let title: String
    let icon: String
    var isOn = false
    @Environment(\.clayPalette) private var palette

    var body: some View {
        VStack(spacing: 4) {
            SoftIcon(icon, size: ClaySize.iconLarge)
                .foregroundStyle(isOn ? palette.accentInk : palette.ink)
            Text(title).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(palette.ink)
        .frame(maxWidth: .infinity, minHeight: ClaySize.tile)
    }
}

private struct DetailRow: View {
    let icon: String
    let title: String
    let value: String
    var url: URL?
    @Environment(\.clayPalette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SoftIcon(icon)
                .foregroundStyle(palette.inkSoft)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(palette.inkSoft)
                if let url {
                    Link(value, destination: url)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.accentInk)
                } else {
                    Text(value).foregroundStyle(palette.ink)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

private struct MoreRow: View {
    let title: String
    let icon: String
    let action: () -> Void
    @Environment(\.clayPalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconBubble(icon: icon)
                Text(title).font(.body.weight(.semibold))
                Spacer()
                SoftIcon("caret-right", size: ClaySize.iconSmall)
                    .foregroundStyle(palette.inkSoft)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: ClaySize.tile)
        }
        .buttonStyle(.clay(shape: .rounded))
    }
}
