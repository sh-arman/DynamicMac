import AppKit
import SwiftUI

/// A share of something as a ring, with a symbol in the middle.
public struct Ring: View {
    /// The line of a ring, for everything that stands beside one.
    public static let line: CGFloat = 0.11
    public static let symbolSize: CGFloat = 0.34

    @Environment(\.look) private var look
    private let value: Double
    private let symbol: String
    private let color: Color

    public init(_ value: Double, symbol: String, color: Color) {
        // Nobody sees less than a percent, so it is not worth a movement.
        self.value = (min(max(value, 0), 1) * 100).rounded() / 100
        self.symbol = symbol
        self.color = color
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().inset(by: side * Self.line / 2).stroke(color.opacity(0.2), lineWidth: side * Self.line)
                Arc(value: value, color: color, isAnimated: look.motion != .off)
                Image(systemName: symbol).font(.system(size: side * Self.symbolSize, weight: .medium))
                    .foregroundStyle(color)
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The part of the ring that is full. macOS moves it to a new value on its own, for a moment. Moved by SwiftUI, the
/// whole window was drawn again for each step.
private struct Arc: NSViewRepresentable {
    let value: Double
    let color: Color
    let isAnimated: Bool

    func makeNSView(context: Context) -> ArcView { ArcView() }

    func updateNSView(_ view: ArcView, context: Context) {
        view.color = NSColor(color)
        view.show(value, isAnimated: isAnimated)
    }

    final class ArcView: NSView {
        private let arc = CAShapeLayer()
        var color = NSColor.white { didSet { if color != oldValue { paint() } } }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            arc.fillColor = nil
            arc.lineCap = .round
            arc.isHidden = true
            arc.strokeEnd = 0
            layer?.addSublayer(arc)
            setAccessibilityElement(false)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not used") }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            let side = min(bounds.width, bounds.height)
            withoutAnimation {
                arc.frame = bounds
                arc.lineWidth = side * Ring.line
                let path = CGMutablePath()
                path.addArc(
                    center: CGPoint(x: bounds.midX, y: bounds.midY), radius: max(side - arc.lineWidth, 0) / 2,
                    startAngle: .pi / 2, endAngle: -.pi * 1.5, clockwise: true)
                arc.path = path
            }
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            paint()
        }

        func show(_ value: Double, isAnimated: Bool) {
            guard value != arc.strokeEnd || arc.isHidden != (value == 0) else { return }
            let old = arc.presentation()?.strokeEnd ?? arc.strokeEnd
            withoutAnimation {
                arc.strokeEnd = value
                // The round end of an empty line would leave a dot.
                arc.isHidden = value == 0
            }
            guard isAnimated, window != nil else { return }
            let animation = CABasicAnimation(keyPath: "strokeEnd")
            animation.fromValue = old
            animation.duration = 0.4
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
            arc.add(animation, forKey: "value")
        }

        private func paint() {
            withoutAnimation {
                effectiveAppearance.performAsCurrentDrawingAppearance { arc.strokeColor = color.cgColor }
            }
        }

        private func withoutAnimation(_ change: () -> Void) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            change()
            CATransaction.commit()
        }
    }
}

/// A share of something as a bar.
public struct Meter: View {
    private let value: Double
    private let color: Color

    public init(_ value: Double, color: Color) {
        self.value = min(max(value, 0), 1)
        self.color = color
    }

    public var body: some View {
        Capsule().fill(.primary.opacity(0.16))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in Capsule().fill(color).frame(width: proxy.size.width * value) }
            }
            .clipShape(.capsule)
            .frame(height: 4)
            .accessibilityHidden(true)
    }
}

/// Values from 0 to 1 as a line over time. The newest one is on the right.
public struct Sparkline: View {
    private let values: [Double]
    private let capacity: Int
    private let color: Color

    public init(_ values: [Double], capacity: Int, color: Color) {
        self.values = values
        self.capacity = capacity
        self.color = color
    }

    public var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            let step = size.width / CGFloat(max(capacity - 1, 1))
            let start = size.width - step * CGFloat(values.count - 1)
            let points = values.enumerated().map { index, value in
                CGPoint(
                    x: start + step * CGFloat(index), y: 1 + (size.height - 2) * (1 - min(max(value, 0), 1)))
            }
            var line = Path()
            line.move(to: points[0])
            // Level at every peak and never steeper than its neighbors, so the curve shows no more or less than was
            // measured.
            let rises = zip(points, points.dropFirst()).map { $1.y - $0.y }
            let inner = zip(rises, rises.dropFirst()).map { $0 * $1 > 0 ? 2 * $0 * $1 / ($0 + $1) : 0 }
            let slopes = rises.prefix(1) + inner + rises.suffix(1)
            for index in rises.indices {
                let (from, to) = (points[index], points[index + 1])
                line.addCurve(
                    to: to, control1: CGPoint(x: from.x + step / 3, y: from.y + slopes[index] / 3),
                    control2: CGPoint(x: to.x - step / 3, y: to.y - slopes[index + 1] / 3))
            }
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: start, y: size.height))
            area.closeSubpath()
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.22), color.opacity(0)]), startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(
                line, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
