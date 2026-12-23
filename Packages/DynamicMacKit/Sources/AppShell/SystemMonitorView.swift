import BuiltInDroplets
import DesignSystem
import SwiftUI

struct SystemMonitorView: View {
    let container: AppContainer

    var body: some View {
        let system = container.tools.system
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("System Monitor").font(.pageTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Options…") { container.openSettings(.system) }.quietButton()
            }
            .padding(.horizontal, Spacing.large)
            .padding(.top, Spacing.huge)
            if container.droplets.enabledIDs.contains(system.info.id) {
                SystemDashboard(droplet: system)
            } else {
                // A feature that is not in the island does no work.
                Prompt("The System card is not in the island, so nothing is measured.", symbol: system.info.symbol) {
                    Button("Add It") { container.droplets.setEnabled(true, system.info.id) }
                }
                .frame(maxWidth: 380)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.5))
        .background { Pane(shape: .rect) }
    }
}
