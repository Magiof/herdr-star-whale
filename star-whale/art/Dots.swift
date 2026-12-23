// 도트 종이: 곡선으로 모양을 잡고, 번짐 없이 단색 면으로만 칠한다.
import CoreGraphics
import Foundation
import ImageIO

typealias P = CGPoint
func p(_ x: Double, _ y: Double) -> P { P(x: x, y: y) }
func hex(_ c: UInt32) -> CGColor { CGColor(srgbRed: Double(c >> 16 & 255) / 255, green: Double(c >> 8 & 255) / 255, blue: Double(c & 255) / 255, alpha: 1) }

/// 점들을 부드럽게 잇는 닫힌 곡선(또는 열린 곡선)
func curve(_ pts: [P], closed: Bool = true, tension: Double = 0.5) -> CGPath {
  let m = CGMutablePath(), n = pts.count; func at(_ i: Int) -> P { closed ? pts[(i + n) % n] : pts[max(0, min(n - 1, i))] }
  m.move(to: pts[0]); for i in 0..<(closed ? n : n - 1) { let a = at(i - 1), b = at(i), c = at(i + 1), d = at(i + 2), k = tension / 3 * 2 
    m.addCurve(to: c, control1: p(b.x + (c.x - a.x) * k / 2, b.y + (c.y - a.y) * k / 2), control2: p(c.x - (d.x - b.x) * k / 2, c.y - (d.y - b.y) * k / 2)) }
  if closed { m.closeSubpath() }; return m
}
func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ turn: Double = 0) -> CGPath { var t = CGAffineTransform(translationX: x, y: y).rotated(by: turn); return CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: &t) }

final class Sheet {
  let w: Int, h: Int; private(set) var px: [UInt32]        // 0이면 빈 점, 아니면 0xFFRRGGBB
  init(_ w: Int, _ h: Int) { (self.w, self.h) = (w, h); px = [UInt32](repeating: 0, count: w * h) }
  /// 곡선 안쪽 점들. 점 한 칸을 5×5로 재서 절반 넘게 덮이면 찍는다.
  func mask(_ path: CGPath) -> [Bool] {
    var out = [Bool](repeating: false, count: w * h); let b = path.boundingBox, k = 5; guard !b.isNull else { return out }
    let x0 = max(0, Int(b.minX.rounded(.down))), y0 = max(0, Int(b.minY.rounded(.down))), x1 = min(w, Int(b.maxX.rounded(.up)) + 1), y1 = min(h, Int(b.maxY.rounded(.up)) + 1); guard x1 > x0, y1 > y0 else { return out }
    let u = x1 - x0, v = y1 - y0, W = u * k, H = v * k; var g = [UInt8](repeating: 0, count: W * H)
    let c = CGContext(data: &g, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    c.setShouldAntialias(false); c.translateBy(x: 0, y: Double(H)); c.scaleBy(x: Double(k), y: -Double(k)); c.translateBy(x: -Double(x0), y: -Double(y0)); c.setFillColor(gray: 1, alpha: 1); c.addPath(path); c.fillPath()
    g.withUnsafeBufferPointer { g in for y in 0..<v { for x in 0..<u { var n = 0; for j in 0..<k { for i in 0..<k where g[(y * k + j) * W + x * k + i] > 127 { n += 1 } }; out[(y + y0) * w + x + x0] = n * 2 > k * k } } }; return out
  }
  func fill(_ m: [Bool], _ c: UInt32) { for i in 0..<(w * h) where m[i] { px[i] = 0xff000000 | c } }
  func fill(_ path: CGPath, _ c: UInt32, in clip: [Bool]? = nil) { let m = mask(path); for i in 0..<(w * h) where m[i] && (clip?[i] ?? true) { px[i] = 0xff000000 | c } }
  func dot(_ x: Int, _ y: Int, _ c: UInt32, in clip: [Bool]? = nil) { if x >= 0, y >= 0, x < w, y < h, clip?[y * w + x] ?? true { px[y * w + x] = 0xff000000 | c } }
  /// 한 점 굵기의 매끈한 선. 모서리에 겹치는 점은 뺀다.
  func line(_ path: [P], _ c: UInt32, in clip: [Bool]? = nil) {
    let q = curve(path, closed: false); var all: [(Int, Int)] = []; var last = path[0]
    q.applyWithBlock { e in let e = e.pointee; if e.type == .addCurveToPoint { let a = last, b = e.points[0], c = e.points[1], d = e.points[2]; for i in 0...200 { let t = Double(i) / 200, u = 1 - t; let x = u*u*u*a.x + 3*u*u*t*b.x + 3*u*t*t*c.x + t*t*t*d.x, y = u*u*u*a.y + 3*u*u*t*b.y + 3*u*t*t*c.y + t*t*t*d.y; let s = (Int(x.rounded(.down)), Int(y.rounded(.down))); if all.last.map({ $0 != s }) ?? true { all.append(s) } }; last = d } }
    var i = 1; while i < all.count - 1 { let a = all[i - 1], b = all[i], c = all[i + 1]; if (a.0 == b.0 || a.1 == b.1) && (c.0 == b.0 || c.1 == b.1) && a.0 != c.0 && a.1 != c.1 { all.remove(at: i) } else { i += 1 } }
    for s in all { dot(s.0, s.1, c, in: clip) }
  }
  /// 모양 바깥을 한 점 두르는 테두리
  func outline(_ m: [Bool], _ c: (Int, Int) -> UInt32?) { for y in 0..<h { for x in 0..<w where !m[y * w + x] { for (i, j) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where x + i >= 0 && y + j >= 0 && x + i < w && y + j < h && m[(y + j) * w + x + i] { if let c = c(x, y) { dot(x, y, c) }; break } } } }
  func stamp(_ rows: [String], _ x: Int, _ y: Int, _ paint: [Character: UInt32], in clip: [Bool]? = nil) { for (j, r) in rows.enumerated() { for (i, ch) in r.enumerated() { if let c = paint[ch] { dot(x + i, y + j, c, in: clip) } } } }
  func lay(_ s: Sheet, _ ox: Int, _ oy: Int) { for y in 0..<s.h { for x in 0..<s.w where s.px[y * s.w + x] != 0 { let X = x + ox, Y = y + oy; if X >= 0, Y >= 0, X < w, Y < h { px[Y * w + X] = s.px[y * s.w + x] } } } }
  func save(_ path: String, _ S: Int) {
    var out = [UInt8](repeating: 255, count: w * S * h * S * 4); for y in 0..<(h * S) { for x in 0..<(w * S) { let c = px[y / S * w + x / S], i = (y * w * S + x) * 4; out[i] = UInt8(c >> 16 & 255); out[i + 1] = UInt8(c >> 8 & 255); out[i + 2] = UInt8(c & 255) } }
    let c = CGContext(data: &out, width: w * S, height: h * S, bitsPerComponent: 8, bytesPerRow: w * S * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)!; CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d)
  }
}
func and(_ a: [Bool], _ b: [Bool]) -> [Bool] { zip(a, b).map { $0 && $1 } }
func not(_ a: [Bool]) -> [Bool] { a.map { !$0 } }
func or(_ a: [Bool], _ b: [Bool]) -> [Bool] { zip(a, b).map { $0 || $1 } }
