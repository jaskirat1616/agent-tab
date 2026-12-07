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

public struct IslandSession: Identifiable, Equatable {
    public let id: String
    public let agent: String
    public let project: String
    public let status: AgentStatus

    public init(id: String, agent: String, project: String, status: AgentStatus) {
        self.id = id
        self.agent = agent
        self.project = project
        self.status = status
    }
}

public struct AgentIsland: View {
    public enum DisplayMode: Equatable {
        case compact, preview, expanded
    }

    public struct Notch: Equatable {
        public let width: CGFloat
        public let depth: CGFloat

        public init(width: CGFloat, depth: CGFloat) {
            self.width = width
            self.depth = depth
        }

        public var compactWidth: CGFloat { depth > 0 ? width + 54 : 70 }
        public var previewWidth: CGFloat { depth > 0 ? max(221, width + 60) : 218 }
        public var previewHeight: CGFloat { 43 }
        public var expandedWidthLimit: CGFloat { depth > 0 ? max(264, width + 102) : 265 }
        public var expandedHeight: CGFloat { 52 }
        public var tabHeight: CGFloat { depth > 0 ? depth : 23 }
        public var hoverWidth: CGFloat { compactWidth + 8 }
    }

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var contentWidth: CGFloat = 0

    public let status: AgentStatus
    private let reduceMotionOverride: Bool
    private let notch: Notch?
    private let displayMode: DisplayMode
    private let source: String?
    private let sessions: [IslandSession]
    private let activeCount: Int
    private let idleAnimation: IdleAnimation
    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }
    public static let paper = Color(red: 239 / 255, green: 236 / 255, blue: 230 / 255)
    private static let spring = Animation.interpolatingSpring(mass: 1, stiffness: 400, damping: 32)

    public init(status: AgentStatus, reduceMotion: Bool = false, notch: Notch? = nil, collapsed: Bool = false) {
        self.status = status
        self.reduceMotionOverride = reduceMotion
        self.notch = notch
        self.displayMode = collapsed ? .compact : .expanded
        self.source = nil
        self.sessions = []
        self.activeCount = 0
        self.idleAnimation = .off
    }

    public init(status: AgentStatus, notch: Notch, mode: DisplayMode, source: String?,
                sessions: [IslandSession] = [], activeCount: Int = 0, idleAnimation: IdleAnimation = .off) {
        self.status = status
        self.reduceMotionOverride = false
        self.notch = notch
        self.displayMode = mode
        self.source = source
        self.sessions = sessions
        self.activeCount = activeCount
        self.idleAnimation = idleAnimation
    }

    public var body: some View {
        Group {
            if let notch {
                NotchActivity(status: status, notch: notch, mode: displayMode, source: source,
                              sessions: sessions, activeCount: activeCount, idleAnimation: idleAnimation,
                              reduced: reduceMotion)
            } else {
                referenceIsland
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(status.title)
        .accessibilityValue(status.caption)
    }

    private var referenceIsland: some View {
        GeometryReader { geometry in
            let available = max(0, geometry.size.width - 32)
            let width = min(max(136, contentWidth + 28), available)
            ZStack(alignment: .top) {
                Rectangle().fill(.black).frame(height: 9)
                IslandOutline()
                    .fill(.black)
                    .shadow(color: .black.opacity(0.15), radius: 9, x: 0, y: 6)
                    .frame(width: min(geometry.size.width, width + 28), height: 61)
                    .animation(reduceMotion ? nil : Self.spring, value: width)
                    .offset(y: 8)

                VStack(spacing: 4) {
                    ZStack {
                        caption.id(status.caption).transition(.opacity)
                    }
                    .frame(height: 17)
                    .animation(.easeInOut(duration: 0.18), value: status.caption)

                    ZStack {
                        titleRow.id(status.title).transition(StatusTransition(reduced: reduceMotion))
                    }
                    .frame(height: 21)
                    .animation(.timingCurve(0.22, 0.64, 0.30, 1, duration: 0.18), value: status.title)
                }
                .frame(width: max(0, width - 28))
                .padding(.top, 16)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .background {
                VStack {
                    caption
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
        .frame(height: 84)
        .onPreferenceChange(IslandTextWidth.self) { contentWidth = $0 }
    }

    private var titleRow: some View {
        HStack(spacing: 7) {
            PixelGlyph(phase: status.phase, reduced: reduceMotion)
                .layoutPriority(1)
            Text(status.title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var caption: some View {
        Text(status.caption)
            .font(.system(size: 14))
            .foregroundStyle(Color(white: 0.59))
            .lineLimit(1)
            .truncationMode(.middle)
    }
}

private struct IslandTextWidth: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct StatusTransition: Transition {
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

struct PixelGlyph: View {
    let phase: AgentStatus.Phase
    let reduced: Bool

    private static let framesByPhase: [AgentStatus.Phase: [[UInt8]]] = [
        .thinking: [
            [0b00100, 0b01010, 0b10101, 0b01010, 0b00100],
            [0b01000, 0b00110, 0b01110, 0b01100, 0b00010],
            [0b00010, 0b01100, 0b01110, 0b00110, 0b01000],
            [0b10001, 0b01110, 0b01010, 0b01110, 0b10001]
        ],
        .planning: [
            [0b00000, 0b00000, 0b00100, 0b01110, 0b11111],
            [0b00000, 0b00100, 0b01110, 0b11011, 0b11111],
            [0b00100, 0b01010, 0b10101, 0b01010, 0b00100],
            [0b01110, 0b10001, 0b10101, 0b10001, 0b01110]
        ],
        .reading: [
            [0b10000, 0b10111, 0b10000, 0b10110, 0b10000],
            [0b01000, 0b11011, 0b01000, 0b11010, 0b01000],
            [0b00100, 0b11101, 0b00100, 0b11100, 0b00100],
            [0b00010, 0b11110, 0b00010, 0b11010, 0b00010],
            [0b00001, 0b11101, 0b00001, 0b10101, 0b00001]
        ],
        .writing: [
            [0b00010, 0b00111, 0b01110, 0b11100, 0b11001],
            [0b00001, 0b00011, 0b00110, 0b01100, 0b11010],
            [0b00010, 0b00111, 0b01110, 0b11100, 0b10100],
            [0b00100, 0b01110, 0b11100, 0b11001, 0b10010]
        ],
        .running: [
            [0b10000, 0b01000, 0b00100, 0b01000, 0b10000],
            [0b01000, 0b00100, 0b00010, 0b00100, 0b01000],
            [0b10100, 0b01010, 0b00101, 0b01010, 0b10100],
            [0b01010, 0b00101, 0b10010, 0b00101, 0b01010]
        ],
        .testing: [
            [0b01110, 0b00100, 0b01010, 0b10101, 0b11111],
            [0b01110, 0b00100, 0b01110, 0b11011, 0b11111],
            [0b01110, 0b00100, 0b01010, 0b11111, 0b11011],
            [0b01110, 0b01100, 0b01010, 0b10111, 0b11111]
        ],
        .networking: [
            [0b00000, 0b00000, 0b00100, 0b00000, 0b00000],
            [0b00000, 0b01110, 0b01010, 0b01110, 0b00000],
            [0b01110, 0b10001, 0b10101, 0b10001, 0b01110],
            [0b10001, 0b00000, 0b00100, 0b00000, 0b10001]
        ],
        .agents: [
            [0b11000, 0b11000, 0b00000, 0b00011, 0b00011],
            [0b00000, 0b11011, 0b11011, 0b00000, 0b00000],
            [0b00011, 0b00011, 0b00000, 0b11000, 0b11000],
            [0b00000, 0b11011, 0b11011, 0b00100, 0b00000]
        ],
        .responding: [
            [0b00100, 0b00100, 0b10101, 0b11111, 0b11111],
            [0b01010, 0b01110, 0b11111, 0b11111, 0b11111],
            [0b10001, 0b10101, 0b11111, 0b11111, 0b11111],
            [0b00100, 0b01110, 0b01110, 0b11111, 0b11111]
        ],
        .waiting: [
            [0b00100, 0b00100, 0b00100, 0b00000, 0b00100],
            [0b01110, 0b00100, 0b00100, 0b00000, 0b01110],
            [0b00100, 0b00100, 0b00000, 0b00100, 0b00000],
            [0b10101, 0b00100, 0b00100, 0b00000, 0b00100]
        ],
        .complete: [
            [0b00001, 0b00010, 0b10100, 0b01000, 0b00000],
            [0b10001, 0b00010, 0b10100, 0b01001, 0b00000]
        ],
        .failed: [
            [0b10001, 0b01010, 0b00100, 0b01010, 0b10001],
            [0b10010, 0b01010, 0b00100, 0b01010, 0b01001]
        ]
    ]

    private static let phaseColors: [AgentStatus.Phase: [Color]] = [
        .thinking: [Color(red: 0.78, green: 0.65, blue: 1), Color(red: 0.56, green: 0.76, blue: 1), Color(red: 0.98, green: 0.58, blue: 0.86)],
        .planning: [Color(red: 0.78, green: 0.65, blue: 1), Color(red: 0.50, green: 0.88, blue: 0.98), Color(red: 0.66, green: 0.74, blue: 1)],
        .reading: [Color(red: 0.45, green: 0.82, blue: 1), Color(red: 0.48, green: 0.94, blue: 0.96), Color(red: 0.65, green: 0.75, blue: 1)],
        .writing: [Color(red: 1, green: 0.52, blue: 0.70), Color(red: 1, green: 0.72, blue: 0.46), Color(red: 0.94, green: 0.56, blue: 0.98)],
        .running: [Color(red: 0.44, green: 0.94, blue: 0.74), Color(red: 0.52, green: 0.88, blue: 1), Color(red: 0.96, green: 0.86, blue: 0.46)],
        .testing: [Color(red: 0.52, green: 0.92, blue: 0.68), Color(red: 0.46, green: 0.86, blue: 0.98), Color(red: 0.72, green: 0.96, blue: 0.52)],
        .networking: [Color(red: 0.44, green: 0.86, blue: 1), Color(red: 0.56, green: 0.72, blue: 1), Color(red: 0.48, green: 0.96, blue: 0.84)],
        .agents: [Color(red: 0.82, green: 0.62, blue: 1), Color(red: 1, green: 0.60, blue: 0.82), Color(red: 0.54, green: 0.84, blue: 1)],
        .responding: [Color(red: 0.54, green: 0.86, blue: 1), Color(red: 0.76, green: 0.68, blue: 1), Color(red: 0.54, green: 0.95, blue: 0.82)],
        .waiting: [Color(red: 1, green: 0.80, blue: 0.40), Color(red: 1, green: 0.62, blue: 0.36), Color(red: 1, green: 0.88, blue: 0.54)],
        .complete: [Color(red: 0.52, green: 0.94, blue: 0.68), Color(red: 0.62, green: 0.98, blue: 0.82)],
        .failed: [Color(red: 1, green: 0.46, blue: 0.48), Color(red: 1, green: 0.66, blue: 0.42)]
    ]

    var body: some View {
        Group {
            if reduced {
                glyph(frame: 0)
            } else {
                let interval = (phase == .complete || phase == .failed) ? 0.38 : 0.13
                TimelineView(.periodic(from: .now, by: interval)) { timeline in
                    glyph(frame: Int(timeline.date.timeIntervalSinceReferenceDate / interval))
                }
            }
        }
        .frame(width: 15, height: 15)
        .accessibilityHidden(true)
    }

    private func glyph(frame: Int) -> some View {
        let frames = Self.framesByPhase[phase] ?? [[0b00100, 0b01110, 0b11111, 0b01110, 0b00100]]
        let colors = Self.phaseColors[phase] ?? [.white]
        let matrix = frames[abs(frame) % frames.count]
        let color = colors[(abs(frame) / 3) % colors.count]
        return Canvas { context, _ in
            var lit = Path()
            for row in 0..<5 {
                let bits = matrix[row]
                for col in 0..<5 where (bits & (1 << (4 - col))) != 0 {
                    lit.addRoundedRect(in: CGRect(x: Double(col) * 3.0, y: Double(row) * 3.0, width: 2.35, height: 2.35),
                                       cornerSize: CGSize(width: 0.55, height: 0.55))
                }
            }
            context.drawLayer { glow in
                glow.addFilter(.blur(radius: 3.6))
                glow.fill(lit, with: .color(color.opacity(0.95)))
            }
            context.fill(lit, with: .color(color))
            context.fill(lit, with: .color(.white.opacity(0.28)))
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
                    let elapsed = max(0, timeline.date.timeIntervalSince(start) - 0.15)
                    Canvas { context, size in
                        for column in 0..<11 {
                            let delay = Double((column * 7) % 11) * 0.08
                            let age = elapsed - delay
                            guard age > 0 else { continue }
                            let travel = max(40, min(size.height * 0.35, 140))
                            let x = size.width * (0.12 + Double(column) * 0.076)
                            for row in 0..<5 {
                                let distance = (age * (20 + Double(column % 4) * 6) - Double(row) * 18)
                                guard distance >= 0 else { continue }
                                let rise = distance.truncatingRemainder(dividingBy: travel)
                                let cycle = Int(distance / travel)
                                let fade = max(0, min(rise / 10, (travel - rise) / (travel * 0.65), 1))
                                let digit = (cycle + row + column * 3) % 2
                                let color = row == 0 ? Color.white.opacity(fade * 0.36) : ink.opacity(fade * 0.28)
                                let text = Text(digit == 0 ? "0" : "1")
                                    .font(.system(size: 11.5, weight: row == 0 ? .bold : .regular, design: .monospaced))
                                    .foregroundStyle(color)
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
