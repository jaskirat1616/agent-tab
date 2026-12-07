import SwiftUI

public struct AgentStatus: Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case thinking, planning, reading, writing, running, testing, networking, agents
        case responding, waiting, complete, failed
    }

    public let phase: Phase
    public let title: String
    public let caption: String

    public init(_ phase: Phase, title: String, caption: String) {
        self.phase = phase
        self.title = title
        self.caption = caption
    }
}

public struct AgentIsland: View {
    public struct Notch: Equatable {
        public let width: CGFloat
        public let depth: CGFloat

        public init(width: CGFloat, depth: CGFloat) {
            self.width = width
            self.depth = depth
        }

        public var attachmentInset: CGFloat { max(0, depth - 2) }
        public var expandedWidthLimit: CGFloat { depth > 0 ? width + 58 : 338 }
        public var expandedHeight: CGFloat { depth > 0 ? 35 : 43 }
        public var tabHeight: CGFloat { depth > 0 ? 10 : 13 }

        fileprivate var joinWidth: CGFloat { depth > 0 ? max(48, width - 16) : width }
        fileprivate var tabWidth: CGFloat { depth > 0 ? joinWidth : max(54, width + 5) }
    }

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var contentWidth: CGFloat = 0

    public let status: AgentStatus
    private let reduceMotionOverride: Bool
    private let notch: Notch?
    private let collapsed: Bool
    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }
    public static let paper = Color(red: 239 / 255, green: 236 / 255, blue: 230 / 255)
    private static let spring = Animation.interpolatingSpring(mass: 1, stiffness: 400, damping: 32)
    private static let shoulders: CGFloat = 28

    public init(status: AgentStatus, reduceMotion: Bool = false, notch: Notch? = nil, collapsed: Bool = false) {
        self.status = status
        self.notch = notch
        self.collapsed = collapsed
        self.reduceMotionOverride = reduceMotion
    }

    private var fitsCamera: Bool { notch.map { $0.depth > 0 } ?? false }
    private var captionHeight: CGFloat { fitsCamera ? 12 : (notch == nil ? 17 : 14) }
    private var titleHeight: CGFloat { fitsCamera ? 16 : (notch == nil ? 21 : 18) }
    private var rowSpacing: CGFloat { fitsCamera ? 1 : (notch == nil ? 4 : 2) }
    private var labelTop: CGFloat { fitsCamera ? 4 : (notch == nil ? 16 : 5) }
    private var totalHeight: CGFloat { notch.map { $0.expandedHeight + 7 } ?? 84 }

    public var body: some View {
        GeometryReader { geometry in
            let available = min(max(0, geometry.size.width - 32), notch?.expandedWidthLimit ?? .infinity)
            let minimum = notch.map { max(146, $0.joinWidth) } ?? 136
            let insets: CGFloat = fitsCamera ? 20 : 28
            let width = min(max(minimum, contentWidth + insets), available)
            let labelsWidth = max(0, width - insets)
            let widthAnimation = reduceMotion ? nil : Self.spring

            ZStack(alignment: .top) {
                if let notch {
                    let shape = NotchOutline(joinWidth: notch.joinWidth, fitsCamera: fitsCamera)
                    shape
                        .fill(.black)
                        .overlay {
                            if status.phase == .writing && !collapsed {
                                BinaryDrift(reduceMotion: reduceMotion, ink: .white)
                                    .clipShape(shape)
                            }
                        }
                        .frame(width: collapsed ? min(geometry.size.width, notch.tabWidth) : width,
                               height: collapsed ? notch.tabHeight : notch.expandedHeight)
                        .shadow(color: .black.opacity(0.14), radius: fitsCamera ? 3 : 5, x: 0, y: 2)
                        .animation(widthAnimation, value: width)
                        .animation(widthAnimation, value: collapsed)

                    if collapsed {
                        PixelGlyph(phase: status.phase, reduced: true, fixedHue: true)
                            .frame(width: 10, height: 10)
                            .scaleEffect(0.62)
                            .padding(.top, fitsCamera ? 1 : 2)
                            .transition(.opacity)
                    }
                } else {
                    Rectangle().fill(.black).frame(height: 9)
                    IslandOutline()
                        .fill(.black)
                        .shadow(color: .black.opacity(0.15), radius: 9, x: 0, y: 6)
                        .frame(width: min(geometry.size.width, width + Self.shoulders), height: 61)
                        .animation(widthAnimation, value: width)
                        .offset(y: 8)
                }

                labels(width: labelsWidth)
                    .padding(.top, labelTop)
                    .opacity(collapsed ? 0 : 1)
                    .animation(.easeInOut(duration: 0.14), value: collapsed)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .background {
                VStack {
                    caption(status.caption)
                    titleRow
                }
                .fixedSize()
                .hidden()
                .background {
                    GeometryReader { measure in
                        Color.clear.preference(key: IslandTextWidth.self, value: measure.size.width)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .frame(height: totalHeight)
        .onPreferenceChange(IslandTextWidth.self) { contentWidth = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(status.title)
        .accessibilityValue(status.caption)
    }

    private func labels(width: CGFloat) -> some View {
        VStack(spacing: rowSpacing) {
            ZStack {
                caption(status.caption)
                    .id(status.caption)
                    .transition(.opacity)
            }
            .frame(height: captionHeight)
            .animation(.easeInOut(duration: 0.18), value: status.caption)

            ZStack {
                titleRow
                    .id(status.title)
                    .transition(StatusTransition(reduced: reduceMotion))
            }
            .frame(height: titleHeight)
            .animation(.timingCurve(0.22, 0.64, 0.30, 1, duration: 0.18), value: status.title)
        }
        .frame(width: width)
    }

    private var titleRow: some View {
        HStack(spacing: 7) {
            PixelGlyph(phase: status.phase, reduced: reduceMotion || collapsed, fixedHue: notch != nil)
                .layoutPriority(1)
            Text(status.title)
                .font(.system(size: notch == nil ? 16 : 14, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private func caption(_ text: String) -> some View {
        let shoulderSafeWidth = notch.flatMap { $0.depth > 0 ? $0.joinWidth - 14 : nil }
        return Text(text)
            .font(.system(size: notch == nil ? 14 : 11.5))
            .foregroundStyle(Color(white: notch == nil ? 0.59 : 0.69))
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: shoulderSafeWidth)
    }
}

private struct NotchOutline: Shape {
    let joinWidth: CGFloat
    let fitsCamera: Bool

    func path(in rect: CGRect) -> Path {
        let width = min(joinWidth, rect.width)
        let left = rect.midX - width / 2
        let right = rect.midX + width / 2
        let shoulderEnd = min(fitsCamera ? 12 : 10, rect.height * 0.44)
        let radius = min(fitsCamera ? 12 : 14, rect.height - shoulderEnd)
        return Path { path in
            path.move(to: CGPoint(x: left, y: rect.minY))
            path.addLine(to: CGPoint(x: right, y: rect.minY))
            path.addCurve(to: CGPoint(x: rect.maxX, y: shoulderEnd),
                          control1: CGPoint(x: right, y: shoulderEnd * 0.68),
                          control2: CGPoint(x: rect.maxX, y: shoulderEnd * 0.35))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
                              control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius),
                              control: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: shoulderEnd))
            path.addCurve(to: CGPoint(x: left, y: rect.minY),
                          control1: CGPoint(x: rect.minX, y: shoulderEnd * 0.35),
                          control2: CGPoint(x: left, y: shoulderEnd * 0.68))
            path.closeSubpath()
        }
    }
}

private struct IslandTextWidth: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct StatusTransition: Transition {
    let reduced: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .offset(y: reduced ? 0 : CGFloat(phase.value) * -10)
            .blur(radius: phase.isIdentity || reduced ? 0 : 4)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

private struct IslandOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let width = rect.width
        let height = rect.height
        let shoulder = min(14, width / 8)
        let corner = min(22, (width - 2 * shoulder) / 3)
        return Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: width, y: 0))
            path.addQuadCurve(to: CGPoint(x: width - shoulder, y: shoulder),
                              control: CGPoint(x: width - shoulder, y: 0))
            path.addLine(to: CGPoint(x: width - shoulder, y: height - corner))
            path.addQuadCurve(to: CGPoint(x: width - shoulder - corner, y: height),
                              control: CGPoint(x: width - shoulder, y: height))
            path.addLine(to: CGPoint(x: shoulder + corner, y: height))
            path.addQuadCurve(to: CGPoint(x: shoulder, y: height - corner),
                              control: CGPoint(x: shoulder, y: height))
            path.addLine(to: CGPoint(x: shoulder, y: shoulder))
            path.addQuadCurve(to: .zero, control: CGPoint(x: shoulder, y: 0))
            path.closeSubpath()
        }
    }
}

private struct PixelGlyph: View {
    let phase: AgentStatus.Phase
    let reduced: Bool
    var fixedHue = false

    private static let patterns = [
        0b000_010_000, 0b000_110_010, 0b001_011_010, 0b110_010_011,
        0b101_010_101, 0b010_111_010, 0b111_111_111, 0b011_011_010,
        0b100_110_100, 0b001_111_000, 0b000_010_010, 0b000_001_000
    ]
    private static let palette: [Color] = [
        Color(red: 1, green: 0.71, blue: 0.51),
        Color(red: 1, green: 0.49, blue: 0.60),
        Color(red: 0.49, green: 0.79, blue: 1),
        Color(red: 0.49, green: 0.87, blue: 0.99),
        Color(red: 0.55, green: 0.88, blue: 0.64),
        Color(red: 0.78, green: 0.65, blue: 1),
        Color(red: 1, green: 0.80, blue: 0.47)
    ]

    var body: some View {
        Group {
            if reduced || phase == .complete || phase == .failed {
                glyph(frame: 0)
            } else {
                TimelineView(.periodic(from: .now, by: 0.12)) { timeline in
                    glyph(frame: Int(timeline.date.timeIntervalSinceReferenceDate / 0.12))
                }
            }
        }
        .frame(width: 14, height: 14)
        .accessibilityHidden(true)
    }

    private func glyph(frame: Int) -> some View {
        let offset: Int = switch phase {
        case .thinking: 0
        case .planning, .agents: 5
        case .reading: 2
        case .writing, .failed: 1
        case .running, .waiting: 6
        case .testing, .complete: 4
        case .networking, .responding: 3
        }
        let color = Self.palette[fixedHue ? offset : (frame / 9 + offset) % 4]
        let pattern = phase == .complete ? 0b001_101_010
            : reduced || phase == .failed ? 0b010_111_010
            : Self.patterns[(frame + offset) % Self.patterns.count]
        return Canvas { context, _ in
            var lit = Path()
            for cell in 0..<9 where pattern & (1 << cell) != 0 {
                lit.addRect(CGRect(x: (cell % 3) * 5, y: (cell / 3) * 5, width: 4, height: 4))
            }
            context.drawLayer { glow in
                glow.addFilter(.blur(radius: 3.7))
                glow.fill(lit, with: .color(color))
            }
            context.fill(lit, with: .color(color))
            context.fill(lit, with: .color(.white.opacity(0.15)))
        }
    }
}

public struct BinaryDrift: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var start = Date()

    private let reduceMotionOverride: Bool
    private let ink: Color

    public init(reduceMotion: Bool = false, ink: Color = .black) {
        self.reduceMotionOverride = reduceMotion
        self.ink = ink
    }

    public var body: some View {
        Group {
            if !systemReduceMotion && !reduceMotionOverride {
                TimelineView(.animation) { timeline in
                    let elapsed = max(0, timeline.date.timeIntervalSince(start) - 0.55)
                    Canvas { context, size in
                        for column in 0..<11 {
                            let delay = Double((column * 7) % 11) * 0.09
                            let age = elapsed - delay
                            guard age > 0 else { continue }
                            let travel = max(40, min(size.height * 0.30, 140))
                            let x = size.width * (0.14 + Double(column) * 0.071)
                            for row in 0..<5 {
                                let distance = (age * (17 + Double(column % 4) * 5) - Double(row) * 19)
                                guard distance >= 0 else { continue }
                                let rise = distance.truncatingRemainder(dividingBy: travel)
                                let cycle = Int(distance / travel)
                                let fade = max(0, min(rise / 12, (travel - rise) / (travel * 0.7), 1))
                                let digit = (cycle + row + column * 3) % 2
                                let text = Text(digit == 0 ? "0" : "1")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(ink.opacity(fade * 0.19))
                                context.draw(text, at: CGPoint(x: x, y: size.height - rise))
                            }
                        }
                    }
                }
            }
        }
        .onAppear { start = .now }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
