import SwiftUI

/// A share of something as a ring, with a symbol in the middle.
public struct Ring: View {
    private let value: Double
    private let symbol: String
    private let color: Color
    @Environment(\.look) private var look

    public init(_ value: Double, symbol: String, color: Color) {
        self.value = min(max(value, 0), 1)
        self.symbol = symbol
        self.color = color
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let line = StrokeStyle(lineWidth: side * 0.13, lineCap: .round)
            ZStack {
                Circle().inset(by: side * 0.065).stroke(color.opacity(0.25), style: line)
                Circle().inset(by: side * 0.065).trim(from: 0, to: value).stroke(color, style: line)
                    .rotationEffect(.degrees(-90))
                    .animation(look.motion == .full ? .smooth(duration: 0.6) : nil, value: value)
                Image(systemName: symbol).font(.system(size: side * 0.34, weight: .medium)).foregroundStyle(color)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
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
            line.addLines(points)
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: start, y: size.height))
            area.closeSubpath()
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.35), color.opacity(0)]), startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.75, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
