import DesignSystem
import SwiftUI

/// A notice of one line.
public struct NoticeLabel: View {
    private let title: String
    private let symbol: String
    private let tint: Color
    private let open: (() -> Void)?

    public init(_ title: String, symbol: String, tint: Color, open: (() -> Void)? = nil) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.open = open
    }

    public var body: some View {
        HStack(spacing: Spacing.medium) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
            .font(.headline)
            .accessibilityElement(children: .combine)
            if let open {
                Spacer(minLength: 0)
                Button("Open", action: open).quietButton().controlSize(.small)
            }
        }
    }
}
