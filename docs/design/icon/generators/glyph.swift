// Builds the A and 文 letter outlines used by build_icons.py (no fonts: drawn as round-capped strokes, then outlined).
// Run: swiftc -O -o /tmp/glyph glyph.swift && /tmp/glyph A 0 0 100
import CoreGraphics
import Foundation
// usage: glyph <A|wen> cx cy height [rotateDeg]  -> SVG path d (filled outline)
// Glyph box: unit height, centered at origin. Strokes use round caps/joins.
struct Stroke { var pts: [(String,[CGFloat])] }
func glyph(_ n: String) -> (strokes: [[(String,[CGFloat])]], w: CGFloat) {
    switch n {
    case "A":
        return ([[("M",[-0.385,0.405]),("L",[0,-0.405]),("L",[0.385,0.405])],
                 [("M",[-0.215,0.165]),("L",[0.215,0.165])]], 0.19)
    default: // 文
        return ([[("M",[0,-0.47]),("L",[0.02,-0.36])],
                 [("M",[-0.43,-0.235]),("L",[0.43,-0.235])],
                 [("M",[0.25,-0.12]),("Q",[0.08,0.30,-0.42,0.45])],
                 [("M",[-0.24,-0.12]),("Q",[-0.02,0.31,0.44,0.45])]], 0.11)
    }
}
let a = CommandLine.arguments
let g = glyph(a[1]); let cx = CGFloat(Double(a[2])!), cy = CGFloat(Double(a[3])!), h = CGFloat(Double(a[4])!)
var result = CGPath(rect: .zero, transform: nil)
var first = true
for s in g.strokes {
    let p = CGMutablePath()
    for (c, v) in s {
        switch c {
        case "M": p.move(to: CGPoint(x: v[0], y: v[1]))
        case "L": p.addLine(to: CGPoint(x: v[0], y: v[1]))
        default: p.addQuadCurve(to: CGPoint(x: v[2], y: v[3]), control: CGPoint(x: v[0], y: v[1]))
        }
    }
    let o = p.copy(strokingWithWidth: g.w, lineCap: .round, lineJoin: .round, miterLimit: 4)
    result = first ? o : result.union(o); first = false
}
var t = CGAffineTransform(translationX: cx, y: cy).scaledBy(x: h, y: h)
let fin = result.copy(using: &t)!
var d = ""
func f(_ x: CGFloat) -> String { String(format: "%.1f", Double(x)) }
fin.applyWithBlock { e in
    let p = e.pointee.points
    switch e.pointee.type {
    case .moveToPoint: d += "M\(f(p[0].x)) \(f(p[0].y))"
    case .addLineToPoint: d += "L\(f(p[0].x)) \(f(p[0].y))"
    case .addQuadCurveToPoint: d += "Q\(f(p[0].x)) \(f(p[0].y)) \(f(p[1].x)) \(f(p[1].y))"
    case .addCurveToPoint: d += "C\(f(p[0].x)) \(f(p[0].y)) \(f(p[1].x)) \(f(p[1].y)) \(f(p[2].x)) \(f(p[2].y))"
    case .closeSubpath: d += "Z"
    @unknown default: break
    }
}
print(d)
