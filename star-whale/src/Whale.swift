// 고래 그림책: 미리 찍어 둔 도트 장면에 눈·금빛 별·잠꼬대·별 분수를 얹어 한 장을 만든다.
import Foundation

enum Look: Hashable { case awake, blink, asleep, waiting }
struct Drop { var vx, vy, born, life: Double; var big: Bool, color: UInt8 }
struct Picture { var png: [UInt8]; var x, y: Int }              // x, y는 고래 그림 안의 자리(점)

/// 크기별 그림책 가운데 칸에 맞는 것을 고른다.
struct Shelf {
  let file: Data, books: [(at: Int, count: Int)]
  init(_ path: String) throws {
    file = try Data(contentsOf: URL(fileURLWithPath: path), options: .alwaysMapped); let d = file; func int(_ i: Int) -> Int { d.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: i * 4, as: Int32.self)) } }
    guard d.count > 64, int(0) == 0x4c414857 else { throw CocoaError(.fileReadCorruptFile) }; books = (0..<int(1)).map { (int(2 + $0 * 2), int(3 + $0 * 2)) }
  }
  /// 칸을 가장 크게 채우는 크기. 도트 하나는 4픽셀 안팎을 좋아한다.
  func pick(_ W: Int, _ H: Int) -> (whale: Whale, scale: Int) {
    let all = books.map { Whale(file, $0.at) }; var best = (score: -1.0, whale: all[0], scale: 1)
    for w in all { for s in 1...9 { let high = Double(w.tall * s), wide = Double(w.w * s) * 0.815; if high > Double(H) * 1.03 || wide > Double(W) * 0.98 { continue }; let v = high * (1 - 0.03 * abs(Double(s) - 4.2)); if v > best.score { best = (v, w, s) } } }
    return (best.whale, best.scale)
  }
}

final class Whale {
  let frames, w, h, top, sink: Int; var tall: Int { sink - top }          // top…sink: 구름 위로 보이는 높이
  private let marks: Int, mark: [Int16], offs: [UInt32], from: Int, file: Data; private var ink: [UInt32], inks: Int, canvas: [UInt8] = [], room = [UInt8]()

  init(_ d: Data, _ at: Int) {
    let v = d.withUnsafeBytes { p in (0..<8).map { Int(p.loadUnaligned(fromByteOffset: at + $0 * 4, as: Int32.self)) } }; (frames, w, h, inks, marks, top, sink) = (v[0], v[1], v[2], v[3], v[4], v[5], v[6]); let n = v[0] * v[4] * 2, a = at + 32 + 1024, b = a + n * 2, o = v[0] + 1
    ink = d.withUnsafeBytes { p in (0..<256).map { p.loadUnaligned(fromByteOffset: at + 32 + $0 * 4, as: UInt32.self) } }; mark = d.withUnsafeBytes { p in (0..<n).map { p.loadUnaligned(fromByteOffset: a + $0 * 2, as: Int16.self) } }
    offs = d.withUnsafeBytes { p in (0..<o).map { p.loadUnaligned(fromByteOffset: b + $0 * 4, as: UInt32.self) } }; from = b + o * 4; file = d
  }
  var spout: Int { spot(0, 1).y }                               // 숨구멍 높이
  var nodes: Int { marks - 3 }                                  // 별자리 별의 개수
  /// 색 번호. 처음 쓰는 색이면 물감에 더한다.
  func color(_ rgb: UInt32) -> UInt8 {
    let c = 0xff000000 | (rgb & 255) << 16 | rgb & 0xff00 | rgb >> 16; if let i = ink[1..<inks].firstIndex(of: c) { return UInt8(i) }
    guard inks < 256 else { return 1 }; ink[inks] = c; inks += 1; return UInt8(inks - 1)
  }
  private func spot(_ f: Int, _ i: Int) -> (x: Int, y: Int) { (Int(mark[(f * marks + i) * 2]), Int(mark[(f * marks + i) * 2 + 1])) }
  private func dot(_ x: Int, _ y: Int, _ c: UInt8) { if x >= 0, y >= 0, x < w, y < h { canvas[y * w + x] = c } }
  private func stamp(_ rows: [String], _ x: Int, _ y: Int, _ paint: [Character: UInt8]) { for (j, r) in rows.enumerated() { for (i, ch) in r.enumerated() { if let c = paint[ch] { dot(x + i, y + j, c) } } } }

  // 눈: 아주 작은 고래, 작은 고래, 큰 고래용. k 먹, w 흰빛, y·o 금빛 반사, l 눈꺼풀 빛
  private static let eyes: [(open: [String], shut: [String])] = [
    ([".kkkkk..", "kkwwkkk.", "kkwwkkyk", ".kkkkyk.", "..kkkk.."], ["........", "........", "k.....k.", "kk...kk.", ".kkkkk.."]),
    (["..lllllll...", ".kkkkkkkkk..", "kkkwwkkkkkk.", "kkkwwkkkkykk", ".kkkkkkyyok.", "...kkkkkk..."], ["............", "............", "kk.......kk.", ".kk.....kk..", "..kkkkkkk...", "............"]),
    (["...lllllllll...", "..kkkkkkkkkkk..", ".kkkwwwkkkkkkk.", "kkkkwwwkkkkkykk", ".kkkwwkkkkkyykk", "..kkkkkkkyyokk.", "....kkkkkkkk...", "......kkkk....."], ["...............", "...............", "...............", "kk...........kk", ".kk.........kk.", "..kkk.....kkk..", "....kkkkkkk....", "..............."])]
  private static let snore = [["###", ".#.", "###"], ["####", "..#.", ".#..", "####"], ["######", "...##.", "..##..", ".##...", "######"]]

  /// 한 장을 그린다. gold는 오늘 커밋 수, spray는 분수 물방울(별), age는 분수가 시작된 뒤 지난 시간
  private func draw(_ f: Int, _ look: Look, gold: Int, spray: [Drop], age: Double) {
    if canvas.isEmpty { canvas = [UInt8](repeating: 0, count: w * h) }
    var n = uLongf(w * h); file.withUnsafeBytes { p in _ = uncompress(&canvas, &n, p.baseAddress!.assumingMemoryBound(to: UInt8.self) + from + Int(offs[f]), uLong(offs[f + 1] - offs[f])) }
    let turn = Double(f) / Double(frames), dark = color(0x0a0c30)
    for i in 0..<min(gold, nodes) { let p = spot(f, 3 + i), wink = sin(2 * .pi * (turn * 2 + Double(i) * 0.37)) > -0.3, a = color(0xffe07a), b = color(0xf0a04c), n = i % 3 == 1 ? 3 : 2
      for d in 1...(wink ? n : n - 1) { for (x, y) in [(d, 0), (-d, 0), (0, d), (0, -d)] { dot(p.x + x, p.y + y, d == n ? b : a) } }; for (x, y) in [(1, 1), (-1, 1), (1, -1), (-1, -1)] { dot(p.x + x, p.y + y, b) }; dot(p.x, p.y, color(0xffffff)) }
    let e = spot(f, 0), kind = Whale.eyes[h < 150 ? 0 : h < 215 ? 1 : 2], lids = look == .asleep || look == .blink ? kind.shut : kind.open; stamp(lids, e.x - lids[0].count / 2, e.y - lids.count / 2, ["k": dark, "w": color(0xffffff), "y": color(0xffe9a8), "o": color(0xf6b96c), "l": color(0xc673d6)])
    let t = spot(f, 2)
    if look == .asleep { for i in 0..<3 { let k = (turn + Double(i) / 3).truncatingRemainder(dividingBy: 1), c = color(k < 0.08 || k > 0.88 ? 0x4a539f : k > 0.68 ? 0x7f8fdc : 0xc8d6ff); stamp(Whale.snore[min(2, Int(k * 3))], t.x + 6 + Int(26 * k + 3 * sin(k * 9)), t.y - 10 - Int(19 * k), ["#": c]) } }
    if look == .waiting { let r = 6.6 + 0.9 * sin(2 * .pi * turn * 5), cx = t.x + 6, cy = t.y - 14, tones = [color(0xfff6d8), color(0xffcf6b), color(0xff9a3d)]
      for y in -9...9 { for x in -9...9 { let q = pow(pow(Double(abs(x)), 0.62) + pow(Double(abs(y)), 0.62), 1 / 0.62) / r; if q <= 1 { dot(cx + x, cy + y, tones[q < 0.42 ? 0 : q < 0.74 ? 1 : 2]) } } } }
    if !spray.isEmpty { let b = spot(f, 1); for s in spray { let a = age - s.born; guard a >= 0, a <= s.life else { continue }
      let x = b.x + Int((s.vx * a).rounded()), y = b.y + Int((s.vy * a + 34 * a * a).rounded()), left = 1 - a / s.life; dot(x, y, left > 0.45 ? color(0xffffff) : s.color); if left > 0.3 { let n = s.big && left > 0.5 ? 2 : 1; for d in 1...n { for (i, j) in [(d, 0), (-d, 0), (0, d), (0, -d)] { dot(x + i, y + j, s.color) } } } } }
  }

  private struct Key: Hashable { let f: Int, look: Look, gold: Int, scale: Int, cut: [Int] }
  private var made: [Key: Picture] = [:]
  /// 도트 하나를 scale 픽셀로 키운 그림. 한 번 만든 장은 다시 만들지 않는다. cut은 화면에 들어오는 범위(점)
  func picture(_ f: Int, _ look: Look, gold: Int, spray: [Drop] = [], age: Double = 0, scale: Int, cut: (x0: Int, y0: Int, x1: Int, y1: Int)) -> Picture? {
    var x0: Int32 = 0, y0: Int32 = 0, x1: Int32 = 0, y1: Int32 = 0; let key = Key(f: f, look: look, gold: min(gold, nodes), scale: scale, cut: [max(0, cut.x0), max(0, cut.y0), min(w, cut.x1), min(h, cut.y1)])
    if spray.isEmpty, let p = made[key] { return p }
    draw(f, look, gold: gold, spray: spray, age: age); guard dots_box(canvas, Int32(w), Int32(h), &x0, &y0, &x1, &y1) != 0 else { return nil }
    let ax = max(Int(x0), cut.x0), ay = max(Int(y0), cut.y0), bx = min(Int(x1), cut.x1), by = min(Int(y1), cut.y1); guard bx > ax, by > ay else { return nil }
    if room.count < 1 << 20 { room = [UInt8](repeating: 0, count: 1 << 20) }
    let n = canvas.withUnsafeBufferPointer { pack_dots($0.baseAddress! + ay * w + ax, Int32(w), Int32(bx - ax), Int32(by - ay), Int32(scale), ink, Int32(inks), &room, room.count) }; guard n > 0 else { return nil }
    let p = Picture(png: Array(room[0..<n]), x: ax, y: ay); if spray.isEmpty { if made.count > 160 { made = [:] }; made[key] = p }; return p
  }

  /// 그림 확인용: 하늘 위에 한 장을 얹는다.
  func lay(_ f: Int, _ look: Look, gold: Int, spray: [Drop], age: Double, on px: inout [UInt32], _ W: Int, _ H: Int, _ ox: Int, _ oy: Int) { draw(f, look, gold: gold, spray: spray, age: age); for y in 0..<h { for x in 0..<w { let c = canvas[y * w + x], X = x + ox, Y = y + oy; if c > 0, X >= 0, Y >= 0, X < W, Y < H { px[Y * W + X] = ink[Int(c)] } } } }

  /// room: 등 위로 남은 높이(점). 별이 그만큼만 솟는다.
  func fountain(room: Double) -> [Drop] {
    let high = min(62, max(30, (136 * (room + 5)).squareRoot()))
    let tones = [0xffe27a, 0x9ff0ff, 0xffc4f4, 0xb4c8ff].map { color(UInt32($0)) }
    return (0..<84).map { i in let side = i % 2 == 0 ? 1.0 : -1.0; return Drop(vx: side * .random(in: 4...34), vy: -.random(in: (high * 0.5)...high), born: .random(in: 0...1.3), life: .random(in: 1.0...1.8), big: i % 5 == 0, color: tones[i % 4]) }
  }
}

/// 밤하늘과 앞 구름: 한 번만 그려 두고, 별 몇 개만 반짝이고 구름은 옆으로 밀기만 한다.
final class Sky {
  let W: Int, H: Int, stars: [SkyStar], band: Int; private(set) var px: [UInt32]; private let bare: [UInt32]; private let cloud: [UInt8], span: Int; private var ink = [UInt32](repeating: 0, count: 256), inks = 0
  init(_ W: Int, _ H: Int, edge: UInt32) {
    (self.W, self.H) = (W, H); var p = [UInt32](repeating: 0, count: W * H), s = [SkyStar](repeating: SkyStar(), count: 1200); let n = Int(sky_draw(&p, Int32(W), Int32(H), edge, &s, 1200)); var live: [SkyStar] = []
    for t in s[0..<n].reversed() { if live.count < 44, t.x > 4, Int(t.x) < W - 4, t.y > 3, !live.contains(where: { abs($0.x - t.x) < 8 && abs($0.y - t.y) < 8 }) { live.append(t) } else { star_draw(&p, Int32(W), Int32(H), t.x, t.y, t.kind, 0.55 + 0.45 * t.phase, t.color) } }
    bare = p; for t in live { star_draw(&p, Int32(W), Int32(H), t.x, t.y, t.kind, 0.7, t.color) }; px = p; stars = live
    band = max(6, Int(Double(H) * 0.26)); span = W + Int(CLOUD_LOOP); var c = [UInt8](repeating: 0, count: span * band); inks = Int(cloud_strip(&c, Int32(W), Int32(band), Int32(H), &ink)); cloud = c
  }
  /// 별 하나가 놓인 7×7 조각을 그 밝기로 다시 그린다.
  func patch(_ i: Int, _ power: Float, scale: Int) -> (png: [UInt8], x: Int, y: Int) {
    let s = stars[i], x0 = Int(s.x) - 3, y0 = Int(s.y) - 3; var p = [UInt32](repeating: 0, count: 49); for y in 0..<7 { for x in 0..<7 { p[y * 7 + x] = bare[max(0, min(H - 1, y0 + y)) * W + x0 + x] } }
    star_draw(&p, 7, 7, 3, 3, s.kind, power, s.color); var out = [UInt8](repeating: 0, count: 6000); let n = pack_color(p, 7, Int32(7 * scale), Int32(7 * scale), Int32(scale), &out, out.count); return (Array(out[0..<n]), x0, y0)
  }
  func whole(_ w: Int, _ h: Int, scale: Int) -> [UInt8] { var out = [UInt8](repeating: 0, count: w * h * 3 / 2 + 4096); let n = pack_color(px, Int32(W), Int32(w), Int32(h), Int32(scale), &out, out.count); return Array(out[0..<n]) }
  /// 앞 구름을 shift점만큼 왼쪽으로 민 그림
  private func slide(_ shift: Int) -> [UInt8] { var d = [UInt8](repeating: 0, count: W * band); let s = shift % span; for y in 0..<band { for x in 0..<W { d[y * W + x] = cloud[y * span + (x + s) % span] } }; return d }
  func front(_ shift: Int, scale: Int) -> (png: [UInt8], y: Int) { let d = slide(shift); var out = [UInt8](repeating: 0, count: 1 << 18); let n = pack_dots(d, Int32(W), Int32(W), Int32(band), Int32(scale), ink, Int32(inks), &out, out.count); return (Array(out[0..<n]), H - band) }
  func layFront(_ shift: Int, on p: inout [UInt32]) { let d = slide(shift); for i in 0..<(W * band) where d[i] > 0 { p[(H - band) * W + i] = ink[Int(d[i])] } }
}
