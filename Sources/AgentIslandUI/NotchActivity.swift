import SwiftUI

struct NotchActivity: View {
    let status: AgentStatus
    let notch: AgentIsland.Notch
    let mode: AgentIsland.DisplayMode
    let source: String?
    let reduced: Bool
    @State private var detailWidth: CGFloat = 0

    private var hasCamera: Bool { notch.depth > 0 }
    private var expanded: Bool { mode == .expanded }
    private var tint: Color { status.phase.activityTint }
    private var quietSignal: Bool { reduced || mode != .compact }
    private var motion: Animation? {
        reduced ? nil : .spring(response: 0.30, dampingFraction: 0.84)
    }

    var body: some View {
        GeometryReader { geometry in
            let room = max(0, geometry.size.width - 20)
            let previewWidth = min(room, notch.previewWidth)
            let width = expanded ? min(room, notch.expandedWidthLimit, max(previewWidth, detailWidth)) : previewWidth
            let height = expanded ? notch.expandedHeight : notch.previewHeight

            ZStack(alignment: .top) {
                if hasCamera {
                    compactWings
                        .opacity(mode == .compact ? 1 : 0)
                } else {
                    HStack(spacing: 8) {
                        PixelFace(phase: status.phase, tint: tint, reduced: quietSignal, faceSize: 11)
                        ActivitySignal(phase: status.phase, tint: tint, reduced: quietSignal)
                    }
                    .frame(width: min(room, 59), height: 22)
                    .background(.black, in: .capsule)
                    .padding(.top, 3)
                    .opacity(mode == .compact ? 1 : 0)
                }

                if mode != .compact {
                    let shape = ActivityShell(join: hasCamera ? max(0, notch.width - 14) : width)
                    activityRow(showsSource: expanded)
                        .frame(width: width, height: height)
                        .animation(motion, value: width)
                        .background {
                            if hasCamera {
                                shape.fill(.black)
                                    .overlay(alignment: .trailing) {
                                        if expanded && status.phase == .writing {
                                            BinaryDrift(reduceMotion: reduced, ink: tint)
                                                .frame(width: 78)
                                                .opacity(0.55)
                                        }
                                    }
                                    .clipShape(shape)
                                    .shadow(color: .black.opacity(0.18), radius: 3, x: 0, y: 2)
                            } else {
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(.black)
                                    .shadow(color: .black.opacity(0.18), radius: 3, x: 0, y: 2)
                            }
                        }
                        .padding(.top, hasCamera ? notch.attachmentInset : 4)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(motion, value: mode)
        }
        .frame(height: notch.attachmentInset + notch.expandedHeight + 10)
        .background {
            activityRow(showsSource: true)
                .fixedSize()
                .hidden()
                .background {
                    GeometryReader { size in
                        Color.clear.preference(key: DetailWidth.self, value: size.size.width)
                    }
                }
                .accessibilityHidden(true)
        }
        .onPreferenceChange(DetailWidth.self) { detailWidth = $0 }
    }

    private var compactWings: some View {
        HStack(spacing: max(0, notch.width - 12)) {
            PixelFace(phase: status.phase, tint: tint, reduced: quietSignal, faceSize: 12)
                .frame(width: 29, height: max(20, notch.depth - 4))
                .background { CameraWing().fill(.black) }
                .offset(x: 1)

            ActivitySignal(phase: status.phase, tint: tint, reduced: quietSignal)
                .frame(width: 29, height: max(20, notch.depth - 4))
                .background { CameraWing().fill(.black).scaleEffect(x: -1, y: 1) }
                .offset(x: -1)
        }
        .padding(.top, 1)
        .accessibilityHidden(true)
    }

    private func activityRow(showsSource: Bool) -> some View {
        HStack(spacing: 7) {
            PixelFace(phase: status.phase, tint: tint, reduced: reduced, faceSize: 13)
                .frame(width: 22, height: 22)
                .background(tint.opacity(0.10), in: .rect(cornerRadius: 7))

            VStack(alignment: .leading, spacing: 1) {
                Text(status.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .contentTransition(.opacity)

                if !status.caption.isEmpty || (showsSource && source != nil) {
                    detailLine(showsSource: showsSource)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .animation(.easeInOut(duration: 0.16), value: status)
    }

    private func detailLine(showsSource: Bool) -> some View {
        let provider = showsSource ? source : nil
        let duplicatesCaption = provider.map {
            $0.caseInsensitiveCompare(status.caption) == .orderedSame
                || "\($0) CLI".caseInsensitiveCompare(status.caption) == .orderedSame
        } ?? false

        return HStack(spacing: 4) {
            if let provider, !duplicatesCaption {
                Text(provider)
                    .foregroundStyle(tint.opacity(0.88))
                    .fixedSize()
                if !status.caption.isEmpty {
                    Circle()
                        .fill(Color(white: 0.44))
                        .frame(width: 2, height: 2)
                        .accessibilityHidden(true)
                }
            }
            if !status.caption.isEmpty {
                Text(status.caption)
                    .foregroundStyle(Color(white: 0.69))
                    .truncationMode(.middle)
                    .contentTransition(.opacity)
            }
        }
    }
}

private struct DetailWidth: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private extension AgentStatus.Phase {
    var activityTint: Color {
        switch self {
        case .thinking, .planning, .agents: Color(red: 0.76, green: 0.67, blue: 0.98)
        case .reading, .networking: Color(red: 0.47, green: 0.79, blue: 1)
        case .writing: Color(red: 1, green: 0.62, blue: 0.73)
        case .running, .testing: Color(red: 0.50, green: 0.88, blue: 0.77)
        case .responding: Color(red: 0.57, green: 0.83, blue: 1)
        case .waiting: Color(red: 1, green: 0.79, blue: 0.48)
        case .complete: Color(red: 0.59, green: 0.90, blue: 0.71)
        case .failed: Color(red: 1, green: 0.56, blue: 0.56)
        }
    }

    var isAnimated: Bool { self != .complete && self != .waiting && self != .failed }
}

private struct PixelFace: View {
    let phase: AgentStatus.Phase
    let tint: Color
    let reduced: Bool
    let faceSize: CGFloat

    var body: some View {
        Group {
            if reduced || !phase.isAnimated {
                face(blink: false)
            } else {
                TimelineView(.periodic(from: .now, by: 0.18)) { timeline in
                    let beat = Int(timeline.date.timeIntervalSinceReferenceDate / 0.18)
                    face(blink: beat % 17 == 16)
                }
            }
        }
        .frame(width: faceSize, height: faceSize)
        .accessibilityHidden(true)
    }

    private func face(blink: Bool) -> some View {
        Canvas { context, size in
            let step = size.width / 5
            let filled = [0b01110, 0b11111, 0b11111, 0b11111, 0b01110]
            for (row, mask) in filled.enumerated() {
                for column in 0..<5 where mask & (1 << column) != 0 {
                    let eye = row == 2 && (column == 1 || column == 3)
                    if eye && !blink && phase != .complete { continue }
                    if row == 3 && column == 2 && phase != .waiting { continue }
                    let frame = CGRect(x: CGFloat(column) * step + 0.30, y: CGFloat(row) * step + 0.30,
                                       width: step - 0.60, height: step - 0.60)
                    let mark = Path(roundedRect: frame, cornerRadius: 0.45)
                    context.fill(mark, with: .color(eye ? tint.opacity(0.35) : tint))
                }
            }
        }
    }
}

private struct ActivitySignal: View {
    let phase: AgentStatus.Phase
    let tint: Color
    let reduced: Bool

    var body: some View {
        Group {
            if phase == .waiting {
                Image(systemName: "pause.fill").font(.system(size: 8, weight: .bold))
            } else if phase == .failed {
                Image(systemName: "exclamationmark").font(.system(size: 9, weight: .bold))
            } else if phase == .complete {
                Circle()
                    .fill(tint.opacity(0.8))
                    .frame(width: 4, height: 4)
            } else if reduced {
                dots(index: 1)
            } else {
                TimelineView(.periodic(from: .now, by: 0.20)) { timeline in
                    dots(index: Int(timeline.date.timeIntervalSinceReferenceDate / 0.20) % 3)
                }
            }
        }
        .foregroundStyle(tint)
        .accessibilityHidden(true)
    }

    private func dots(index: Int) -> some View {
        HStack(spacing: 2.5) {
            ForEach(0..<3) { dot in
                Circle()
                    .fill(tint.opacity(dot == index ? 1 : 0.33))
                    .frame(width: 2.7, height: 2.7)
            }
        }
    }
}

private struct CameraWing: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.height / 2, 10)
        return Path { path in
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: radius, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: radius), control: .zero)
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - radius))
            path.addQuadCurve(to: CGPoint(x: radius, y: rect.maxY), control: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

private struct ActivityShell: Shape {
    let join: CGFloat

    func path(in rect: CGRect) -> Path {
        let span = min(join, rect.width)
        let shoulder = min(10, rect.height / 3)
        let radius = min(13, rect.height / 2)
        let right = rect.midX + span / 2
        let left = rect.midX - span / 2
        return Path { path in
            path.move(to: CGPoint(x: left, y: 0))
            path.addLine(to: CGPoint(x: right, y: 0))
            path.addCurve(to: CGPoint(x: rect.maxX, y: shoulder),
                          control1: CGPoint(x: right, y: shoulder * 0.74),
                          control2: CGPoint(x: rect.maxX, y: shoulder * 0.12))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
                              control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius),
                              control: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: shoulder))
            path.addCurve(to: CGPoint(x: left, y: 0),
                          control1: CGPoint(x: rect.minX, y: shoulder * 0.12),
                          control2: CGPoint(x: left, y: shoulder * 0.74))
            path.closeSubpath()
        }
    }
}
