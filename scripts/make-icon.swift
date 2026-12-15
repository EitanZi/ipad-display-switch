// Renders the app icon: an iPad whose screen is split diagonally between
// Universal Control (cursor, cool blue) and Sidecar (desktop windows, warm orange).
// Usage: swift scripts/make-icon.swift <out.iconset dir>
import AppKit

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024) // draw on a 1024 grid, y up

    // macOS icon tile: 824 pt squircle-ish rounded rect with a soft shadow.
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35).cgColor)
    NSGradient(starting: color(0x2B2D42), ending: color(0x11121C))!.draw(in: tile, angle: -90)
    ctx.restoreGState()

    // iPad body (landscape).
    let body = NSRect(x: 172, y: 262, width: 680, height: 500)
    NSGradient(starting: color(0xE9ECF2), ending: color(0xB9BFCC))!.draw(in: NSBezierPath(roundedRect: body, xRadius: 64, yRadius: 64), angle: -90)
    let screen = body.insetBy(dx: 30, dy: 30)
    let screenPath = NSBezierPath(roundedRect: screen, xRadius: 38, yRadius: 38)

    ctx.saveGState()
    screenPath.addClip()
    // Sidecar half (bottom-right): warm gradient with desktop windows.
    NSGradient(starting: color(0xFF9F43), ending: color(0xFF5E62))!.draw(in: screen, angle: -45)
    for (r, c) in [(NSRect(x: 560, y: 330, width: 200, height: 130), 0xFFFFFF), (NSRect(x: 620, y: 400, width: 160, height: 110), 0xFFF3E6)] {
        color(UInt32(c), 0.92).setFill()
        NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).fill()
        color(0xFF5E62, 0.85).setFill()
        NSBezierPath(roundedRect: NSRect(x: r.minX, y: r.maxY - 24, width: r.width, height: 24), xRadius: 12, yRadius: 12).fill()
    }
    // Universal Control half (top-left triangle): cool gradient.
    let split = NSBezierPath()
    split.move(to: NSPoint(x: screen.minX, y: screen.minY))
    split.line(to: NSPoint(x: screen.maxX, y: screen.maxY))
    split.line(to: NSPoint(x: screen.minX, y: screen.maxY))
    split.close()
    ctx.saveGState()
    split.addClip()
    NSGradient(starting: color(0x4FACFE), ending: color(0x3A4FF0))!.draw(in: screen, angle: -45)
    ctx.restoreGState()
    // Diagonal seam.
    color(0xFFFFFF, 0.9).setStroke()
    let seam = NSBezierPath()
    seam.move(to: NSPoint(x: screen.minX, y: screen.minY))
    seam.line(to: NSPoint(x: screen.maxX, y: screen.maxY))
    seam.lineWidth = 10
    seam.stroke()
    ctx.restoreGState()

    // Big pointer on the Universal Control side.
    let tip = NSPoint(x: 268, y: 690)
    let arrow = NSBezierPath()
    arrow.move(to: tip)
    for (dx, dy) in [(0, -250), (60, -192), (102, -282), (146, -262), (104, -174), (186, -174)] {
        arrow.line(to: NSPoint(x: tip.x + CGFloat(dx), y: tip.y + CGFloat(dy)))
    }
    arrow.close()
    arrow.lineJoinStyle = .round
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 12, color: color(0x000000, 0.35).cgColor)
    color(0xFFFFFF).setFill()
    arrow.fill()
    ctx.restoreGState()
    color(0x11121C).setStroke()
    arrow.lineWidth = 14
    arrow.stroke()
    color(0xFFFFFF).setFill()
    arrow.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try render(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
