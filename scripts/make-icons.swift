// Draws the Hexoterm app icon: a dark terminal window with a prompt on a light tile.
// Writes Assets/AppIcon.icns. Run from the repository root: swift scripts/make-icons.swift [preview.png]
import AppKit

let size = 1024
let ink = NSColor(srgbRed: 0.035, green: 0.043, blue: 0.063, alpha: 1)
let accent = NSColor(srgbRed: 0.37, green: 0.92, blue: 0.83, alpha: 1)

func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func gradient(_ path: NSBezierPath, from top: NSColor, to bottom: NSColor) {
    NSGradient(starting: top, ending: bottom)?.draw(in: path, angle: -90)
}

func line(_ points: [(CGFloat, CGFloat)], width: CGFloat, color: NSColor) {
    let path = NSBezierPath()
    for (index, point) in points.enumerated() {
        let p = NSPoint(x: point.0, y: point.1)
        if index == 0 { path.move(to: p) } else { path.line(to: p) }
    }
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color.setStroke()
    path.stroke()
}

func glow(_ color: NSColor, blur: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color.withAlphaComponent(0.85)
    shadow.shadowBlurRadius = blur
    shadow.shadowOffset = .zero
    shadow.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

func draw() -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    // Flip so y grows downward.
    context.cgContext.translateBy(x: 0, y: CGFloat(size))
    context.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)

    // The design is a 100-unit SVG; map it onto the 824-point macOS tile.
    let unit: CGFloat = 824 / 100
    func p(_ x: CGFloat) -> CGFloat { 100 + x * unit }
    let paper = NSColor(srgbRed: 0.98, green: 0.98, blue: 0.98, alpha: 1)

    // Tile.
    let tile = rounded(NSRect(x: 100, y: 100, width: 824, height: 824), 186)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.set()
    paper.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Terminal window.
    ink.setFill()
    rounded(NSRect(x: p(20), y: p(24), width: 60 * unit, height: 52 * unit), 12 * unit).fill()

    // Prompt: chevron and cursor.
    line([(p(33), p(40)), (p(45), p(50)), (p(33), p(60))], width: 6 * unit, color: paper)
    line([(p(52), p(62)), (p(66), p(62))], width: 6 * unit, color: paper)

    // The small slanted tick, turned -25 degrees around its middle.
    let cg = context.cgContext
    cg.saveGState()
    cg.translateBy(x: p(69), y: p(36))
    cg.rotate(by: -25 * .pi / 180)
    cg.translateBy(x: -p(69), y: -p(36))
    paper.setFill()
    rounded(NSRect(x: p(67.2), y: p(32), width: 3.6 * unit, height: 8 * unit), 1.8 * unit).fill()
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func png(_ rep: NSBitmapImageRep, pixels: Int) -> Data {
    let scaled = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: scaled)
    NSGraphicsContext.current?.imageInterpolation = .high
    rep.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    return scaled.representation(using: .png, properties: [:])!
}

let fileManager = FileManager.default
let rep = draw()

let iconset = NSTemporaryDirectory() + "Hexoterm.iconset"
try? fileManager.removeItem(atPath: iconset)
try fileManager.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
    try png(rep, pixels: points * scale).write(to: URL(fileURLWithPath: iconset + "/" + name))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset, "-o", "Assets/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()

if let path = CommandLine.arguments.dropFirst().first {
    try png(rep, pixels: 512).write(to: URL(fileURLWithPath: path))
}
print("wrote Assets/AppIcon.icns")
