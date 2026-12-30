// Draws the app icon. Run from the project folder: swift Tools/make-icon.swift
import AppKit

func icon(_ size: Int, mac: Bool) -> Data {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                 isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    let s = CGFloat(size), inset = mac ? s * 0.09 : 0
    let frame = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2), w = frame.width
    let shape = mac ? NSBezierPath(roundedRect: frame, xRadius: w * 0.225, yRadius: w * 0.225) : NSBezierPath(rect: frame)
    NSGradient(starting: NSColor(red: 0.10, green: 0.45, blue: 0.33, alpha: 1), ending: NSColor(red: 0.04, green: 0.20, blue: 0.15, alpha: 1))!.draw(in: shape, angle: -90)

    let card = NSRect(x: frame.midX - w * 0.23, y: frame.midY - w * 0.32, width: w * 0.46, height: w * 0.64)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: card, xRadius: w * 0.05, yRadius: w * 0.05).fill()

    // A spade: two curves for the leaf, and a stem.
    let c = NSPoint(x: card.midX, y: card.midY + w * 0.02), r = w * 0.155
    let spade = NSBezierPath()
    spade.move(to: NSPoint(x: c.x, y: c.y + r * 1.25))
    spade.curve(to: NSPoint(x: c.x, y: c.y - r * 0.55), controlPoint1: NSPoint(x: c.x + r * 0.35, y: c.y + r * 0.55), controlPoint2: NSPoint(x: c.x + r * 2.1, y: c.y - r * 0.75))
    spade.curve(to: NSPoint(x: c.x, y: c.y + r * 1.25), controlPoint1: NSPoint(x: c.x - r * 2.1, y: c.y - r * 0.75), controlPoint2: NSPoint(x: c.x - r * 0.35, y: c.y + r * 0.55))
    spade.move(to: NSPoint(x: c.x, y: c.y - r * 0.2))
    spade.line(to: NSPoint(x: c.x + r * 0.45, y: c.y - r * 1.25))
    spade.line(to: NSPoint(x: c.x - r * 0.45, y: c.y - r * 1.25))
    spade.close()
    NSColor(red: 0.08, green: 0.10, blue: 0.12, alpha: 1).setFill()
    spade.fill()

    let badge = NSRect(x: card.maxX - w * 0.13, y: card.minY - w * 0.06, width: w * 0.26, height: w * 0.26)
    NSColor(red: 0.95, green: 0.76, blue: 0.31, alpha: 1).setFill()
    NSBezierPath(ovalIn: badge).fill()
    let tick = NSBezierPath()
    tick.move(to: NSPoint(x: badge.minX + badge.width * 0.27, y: badge.midY - badge.height * 0.02))
    tick.line(to: NSPoint(x: badge.minX + badge.width * 0.44, y: badge.midY - badge.height * 0.18))
    tick.line(to: NSPoint(x: badge.minX + badge.width * 0.74, y: badge.midY + badge.height * 0.18))
    tick.lineWidth = w * 0.032; tick.lineCapStyle = .round; tick.lineJoinStyle = .round
    NSColor(red: 0.04, green: 0.20, blue: 0.15, alpha: 1).setStroke()
    tick.stroke()

    if mac { return image.representation(using: .png, properties: [:])! }
    // App Store icons may not contain transparency.
    let flat = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    flat.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: size, height: size))
    return NSBitmapImageRep(cgImage: flat.makeImage()!).representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: "Apps/Shared/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
var images = [#"{"filename":"ios.png","idiom":"universal","platform":"ios","size":"1024x1024"}"#]
try icon(1024, mac: false).write(to: set.appending(path: "ios.png"))
for points in [16, 32, 128, 256, 512] { for scale in [1, 2] {
    let name = "mac-\(points)@\(scale).png"
    try icon(points * scale, mac: true).write(to: set.appending(path: name))
    images.append(#"{"filename":"\#(name)","idiom":"mac","scale":"\#(scale)x","size":"\#(points)x\#(points)"}"#)
} }
try Data("{\"images\":[\(images.joined(separator: ","))],\"info\":{\"author\":\"xcode\",\"version\":1}}".utf8).write(to: set.appending(path: "Contents.json"))
try Data(#"{"info":{"author":"xcode","version":1}}"#.utf8).write(to: set.deletingLastPathComponent().appending(path: "Contents.json"))
