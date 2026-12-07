import AppKit
import CoreGraphics
import Foundation

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func rounded(_ context: CGContext, _ frame: CGRect, _ radius: CGFloat, _ color: CGColor) {
    context.setFillColor(color)
    context.addPath(CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.fillPath()
}

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
}

func image(_ name: String, pixels: Int, draw: (CGContext) -> Void) throws {
    guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw CocoaError(.fileWriteUnknown)
    }
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw(context)
    guard let bitmap = context.makeImage(),
          let png = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: destination.appendingPathComponent(name))
}

let mark = color(0.43, 0.96, 0.77)
try image("AppIcon.png", pixels: 1024) { context in
    rounded(context, CGRect(x: 72, y: 72, width: 880, height: 880), 202, color(0.055, 0.075, 0.09))
    rounded(context, CGRect(x: 238, y: 366, width: 548, height: 250), 94, color(0.14, 0.18, 0.21))
    rounded(context, CGRect(x: 271, y: 398, width: 482, height: 186), 67, color(0.038, 0.054, 0.068))
    for (x, y) in [(448, 506), (517, 506), (448, 437)] {
        rounded(context, CGRect(x: x, y: y, width: 58, height: 58), 8, mark)
    }
}

try image("MenuIcon.png", pixels: 128) { context in
    rounded(context, CGRect(x: 65, y: 255, width: 894, height: 514), 193, color(0, 0, 0))
    context.setBlendMode(.clear)
    for (x, y) in [(393, 516), (520, 516), (393, 389)] {
        rounded(context, CGRect(x: x, y: y, width: 96, height: 96), 7, color(0, 0, 0))
    }
}
