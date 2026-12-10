//
//  ResultsPanel.swift
//  CarPlay_Map_Prototypee
//

import SwiftUI
import MapKit

struct ResultsPanel: View {
    @Environment(MapModel.self) private var model
    @Environment(LocationService.self) private var location
    @Environment(\.clayPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: model.resultsTitle,
                        subtitle: model.isSearching ? nil : resultCount,
                        onClose: model.clearResults)

            if model.isSearching {
                ProgressView()
                    .tint(palette.accentInk)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.searchFailed {
                ClayEmptyState(icon: "wifi-slash", title: "Couldn't search",
                               message: "Check your connection, then try again.",
                               action: ("Try again", model.retrySearch))
            } else if model.searchResults.isEmpty {
                ClayEmptyState(icon: "magnifying-glass", title: "No results",
                               message: "Try another search, or move the map to a different area.")
            } else {
                List(Array(model.searchResults.enumerated()), id: \.offset) { _, item in
                    Button { model.show(item) } label: { row(item) }
                        .buttonStyle(SquishStyle())
                        .clayListRow()
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 8, for: .scrollContent)
            }
        }
    }

    private var resultCount: String {
        model.searchResults.count == 1 ? "1 place" : "\(model.searchResults.count) places"
    }

    private func row(_ item: MKMapItem) -> some View {
        ClayRow {
            EmojiBubble(emoji: PlaceIcons.emoji(for: item, theme: .classic))
        } content: {
            Text(item.name ?? "Unknown Place")
                .font(.headline)
                .foregroundStyle(palette.ink)
            Text(detail(for: item))
                .font(.subheadline)
                .foregroundStyle(palette.inkSoft)
                .lineLimit(1)
        }
    }

    private func detail(for item: MKMapItem) -> String {
        let distance = location.location.map { Format.distance($0.distance(from: item.location)) }
        return [distance, Format.address(of: item)].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Empty / error state: a soft icon in a bubble, a short message, an optional action.
struct ClayEmptyState: View {
    let icon: String
    let title: String
    let message: String
    var action: (title: String, run: () -> Void)?
    @Environment(\.clayPalette) private var palette

    var body: some View {
        VStack(spacing: 14) {
            IconBubble(icon: icon, size: 80)
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(palette.ink)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(palette.inkSoft)
                .multilineTextAlignment(.center)
            if let action {
                Button(action: action.run) {
                    Text(action.title)
                        .padding(.horizontal, 24)
                        .frame(height: ClaySize.button)
                }
                .buttonStyle(.clay(.accent))
                .padding(.top, 4)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
