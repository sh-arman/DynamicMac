import AppKit
import SwiftUI

/// One line that scrolls once when it is too long for its place, and again under the pointer. macOS moves the finished
/// text, but it puts the whole window together again for each step, which costs more than anything else in the island.
public struct ScrollingText: View {
    @Environment(\.look) private var look
    @State private var isHovered = false
    private let text: String
    private let isMoving: Bool

    public init(_ text: String, isMoving: Bool) {
        self.text = text
        self.isMoving = isMoving
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            line.fixedSize()
            if isMoving, look.motion == .full {
                MovingLine(text: text, isHovered: isHovered).frame(height: 18)
                    .onHover { isHovered = $0 }
                    .mask {
                        LinearGradient(
                            stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                            startPoint: .leading, endPoint: .trailing)
                    }
                    .accessibilityElement().accessibilityLabel(text)
            } else {
                line
            }
        }
    }

    private var line: some View { Text(text).font(Font(MovingLine.font as CTFont)).lineLimit(1) }
}

private struct MovingLine: NSViewRepresentable {
    static let font = NSFont.systemFont(ofSize: 14, weight: .semibold)
    let text: String
    let isHovered: Bool

    func makeNSView(context: Context) -> LineView { LineView() }
    func updateNSView(_ view: LineView, context: Context) {
        view.text = text
        view.isHovered = isHovered
    }

    final class LineView: NSView {
        private let line = CALayer()
        private let copies = [CATextLayer(), CATextLayer()]
        var text = "" { didSet { if text != oldValue { arrange() } } }
        /// A line on its way finishes first.
        var isHovered = false {
            didSet { if isHovered, !oldValue, line.animation(forKey: "scroll") == nil { arrange(rest: 0.3) } }
        }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            layer?.addSublayer(line)
            for copy in copies { line.addSublayer(copy) }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not used") }

        /// Layers lose their animations when they leave a window.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            arrange()
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            arrange()
        }

        private func arrange(rest: Double = 2.5) {
            line.removeAllAnimations()
            guard window != nil else { return }
            var color = NSColor.labelColor.cgColor
            effectiveAppearance.performAsCurrentDrawingAppearance { color = NSColor.labelColor.cgColor }
            let label = NSAttributedString(string: text, attributes: [.font: MovingLine.font])
            let size = CGSize(width: label.size().width.rounded(.up), height: 18)
            let step = size.width + 40
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (index, copy) in copies.enumerated() {
                copy.string = text
                copy.font = MovingLine.font
                copy.fontSize = MovingLine.font.pointSize
                copy.foregroundColor = color
                copy.contentsScale = window?.backingScaleFactor ?? 2
                copy.frame = CGRect(origin: CGPoint(x: step * CGFloat(index), y: 0), size: size)
            }
            CATransaction.commit()
            // It rests at the start, then the second copy takes the place of the first.
            let travel = step / 30
            let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
            animation.values = [0, 0, -step]
            animation.keyTimes = [0, NSNumber(value: rest / (rest + travel)), 1]
            animation.duration = rest + travel
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            line.add(animation, forKey: "scroll")
        }
    }
}
