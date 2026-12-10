//
//  HomePanel.swift
//  CarPlay_Map_Prototypee
//
//  Default sheet: search with live suggestions, category shortcuts, saved places
//  and place alerts.
//

import SwiftUI
import SwiftData
import MapKit

struct HomePanel: View {
    @Environment(MapModel.self) private var model
    @Environment(LocationService.self) private var location
    @Environment(GeofenceMonitor.self) private var geofences
    @Environment(\.modelContext) private var modelContext
    @Environment(\.clayPalette) private var palette
    @Query(sort: \SavedPlace.createdAt, order: .reverse) private var savedPlaces: [SavedPlace]
    @State private var completer = LocationSearchCompleter()
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchField
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 12)

            List {
                if completer.queryFragment.isEmpty {
                    categoriesSection
                    if location.isDenied { locationDeniedSection }
                    savedSection
                    if !geofences.geofences.isEmpty { alertsSection }
                } else {
                    suggestionsSection
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 0, for: .scrollContent)
        }
        .onChange(of: isSearchFocused) { _, focused in
            if focused { model.detent = .large }
        }
        .onChange(of: model.visibleRegion?.center.latitude) {
            if let center = model.visibleRegion?.center { completer.setBiasRegion(center: center) }
        }
    }

    // MARK: Search

    private var searchField: some View {
        @Bindable var completer = completer
        return HStack(spacing: 10) {
            SoftIcon("magnifying-glass")
                .foregroundStyle(palette.inkSoft)
            TextField("Where to, gorgeous?", text: $completer.queryFragment)
                .foregroundStyle(palette.ink)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit {
                    let text = completer.queryFragment.trimmingCharacters(in: .whitespaces)
                    guard !text.isEmpty else { return }
                    completer.queryFragment = ""
                    model.search(text: text)
                }
            if !completer.queryFragment.isEmpty {
                Button { completer.queryFragment = "" } label: {
                    SoftLabel("Clear", icon: "x-circle").labelStyle(.iconOnly)
                }
                .foregroundStyle(palette.inkSoft)
                .frame(width: 44, height: 44)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .frame(minHeight: ClaySize.button + 4)
        .clayInset()
    }

    private var suggestionsSection: some View {
        ForEach(completer.results, id: \.self) { result in
            Button {
                isSearchFocused = false
                completer.queryFragment = ""
                model.select(result)
            } label: {
                ClayRow {
                    IconBubble(icon: "map-pin")
                } content: {
                    Text(result.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.ink)
                    if !result.subtitle.isEmpty {
                        Text(result.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(palette.inkSoft)
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(SquishStyle())
            .clayListRow()
        }
    }

    // MARK: Browse

    private var categoriesSection: some View {
        Section {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(PlaceCategory.allCases) { category in
                        Button {
                            model.search(category: category)
                        } label: {
                            VStack(spacing: 6) {
                                Text(category.emoji)
                                    .font(.title2)
                                    .frame(width: ClaySize.chip, height: ClaySize.chip)
                                    .clayCircle(depth: 0.6)
                                Text(category.label)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                            }
                            .frame(width: 72)
                        }
                        .buttonStyle(SquishStyle())
                        .accessibilityLabel("Find \(category.label)")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .clayListRow(padded: false)
        } header: {
            ClaySectionHeader("Find nearby ✨")
        }
    }

    private var locationDeniedSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                ClayRow {
                    IconBubble(icon: "navigation-arrow")
                } content: {
                    Text("Location is off")
                        .font(.headline)
                        .foregroundStyle(palette.ink)
                    Text("Turn it on in Settings so we can show where you are and get you there.")
                        .font(.subheadline)
                        .foregroundStyle(palette.inkSoft)
                }
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link(destination: url) {
                        Text("Open Settings")
                            .padding(.horizontal, 20)
                            .frame(height: ClaySize.button)
                    }
                    .buttonStyle(.clay(.accent))
                }
            }
            .clayListRow()
        }
    }

    private var savedSection: some View {
        Section {
            if savedPlaces.isEmpty {
                Text("Places you save show up here 💕 Long-press the map to drop a pin anywhere.")
                    .font(.subheadline)
                    .foregroundStyle(palette.inkSoft)
                    .padding(.horizontal, 24)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            ForEach(savedPlaces) { place in
                Button {
                    Task { await model.open(place) }
                } label: {
                    ClayRow {
                        IconBubble(icon: "star-fill")
                    } content: {
                        Text(place.name)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(palette.ink)
                        if let address = place.address {
                            Text(address)
                                .font(.subheadline)
                                .foregroundStyle(palette.inkSoft)
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(SquishStyle())
                .clayListRow()
            }
            .onDelete { offsets in
                offsets.map { savedPlaces[$0] }.forEach(modelContext.delete)
            }
        } header: {
            ClaySectionHeader("Saved 💖")
        }
    }

    private var alertsSection: some View {
        Section {
            ForEach(geofences.geofences) { fence in
                ClayRow {
                    IconBubble(icon: "bell")
                } content: {
                    Text(fence.id)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.ink)
                }
                .clayListRow()
            }
            .onDelete { offsets in
                let names = offsets.map { geofences.geofences[$0].id }
                Task { for name in names { await geofences.remove(name) } }
            }
        } header: {
            ClaySectionHeader("Arrival alerts")
        } footer: {
            Text("While the app is open, we'll tell you when you're within \(Format.distance(GeofenceMonitor.defaultRadius)) of these places.")
                .font(.footnote)
                .foregroundStyle(palette.inkSoft)
                .padding(.horizontal, 24)
        }
    }
}

// MARK: - Shared list pieces

/// A list row as a white clay pill: leading emoji bubble + text.
struct ClayRow<Leading: View, Content: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 2) { content }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(minHeight: ClaySize.tile)
        .clay(cornerRadius: ClaySize.controlRadius, depth: 0.6)
        .contentShape(.rect(cornerRadius: ClaySize.controlRadius))
    }
}

struct ClaySectionHeader: View {
    let title: String
    @Environment(\.clayPalette) private var palette

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.headline.weight(.bold))
            .foregroundStyle(palette.ink)
            .textCase(nil)
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .listRowInsets(EdgeInsets())
    }
}

extension View {
    /// Clear, separator-free list row with room for the clay shadow.
    func clayListRow(padded: Bool = true) -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(padded ? EdgeInsets(top: 5, leading: 20, bottom: 7, trailing: 20) : EdgeInsets())
    }
}
