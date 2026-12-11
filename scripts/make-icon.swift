// make-icon.swift: draws the dev-sticky app icon with CoreGraphics, in the style of PDF Markup's and DevTex's.
//
//   swift scripts/make-icon.swift Sources/StickyApp/Assets.xcassets
//
// Design: warm near-black tile with a faint grid, circuit traces, and a glowing yellow sticky note with a
// curled corner and a bright tick, in front of a second, tilted note. iOS gets a full-bleed opaque square
// (the system masks it); macOS gets the rounded tile inside the 1024 grid, with a shadow.
import AppKit

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: swift make-icon.swift <Assets.xcassets>\n".utf8))
    exit(1)
}
let catalog = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

let yellow: UInt32 = 0xFFD83A
let yellowDeep: UInt32 = 0xD9A514
let top: UInt32 = 0x4A3A0C
let bottom: UInt32 = 0x0D0A03

/// `scale` is pixels per design unit: CoreGraphics shadows ignore the transform, so they scale by hand.
func draw(_ ctx: CGContext, mac: Bool, scale: CGFloat) {
    func glow(_ blur: CGFloat, _ c: CGColor) { ctx.setShadow(offset: .zero, blur: blur * scale, color: c) }
    // top-left origin, 1024 × 1024 design space
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let tile = mac ? CGRect(x: 100, y: 100, width: 824, height: 824) : CGRect(x: 0, y: 0, width: 1024, height: 1024)
    let tilePath = mac ? CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil) : CGPath(rect: tile, transform: nil)
    if mac {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 28 * scale, color: color(0x000000, 0.45))
        ctx.addPath(tilePath)
        ctx.setFillColor(color(bottom))
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.addPath(tilePath)
    ctx.clip()
    let bg = CGGradient(colorsSpace: space, colors: [color(top), color(bottom)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: pt(0, tile.minY), end: pt(0, tile.maxY), options: [])
    let halo = CGGradient(colorsSpace: space, colors: [color(yellow, 0.32), color(yellow, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(halo, startCenter: pt(512, 500), startRadius: 0, endCenter: pt(512, 500), endRadius: 450, options: [])

    ctx.setStrokeColor(color(yellow, 0.07))
    ctx.setLineWidth(2)
    for g in stride(from: tile.minX, through: tile.maxX, by: 64) {
        ctx.move(to: pt(g, tile.minY)); ctx.addLine(to: pt(g, tile.maxY))
        ctx.move(to: pt(tile.minX, g)); ctx.addLine(to: pt(tile.maxX, g))
    }
    ctx.strokePath()

    // circuit traces, ending in nodes
    let traces: [[CGPoint]] = [
        [pt(290, 420), pt(235, 420), pt(195, 380)],
        [pt(290, 540), pt(185, 540)],
        [pt(290, 660), pt(235, 660), pt(195, 700)],
        [pt(734, 590), pt(829, 590)],
        [pt(450, 764), pt(450, 840)],
    ]
    for t in traces {
        ctx.addLines(between: t)
        ctx.setStrokeColor(color(yellowDeep, 0.9))
        ctx.setLineWidth(11)
        ctx.strokePath()
        let node = CGRect(x: t.last!.x - 18, y: t.last!.y - 18, width: 36, height: 36)
        ctx.setFillColor(color(bottom))
        ctx.fillEllipse(in: node)
        ctx.setStrokeColor(color(yellow))
        ctx.setLineWidth(9)
        ctx.strokeEllipse(in: node)
    }

    // the note behind, tilted
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 542)
    ctx.rotate(by: .pi / 15)
    let back = CGPath(roundedRect: CGRect(x: -222, y: -254, width: 444, height: 444), cornerWidth: 34, cornerHeight: 34, transform: nil)
    ctx.addPath(back)
    ctx.setFillColor(color(0x2B2107, 0.95))
    ctx.fillPath()
    ctx.addPath(back)
    ctx.setStrokeColor(color(yellowDeep, 0.8))
    ctx.setLineWidth(11)
    ctx.strokePath()
    ctx.restoreGState()

    // the front note: a square with its bottom-right corner curled up
    let n = CGRect(x: 290, y: 320, width: 444, height: 444)
    let curl: CGFloat = 120
    let r: CGFloat = 34
    let p = CGMutablePath()
    p.move(to: pt(n.maxX, n.maxY - curl))
    p.addLine(to: pt(n.maxX - curl, n.maxY))
    p.addArc(tangent1End: pt(n.minX, n.maxY), tangent2End: pt(n.minX, n.minY), radius: r)
    p.addArc(tangent1End: pt(n.minX, n.minY), tangent2End: pt(n.maxX, n.minY), radius: r)
    p.addArc(tangent1End: pt(n.maxX, n.minY), tangent2End: pt(n.maxX, n.maxY), radius: r)
    p.closeSubpath()
    ctx.addPath(p)
    ctx.setFillColor(color(0x1D1604))
    ctx.fillPath()
    // faint yellow wash, stronger at the top like a sticky's adhesive strip
    ctx.saveGState()
    ctx.addPath(p)
    ctx.clip()
    let wash = CGGradient(colorsSpace: space, colors: [color(yellow, 0.34), color(yellow, 0.08)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(wash, start: pt(0, n.minY), end: pt(0, n.maxY), options: [])
    ctx.restoreGState()
    ctx.saveGState()
    glow(28, color(yellow, 0.9))
    ctx.addPath(p)
    ctx.setStrokeColor(color(yellow))
    ctx.setLineWidth(13)
    ctx.strokePath()
    ctx.restoreGState()
    // the curl
    let c = CGMutablePath()
    c.move(to: pt(n.maxX, n.maxY - curl))
    c.addQuadCurve(to: pt(n.maxX - curl, n.maxY - curl + 8), control: pt(n.maxX - 60, n.maxY - curl + 18))
    c.addQuadCurve(to: pt(n.maxX - curl, n.maxY), control: pt(n.maxX - curl + 14, n.maxY - 60))
    c.closeSubpath()
    ctx.addPath(c)
    ctx.setFillColor(color(yellow))
    ctx.fillPath()
    ctx.addPath(c)
    ctx.setStrokeColor(color(yellow))
    ctx.setLineWidth(11)
    ctx.strokePath()

    // text lines
    for (y, x2, a) in [(392, 540, 0.95), (700, 530, 0.4)] as [(CGFloat, CGFloat, CGFloat)] {
        ctx.addLines(between: [pt(356, y), pt(x2, y)])
        ctx.setStrokeColor(color(yellow, a))
        ctx.setLineWidth(22)
        ctx.strokePath()
    }

    // the tick
    ctx.saveGState()
    glow(46, color(yellow, 1))
    ctx.addLines(between: [pt(400, 548), pt(482, 630), pt(640, 450)])
    ctx.setStrokeColor(color(0xFFFCEB))
    ctx.setLineWidth(46)
    ctx.strokePath()
    ctx.restoreGState()
}

func render(_ size: Int, mac: Bool) -> Data {
    let alpha: CGImageAlphaInfo = mac ? .premultipliedLast : .noneSkipLast
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue)!
    let scale = CGFloat(size) / 1024
    ctx.scaleBy(x: scale, y: scale)
    draw(ctx, mac: mac, scale: scale)
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let iconSet = catalog.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
let info = ["author": "xcode", "version": 1] as [String: Any]
func writeJSON(_ object: [String: Any], to url: URL) throws {
    try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url)
}
try writeJSON(["info": info], to: catalog.appendingPathComponent("Contents.json"))
var images: [[String: String]] = [["filename": "ios-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]
try render(1024, mac: false).write(to: iconSet.appendingPathComponent("ios-1024.png"))
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "mac-\(points)@\(scale)x.png"
        try render(points * scale, mac: true).write(to: iconSet.appendingPathComponent(name))
        images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)"])
    }
}
try writeJSON(["images": images, "info": info], to: iconSet.appendingPathComponent("Contents.json"))
