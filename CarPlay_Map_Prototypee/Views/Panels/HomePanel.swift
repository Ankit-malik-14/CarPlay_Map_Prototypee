//
//  HomePanel.swift
//  CarPlay_Map_Prototypee
//
//  Default sheet: search with live suggestions, category shortcuts, saved places
//  and place alerts. Categories and saved places show 6 up front; "See all" pushes the rest.
//

import SwiftUI
import SwiftData
import MapKit

struct HomePanel: View {
    @Environment(MapModel.self) private var model
    @Environment(LocationService.self) private var location
    @Environment(GeofenceMonitor.self) private var geofences
    @Environment(\.clayPalette) private var palette
    @Query(sort: \SavedPlace.createdAt, order: .reverse) private var savedPlaces: [SavedPlace]
    @State private var completer = LocationSearchCompleter()
    @FocusState private var isSearchFocused: Bool
    @State private var path: [HomeRoute] = []

    /// How many categories or saved places show before "See all".
    private static let upFront = 6

    var body: some View {
        NavigationStack(path: $path) {
            root
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: HomeRoute.self) { route in
                    switch route {
                    case .categories: AllCategoriesView()
                    case .saved: AllSavedView()
                    }
                }
        }
        .containerBackground(palette.wash, for: .navigation)
        .onChange(of: path) { _, path in
            if !path.isEmpty { model.detent = .large }
        }
    }

    private var root: some View {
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
            guard focused else { return }
            model.detent = .large
            // Only on focus: changing the region re-sends the current query.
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
            CategoryGrid(categories: Array(PlaceCategory.allCases.prefix(Self.upFront)))
                .clayListRow()
        } header: {
            HeaderWithSeeAll(title: "Find nearby ✨",
                             showsSeeAll: PlaceCategory.allCases.count > Self.upFront) { path.append(.categories) }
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
            } else {
                SavedGrid(places: Array(savedPlaces.prefix(Self.upFront)))
                    .clayListRow()
            }
        } header: {
            HeaderWithSeeAll(title: "Saved 💖", showsSeeAll: savedPlaces.count > Self.upFront) { path.append(.saved) }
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

// MARK: - Grids and "See all"

enum HomeRoute: Hashable {
    case categories, saved
}

private struct HeaderWithSeeAll: View {
    let title: String
    let showsSeeAll: Bool
    let action: () -> Void
    @Environment(\.clayPalette) private var palette

    var body: some View {
        HStack {
            ClaySectionHeader(title)
            Spacer()
            if showsSeeAll {
                Button("See all", action: action)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.accentInk)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
            }
        }
        .listRowInsets(EdgeInsets())
    }
}

private struct CategoryGrid: View {
    let categories: [PlaceCategory]
    @Environment(MapModel.self) private var model
    @Environment(\.clayPalette) private var palette

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach(categories) { category in
                Button {
                    model.search(category: category)
                } label: {
                    VStack(spacing: 6) {
                        Text(category.emoji).font(.title2)
                        Text(category.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: ClaySize.tile + 16)
                }
                .buttonStyle(.clay(shape: .rounded))
                .accessibilityLabel("Find \(category.label)")
            }
        }
    }
}

private struct SavedGrid: View {
    let places: [SavedPlace]
    @Environment(MapModel.self) private var model
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
            ForEach(places) { place in
                Button {
                    Task { await model.open(place) }
                } label: {
                    SavedPlaceCard(place: place)
                }
                .buttonStyle(SquishStyle())
                .contextMenu {
                    Button("Remove", systemImage: "trash", role: .destructive) { modelContext.delete(place) }
                }
            }
        }
    }
}

/// Second layer behind "See all": every category.
private struct AllCategoriesView: View {
    @Environment(\.clayPalette) private var palette

    var body: some View {
        ScrollView {
            CategoryGrid(categories: PlaceCategory.allCases).padding(20)
        }
        .background(palette.wash)
        .navigationTitle("Find nearby")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Second layer behind "See all": every saved place.
private struct AllSavedView: View {
    @Query(sort: \SavedPlace.createdAt, order: .reverse) private var savedPlaces: [SavedPlace]
    @Environment(\.clayPalette) private var palette

    var body: some View {
        ScrollView {
            SavedGrid(places: savedPlaces).padding(20)
        }
        .background(palette.wash)
        .navigationTitle("Saved")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Saved place card

/// Picture on top (Look Around, else a map snapshot), then name, type, distance and address.
private struct SavedPlaceCard: View {
    let place: SavedPlace
    @Environment(LocationService.self) private var location
    @Environment(\.clayPalette) private var palette
    @State private var info: SavedPlaceInfo?

    private static let imageHeight: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picture
                .frame(height: Self.imageHeight)
                .frame(maxWidth: .infinity)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: ClaySize.cardRadius,
                                                  topTrailingRadius: ClaySize.cardRadius, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(place.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                Text("\(info?.emoji ?? "📍") \(info?.kind ?? "Place")")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accentInk)
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(palette.inkSoft)
                    .lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .clay(cornerRadius: ClaySize.cardRadius, depth: 0.6)
        .contentShape(.rect(cornerRadius: ClaySize.cardRadius))
        .accessibilityElement(children: .combine)
        .task(id: place.id) { info = await SavedPlaceInfo.load(place) }
    }

    @ViewBuilder
    private var picture: some View {
        if let image = info?.image {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            palette.wash.overlay {
                Text(info?.emoji ?? "📍").font(.largeTitle)
            }
            .accessibilityHidden(true)
        }
    }

    private var detail: String {
        let distance = location.location.map { Format.distance($0.distance(from: CLLocation(place.coordinate))) }
        return [distance, place.address].compactMap { $0 }.joined(separator: " · ")
    }
}

/// What a saved-place card shows beyond what SavedPlace stores: its type and a picture.
/// Fetched once per place per launch.
private struct SavedPlaceInfo {
    let emoji: String
    let kind: String
    let image: UIImage?

    private static var cache: [String: SavedPlaceInfo] = [:]
    /// Held for the app's life: releasing a snapshotter right after it returns can free Metal
    /// buffers its last command buffer still uses (same issue MapModel guards against).
    private static var snapshotters: [AnyObject] = []

    static func load(_ place: SavedPlace) async -> SavedPlaceInfo {
        let key = place.placeID ?? "\(place.latitude),\(place.longitude)"
        if let cached = cache[key] { return cached }

        var item: MKMapItem?
        if let raw = place.placeID, let id = MKMapItem.Identifier(rawValue: raw) {
            item = try? await MKMapItemRequest(mapItemIdentifier: id).mapItem
        }
        var image = await lookAround(item: item, coordinate: place.coordinate)
        if image == nil { image = await mapSnapshot(place.coordinate) }
        let info = SavedPlaceInfo(emoji: item.map { PlaceIcons.emoji(for: $0, theme: .classic) } ?? "📍",
                                  kind: item.map(PlaceIcons.label(for:)) ?? "Pinned place",
                                  image: image)
        // A failed lookup (offline, throttled) isn't cached, so the card retries next time it appears.
        if image != nil, place.placeID == nil || item != nil { cache[key] = info }
        return info
    }

    private static let imageSize = CGSize(width: 360, height: 200)

    private static func lookAround(item: MKMapItem?, coordinate: CLLocationCoordinate2D) async -> UIImage? {
        let request = item.map(MKLookAroundSceneRequest.init(mapItem:)) ?? MKLookAroundSceneRequest(coordinate: coordinate)
        guard let scene = try? await request.scene else { return nil }
        let options = MKLookAroundSnapshotter.Options()
        options.size = imageSize
        let snapshotter = MKLookAroundSnapshotter(scene: scene, options: options)
        snapshotters.append(snapshotter)
        return try? await snapshotter.snapshot.image
    }

    private static func mapSnapshot(_ coordinate: CLLocationCoordinate2D) async -> UIImage? {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 400, longitudinalMeters: 400)
        options.size = imageSize
        let snapshotter = MKMapSnapshotter(options: options)
        snapshotters.append(snapshotter)
        return try? await snapshotter.start().image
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
    func clayListRow() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 5, leading: 20, bottom: 7, trailing: 20))
    }
}
