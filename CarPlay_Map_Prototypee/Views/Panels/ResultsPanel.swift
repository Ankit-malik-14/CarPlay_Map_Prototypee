//
//  ResultsPanel.swift
//  CarPlay_Map_Prototypee
//

import SwiftUI
import MapKit

struct ResultsPanel: View {
    @Environment(MapModel.self) private var model
    @Environment(LocationService.self) private var location

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: model.resultsTitle,
                        subtitle: model.isSearching ? nil : resultCount,
                        onClose: model.clearResults)

            if model.isSearching {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.searchFailed {
                ContentUnavailableView {
                    Label("Couldn't Search", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("Check your connection, then try again.")
                } actions: {
                    Button("Try Again", action: model.retrySearch)
                        .buttonStyle(.bordered)
                }
            } else if model.searchResults.isEmpty {
                ContentUnavailableView("No Results",
                                       systemImage: "magnifyingglass",
                                       description: Text("Try another search, or move the map to a different area."))
            } else {
                List(Array(model.searchResults.enumerated()), id: \.offset) { _, item in
                    Button { model.show(item) } label: { row(item) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    private var resultCount: String {
        model.searchResults.count == 1 ? "1 place" : "\(model.searchResults.count) places"
    }

    private func row(_ item: MKMapItem) -> some View {
        let category = PlaceCategory(item.pointOfInterestCategory)
        return HStack(spacing: 12) {
            RowIcon(symbol: category?.symbol ?? "mappin", color: category?.color ?? .red)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name ?? "Unknown Place")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(detail(for: item))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }

    private func detail(for item: MKMapItem) -> String {
        let distance = location.location.map { Format.distance($0.distance(from: item.location)) }
        return [distance, Format.address(of: item)].compactMap { $0 }.joined(separator: " · ")
    }
}
