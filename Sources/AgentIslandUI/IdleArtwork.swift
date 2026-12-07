import SwiftUI

public enum IdleAnimation: String, CaseIterable, Identifiable {
    case gremlin, raveCat, ufo, butterfly, rain, stars, field, rotate, off

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .gremlin: "Notch Gremlin"
        case .raveCat: "Rave Cat"
        case .ufo: "UFO Abduction"
        case .butterfly: "Butterfly"
        case .rain: "Matrix Rain"
        case .stars: "Warp Starfield"
        case .field: "ASCII Field"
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
                    TimelineView(.periodic(from: .now, by: compact ? 0.16 : 1.0 / 24)) { context in
                        drawing(context.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func drawing(_ time: Double) -> some View {
        let rotation: [IdleAnimation] = [.gremlin, .raveCat, .ufo, .butterfly, .rain, .stars, .field]
        let kind = animation == .rotate ? rotation[Int(time / 16) % rotation.count] : animation
        if compact {
            CompactIdleCanvas(kind: kind, time: time)
                .frame(width: 15, height: 15)
        } else {
            switch kind {
            case .gremlin:
                NotchGremlinScene(time: time).frame(width: 208, height: 54)
            case .raveCat:
                RaveCatScene(time: time).frame(width: 208, height: 54)
            case .ufo:
                UfoAbductionScene(time: time).frame(width: 208, height: 54)
            case .rain:
                MatrixRainScene(time: time).frame(width: 208, height: 54)
            case .stars:
                WarpStarfieldScene(time: time).frame(width: 208, height: 54)
            case .butterfly:
                AsciiTiles(time: time, butterfly: true).frame(width: 208, height: 54)
            case .field:
                AsciiTiles(time: time, butterfly: false).frame(width: 208, height: 54)
            case .rotate, .off:
                EmptyView()
            }
        }
    }
}

private struct CompactIdleCanvas: View {
    let kind: IdleAnimation
    let time: Double

    var body: some View {
        Canvas { context, size in
            let t = time.truncatingRemainder(dividingBy: 120)
            let beat = Int(t * 6)
            let px = size.width / 7.0

            func dot(_ x: Int, _ y: Int, _ color: Color, dy: Double = 0) {
                let r = CGRect(x: Double(x) * px, y: Double(y) * px + dy, width: px - 0.3, height: px - 0.3)
                context.fill(Path(roundedRect: r, cornerRadius: 0.4), with: .color(color))
            }

            switch kind {
            case .gremlin:
                let bob = beat % 2 == 0 ? 0.0 : -0.7
                let body = Color(red: 0.68, green: 0.54, blue: 1)
                dot(3, 0, Color(red: 0.45, green: 0.96, blue: 0.84), dy: bob)
                for y in 2...5 {
                    for x in 1...5 { dot(x, y, body, dy: bob) }
                }
                dot(2, 6, body, dy: bob); dot(4, 6, body, dy: bob)
                if (beat / 5) % 2 == 0 {
                    dot(2, 3, .black, dy: bob); dot(4, 3, .black, dy: bob)
                    dot(3, 4, .black, dy: bob)
                } else {
                    for x in 1...5 { dot(x, 3, .black, dy: bob) }
                    dot(2, 3, .white.opacity(0.8), dy: bob)
                }

            case .raveCat:
                let bob = beat % 2 == 0 ? 0.0 : -0.8
                let neon = Color(hue: (t * 0.25).truncatingRemainder(dividingBy: 1), saturation: 0.78, brightness: 1)
                dot(1, 1, neon, dy: bob); dot(5, 1, neon, dy: bob)
                for y in 2...5 {
                    for x in 1...5 { dot(x, y, neon, dy: bob) }
                }
                for x in 1...5 { dot(x, 3, .black, dy: bob) }
                let glint = 1 + (beat % 5)
                dot(glint, 3, .white, dy: bob)
                dot(3, 4, Color(red: 1, green: 0.62, blue: 0.8), dy: bob)

            case .ufo:
                let hover = sin(t * 4.5) * 1.1
                let cyan = Color(red: 0.45, green: 0.95, blue: 0.92)
                for x in 2...4 { dot(x, 1, cyan, dy: hover) }
                for x in 0...6 { dot(x, 2, Color(white: 0.82), dy: hover) }
                let light = 1 + (beat % 5)
                dot(light, 2, Color(red: 1, green: 0.48, blue: 0.76), dy: hover)
                if beat % 2 == 0 {
                    dot(3, 4, cyan.opacity(0.65), dy: 0)
                    dot(2, 5, cyan.opacity(0.45), dy: 0)
                    dot(4, 5, cyan.opacity(0.45), dy: 0)
                }

            case .rain:
                let green = Color(red: 0.40, green: 0.96, blue: 0.62)
                for col in [1, 3, 5] {
                    let head = (beat + col * 3) % 7
                    dot(col, head, .white)
                    dot(col, (head + 6) % 7, green)
                    dot(col, (head + 5) % 7, green.opacity(0.4))
                }

            case .stars:
                let cyan = Color(red: 0.56, green: 0.86, blue: 1)
                let r = Double(beat % 3) + 1.0
                dot(3, 3, .white.opacity(0.5))
                dot(Int(3 - r), Int(3 - r), cyan)
                dot(Int(3 + r), Int(3 - r), Color(red: 0.78, green: 0.62, blue: 1))
                dot(Int(3 - r), Int(3 + r), Color(red: 1, green: 0.62, blue: 0.8))
                dot(Int(3 + r), Int(3 + r), cyan)

            case .butterfly:
                let flap = (beat / 2) % 2 == 0
                let wing = Color(red: 0.76, green: 0.64, blue: 1)
                let accent = Color(red: 1, green: 0.58, blue: 0.78)
                dot(3, 2, .white); dot(3, 3, .white); dot(3, 4, .white)
                if flap {
                    dot(1, 1, wing); dot(2, 2, accent); dot(1, 3, wing); dot(2, 4, wing)
                    dot(5, 1, wing); dot(4, 2, accent); dot(5, 3, wing); dot(4, 4, wing)
                } else {
                    dot(2, 2, wing); dot(2, 3, accent); dot(2, 4, wing)
                    dot(4, 2, wing); dot(4, 3, accent); dot(4, 4, wing)
                }

            case .field:
                let blue = Color(red: 0.56, green: 0.78, blue: 1)
                for y in 1...5 {
                    for x in 1...5 where (x + y + beat) % 3 == 0 {
                        dot(x, y, blue.opacity(0.85))
                    }
                }

            case .rotate, .off:
                break
            }
        }
    }
}

private struct NotchGremlinScene: View {
    let time: Double

    var body: some View {
        Canvas { context, size in
            let cycle = time.truncatingRemainder(dividingBy: 16.0)
            let px = 2.6
            let floorY = size.height - 6.0

            func pixel(_ gx: Double, _ gy: Double, _ color: Color, w: Double = 1, h: Double = 1) {
                let rect = CGRect(x: gx * px, y: floorY - gy * px, width: w * px - 0.3, height: h * px - 0.3)
                context.fill(Path(roundedRect: rect, cornerRadius: 0.4), with: .color(color))
            }

            // Subtle synth floor line
            context.fill(Path(CGRect(x: 8, y: floorY + 2.5, width: size.width - 16, height: 1)),
                         with: .color(Color.white.opacity(0.14)))

            let body = Color(red: 0.66, green: 0.52, blue: 1)
            let highlight = Color(red: 0.80, green: 0.70, blue: 1)
            let neonCyan = Color(red: 0.42, green: 0.96, blue: 0.88)
            let neonPink = Color(red: 1, green: 0.46, blue: 0.72)
            let gold = Color(red: 1, green: 0.84, blue: 0.36)

            func drawGremlin(x: Double, y: Double, lookRight: Bool, armsUp: Bool, shadesOffset: Double?, shocked: Bool, typingBeat: Int?) {
                // Antenna
                pixel(x + 3, y + 9, body)
                pixel(x + 3, y + 10, shocked ? gold : neonCyan)
                // Head & torso
                for row in 2..<9 {
                    let start = (row == 8 || row == 2) ? 1.0 : 0.0
                    let end = (row == 8 || row == 2) ? 6.0 : 7.0
                    pixel(x + start, y + Double(row), body, w: end - start, h: 1)
                }
                pixel(x + 1, y + 8, highlight, w: 3, h: 1)
                // Feet
                pixel(x + 1, y + 1, body, w: 2, h: 1)
                pixel(x + 4, y + 1, body, w: 2, h: 1)
                // Eyes
                let eyeShift = lookRight ? 0.5 : -0.5
                if shocked {
                    pixel(x + 1.5 + eyeShift, y + 6, .white, w: 1.5, h: 1.5)
                    pixel(x + 4.5 + eyeShift, y + 6, .white, w: 1.5, h: 1.5)
                    pixel(x + 2.0 + eyeShift, y + 6, .black, w: 0.7, h: 0.7)
                    pixel(x + 5.0 + eyeShift, y + 6, .black, w: 0.7, h: 0.7)
                    pixel(x + 3, y + 4, .black, w: 1.2, h: 1.2)
                } else {
                    pixel(x + 1.5 + eyeShift, y + 6, .black, w: 1.1, h: 1.2)
                    pixel(x + 4.5 + eyeShift, y + 6, .black, w: 1.1, h: 1.2)
                    pixel(x + 2.5, y + 4, .black, w: 2, h: 0.8)
                }
                // Sunglasses ("Deal With It")
                if let offset = shadesOffset {
                    let sy = y + 6 + offset
                    pixel(x + 0.5, sy, .black, w: 6, h: 1.1)
                    pixel(x + 1, sy - 0.8, .black, w: 2, h: 0.9)
                    pixel(x + 4, sy - 0.8, .black, w: 2, h: 0.9)
                    let glint = (Int(time * 8) % 6)
                    if glint < 2 {
                        pixel(x + 1.2 + Double(glint) * 0.8, sy, .white, w: 0.7, h: 0.9)
                        pixel(x + 4.2 + Double(glint) * 0.8, sy, .white, w: 0.7, h: 0.9)
                    }
                }
                // Arms
                if armsUp {
                    pixel(x - 1, y + 7, highlight, w: 1, h: 2.5)
                    pixel(x + 7, y + 7, highlight, w: 1, h: 2.5)
                } else if let beat = typingBeat {
                    let leftY = beat % 2 == 0 ? y + 4.5 : y + 3.5
                    let rightY = beat % 2 == 0 ? y + 3.5 : y + 4.5
                    pixel(x + 6.5, leftY, highlight, w: 2, h: 1)
                    pixel(x + 7.5, rightY, highlight, w: 1.5, h: 1)
                } else {
                    pixel(x - 1, y + 4, highlight, w: 1, h: 2)
                    pixel(x + 7, y + 4, highlight, w: 1, h: 2)
                }
            }

            func drawDesk(x: Double, y: Double, flipped: Bool, withLaptop: Bool) {
                let wood = Color(red: 0.58, green: 0.64, blue: 0.74)
                if !flipped {
                    pixel(x, y + 4, wood, w: 11, h: 1)
                    pixel(x + 1, y + 3, wood.opacity(0.8), w: 1, h: 3)
                    pixel(x + 9, y + 3, wood.opacity(0.8), w: 1, h: 3)
                    if withLaptop {
                        pixel(x + 2, y + 5, Color(white: 0.82), w: 5, h: 0.8)
                        pixel(x + 6, y + 8, Color(white: 0.82), w: 1, h: 3)
                        pixel(x + 5.3, y + 7.5, neonCyan, w: 0.8, h: 2.5)
                    }
                } else {
                    pixel(x, y + 1, wood, w: 11, h: 1)
                    pixel(x + 1, y + 4, wood.opacity(0.8), w: 1, h: 3)
                    pixel(x + 9, y + 4, wood.opacity(0.8), w: 1, h: 3)
                }
            }

            if cycle < 4.0 {
                // ACT 1: Frantic coding + sweat drop + flying sparks
                let beat = Int(cycle * 14)
                let bounce = beat % 2 == 0 ? 0.0 : 0.4
                drawGremlin(x: 18, y: bounce, lookRight: true, armsUp: false, shadesOffset: nil, shocked: false, typingBeat: beat)
                drawDesk(x: 27, y: 0, flipped: false, withLaptop: true)
                // Sweat drop
                let sweatAge = (cycle * 1.8).truncatingRemainder(dividingBy: 1.0)
                pixel(16.5, 8.5 - sweatAge * 2.5, Color(red: 0.48, green: 0.84, blue: 1).opacity(1 - sweatAge))
                // Flying keyboard sparks & code snippets
                for i in 0..<4 {
                    let age = (cycle * 2.4 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                    let sx = 31.0 + Double(i) * 1.6 + sin(age * 8 + Double(i)) * 2.0
                    let sy = 6.0 + age * 10.0
                    pixel(sx, sy, (i % 2 == 0 ? neonCyan : gold).opacity(sin(age * .pi)))
                }
                let tag = ["SHIP IT!", "LGTM", "0 BUGS*", "COMPILING..."][Int(cycle) % 4]
                context.draw(
                    Text(tag).font(.system(size: 7.5, weight: .bold, design: .monospaced)).foregroundStyle(neonCyan.opacity(0.85)),
                    at: CGPoint(x: 146, y: 17)
                )
            } else if cycle < 8.0 {
                // ACT 2: Red pixel BUG scurries in -> Gremlin panics & zaps it with eye lasers!
                let t = cycle - 4.0
                let bugAlive = t < 2.2
                let bugX = 66.0 - min(t, 1.5) * 12.0
                let shocked = t > 0.5 && t < 1.5
                let firing = t >= 1.5 && t < 2.35
                let hop = (!bugAlive && t < 3.4) ? abs(sin((t - 2.2) * 9.0)) * 2.5 : 0.0

                drawGremlin(x: 18, y: hop, lookRight: true, armsUp: !bugAlive, shadesOffset: nil, shocked: shocked, typingBeat: nil)

                if shocked {
                    context.draw(
                        Text("!").font(.system(size: 13, weight: .black, design: .monospaced)).foregroundStyle(gold),
                        at: CGPoint(x: 56, y: 10)
                    )
                }
                if bugAlive {
                    let legWiggle = Int(t * 16) % 2 == 0 ? 0.0 : 0.5
                    let bugRed = Color(red: 1, green: 0.34, blue: 0.42)
                    pixel(bugX, 3.2, bugRed, w: 4, h: 2)
                    pixel(bugX - 1, 2.2, bugRed, w: 1, h: 1)
                    pixel(bugX + 0.5 + legWiggle, 1.2, bugRed)
                    pixel(bugX + 2.5 - legWiggle, 1.2, bugRed)
                    pixel(bugX - 0.5, 3.2, .white, w: 0.7, h: 0.7)
                }
                if firing {
                    let start = CGPoint(x: 24.5 * px, y: floorY - 6.0 * px)
                    let end = CGPoint(x: bugX * px, y: floorY - 2.5 * px)
                    var beam = Path()
                    beam.move(to: start)
                    beam.addLine(to: end)
                    context.drawLayer { layer in
                        layer.addFilter(.blur(radius: 3))
                        layer.stroke(beam, with: .color(neonPink), lineWidth: 3.5)
                    }
                    context.stroke(beam, with: .color(.white), lineWidth: 1.4)
                }
                if !bugAlive {
                    let boomT = min(1.0, (t - 2.2) / 1.2)
                    let palette = [neonPink, gold, neonCyan, .white]
                    for i in 0..<10 {
                        let angle = Double(i) * (.pi * 2 / 10)
                        let dist = boomT * 11.0
                        let pxX = bugX + 1.5 + cos(angle) * dist
                        let pxY = 3.0 + sin(angle) * dist * 0.8
                        pixel(pxX, pxY, palette[i % palette.count].opacity(1 - boomT))
                    }
                    if t < 3.6 {
                        context.draw(
                            Text("ZAPPED!").font(.system(size: 7.5, weight: .black, design: .monospaced)).foregroundStyle(gold.opacity(1 - boomT * 0.4)),
                            at: CGPoint(x: bugX * px, y: 14)
                        )
                    }
                }
            } else if cycle < 12.0 {
                // ACT 3: Steaming coffee sip + "Deal With It" pixel shades drop down
                let t = cycle - 8.0
                let dropProgress = max(0, min(1, (t - 1.1) / 1.1))
                let shadesOffset = t > 1.1 ? (1 - dropProgress) * 9.0 : nil
                drawGremlin(x: 26, y: 0, lookRight: true, armsUp: false, shadesOffset: shadesOffset, shocked: false, typingBeat: nil)
                // Coffee mug
                let mugX = 35.5
                pixel(mugX, 4.5, Color(white: 0.92), w: 3, h: 3.2)
                pixel(mugX + 3, 3.8, Color(white: 0.92), w: 0.9, h: 1.6)
                pixel(mugX + 0.5, 4.5, Color(red: 0.55, green: 0.34, blue: 0.18), w: 2, h: 0.7)
                // Rising coffee steam
                for s in 0..<3 {
                    let age = (t * 0.9 + Double(s) * 0.33).truncatingRemainder(dividingBy: 1.0)
                    let sx = mugX + 0.6 + Double(s) * 0.9 + sin(age * 6 + Double(s)) * 0.7
                    let sy = 5.5 + age * 6.5
                    pixel(sx, sy, Color.white.opacity(sin(age * .pi) * 0.65), w: 0.8, h: 0.8)
                }
                if dropProgress >= 0.95 {
                    context.draw(
                        Text("CAFFEINATED").font(.system(size: 7.5, weight: .bold, design: .monospaced)).foregroundStyle(gold),
                        at: CGPoint(x: 152, y: 20)
                    )
                }
            } else {
                // ACT 4: Dramatic Table Flip -> awkward pause -> politely sets it back!
                let t = cycle - 12.0
                if t < 0.7 {
                    drawGremlin(x: 22, y: 0, lookRight: true, armsUp: false, shadesOffset: nil, shocked: false, typingBeat: nil)
                    drawDesk(x: 31, y: 0, flipped: false, withLaptop: false)
                } else if t < 2.2 {
                    let fly = min(1.0, (t - 0.7) / 0.7)
                    let arcY = sin(fly * .pi) * 7.0
                    let deskX = 31.0 + fly * 17.0
                    drawGremlin(x: 22, y: 0, lookRight: true, armsUp: true, shadesOffset: nil, shocked: false, typingBeat: nil)
                    drawDesk(x: deskX, y: arcY, flipped: true, withLaptop: false)
                    context.draw(
                        Text("(╯°□°)╯︵ ┻━┻").font(.system(size: 7.5, weight: .bold, design: .monospaced)).foregroundStyle(neonPink),
                        at: CGPoint(x: 145, y: 12)
                    )
                } else {
                    let putBack = min(1.0, (t - 2.2) / 0.9)
                    let gremlinX = 22.0 + putBack * 16.0
                    let restored = t > 3.1
                    drawGremlin(x: gremlinX, y: 0, lookRight: true, armsUp: false, shadesOffset: nil, shocked: false, typingBeat: nil)
                    drawDesk(x: 48, y: 0, flipped: !restored, withLaptop: false)
                    if restored {
                        context.draw(
                            Text("┬─┬ノ( º_ºノ)").font(.system(size: 7.5, weight: .bold, design: .monospaced)).foregroundStyle(neonCyan),
                            at: CGPoint(x: 145, y: 12)
                        )
                    }
                }
            }
        }
    }
}

private struct RaveCatScene: View {
    let time: Double

    var body: some View {
        Canvas { context, size in
            let t = time.truncatingRemainder(dividingBy: 120)
            let bpm = t * (128.0 / 60.0)
            let beatFrac = bpm - floor(bpm)
            let bob = pow(max(0, 1 - beatFrac * 2.2), 2) * 3.5

            // Sweeping rainbow lasers
            for i in 0..<4 {
                let hue = (t * 0.22 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                let color = Color(hue: hue, saturation: 0.85, brightness: 1.0)
                let origin = CGPoint(x: i < 2 ? 12 : size.width - 12, y: 2)
                let sweep = sin(t * (2.2 + Double(i) * 0.5) + Double(i) * 1.4)
                let targetX = size.width * (0.5 + sweep * 0.45)
                var beam = Path()
                beam.move(to: origin)
                beam.addLine(to: CGPoint(x: targetX - 9, y: size.height))
                beam.addLine(to: CGPoint(x: targetX + 9, y: size.height))
                beam.closeSubpath()
                context.fill(beam, with: .color(color.opacity(0.14)))
            }

            // Background bouncing rainbow equalizer
            let bars = 16
            let barStep = (size.width - 20) / Double(bars)
            for i in 0..<bars {
                let amp = 0.25 + 0.75 * abs(sin(bpm * .pi + Double(i) * 0.55))
                let bh = 5.0 + amp * 20.0
                let hue = (Double(i) / Double(bars) + t * 0.15).truncatingRemainder(dividingBy: 1.0)
                let rect = CGRect(x: 10 + Double(i) * barStep, y: size.height - bh - 1, width: barStep - 2.5, height: bh)
                context.fill(Path(roundedRect: rect, cornerRadius: 1),
                             with: .color(Color(hue: hue, saturation: 0.78, brightness: 0.95).opacity(0.28)))
            }

            // Pixel DJ Cat centered
            let px = 2.6
            let cx = size.width * 0.5
            let baseY = size.height - 13.0 + bob

            func catPx(_ dx: Double, _ dy: Double, _ color: Color, w: Double = 1, h: Double = 1) {
                let r = CGRect(x: cx + dx * px, y: baseY - dy * px, width: w * px - 0.3, height: h * px - 0.3)
                context.fill(Path(roundedRect: r, cornerRadius: 0.4), with: .color(color))
            }

            let fur = Color(red: 0.96, green: 0.94, blue: 1)
            let pink = Color(red: 1, green: 0.54, blue: 0.78)
            let shadesHue = (t * 0.45).truncatingRemainder(dividingBy: 1.0)
            let shadesColor = Color(hue: shadesHue, saturation: 0.9, brightness: 1)

            // Ears
            catPx(-4.5, 9, fur, w: 2, h: 2)
            catPx(2.5, 9, fur, w: 2, h: 2)
            catPx(-4.0, 8.5, pink, w: 1, h: 1)
            catPx(3.0, 8.5, pink, w: 1, h: 1)
            // Head
            catPx(-4.5, 7, fur, w: 9, h: 6)
            // Whiskers
            catPx(-6.2, 4.5, fur.opacity(0.7), w: 1.5, h: 0.7)
            catPx(4.7, 4.5, fur.opacity(0.7), w: 1.5, h: 0.7)
            // Neon shutter shades
            catPx(-4.2, 6, .black, w: 8.4, h: 2)
            catPx(-3.8, 5.7, shadesColor, w: 3, h: 0.7)
            catPx(0.8, 5.7, shadesColor, w: 3, h: 0.7)
            catPx(-3.8, 4.6, shadesColor.opacity(0.75), w: 3, h: 0.6)
            catPx(0.8, 4.6, shadesColor.opacity(0.75), w: 3, h: 0.6)
            // Nose & smile
            catPx(-0.5, 3.6, pink, w: 1, h: 0.8)
            catPx(-1.5, 2.5, .black, w: 3, h: 0.7)

            // DJ Deck + spinning vinyls
            let deckRect = CGRect(x: cx - 34, y: size.height - 12, width: 68, height: 11)
            context.fill(Path(roundedRect: deckRect, cornerRadius: 2), with: .color(Color(white: 0.14)))
            context.stroke(Path(roundedRect: deckRect, cornerRadius: 2), with: .color(shadesColor.opacity(0.65)), lineWidth: 1)

            for side in [-1.0, 1.0] {
                let vx = cx + side * 19
                let vy = size.height - 6.5
                context.fill(Path(ellipseIn: CGRect(x: vx - 5, y: vy - 3.5, width: 10, height: 7)), with: .color(.black))
                let markX = vx + cos(t * 7.5 * side) * 2.8
                let markY = vy + sin(t * 7.5 * side) * 1.8
                context.fill(Path(ellipseIn: CGRect(x: markX - 1.1, y: markY - 1.1, width: 2.2, height: 2.2)),
                             with: .color(side < 0 ? Color.cyan : pink))
            }

            // Floating music notes
            let notes = ["♪", "♫", "♪", "♫"]
            for i in 0..<4 {
                let age = (t * 0.65 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                let side = i % 2 == 0 ? -1.0 : 1.0
                let nx = cx + side * (26.0 + Double(i) * 9.0) + sin(age * 6 + Double(i)) * 5.0
                let ny = size.height - 14.0 - age * 36.0
                let hue = (t * 0.3 + Double(i) * 0.23).truncatingRemainder(dividingBy: 1.0)
                context.draw(
                    Text(notes[i]).font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(hue: hue, saturation: 0.8, brightness: 1).opacity(sin(age * .pi))),
                    at: CGPoint(x: nx, y: ny)
                )
            }
        }
    }
}

private struct UfoAbductionScene: View {
    let time: Double

    var body: some View {
        Canvas { context, size in
            let cycle = time.truncatingRemainder(dividingBy: 8.0)
            let cyan = Color(red: 0.38, green: 0.96, blue: 0.90)
            let neonGreen = Color(red: 0.50, green: 0.98, blue: 0.64)

            // Twinkling stars
            for i in 0..<18 {
                let sx = Double((i * 43 + 17) % Int(size.width - 12)) + 6
                let sy = Double((i * 29 + 5) % Int(size.height - 14)) + 4
                let twinkle = 0.25 + 0.65 * abs(sin(time * 2.2 + Double(i) * 1.7))
                context.fill(Path(CGRect(x: sx, y: sy, width: 1.5, height: 1.5)),
                             with: .color(Color.white.opacity(twinkle)))
            }

            // Ground
            context.fill(Path(CGRect(x: 8, y: size.height - 4, width: size.width - 16, height: 3)),
                         with: .color(Color(red: 0.16, green: 0.36, blue: 0.24).opacity(0.65)))

            // UFO position
            let cowHomeX = size.width * 0.62
            let ufoX: Double
            let ufoY = 14.0 + sin(time * 4.5) * 1.6
            if cycle < 1.8 {
                let p = cycle / 1.8
                let ease = 1 - pow(1 - p, 3)
                ufoX = -24 + ease * (cowHomeX + 24)
            } else if cycle < 6.0 {
                ufoX = cowHomeX + sin((cycle - 1.8) * 3.0) * 2.5
            } else {
                let p = (cycle - 6.0) / 2.0
                let ease = p * p
                ufoX = cowHomeX + ease * (size.width - cowHomeX + 32)
            }

            // Tractor beam
            let beamOn = cycle >= 1.9 && cycle <= 5.5
            if beamOn {
                let beamAlpha = 0.22 + 0.10 * sin(time * 16)
                var cone = Path()
                cone.move(to: CGPoint(x: ufoX - 7, y: ufoY + 4))
                cone.addLine(to: CGPoint(x: ufoX + 7, y: ufoY + 4))
                cone.addLine(to: CGPoint(x: ufoX + 24, y: size.height - 3))
                cone.addLine(to: CGPoint(x: ufoX - 24, y: size.height - 3))
                cone.closeSubpath()
                context.fill(cone, with: .linearGradient(
                    Gradient(colors: [cyan.opacity(beamAlpha * 1.6), neonGreen.opacity(beamAlpha * 0.35)]),
                    startPoint: CGPoint(x: ufoX, y: ufoY + 4),
                    endPoint: CGPoint(x: ufoX, y: size.height - 3)
                ))
                for ring in 0..<3 {
                    let prog = (time * 1.4 + Double(ring) / 3.0).truncatingRemainder(dividingBy: 1.0)
                    let ry = size.height - 5 - prog * (size.height - ufoY - 12)
                    let rw = 20 - prog * 13
                    context.stroke(Path(ellipseIn: CGRect(x: ufoX - rw, y: ry - 2, width: rw * 2, height: 4)),
                                   with: .color(cyan.opacity((1 - prog) * 0.55)), lineWidth: 1)
                }
            }

            // Tiny pixel Cow being abducted!
            if cycle < 5.35 {
                let lift = cycle < 2.2 ? 0.0 : min(1.0, (cycle - 2.2) / 3.0)
                let cowX = cowHomeX + (lift > 0 ? sin(time * 9) * 3.5 : 0)
                let cowY = (size.height - 10.0) - lift * (size.height - ufoY - 15.0)
                let scale = 1.0 - lift * 0.35
                context.drawLayer { layer in
                    layer.translateBy(x: cowX, y: cowY)
                    layer.rotate(by: .radians(lift > 0 ? sin(time * 5.5) * 0.35 : 0))
                    layer.scaleBy(x: scale, y: scale)
                    layer.fill(Path(roundedRect: CGRect(x: -6, y: -3, width: 11, height: 6), cornerRadius: 1), with: .color(.white))
                    layer.fill(Path(CGRect(x: -3, y: -2, width: 3, height: 3)), with: .color(.black))
                    layer.fill(Path(CGRect(x: 2, y: 0, width: 2.5, height: 2)), with: .color(.black))
                    layer.fill(Path(CGRect(x: 5, y: -4.5, width: 4, height: 4)), with: .color(.white))
                    layer.fill(Path(CGRect(x: 7.2, y: -3.5, width: 1.1, height: 1.1)), with: .color(.black))
                    layer.fill(Path(CGRect(x: -5, y: 3, width: 1.6, height: 3)), with: .color(.white))
                    layer.fill(Path(CGRect(x: 2.5, y: 3, width: 1.6, height: 3)), with: .color(.white))
                }
                if lift > 0.15 && lift < 0.85 {
                    context.draw(
                        Text("MOO!").font(.system(size: 7.5, weight: .black, design: .monospaced))
                            .foregroundStyle(Color(red: 1, green: 0.86, blue: 0.45)),
                        at: CGPoint(x: cowX + 24, y: cowY - 6)
                    )
                }
            } else if cycle < 5.9 {
                // Sparkle pop when beamed inside
                let flash = 1 - (cycle - 5.35) / 0.55
                for i in 0..<8 {
                    let a = Double(i) * (.pi / 4)
                    let d = (1 - flash) * 14
                    context.fill(Path(CGRect(x: ufoX + cos(a) * d - 1, y: ufoY + 4 + sin(a) * d - 1, width: 2.4, height: 2.4)),
                                 with: .color(Color.white.opacity(flash)))
                }
            }

            // Flying saucer dome & hull
            let dome = Path(ellipseIn: CGRect(x: ufoX - 8, y: ufoY - 7, width: 16, height: 9))
            context.fill(dome, with: .color(cyan.opacity(0.85)))
            context.fill(Path(ellipseIn: CGRect(x: ufoX - 4, y: ufoY - 5.5, width: 5, height: 3)),
                         with: .color(.white.opacity(0.65)))
            let hull = Path(ellipseIn: CGRect(x: ufoX - 17, y: ufoY - 2, width: 34, height: 8))
            context.fill(hull, with: .color(Color(white: 0.78)))
            // Chasing neon rim lights
            let activeLight = Int(time * 10) % 5
            let rimColors: [Color] = [Color(red: 1, green: 0.42, blue: 0.72), cyan, Color(red: 1, green: 0.85, blue: 0.35), neonGreen, Color(red: 0.76, green: 0.62, blue: 1)]
            for i in 0..<5 {
                let lx = ufoX - 12 + Double(i) * 6.0
                let lit = i == activeLight || (i + 2) % 5 == activeLight
                context.fill(Path(ellipseIn: CGRect(x: lx - 1.4, y: ufoY + 0.8, width: 2.8, height: 2.8)),
                             with: .color(rimColors[i].opacity(lit ? 1.0 : 0.28)))
            }
        }
    }
}

private struct MatrixRainScene: View {
    let time: Double
    private static let glyphs = Array("01アイウエオカキクケコサシスセソ<>/{}#$*")

    var body: some View {
        Canvas { context, size in
            let cols = 22
            let rows = 7
            let cw = size.width / Double(cols)
            let rh = size.height / Double(rows)
            let green = Color(red: 0.30, green: 0.96, blue: 0.56)

            for c in 0..<cols {
                let speed = 5.5 + Double((c * 7) % 5) * 1.6
                let offset = Double((c * 13) % 19)
                let head = Int((time * speed + offset).truncatingRemainder(dividingBy: Double(rows + 6)))
                for r in 0..<rows {
                    let dist = head - r
                    guard dist >= 0 && dist < 5 else { continue }
                    let idx = abs(c * 17 + r * 11 + Int(time * 4)) % Self.glyphs.count
                    let alpha = dist == 0 ? 0.95 : max(0.12, 1.0 - Double(dist) * 0.22)
                    let color = dist == 0 ? Color.white.opacity(alpha) : green.opacity(alpha)
                    context.draw(
                        Text(String(Self.glyphs[idx]))
                            .font(.system(size: 7.5, weight: dist == 0 ? .bold : .medium, design: .monospaced))
                            .foregroundStyle(color),
                        at: CGPoint(x: (Double(c) + 0.5) * cw, y: (Double(r) + 0.5) * rh)
                    )
                }
            }
        }
    }
}

private struct WarpStarfieldScene: View {
    let time: Double

    var body: some View {
        Canvas { context, size in
            let cx = size.width * 0.5
            let cy = size.height * 0.5
            let stars = 34
            let palette: [Color] = [
                .white,
                Color(red: 0.52, green: 0.88, blue: 1),
                Color(red: 0.78, green: 0.64, blue: 1),
                Color(red: 1, green: 0.64, blue: 0.84)
            ]

            for i in 0..<stars {
                let angle = Double(i) * 2.399963229728653 // golden angle
                let speed = 0.55 + Double(i % 5) * 0.14
                let z = (time * speed + Double(i) * 0.19).truncatingRemainder(dividingBy: 1.0)
                let prevZ = max(0, z - 0.11)
                let r1 = pow(prevZ, 1.8) * (size.width * 0.54)
                let r2 = pow(z, 1.8) * (size.width * 0.54)
                let p1 = CGPoint(x: cx + cos(angle) * r1, y: cy + sin(angle) * r1 * 0.42)
                let p2 = CGPoint(x: cx + cos(angle) * r2, y: cy + sin(angle) * r2 * 0.42)
                var streak = Path()
                streak.move(to: p1)
                streak.addLine(to: p2)
                let alpha = min(1.0, z * 1.4) * (1 - max(0, z - 0.85) / 0.15)
                context.stroke(streak, with: .color(palette[i % palette.count].opacity(alpha * 0.9)),
                               lineWidth: 0.7 + z * 1.3)
            }
        }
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
