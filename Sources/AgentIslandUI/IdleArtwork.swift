import SwiftUI

public enum IdleAnimation: String, CaseIterable, Identifiable {
    case butterfly, field, stars, rain, rotate, off

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .butterfly: "Butterfly"
        case .field: "ASCII Field"
        case .stars: "Starfield"
        case .rain: "Rain"
        case .rotate: "Rotate all"
        case .off: "Off"
        }
    }
}

public struct IdleArtwork: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: IdleAnimation
    let compact: Bool

    public init(_ animation: IdleAnimation, compact: Bool = false) {
        self.animation = animation
        self.compact = compact
    }

    public var body: some View {
        Group {
            if animation != .off {
                if reduceMotion {
                    drawing(0)
                } else {
                    TimelineView(.periodic(from: .now, by: compact ? 0.20 : 1.0 / 12)) { context in
                        drawing(context.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func drawing(_ time: Double) -> some View {
        let rotation: [IdleAnimation] = [.butterfly, .field, .stars, .rain]
        let kind = animation == .rotate ? rotation[Int(time / 6) % rotation.count] : animation
        if !compact && (kind == .butterfly || kind == .field) {
            AsciiTiles(time: time, butterfly: kind == .butterfly)
                .frame(width: 208, height: 54)
        } else {
            textDrawing(kind, tick: Int(time / 0.19))
        }
    }

    private func textDrawing(_ kind: IdleAnimation, tick: Int) -> some View {
        let color: Color
        let rows: [String]
        switch kind {
        case .butterfly:
            color = Color(red: 0.73, green: 0.66, blue: 0.99)
            let frame = (tick / 2) % 6
            rows = frame == 2 || frame == 3
                ? [#" \|/ "#, #"  o  "#, #" /|\ "#]
                : [#"\ | /"#, #") o ("#, #"/ | \"#]
        case .field:
            color = Color(red: 0.64, green: 0.78, blue: 1)
            rows = tick % 3 == 0 ? [" .:x ", "+1#*.", " .+o "] : [" .*o ", ".#*1+", " x:. "]
        case .stars:
            color = Color(red: 0.55, green: 0.87, blue: 1)
            let columns = compact ? 6 : 19
            let height = compact ? 3 : 5
            rows = (0..<height).map { row in
                String((0..<columns).map { column -> Character in
                    let pattern = (column * 13 + row * 19) % 29
                    return switch (pattern + tick / 3) % 16 {
                    case 0 where pattern % 3 == 0: "+"
                    case 3 where pattern % 2 == 0: "*"
                    case 6 where pattern % 4 == 0, 11 where pattern % 4 == 0: "."
                    default: " "
                    }
                })
            }
        case .rain:
            color = Color(red: 0.47, green: 0.91, blue: 0.71)
            let columns = compact ? 6 : 19
            let height = compact ? 3 : 5
            rows = (0..<height).map { row in
                String((0..<columns).map { column -> Character in
                    guard column % 2 == 0 else { return " " }
                    let distance = (row + height + 2 - (tick + column * 5) % (height + 2)) % (height + 2)
                    if distance == 0 { return column % 3 == 0 ? "1" : "0" }
                    return distance == height + 1 ? ":" : " "
                })
            }
        case .rotate, .off:
            color = .clear
            rows = []
        }

        return Text(rows.joined(separator: "\n"))
            .font(.system(size: compact ? 4.6 : 9.5, weight: .medium, design: .monospaced))
            .foregroundStyle(color)
            .lineSpacing(-1)
            .multilineTextAlignment(.center)
            .fixedSize()
    }
}

private struct AsciiTiles: View {
    let time: Double
    let butterfly: Bool

    private static let glyphs = Array(".,:;il!|+tjo0%#@")
    private static let colors: [(red: Double, green: Double, blue: Double)] = [
        (0.36, 0.64, 1), (0.65, 0.56, 1), (0.94, 0.47, 0.64),
        (1, 0.68, 0.35), (0.47, 0.85, 0.75)
    ]

    var body: some View {
        Canvas { context, size in
            let columns = 35
            let rows = 9
            let width = size.width / Double(columns)
            let height = size.height / Double(rows)
            let time = time.truncatingRemainder(dividingBy: 120)
            let beat = Int(time * 12)
            let glyphs = Self.glyphs.map {
                context.resolve(Text(String($0)).font(.system(size: 6.6, weight: .semibold, design: .monospaced)))
            }

            for row in 0..<rows {
                let y = (Double(row) + 0.5) / Double(rows) * 2 - 1
                for column in 0..<columns {
                    let x = (Double(column) + 0.5) / Double(columns) * 2 - 1
                    let ripple = sin(x * 8.2 + y * 4.6 - time * 2.4)
                    let crossWave = cos(y * 5.1 - x * 3.8 + time * 1.6)
                    let edge = max(0, 1 - pow(abs(x), 3) * 0.8 - abs(y) * 0.26)
                    let energy = butterfly ? wingDensity(x: x, y: y, time: time) : (1 + ripple * crossWave) * 0.5
                    let value = min(1, max(0, (0.13 + 0.64 * energy + 0.13 * ripple + 0.10 * crossWave) * edge))
                    let color = tileColor(Double(column) * 0.19 + Double(row) * 0.31 + time / 2)
                    let left = Double(column) * width
                    let top = Double(row) * height
                    let tile = CGRect(x: left, y: top, width: width - 0.6, height: height - 0.5)
                    context.fill(Path(tile), with: .color(color.opacity(value * 0.40)))

                    let density = Int(value * Double(glyphs.count - 1))
                    let variation = (column * 11 + (row - beat / 3) * 7).magnitude % 3
                    let index = min(max(density + Int(variation) - 1, 0), glyphs.count - 1)
                    var glyph = glyphs[index]
                    glyph.shading = .color((value > 0.68 ? .white : color).opacity(0.17 * edge + value * 0.90))
                    context.draw(glyph, at: CGPoint(x: tile.midX, y: tile.midY))
                }
            }
        }
    }

    private func tileColor(_ position: Double) -> Color {
        let index = Int(position) % Self.colors.count
        let fraction = position - floor(position)
        let first = Self.colors[index]
        let next = Self.colors[(index + 1) % Self.colors.count]
        return Color(red: first.red + (next.red - first.red) * fraction,
                     green: first.green + (next.green - first.green) * fraction,
                     blue: first.blue + (next.blue - first.blue) * fraction)
    }

    private func wingDensity(x: Double, y: Double, time: Double) -> Double {
        let spread = 0.64 + 0.36 * abs(cos(time * 2.8))
        let wingX = abs(x) / spread
        let topWing = 1 - pow((wingX - 0.47) / 0.44, 2) - pow((y + 0.38 + wingX * 0.15) / 0.53, 2)
        let bottomWing = 1 - pow((wingX - 0.30) / 0.31, 2) - pow((y - 0.30 + wingX * 0.24) / 0.46, 2)
        let body = 1 - pow(x / 0.068, 2) - pow(y / 0.73, 2)
        let density = max(topWing, bottomWing, body)
        return max(0, min(1, density * 1.9))
    }
}
