import SwiftUI

public enum IdleAnimation: String, CaseIterable, Identifiable {
    case butterfly, stars, rain, rotate, off

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .butterfly: "Butterfly"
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
                    TimelineView(.periodic(from: .now, by: 0.19)) { context in
                        drawing(Int(context.date.timeIntervalSinceReferenceDate / 0.19))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func drawing(_ tick: Int) -> some View {
        let kind = animation == .rotate ? [.butterfly, .stars, .rain][(tick / 31) % 3] : animation
        let color: Color
        let rows: [String]
        switch kind {
        case .butterfly:
            color = Color(red: 0.73, green: 0.66, blue: 0.99)
            let frame = (tick / 2) % 6
            if compact {
                rows = frame == 2 || frame == 3
                    ? [#" \|/ "#, #"  o  "#, #" /|\ "#]
                    : [#"\ | /"#, #") o ("#, #"/ | \"#]
            } else {
                rows = [
                    [#"    _     _    "#, #"  .' \   / '.  "#, #" (    \o/    ) "#, #"  '.__/|\__.'  "#, #"      / \      "#],
                    [#"      _ _      "#, #"    .' V '.    "#, #"   (   o   )   "#, #"    '-/|\-'    "#, #"      / \      "#],
                    [#"     /| |\     "#, #"    ( | | )    "#, #"     \ o /     "#, #"      /|\      "#, #"      / \      "#]
                ][[0, 1, 2, 2, 1, 0][frame]]
            }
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
