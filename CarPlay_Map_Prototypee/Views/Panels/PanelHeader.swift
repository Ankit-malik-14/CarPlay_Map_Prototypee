//
//  PanelHeader.swift
//  CarPlay_Map_Prototypee
//

import SwiftUI

/// Title + subtitle + close button used at the top of every sheet panel except Home.
struct PanelHeader: View {
    let title: String
    var subtitle: String?
    let onClose: () -> Void
    @Environment(\.clayPalette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.inkSoft)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            ClayIconButton("Close", icon: "x", action: onClose)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
}
