// Draws the app icons you can choose in Settings: near-black shapes lit by an electric-blue AI spark, on a navy tile,
// and a few of them in other colors.
// Writes Assets/Icons/<id>.png for each, and Assets/AppIcon.icns from the default one.
// Run from the repository root: swift scripts/make-icons.swift [preview.png]
import AppKit
import CoreImage

let size = 1024
let canvas = CGRect(x: 0, y: 0, width: size, height: size)
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let ciContext = CIContext()

func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

let night = rgb(3, 7, 32), navy = rgb(17, 47, 135), interior = rgb(1, 2, 14)
let deepBlue = rgb(20, 58, 170), blue = rgb(45, 103, 230), sky = rgb(91, 164, 248), ice = rgb(223, 239, 253), hot = rgb(240, 247, 255)
typealias Stops = [(CGFloat, CGColor)]

// MARK: Shapes

func spark(_ center: CGPoint, _ radius: CGFloat) -> CGPath {
    let path = CGMutablePath(), waist = radius * 0.12
    path.move(to: p(center.x, center.y + radius))
    for (dx, dy, cx, cy) in [(1, 0, 1, 1), (0, -1, 1, -1), (-1, 0, -1, -1), (0, 1, -1, 1)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
        path.addQuadCurve(to: p(center.x + dx * radius, center.y + dy * radius), control: p(center.x + cx * waist, center.y + cy * waist))
    }
    path.closeSubpath()
    return path.union(path.copy(strokingWithWidth: radius * 0.09, lineCap: .round, lineJoin: .round, miterLimit: 1))
}
func line(_ points: [CGPoint], _ width: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points)
    return path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)
}
func dot(_ center: CGPoint, _ radius: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), transform: nil)
}
func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ corner: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerWidth: corner, cornerHeight: corner, transform: nil)
}
func corners(_ center: CGPoint, _ radius: CGFloat) -> [CGPoint] {
    (0..<6).map { p(center.x + radius * cos(.pi / 2 - CGFloat($0) * .pi / 3), center.y + radius * sin(.pi / 2 - CGFloat($0) * .pi / 3)) }
}
/// A pointy-top hexagon with rounded corners, like the reference picture.
func hexagon(_ center: CGPoint, _ radius: CGFloat, _ corner: CGFloat) -> CGPath {
    let c = corners(center, radius), path = CGMutablePath()
    path.move(to: p((c[5].x + c[0].x) / 2, (c[5].y + c[0].y) / 2))
    for i in 0..<6 { path.addArc(tangent1End: c[i], tangent2End: c[(i + 1) % 6], radius: corner) }
    path.closeSubpath()
    return path
}
/// The >_ prompt around a center; scale 1 is about 300 points wide.
func prompt(_ c: CGPoint, _ s: CGFloat) -> CGPath {
    line([p(c.x - 128 * s, c.y + 82 * s), p(c.x - 40 * s, c.y), p(c.x - 128 * s, c.y - 82 * s)], 52 * s)
        .union(line([p(c.x + 24 * s, c.y - 78 * s), p(c.x + 128 * s, c.y - 78 * s)], 52 * s))
}

// MARK: Light

struct Painter {
    let cg: CGContext, light: CGPoint

    static func radial(_ cg: CGContext, _ stops: Stops, _ center: CGPoint, _ radius: CGFloat) {
        let gradient = CGGradient(colorsSpace: sRGB, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
        cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func lit(_ cg: CGContext, _ path: CGPath, _ stops: Stops) {
        cg.saveGState()
        cg.addPath(path)
        cg.clip()
        Self.radial(cg, stops, light, 760)
        cg.restoreGState()
    }
    func glow(_ sigma: Double, _ alpha: CGFloat = 1, _ body: (CGContext) -> Void) {
        let layer = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        body(layer)
        let image = ciContext.createCGImage(CIImage(cgImage: layer.makeImage()!).applyingGaussianBlur(sigma: sigma), from: canvas, format: .RGBA8, colorSpace: sRGB)!
        cg.saveGState()
        cg.setBlendMode(.screen)
        cg.setAlpha(alpha)
        cg.draw(image, in: canvas)
        cg.restoreGState()
    }
    func edge(_ path: CGPath, _ width: CGFloat) -> CGPath {
        path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)
    }
    /// A near-black shape lit from behind: outer glow, dark inside, light spilling in, bright edge.
    func panel(_ path: CGPath, width: CGFloat = 11, strength: CGFloat = 1, fill: CGColor = interior) {
        glow(44, strength) { lit($0, edge(path, 90), [(0.1, blue), (0.55, rgb(20, 58, 170, 0.8)), (0.95, rgb(20, 58, 170, 0.12))]) }
        glow(14, strength) { lit($0, edge(path, 34), [(0.1, sky), (0.55, rgb(45, 103, 230, 0.75)), (0.95, rgb(20, 58, 170, 0.25))]) }
        cg.addPath(path)
        cg.setFillColor(fill)
        cg.fillPath()
        cg.saveGState()
        cg.addPath(path)
        cg.clip()
        glow(10, strength) { lit($0, edge(path, 24), [(0.1, blue), (0.55, deepBlue), (0.95, rgb(20, 58, 170, 0.2))]) }
        cg.restoreGState()
        lit(cg, edge(path, width), [(0.2, ice), (0.42, sky), (0.68, blue), (0.95, rgb(24, 62, 170))])
    }
    func flat(_ path: CGPath, _ color: CGColor = ice) {
        cg.addPath(path)
        cg.setFillColor(color)
        cg.fillPath()
    }
    /// A shape that gives off light itself.
    func neon(_ path: CGPath, _ color: CGColor = hot, strength: CGFloat = 1) {
        glow(30, strength) { $0.addPath(path.union(edge(path, 30))); $0.setFillColor(blue); $0.fillPath() }
        glow(9, strength) { $0.addPath(path); $0.setFillColor(sky); $0.fillPath() }
        flat(path, color)
    }
    /// A light tube that fades with distance from the light.
    func tube(_ path: CGPath) {
        glow(32) { lit($0, path.union(edge(path, 30)), [(0.1, blue), (0.95, rgb(20, 58, 170, 0.4))]) }
        glow(10) { lit($0, path, [(0.1, sky), (0.95, deepBlue)]) }
        lit(cg, path, [(0.1, hot), (0.35, rgb(170, 210, 252)), (0.6, sky), (0.95, blue)])
    }
}

func icon(light: CGPoint, _ body: (Painter) -> Void) -> CGImage {
    let cg = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let tile = box(100, 100, 824, 824, 185)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0, 0, 0, 0.3))
    cg.addPath(tile)
    cg.setFillColor(night)
    cg.fillPath()
    cg.restoreGState()
    cg.addPath(tile)
    cg.clip()
    Painter.radial(cg, [(0, navy), (0.4, rgb(10, 27, 88)), (0.9, night)], light, 800)
    body(Painter(cg: cg, light: light))
    return cg.makeImage()!
}

// MARK: The icons (the ids match AppIcon.all in HexotermKit)

let middle = p(512, 512), upperRight = p(760, 740)
let defaultIcon = "orbit"
var icons: [String: CGImage] = [:]
func add(_ id: String, light: CGPoint = upperRight, _ body: (Painter) -> Void) {
    icons[id] = icon(light: light, body)
}

add("hex-prompt") { a in
    a.panel(hexagon(middle, 318, 48), width: 13)
    a.flat(prompt(p(512, 512), 1.12))
}

add("orbit", light: p(722, 722)) { a in
    a.tube(a.edge(dot(middle, 297), 9).subtracting(dot(p(722, 722), 122)))
    a.panel(dot(middle, 188), width: 12)
    a.flat(prompt(p(512, 516), 0.82))
    func at(_ degrees: CGFloat) -> CGPoint { p(512 + 297 * cos(degrees * .pi / 180), 512 + 297 * sin(degrees * .pi / 180)) }
    a.neon(dot(at(160), 34), rgb(170, 210, 252), strength: 0.8)
    a.neon(dot(at(275), 42), sky, strength: 0.7)
    a.neon(spark(at(45), 112))
}

add("prompt-spark", light: p(655, 512)) { a in
    a.tube(line([p(238, 684), p(398, 512), p(238, 340)], 84))
    a.neon(spark(p(664, 512), 168))
}

add("cube") { a in
    let c = corners(middle, 318), body = hexagon(middle, 318, 30)
    a.panel(body, width: 13)
    a.cg.saveGState()
    a.cg.addPath(body)
    a.cg.clip()
    for (face, color) in [([c[0], c[1], middle, c[5]], rgb(38, 92, 214)), ([middle, c[1], c[2], c[3]], rgb(12, 34, 108))] {
        let path = CGMutablePath()
        path.addLines(between: face)
        path.closeSubpath()
        a.flat(path, color)
    }
    a.cg.restoreGState()
    let seams = line([c[5], middle], 11).union(line([c[1], middle], 11)).union(line([c[3], middle], 11)).intersection(body)
    a.tube(seams)
    a.lit(a.cg, a.edge(body, 13), [(0.2, ice), (0.42, sky), (0.68, blue), (0.95, rgb(24, 62, 170))])
    // Each face maps from a 400-point square.
    func face(_ origin: CGPoint, _ x: CGPoint, _ y: CGPoint, _ path: CGPath) -> CGPath {
        var map = CGAffineTransform(a: (x.x - origin.x) / 400, b: (x.y - origin.y) / 400, c: (y.x - origin.x) / 400, d: (y.y - origin.y) / 400, tx: origin.x, ty: origin.y)
        return path.copy(using: &map)!
    }
    a.flat(face(c[4], c[3], c[5], prompt(p(200, 200), 0.95)))
    var diagonal = CGAffineTransform(translationX: 200, y: 200).rotated(by: .pi / 4)
    a.neon(face(c[5], middle, c[0], spark(.zero, 190).copy(using: &diagonal)!), strength: 0.7)
    a.flat(face(c[3], c[2], middle, line([p(90, 280), p(310, 280)], 34).union(line([p(90, 200), p(230, 200)], 34)).union(line([p(90, 120), p(280, 120)], 34))), sky)
}

add("parallel") { a in
    a.panel(box(382, 424, 440, 380, 76), width: 9, strength: 0.7)
    a.panel(box(292, 334, 440, 380, 76), width: 10, strength: 0.7)
    a.panel(box(202, 220, 470, 404, 80), width: 12)
    a.flat(prompt(p(428, 414), 0.95))
}

add("agent-face", light: p(640, 800)) { a in
    a.panel(box(168, 380, 90, 170, 40), width: 10)
    a.panel(box(766, 380, 90, 170, 40), width: 10)
    a.tube(line([p(512, 660), p(512, 750)], 24))
    a.panel(box(214, 246, 596, 430, 130), width: 13)
    a.neon(dot(p(512, 782), 44))
    a.flat(line([p(338, 562), p(424, 490), p(338, 418)], 50))
    a.flat(box(632, 412, 62, 156, 20))
    a.flat(line([p(462, 336), p(562, 336)], 40))
}

add("command-spark") { a in
    let s: CGFloat = 118, r: CGFloat = 86
    // Each loop is a circle missing the quarter that faces the middle, joined to the square by two short straights.
    let loops = CGMutablePath()
    loops.addRect(CGRect(x: 512 - s, y: 512 - s, width: s * 2, height: s * 2))
    for (x, y) in [(1, 1), (-1, 1), (-1, -1), (1, -1)] as [(CGFloat, CGFloat)] {
        var turn = CGAffineTransform(translationX: 512, y: 512).scaledBy(x: x, y: y)
        let loop = CGMutablePath()
        loop.move(to: p(s, s))
        loop.addLine(to: p(s, s + r))
        loop.addArc(center: p(s + r, s + r), radius: r, startAngle: .pi, endAngle: -.pi / 2, clockwise: true)
        loop.closeSubpath()
        loops.addPath(loop.copy(using: &turn)!)
    }
    a.tube(loops.copy(strokingWithWidth: 50, lineCap: .round, lineJoin: .round, miterLimit: 1).normalized())
    a.neon(spark(middle, 80), strength: 0.8)
}

add("hive", light: p(622, 702)) { a in
    for angle in [120, 180, 240, 300, 0] as [CGFloat] {
        a.panel(hexagon(p(512 + 220 * cos(angle * .pi / 180), 512 + 220 * sin(angle * .pi / 180)), 112, 20), width: 9, strength: 0.55)
    }
    a.panel(hexagon(middle, 112, 20), width: 10, strength: 0.8)
    a.flat(prompt(p(512, 514), 0.44))
    let agent = p(622, 512 + 220 * sin(.pi / 3))
    a.neon(hexagon(agent, 112, 20), sky)
    a.flat(spark(agent, 74), hot)
}

add("agent-chat") { a in
    let tail = CGMutablePath()
    tail.addLines(between: [p(290, 400), p(280, 214), p(470, 340)])
    tail.closeSubpath()
    let softTail = tail.union(a.edge(tail, 30))
    a.panel(box(196, 316, 632, 456, 170).union(softTail), width: 13)
    a.flat(line([p(330, 632), p(424, 544), p(330, 456)], 56))
    a.neon(dot(p(530, 544), 32), sky, strength: 0.5)
    a.neon(dot(p(622, 544), 32), rgb(160, 205, 251), strength: 0.6)
    a.neon(dot(p(714, 544), 32), hot, strength: 0.7)
}

add("neural-prompt", light: p(560, 560)) { a in
    let nodes = [p(270, 752), p(415, 632), p(560, 512), p(415, 392), p(270, 272)]
    let inner = p(270, 512)
    a.tube(line([nodes[1], inner, nodes[3]], 10).union(line([nodes[0], inner, nodes[4]], 10)).union(line([inner, nodes[2]], 10)))
    a.tube(line(nodes, 28))
    a.tube(line([p(600, 272), p(764, 272)], 28))
    for (node, radius) in [(nodes[0], 46), (nodes[1], 34), (nodes[3], 34), (nodes[4], 46), (inner, 28), (p(600, 272), 34), (p(764, 272), 46)] as [(CGPoint, CGFloat)] {
        a.neon(dot(node, radius), ice, strength: 0.6)
    }
    a.neon(spark(nodes[2], 128))
}

/// The same drawing in another color; the angle turns blue around the color wheel.
func tint(_ id: String, _ source: String, degrees: Double, saturation: Double = 1, brightness: Double = 0) {
    let image = CIImage(cgImage: icons[source]!)
        .applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: degrees * .pi / 180])
        .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: saturation, kCIInputBrightnessKey: brightness])
    icons[id] = ciContext.createCGImage(image, from: canvas, format: .RGBA8, colorSpace: sRGB)!
}
tint("ember-prompt", "hex-prompt", degrees: 165)
tint("evergreen-hive", "hive", degrees: -80)
tint("violet-spark", "prompt-spark", degrees: 45)
tint("rose-face", "agent-face", degrees: 105)
tint("teal-orbit", "orbit", degrees: -40)

// MARK: Output

func png(_ image: CGImage, pixels: Int) -> Data {
    let cg = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    cg.interpolationQuality = .high
    cg.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    return NSBitmapImageRep(cgImage: cg.makeImage()!).representation(using: .png, properties: [:])!
}

let fileManager = FileManager.default
try fileManager.createDirectory(atPath: "Assets/Icons", withIntermediateDirectories: true)
for (id, image) in icons { try png(image, pixels: 512).write(to: URL(fileURLWithPath: "Assets/Icons/\(id).png")) }

let iconset = NSTemporaryDirectory() + "Hexoterm.iconset"
try? fileManager.removeItem(atPath: iconset)
try fileManager.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
    try png(icons[defaultIcon]!, pixels: points * scale).write(to: URL(fileURLWithPath: iconset + "/" + name))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset, "-o", "Assets/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()

if let path = CommandLine.arguments.dropFirst().first {
    try png(icons[defaultIcon]!, pixels: 512).write(to: URL(fileURLWithPath: path))
}
print("wrote Assets/AppIcon.icns and \(icons.count) icons in Assets/Icons")
