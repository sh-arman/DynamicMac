import DesignSystem
import DropletKit
import SwiftUI

/// A round button in the island for something another part of the app does.
public final class ActionDroplet: Droplet {
    public let info: DropletInfo
    private let run: () -> Void

    public init(id: String, name: String, symbol: String, summary: String, run: @escaping () -> Void) {
        info = DropletInfo(id: id, name: name, symbol: symbol, summary: summary, placement: .button)
        self.run = run
    }

    public func start() {}
    public func stop() {}
    public func makeView() -> AnyView { AnyView(RoundButton(info.name, symbol: info.symbol, action: run)) }
}
