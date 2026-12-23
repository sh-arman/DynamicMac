import DesignSystem
import DropletKit
import SwiftUI

/// The closed island. One activity uses both sides of the notch, and two get a side each.
struct CompactIsland: View {
    let activities: [IslandActivity]
    let notchWidth: CGFloat
    let side: CGFloat

    /// How much room each side needs.
    static func side(for activities: [IslandActivity]) -> CGFloat {
        switch activities.count {
        case 0: 0
        case 1: activities[0].status.isPlaying == nil ? 76 : 44
        default: 88
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            if let first = activities.first {
                HStack(spacing: Spacing.snug) {
                    CompactSymbol(status: first.status)
                    if activities.count > 1 { CompactDetail(status: first.status) }
                }
                .frame(width: side - Spacing.medium, alignment: .leading)
                .padding(.leading, Spacing.medium)
                Group {
                    // Without a notch there is room for the title.
                    if notchWidth == 0, activities.count == 1, first.status.isPlaying != nil {
                        Text(first.status.text).lineLimit(1)
                    } else {
                        Color.clear
                    }
                }
                .frame(maxWidth: .infinity)
                HStack(spacing: Spacing.snug) {
                    CompactDetail(status: activities.count > 1 ? activities[1].status : first.status)
                    if activities.count > 1 { CompactSymbol(status: activities[1].status, isShared: false) }
                }
                .frame(width: side - Spacing.medium, alignment: .trailing)
                .padding(.trailing, Spacing.medium)
            } else {
                Color.clear
            }
        }
        .font(.compact)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct CompactSymbol: View {
    let status: CompactStatus
    var isShared = true

    var body: some View {
        if let artwork = status.artwork {
            let cover = Color.clear
                .overlay { Image(nsImage: artwork).resizable().scaledToFill() }
                .clipShape(.rect(cornerRadius: 5, style: .continuous))
            Group { if isShared { cover.sharedArtwork() } else { cover } }.frame(width: 20, height: 20)
        } else {
            Image(systemName: status.symbol).foregroundStyle(status.tint)
        }
    }
}

private struct CompactDetail: View {
    let status: CompactStatus

    var body: some View {
        if let isPlaying = status.isPlaying {
            PlayingBars(isPlaying: isPlaying, color: status.tint).frame(width: 18, height: 14)
        } else {
            Text(status.text).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
