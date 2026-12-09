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
    @Environment(LocationManager.self) private var location
    @Environment(GeofenceMonitor.self) private var geofences
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedPlace.createdAt, order: .reverse) private var savedPlaces: [SavedPlace]
    @State private var completer = LocationSearchCompleter()
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchField
                .padding(.horizontal, 16)
                .padding(.top, 20)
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
            .listStyle(.insetGrouped)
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
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Search Maps", text: $completer.queryFragment)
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
                Button("Clear", systemImage: "xmark.circle.fill") { completer.queryFragment = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(.quaternary.opacity(0.7), in: .rect(cornerRadius: 12))
    }

    private var suggestionsSection: some View {
        Section {
            ForEach(completer.results, id: \.self) { result in
                Button {
                    isSearchFocused = false
                    completer.queryFragment = ""
                    model.select(result)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(.secondary)
                            .frame(width: 32)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.title).foregroundStyle(.primary)
                            if !result.subtitle.isEmpty {
                                Text(result.subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Browse

    private var categoriesSection: some View {
        Section("Find Nearby") {
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(PlaceCategory.allCases) { category in
                        Button {
                            model.search(category: category)
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: category.symbol)
                                    .font(.title3)
                                    .foregroundStyle(.white)
                                    .frame(width: 52, height: 52)
                                    .background(category.color.gradient, in: .circle)
                                Text(category.label)
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                            .frame(width: 72)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .listRowInsets(EdgeInsets())
        }
    }

    private var locationDeniedSection: some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Location is off").font(.headline)
                    Text("Turn on location in Settings to see where you are and get directions.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "location.slash.fill").foregroundStyle(.orange)
            }
            if let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url)
            }
        }
    }

    private var savedSection: some View {
        Section("Saved") {
            if savedPlaces.isEmpty {
                Text("Places you save appear here. Long-press the map to drop a pin anywhere.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(savedPlaces) { place in
                Button {
                    Task { await model.open(place) }
                } label: {
                    HStack(spacing: 12) {
                        RowIcon(symbol: "star.fill", color: .yellow)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.name).foregroundStyle(.primary)
                            if let address = place.address {
                                Text(address)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
            .onDelete { offsets in
                offsets.map { savedPlaces[$0] }.forEach(modelContext.delete)
            }
        }
    }

    private var alertsSection: some View {
        Section {
            ForEach(geofences.geofences) { fence in
                Label(fence.id, systemImage: "bell")
            }
            .onDelete { offsets in
                let names = offsets.map { geofences.geofences[$0].id }
                Task { for name in names { await geofences.remove(name) } }
            }
        } header: {
            Text("Arrival Alerts")
        } footer: {
            Text("While the app is open, you'll be told when you're within \(Format.distance(GeofenceMonitor.defaultRadius)) of these places.")
        }
    }
}

/// Small filled circle with a glyph, the leading icon for list rows.
struct RowIcon: View {
    let symbol: String
    let color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(color.gradient, in: .circle)
            .accessibilityHidden(true)
    }
}
