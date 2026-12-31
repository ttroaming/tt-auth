import AppKit
// Draws the 1024pt icon and writes every size of an .iconset.
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func c(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat(h >> 16 & 255) / 255, CGFloat(h >> 8 & 255) / 255, CGFloat(h & 255) / 255, a])!
}
func grad(_ cs: [CGColor], _ l: [CGFloat]) -> CGGradient { CGGradient(colorsSpace: rgb, colors: cs as CFArray, locations: l)! }
func bitmap(_ n: Int) -> CGContext {
    let x = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    x.interpolationQuality = .high; return x
}
func squircle(_ r: CGRect) -> CGPath {   // superellipse, close to the system icon shape
    let p = CGMutablePath(), n = 5.0
    for i in 0..<720 {
        let t = Double(i) / 720 * 2 * .pi, x = cos(t), y = sin(t)
        let q = CGPoint(x: r.midX + r.width / 2 * CGFloat(copysign(pow(abs(x), 2 / n), x)), y: r.midY + r.height / 2 * CGFloat(copysign(pow(abs(y), 2 / n), y)))
        i == 0 ? p.move(to: q) : p.addLine(to: q)
    }
    p.closeSubpath(); return p
}
let g = bitmap(1024), body = CGRect(x: 100, y: 100, width: 824, height: 824), shape = squircle(body)
let mid = CGPoint(x: 512, y: 512)
func circle(_ r: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: mid.x - r, y: mid.y - r, width: 2 * r, height: 2 * r), transform: nil) }
func clipped(_ p: CGPath, _ f: () -> Void) { g.saveGState(); g.addPath(p); g.clip(); f(); g.restoreGState() }
func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ h: UInt32, _ a: CGFloat) {
    g.drawRadialGradient(grad([c(h, a), c(h, 0)], [0, 1]), startCenter: .init(x: x, y: y), startRadius: 0, endCenter: .init(x: x, y: y), endRadius: r, options: [])
}
// Rim of light: bright at the top left, fading, faint at the bottom right.
func rim(_ p: CGPath, _ w: CGFloat, _ r: CGRect, _ a: CGFloat) {
    clipped(p.copy(strokingWithWidth: w, lineCap: .round, lineJoin: .round, miterLimit: 1)) {
        g.drawLinearGradient(grad([c(0xFFFFFF, a), c(0xFFFFFF, a * 0.12), c(0xFFFFFF, a * 0.6)], [0, 0.55, 1]), start: .init(x: r.minX, y: r.maxY), end: .init(x: r.maxX, y: r.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}
// Base
g.saveGState(); g.setShadow(offset: .init(width: 0, height: -12), blur: 28, color: c(0x3C4A5A, 0.28)); g.addPath(shape); g.setFillColor(c(0xF2F6FA)); g.fillPath(); g.restoreGState()
clipped(shape) {
    g.drawLinearGradient(grad([c(0xFFFFFF), c(0xF4F8FC), c(0xDCE7F2)], [0, 0.48, 1]), start: .init(x: 260, y: 924), end: .init(x: 760, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    glow(250, 860, 520, 0xFFFFFF, 0.55); glow(850, 230, 430, 0xFBEBD6, 0.8); glow(180, 210, 400, 0xC3DDF5, 0.6)
}
rim(shape, 10, body, 0.9)
// Glass disc
let disc = circle(290), dr = CGRect(x: 222, y: 222, width: 580, height: 580)
g.saveGState(); g.setShadow(offset: .init(width: 0, height: -22), blur: 60, color: c(0x4A6580, 0.32))
g.addPath(disc); g.setFillColor(c(0xF5F9FD)); g.fillPath(); g.restoreGState()
clipped(disc) {
    g.drawLinearGradient(grad([c(0xFFFFFF), c(0xF6FAFE), c(0xE1ECF7)], [0, 0.5, 1]), start: .init(x: 330, y: 802), end: .init(x: 700, y: 222), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    glow(740, 300, 300, 0xFFF1DF, 0.8); glow(400, 760, 300, 0xFFFFFF, 0.7)
}
rim(disc, 8, dr, 1)
// Countdown ring
g.setLineCap(.round); g.setLineWidth(38)
g.setStrokeColor(c(0x5E94C4, 0.16)); g.addPath(circle(214)); g.strokePath()
g.saveGState(); g.setShadow(offset: .init(width: 0, height: -6), blur: 16, color: c(0x3F78AA, 0.25)); g.setStrokeColor(c(0x8FC4EE))
g.addArc(center: mid, radius: 214, startAngle: .pi / 2, endAngle: .pi / 2 - 1.5 * .pi, clockwise: true); g.strokePath(); g.restoreGState()
// Keyhole
let key = CGMutablePath()
key.addEllipse(in: CGRect(x: 512 - 62, y: 530 - 20, width: 124, height: 124))
let stem = CGMutablePath(); stem.move(to: .init(x: 486, y: 560)); stem.addLine(to: .init(x: 538, y: 560)); stem.addLine(to: .init(x: 564, y: 412)); stem.addLine(to: .init(x: 460, y: 412)); stem.closeSubpath()
let hole = key.union(stem.union(stem.copy(strokingWithWidth: 22, lineCap: .round, lineJoin: .round, miterLimit: 1)))
clipped(hole) { g.drawLinearGradient(grad([c(0x86BCE8), c(0x5E9BD0)], [0, 1]), start: .init(x: 512, y: 640), end: .init(x: 512, y: 400), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }

let master = g.makeImage()!, out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func save(_ n: Int, _ name: String) {
    let x = bitmap(n); x.draw(master, in: CGRect(x: 0, y: 0, width: n, height: n))
    try! NSBitmapImageRep(cgImage: x.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out + "/" + name))
}
for s in [16, 32, 128, 256, 512] { save(s, "icon_\(s)x\(s).png"); save(s * 2, "icon_\(s)x\(s)@2x.png") }
