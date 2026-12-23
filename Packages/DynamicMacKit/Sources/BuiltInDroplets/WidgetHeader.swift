import DropletKit
import SwiftUI

struct WidgetHeader: View {
    let info: DropletInfo

    var body: some View {
        Label(info.name, systemImage: info.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}
