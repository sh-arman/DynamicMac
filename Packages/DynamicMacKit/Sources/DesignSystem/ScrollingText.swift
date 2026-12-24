import AppKit
import SwiftUI

/// One line that scrolls three times when it is too long for its place. macOS moves the finished text, but it puts the
/// whole window together again for each step, so the line does not move for ever.
public struct ScrollingText: View {
    @Environment(\.look) private var look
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
                MovingLine(text: text).frame(height: 18)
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

    func makeNSView(context: Context) -> LineView { LineView() }
    func updateNSView(_ view: LineView, context: Context) { view.text = text }

    final class LineView: NSView {
        private let line = CALayer()
        private let copies = [CATextLayer(), CATextLayer()]
        var text = "" { didSet { if text != oldValue { arrange() } } }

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

        private func arrange() {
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
            let (rest, travel) = (2.5, step / 30)
            let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
            animation.values = [0, 0, -step]
            animation.keyTimes = [0, NSNumber(value: rest / (rest + travel)), 1]
            animation.duration = rest + travel
            animation.repeatCount = 3
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            line.add(animation, forKey: "scroll")
        }
    }
}
