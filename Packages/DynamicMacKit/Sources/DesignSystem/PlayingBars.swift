import AppKit
import SwiftUI

/// Moving bars that say "this is playing". They do not listen to the sound. macOS animates them on its own, but it
/// puts the whole window together again for each picture. So they jump together, three times a second.
public struct PlayingBars: NSViewRepresentable {
    @Environment(\.look) private var look
    private let isPlaying: Bool
    private let color: Color

    public init(isPlaying: Bool, color: Color) {
        self.isPlaying = isPlaying
        self.color = color
    }

    public func makeNSView(context: Context) -> BarsView { BarsView() }

    public func updateNSView(_ view: BarsView, context: Context) {
        view.color = NSColor(color)
        view.isMoving = isPlaying && look.motion == .full
    }

    public final class BarsView: NSView {
        private let bars = (0..<4).map { _ in CALayer() }
        var color = NSColor.white { didSet { needsLayout = true } }
        var isMoving = false { didSet { if isMoving != oldValue { animate() } } }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            for bar in bars { layer?.addSublayer(bar) }
            setAccessibilityElement(false)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not used") }

        public override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let width = bounds.width / CGFloat(bars.count * 2 - 1)
            for (index, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: width, height: bounds.height)
                bar.position = CGPoint(x: width * (CGFloat(index) * 2 + 0.5), y: bounds.midY)
                bar.cornerRadius = width / 2
                bar.backgroundColor = color.cgColor
                bar.transform = CATransform3DMakeScale(1, 0.25, 1)
            }
            CATransaction.commit()
        }

        /// Layers lose their animations when they leave a window.
        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            animate()
        }

        private func animate() {
            for (index, bar) in bars.enumerated() {
                bar.removeAllAnimations()
                guard isMoving, window != nil else { continue }
                let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
                animation.values =
                    [
                        [0.3, 0.8, 0.45, 1, 0.6, 0.35], [0.7, 0.4, 1, 0.55, 0.85, 0.5],
                        [0.5, 1, 0.7, 0.35, 0.9, 0.6], [0.9, 0.55, 0.3, 0.75, 0.45, 1],
                    ][index]
                animation.duration = 2
                animation.repeatCount = .infinity
                animation.calculationMode = .discrete
                bar.add(animation, forKey: "playing")
            }
        }
    }
}
