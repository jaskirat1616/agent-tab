import SwiftUI

struct NotchActivity: View {
    let status: AgentStatus
    let notch: AgentIsland.Notch
    let mode: AgentIsland.DisplayMode
    let source: String?
    let sessions: [IslandSession]
    let activeCount: Int
    let idleAnimation: IdleAnimation
    let reduced: Bool
    @State private var detailWidth: CGFloat = 0

    private var compact: Bool { mode == .compact }
    private var expanded: Bool { mode == .expanded }
    private var tint: Color { status.phase.activityTint }
    private var idle: Bool { idleAnimation != .off }
    private var listed: ArraySlice<IslandSession> { sessions.prefix(3) }
    private var extras: Int { sessions.count - listed.count }
    private var contentHeight: CGFloat {
        guard expanded else { return notch.previewHeight }
        if idle { return 82 }
        guard !listed.isEmpty else { return notch.expandedHeight }
        return notch.expandedHeight + 9 + CGFloat(listed.count) * 29 + (extras > 0 ? 19 : 0)
    }
    private var shellSpring: Animation? {
        reduced ? nil : .interpolatingSpring(mass: 1, stiffness: 400, damping: 32)
    }

    var body: some View {
        GeometryReader { geometry in
            let room = geometry.size.width
            let expandedWidth = listed.isEmpty || idle
                ? min(notch.expandedWidthLimit, max(notch.previewWidth + 24, detailWidth + 36))
                : max(300, notch.expandedWidthLimit)
            let width = min(room, compact ? notch.compactWidth : (expanded ? expandedWidth : notch.previewWidth))
            let height = compact ? notch.tabHeight : notch.depth + contentHeight
            let shell = CameraShell(shoulder: compact ? 8 : (expanded ? 18 : 13),
                                    corner: compact ? 9 : (expanded ? 21 : 17))

            ZStack(alignment: .top) {
                shell
                    .fill(.black)
                    .overlay(alignment: .bottomTrailing) {
                        if !compact && status.phase == .writing {
                            BinaryDrift(reduceMotion: reduced, ink: tint)
                                .frame(width: 68, height: contentHeight)
                                .padding(.trailing, 10)
                                .opacity(0.38)
                        }
                    }
                    .clipShape(shell)
                    .frame(width: width, height: height)
                    .shadow(color: .black.opacity(compact ? 0 : 0.18), radius: 4, x: 0, y: 2)

                if compact {
                    compactSignals
                        .frame(width: width, height: notch.tabHeight)
                        .transition(.opacity)
                } else {
                    openContent
                        .frame(width: max(0, width - (expanded ? 46 : 44)), height: contentHeight)
                        .padding(.top, notch.depth)
                        .transition(.opacity)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .animation(shellSpring, value: width)
            .animation(shellSpring, value: contentHeight)
            .animation(shellSpring, value: mode)
        }
        .frame(height: notch.depth + contentHeight + 10)
        .background {
            VStack {
                caption(showsSource: true)
                HStack(spacing: 8) {
                    Color.clear.frame(width: 14, height: 14)
                    title
                }
            }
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

    private var compactSignals: some View {
        HStack {
            Group {
                if idle {
                    IdleArtwork(idleAnimation, compact: true)
                } else {
                    PixelFace(phase: status.phase, tint: tint, reduced: reduced, faceSize: 13.5)
                }
            }
            .frame(width: 16)
            Spacer(minLength: 0)
            Group {
                if activeCount > 1 {
                    Text(activeCount > 9 ? "9+" : "\(activeCount)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(tint)
                        .contentTransition(.numericText())
                } else {
                    ActivitySignal(phase: status.phase, tint: tint, reduced: reduced)
                }
            }
            .frame(width: 16)
        }
        .padding(.horizontal, notch.depth > 0 ? 9 : 10)
        .accessibilityHidden(true)
    }

    private var openContent: some View {
        VStack(spacing: 0) {
            if expanded && idle {
                IdleArtwork(idleAnimation)
                    .frame(height: 54)
                Text(status.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(white: 0.72))
                    .padding(.top, 2)
            } else {
                statusStack(showsSource: expanded)
                    .frame(height: expanded ? notch.expandedHeight : notch.previewHeight)
                if expanded && !listed.isEmpty {
                    Divider().overlay(.white.opacity(0.10))
                    ForEach(listed) { session in
                        sessionRow(session)
                    }
                    if extras > 0 {
                        Text("+\(extras) more in the menu bar")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color(white: 0.56))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: 19)
                    }
                }
            }
        }
    }

    private func sessionRow(_ session: IslandSession) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(session.status.phase.activityTint)
                .frame(width: 5, height: 5)
                .accessibilityHidden(true)
            Text(session.agent)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize()
            if !session.project.isEmpty {
                Text(session.project)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(white: 0.61))
                    .truncationMode(.middle)
            }
            Spacer(minLength: 2)
            Text(session.status.title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(session.status.phase == .waiting ? session.status.phase.activityTint : Color(white: 0.76))
                .layoutPriority(1)
        }
        .lineLimit(1)
        .frame(height: 29)
    }

    private func statusStack(showsSource: Bool) -> some View {
        VStack(spacing: 2) {
            ZStack {
                caption(showsSource: showsSource)
                    .id(status.caption)
                    .transition(.opacity)
            }
            .frame(height: 14)
            .animation(.easeInOut(duration: 0.18), value: status.caption)

            ZStack {
                HStack(spacing: 8) {
                    PixelGlyph(phase: status.phase, reduced: reduced)
                    title
                }
                .id(status.title)
                .transition(StatusTransition(reduced: reduced))
            }
            .frame(height: 22)
            .clipped()
            .animation(.timingCurve(0.22, 0.64, 0.30, 1, duration: 0.18), value: status.title)
        }
    }

    private var title: some View {
        Text(status.title)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
    }

    private func caption(showsSource: Bool) -> some View {
        let provider = showsSource ? source : nil
        let duplicatesCaption = provider.map {
            $0.caseInsensitiveCompare(status.caption) == .orderedSame
                || "\($0) CLI".caseInsensitiveCompare(status.caption) == .orderedSame
        } ?? false
        return HStack(spacing: 5) {
            if let provider, !duplicatesCaption {
                Text(provider)
                    .foregroundStyle(tint.opacity(0.9))
                    .fixedSize()
                if !status.caption.isEmpty {
                    Circle().fill(Color(white: 0.43))
                        .frame(width: 2, height: 2)
                        .accessibilityHidden(true)
                }
            }
            if !status.caption.isEmpty {
                Text(status.caption)
                    .foregroundStyle(Color(white: 0.65))
                    .truncationMode(.middle)
            }
        }
        .font(.system(size: 11.5, weight: .medium))
        .lineLimit(1)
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
            if reduced {
                face(beat: 0)
            } else {
                TimelineView(.periodic(from: .now, by: 0.14)) { timeline in
                    face(beat: Int(timeline.date.timeIntervalSinceReferenceDate / 0.14))
                }
            }
        }
        .frame(width: faceSize, height: faceSize)
        .accessibilityHidden(true)
    }

    private func face(beat: Int) -> some View {
        let bounce: CGFloat = {
            guard !reduced else { return 0 }
            switch phase {
            case .writing, .running: return beat % 2 == 0 ? -0.6 : 0.4
            case .waiting: return beat % 4 == 0 ? -1.0 : 0
            case .failed: return beat % 6 == 0 ? 0.6 : 0
            default: return 0
            }
        }()

        return Canvas { context, size in
            let cols = 7
            let step = size.width / CGFloat(cols)

            func plot(_ col: Int, _ row: Int, color: Color) {
                guard col >= 0, col < cols, row >= 0, row < cols else { return }
                let frame = CGRect(
                    x: CGFloat(col) * step + 0.22,
                    y: CGFloat(row) * step + 0.22 + bounce,
                    width: step - 0.44,
                    height: step - 0.44
                )
                context.fill(Path(roundedRect: frame, cornerRadius: 0.4), with: .color(color))
            }

            let head: [UInt8] = [
                0b0000000,
                0b0111110,
                0b1111111,
                0b1111111,
                0b1111111,
                0b1111111,
                0b0111110
            ]
            for row in 0..<cols {
                for col in 0..<cols where (head[row] & (1 << (6 - col))) != 0 {
                    plot(col, row, color: tint)
                }
            }

            let dark = Color.black.opacity(0.88)
            let bright = Color.white
            let blink = !reduced && (beat % 19 == 18)

            switch phase {
            case .complete:
                // "Deal with it" pixel sunglasses dropping onto the eyes + happy grin
                let shadesRow = reduced ? 3 : min(3, (beat % 16) < 2 ? 2 : 3)
                for c in 1...5 { plot(c, shadesRow, color: dark) }
                plot(2, shadesRow, color: Color(white: 0.18))
                plot(4, shadesRow, color: Color(white: 0.18))
                if beat % 6 == 0 { plot(1, shadesRow, color: bright.opacity(0.85)) }
                if beat % 6 == 1 { plot(2, shadesRow, color: bright.opacity(0.85)) }
                plot(2, 5, color: dark)
                plot(3, 5, color: dark)
                plot(4, 5, color: dark)

            case .failed:
                // Classic X_X dizzy eyes + spinning yellow star on top
                plot(1, 2, color: dark); plot(2, 3, color: dark); plot(1, 4, color: dark)
                plot(5, 2, color: dark); plot(4, 3, color: dark); plot(5, 4, color: dark)
                plot(3, 5, color: dark)
                let starX = [2, 3, 4, 3][abs(beat) % 4]
                plot(starX, 0, color: Color(red: 1, green: 0.88, blue: 0.35))

            case .waiting:
                // Startled wide O_O eyes blinking rapidly + top alert pip
                if beat % 5 != 4 {
                    plot(2, 3, color: dark); plot(2, 4, color: dark)
                    plot(4, 3, color: dark); plot(4, 4, color: dark)
                } else {
                    plot(2, 3, color: dark); plot(4, 3, color: dark)
                }
                plot(3, 5, color: dark)
                if beat % 2 == 0 { plot(3, 0, color: bright) }

            case .reading:
                // Speed-reading eyes zipping left to right
                let shift = [0, 0, 1, 1, 2][abs(beat) % 5]
                let leftEye = 1 + shift
                let rightEye = min(5, 3 + shift)
                plot(leftEye, 3, color: dark)
                plot(rightEye, 3, color: dark)
                plot(3, 5, color: dark.opacity(0.65))

            case .writing:
                // Hyped sparkly coding eyes + happy mouth
                plot(2, 3, color: dark); plot(4, 3, color: dark)
                if beat % 2 == 0 {
                    plot(2, 2, color: bright.opacity(0.8))
                    plot(4, 2, color: bright.opacity(0.8))
                }
                plot(2, 5, color: dark); plot(3, 5, color: dark); plot(4, 5, color: dark)

            case .running:
                // Cool turbo visor shades sweeping a glint
                for c in 1...5 { plot(c, 3, color: dark) }
                let glint = 1 + (abs(beat) % 5)
                plot(glint, 3, color: bright.opacity(0.85))
                plot(3, 5, color: dark)

            case .testing:
                // Suspicious detective squint scanning side to side
                let off = (beat / 3) % 2
                plot(1 + off, 3, color: dark); plot(2 + off, 3, color: dark)
                plot(4 + off, 3, color: dark); plot(5 + off, 3, color: dark)
                plot(3, 5, color: dark)

            case .responding:
                // Animated chattering mouth
                plot(2, 3, color: dark); plot(4, 3, color: dark)
                if beat % 2 == 0 {
                    plot(2, 5, color: dark); plot(3, 5, color: dark); plot(4, 5, color: dark)
                } else {
                    plot(3, 4, color: dark); plot(3, 5, color: dark)
                }

            case .planning:
                // Blinking golden lightbulb pixel above head
                plot(2, 3, color: dark); plot(4, 3, color: dark)
                plot(3, 5, color: dark)
                let bulbOn = (beat / 2) % 2 == 0
                plot(3, 0, color: bulbOn ? Color(red: 1, green: 0.90, blue: 0.35) : tint.opacity(0.35))

            case .networking:
                // Pulsing antenna signal above head
                plot(2, 3, color: dark); plot(4, 3, color: dark)
                plot(3, 0, color: beat % 3 == 0 ? bright : tint.opacity(0.5))
                if beat % 3 == 1 {
                    plot(2, 0, color: tint.opacity(0.6))
                    plot(4, 0, color: tint.opacity(0.6))
                }

            case .agents:
                // Looking around + twin spark dots overhead
                let off = (beat / 4) % 2
                plot(2 + off, 3, color: dark); plot(4 + off, 3, color: dark)
                plot(beat % 2 == 0 ? 1 : 5, 0, color: Color(red: 1, green: 0.62, blue: 0.86))

            case .thinking:
                // Darting eyes + blinking galaxy brain spark
                let look = [0, 0, 1, 1, 0, -1, -1][abs(beat / 2) % 7]
                if !blink {
                    plot(2 + look, 3, color: dark)
                    plot(4 + look, 3, color: dark)
                }
                if beat % 3 != 0 {
                    plot(5, 0, color: Color(red: 1, green: 0.82, blue: 0.55))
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
            if reduced {
                staticSignal
            } else {
                TimelineView(.periodic(from: .now, by: 0.14)) { timeline in
                    let beat = Int(timeline.date.timeIntervalSinceReferenceDate / 0.14)
                    animatedSignal(beat: beat)
                }
            }
        }
        .foregroundStyle(tint)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var staticSignal: some View {
        switch phase {
        case .waiting:
            Image(systemName: "pause.fill").font(.system(size: 8, weight: .bold))
        case .failed:
            Image(systemName: "exclamationmark").font(.system(size: 9, weight: .bold))
        case .complete:
            Circle().fill(tint.opacity(0.85)).frame(width: 4.5, height: 4.5)
        default:
            equalizer(heights: [4, 7, 5])
        }
    }

    @ViewBuilder
    private func animatedSignal(beat: Int) -> some View {
        switch phase {
        case .waiting:
            Image(systemName: "exclamationmark")
                .font(.system(size: 9.5, weight: .black))
                .scaleEffect(beat % 4 < 2 ? 1.12 : 0.88)
                .opacity(beat % 4 < 2 ? 1 : 0.55)
        case .failed:
            Image(systemName: "xmark")
                .font(.system(size: 8.5, weight: .black))
                .offset(x: beat % 5 == 0 ? 0.8 : 0)
        case .complete:
            Image(systemName: "sparkle")
                .font(.system(size: 9, weight: .bold))
                .scaleEffect(beat % 6 == 0 ? 1.15 : 0.9)
                .opacity(beat % 6 == 0 ? 1 : 0.72)
        case .running, .testing, .responding:
            let h1: CGFloat = [3, 7, 10, 5, 8, 4][abs(beat) % 6]
            let h2: CGFloat = [9, 4, 6, 10, 4, 8][abs(beat) % 6]
            let h3: CGFloat = [5, 9, 3, 7, 10, 6][abs(beat) % 6]
            equalizer(heights: [h1, h2, h3])
        case .reading, .networking:
            let pos = abs(beat) % 4
            let index = pos == 3 ? 1 : pos
            HStack(spacing: 2.2) {
                ForEach(0..<3, id: \.self) { dot in
                    Circle()
                        .fill(tint.opacity(dot == index ? 1 : 0.28))
                        .frame(width: dot == index ? 3.4 : 2.4, height: dot == index ? 3.4 : 2.4)
                }
            }
        case .writing:
            let active = abs(beat) % 3
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { idx in
                    RoundedRectangle(cornerRadius: 0.6)
                        .fill(idx == active ? Color.white : tint.opacity(0.45))
                        .frame(width: 2.4, height: idx == active ? 6.5 : 3.2)
                }
            }
        case .thinking, .planning, .agents:
            let orbit = abs(beat) % 4
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    pip(lit: orbit == 0)
                    pip(lit: orbit == 1)
                }
                HStack(spacing: 2) {
                    pip(lit: orbit == 3)
                    pip(lit: orbit == 2)
                }
            }
        }
    }

    private func equalizer(heights: [CGFloat]) -> some View {
        HStack(alignment: .bottom, spacing: 1.8) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
                RoundedRectangle(cornerRadius: 0.8)
                    .fill(tint)
                    .frame(width: 2.3, height: h)
            }
        }
        .frame(height: 11, alignment: .bottom)
    }

    private func pip(lit: Bool) -> some View {
        RoundedRectangle(cornerRadius: 0.7)
            .fill(lit ? Color.white : tint.opacity(0.32))
            .frame(width: 3.2, height: 3.2)
    }
}

private struct CameraShell: Shape {
    var shoulder: CGFloat
    var corner: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(shoulder, corner) }
        set {
            shoulder = newValue.first
            corner = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let shoulder = min(shoulder, rect.width / 8, rect.height / 3)
        let left = rect.minX + shoulder
        let right = rect.maxX - shoulder
        let corner = min(corner, (right - left) / 3, rect.height - shoulder)

        return Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: right, y: shoulder),
                              control: CGPoint(x: right, y: rect.minY))
            path.addLine(to: CGPoint(x: right, y: rect.maxY - corner))
            path.addQuadCurve(to: CGPoint(x: right - corner, y: rect.maxY),
                              control: CGPoint(x: right, y: rect.maxY))
            path.addLine(to: CGPoint(x: left + corner, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: left, y: rect.maxY - corner),
                              control: CGPoint(x: left, y: rect.maxY))
            path.addLine(to: CGPoint(x: left, y: shoulder))
            path.addQuadCurve(to: .zero, control: CGPoint(x: left, y: rect.minY))
            path.closeSubpath()
        }
    }
}
