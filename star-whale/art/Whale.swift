// 별자리 고래: 우아한 몸 안에 밤하늘이 들어 있고, 별을 이은 선이 등을 각진 유리 칸으로 나눈다.
import CoreGraphics
import Foundation

let RAMP: [UInt32] = [0x10144a, 0x181d60, 0x232879, 0x353096, 0x4e3bb0, 0x7049c6, 0x9a5bd2, 0xc673d6, 0xe88fd2, 0xffb0cd, 0xffd2d4]
let ICE: [UInt32] = [0x3a55b8, 0x5f8be4, 0x97c8f8, 0xd6f3ff], INK: UInt32 = 0x0a0c30
func rnd(_ i: Int, _ k: Int) -> Double { var x = UInt64(truncatingIfNeeded: i &* 1_000_003 &+ k &* 7919 &+ 77) &* 0x9e3779b97f4a7c15; x = (x ^ x >> 30) &* 0xbf58476d1ce4e5b9; x = (x ^ x >> 27) &* 0x94d049bb133111eb; return Double((x ^ x >> 31) & 0xffffff) / 16777216 }
func along(_ q: [(Double, Double)], _ x: Double) -> Double { var i = 0; while i < q.count - 2, q[i + 1].0 < x { i += 1 }; let f = max(0, min(1, (x - q[i].0) / (q[i + 1].0 - q[i].0))); return q[i].1 + (q[i + 1].1 - q[i].1) * f }

struct Beat {                                                  // 헤엄 박자(0…1)에 맞춘 몸의 휨
  let a: Double, k: Double, ox: Double, oy: Double
  init(_ turn: Double, scale: Double, _ ox: Double, _ oy: Double) { a = turn * 2 * .pi; k = scale; self.ox = ox; self.oy = oy }
  /// 몸 위의 점. 꼬리로 갈수록 크게 출렁인다
  func b(_ x: Double, _ y: Double) -> P { let u = max(0, (205 - x) / 205), v = pow(u, 1.8), w = sin(a - 0.9 * u), t = 0.15 * v * w, dy = y - 80, X = x + dy * t * 0.9 + 2 * v * w - 170, Y = y + 13 * v * w - 2 * sin(a - 0.5) - 95, q = Beat.pitch; return p(ox + (170 + X * cos(q) - Y * sin(q)) * k, oy + (95 + X * sin(q) + Y * cos(q)) * k) }
  static let pitch = -0.10                                     // 달을 향해 살짝 들린 머리
  func hinge(_ x: Double, _ y: Double, _ cx: Double, _ cy: Double, _ q: Double) -> P { let dx = x - cx, dy = y - cy; return b(cx + dx * cos(q) - dy * sin(q), cy + dx * sin(q) + dy * cos(q)) }
  func t(_ x: Double, _ y: Double) -> P { let near = min(1, max(0, (x - 20) / 24)); return hinge(30 + (x - 30) * (1.06 - 0.16 * near), 68 + (y - 68) * (0.74 - 0.06 * near), 30, 68, 0.14 * sin(a - 1.5)) }                                                                       // 꼬리
  func f(_ x: Double, _ y: Double) -> P { let u = hypot(x - 192, y - 122) / 130; return hinge(x, y, 192, 122, 0.34 + 0.12 * sin(a - 1.0) + 0.12 * u * sin(a - 1.9)) }      // 가까운 지느러미
  func g(_ x: Double, _ y: Double) -> P { let u = hypot(x - 238, y - 128) / 90; return hinge(x, y, 238, 128, 0.26 + 0.11 * sin(a - 1.0) + 0.10 * u * sin(a - 1.9)) }       // 먼 지느러미
}

/// 별자리의 별(자리, 크기). 오늘 커밋이 앞에서부터 하나씩 금빛으로 켠다
let NODES: [(Double, Double, Int)] = [(276, 84, 1), (247, 63, 2), (232, 87, 1), (206, 56, 1), (200, 94, 2), (176, 81, 1), (166, 63, 2), (158, 99, 2), (128, 76, 1), (122, 107, 1), (104, 87, 2), (86, 103, 1), (72, 85, 1), (46, 70, 1)]
private let CELLS: [([Int], Int)] = [([0, 1, 2], 1), ([1, 3, 2], 2), ([3, 2, 4], 3), ([3, 4, 5], 1), ([3, 6, 5], 2), ([6, 5, 7], 1), ([5, 4, 7], 2), ([6, 8, 7], 2), ([8, 10, 7], 1), ([10, 7, 9], 2), ([10, 9, 11], 1), ([10, 12, 11], 2)]
private let TIES = [(0, 1), (0, 2), (1, 2), (1, 3), (3, 2), (2, 4), (3, 4), (3, 5), (3, 6), (5, 4), (5, 6), (5, 7), (4, 7), (6, 7), (6, 8), (8, 7), (8, 10), (7, 10), (7, 9), (9, 10), (9, 11), (10, 11), (10, 12), (11, 12), (12, 13)]
private let BELLY = [(50.0, 106.0), (80, 113), (100, 117.5), (132, 120.5), (180, 122), (226, 119), (262, 111), (286, 100.5), (311, 90.5), (330, 82)], KEEL = [(33.0, 84.0), (59, 98), (98, 115), (144, 132), (189, 144), (231, 141), (270, 128), (300, 110), (311, 90.5)]

func grand(_ turn: Double, w: Int, h: Int, scale: Double, _ ox: Double, _ oy: Double) -> (Sheet, [(Int, Int)]) {
  let s = Sheet(w, h), m = Beat(turn, scale: scale, ox, oy), a = m.a; func b(_ x: Double, _ y: Double) -> P { m.b(x, y) }; func t(_ x: Double, _ y: Double) -> P { m.t(x, y) }; func f(_ x: Double, _ y: Double) -> P { m.f(x, y) }; func g(_ x: Double, _ y: Double) -> P { m.g(x, y) }
  func poly(_ q: [P]) -> CGPath { let c = CGMutablePath(); c.addLines(between: q); c.closeSubpath(); return c }
  func ray(_ u: P, _ v: P, _ c: UInt32, in clip: [Bool]? = nil) { let n = Int(max(abs(u.x - v.x), abs(u.y - v.y)).rounded()) + 1; for i in 0...n { let r = Double(i) / Double(n); s.dot(Int((u.x + (v.x - u.x) * r).rounded(.down)), Int((u.y + (v.y - u.y) * r).rounded(.down)), c, in: clip) } }
  func plus(_ c: P, _ n: Int, _ core: UInt32, _ arm: UInt32, _ tip: UInt32) { let x = Int(c.x.rounded(.down)), y = Int(c.y.rounded(.down)); if n > 0 { for d in 1...n { for (u, v) in [(d, 0), (-d, 0), (0, d), (0, -d)] { s.dot(x + u, y + v, d == n && n > 1 ? tip : arm) } } }; s.dot(x, y, core) }
  // ── 꼬리에서 흩어지는 별가루
  for i in 0..<34 { let z = Double(i), u = (turn + rnd(i, 1)).truncatingRemainder(dividingBy: 1), top = rnd(i, 2) < 0.5, from = top ? t(18 + 66 * rnd(i, 3), 36 - 32 * rnd(i, 3)) : t(-48 + 52 * rnd(i, 3), 26 + 22 * rnd(i, 4)); let x = from.x - (18 + 62 * u) * scale, y = from.y + (6 * sin(z + u * 5) + 10 * (rnd(i, 5) - 0.4)) * scale
    let c = P(x: x, y: y); if u > 0.93 { continue }; if i % 6 == 0, u > 0.12, u < 0.6 { plus(c, 1, 0xffffff, 0x9fb4ff, 0) } else { s.dot(Int(c.x), Int(c.y), u < 0.35 ? 0xffffff : u < 0.65 ? 0x9fb4ff : 0x5f67c8) } }
  // ── 먼 지느러미
  let far = s.mask(curve([g(226, 122), g(246, 122), g(252, 134), g(246, 152), g(231, 170), g(210, 186), g(192, 194), g(208, 174), g(217, 156), g(222, 138)], tension: 0.5))
  s.fill(far, RAMP[1]); s.fill(poly([g(224, 120), g(236, 124), g(224, 164), g(188, 198), g(204, 160)]), RAMP[0], in: far); s.fill(poly([g(238, 150), g(256, 140), g(232, 176), g(218, 178)]), RAMP[2], in: far); s.fill(poly([g(214, 178), g(228, 172), g(186, 202)]), RAMP[4], in: far)
  // ── 꼬리: 날카로운 초승달 두 잎
  let tail = s.mask(curve([t(24, 74), t(8, 69), t(-13, 62), t(-36, 50), t(-62, 28), t(-36, 26), t(-10, 29), t(12, 38), t(25, 52), t(31, 36), t(45, 20), t(66, 8), t(98, -3), t(91, 17), t(77, 36), t(60, 50), t(46, 60), t(40, 72)], tension: 0.5))
  s.fill(tail, RAMP[1])
  for (q, c) in [([t(26, 74), t(25, 52), t(8, 35), t(-14, 27), t(-40, 25), t(-70, 20), t(-34, 40), t(2, 58)], 3), ([t(33, 74), t(25, 52), t(31, 34), t(45, 18), t(66, 6), t(104, -8), t(74, 22), t(50, 46)], 3), ([t(16, 46), t(-8, 29), t(-38, 24), t(-22, 38)], 4), ([t(35, 44), t(45, 18), t(68, 5), t(55, 30)], 4), ([t(-14, 34), t(-40, 24), t(-72, 20), t(-34, 42)], 5), ([t(53, 26), t(70, 4), t(106, -9), t(74, 24)], 5), ([t(-30, 25), t(-74, 20), t(-50, 48), t(-28, 48)], 7), ([t(72, 4), t(110, -12), t(100, 26), t(74, 32)], 7), ([t(-44, 24), t(-74, 20), t(-54, 42)], 9), ([t(85, 0), t(110, -12), t(98, 14)], 9), ([t(-6, 62), t(-20, 47), t(-52, 40), t(-36, 56)], 2), ([t(62, 50), t(62, 36), t(92, 16), t(80, 40)], 2)] as [([P], Int)] { s.fill(poly(q), RAMP[c], in: tail) }
  s.fill(poly([t(48, 84), t(4, 80), t(-2, 46), t(16, 34), t(27, 42), t(38, 34), t(54, 44)]), RAMP[2], in: tail); s.fill(poly([t(48, 84), t(14, 82), t(10, 54), t(25, 48), t(44, 50), t(50, 62)]), RAMP[1], in: tail); s.fill(poly([t(48, 84), t(20, 82), t(21, 62), t(38, 58), t(48, 68)]), RAMP[0], in: tail)      // 뿌리로 갈수록 몸의 어둠에 녹아든다
  // ── 등의 수정: 앞면은 밝고 뒷면은 어둡다
  var spikes = [Bool](repeating: false, count: w * h)
  for (x, l, z) in [(66.0, 24.0, 10.0), (84.0, 32.0, 15.5), (107.0, 41.0, 21.5), (134.0, 48.0, 27.0)] { let y = along([(60, 73), (90, 76.5), (110, 72), (126, 66), (150, 56)], x), y1 = along([(60, 73), (90, 76.5), (110, 72), (126, 66), (150, 56)], x + l * 0.45)
    let F = b(x + l * 0.45, y1 + 3), S = b(x - l * 0.12, y - z * 0.70), T = b(x - l * 0.60, y - z), B = b(x - l * 0.44, y + 5), M = b(x + l * 0.02, y + 6), n = s.mask(poly([F, S, T, B])); spikes = or(spikes, n)
    s.fill(n, RAMP[3]); s.fill(poly([F, S, T, M]), RAMP[5], in: n); let J = b(x - l * 0.40, y - z * 0.42); s.fill(poly([S, T, J, b(x - l * 0.05, y - z * 0.36)]), RAMP[7], in: n); s.fill(poly([T, J, b(x - l * 0.62, y - z * 0.20), b(x - l * 0.9, y - z * 0.6)]), RAMP[4], in: n); ray(M, T, RAMP[8], in: n); s.fill(poly([F, b(x + l * 0.2, y1 - 1), b(x - l * 0.34, y - 1), b(x - l * 0.5, y + 8)]), RAMP[2], in: n) }
  // ── 몸: 등은 밤하늘, 배로 갈수록 노을
  let body = s.mask(curve([b(27, 64), b(42, 62), b(60, 72), b(87, 77), b(124, 67), b(165, 53), b(210, 46), b(251, 50.5), b(287, 66), b(311, 89), b(300, 110), b(270, 128), b(231, 141), b(189, 144), b(144, 132), b(98, 115), b(59, 98), b(32, 83)]))
  s.fill(body, RAMP[0])
  for (i, y) in [(1, 72.0), (2, 84.0), (3, 94.0), (4, 102.0), (5, 109.0), (6, 115.0)] { let z = Double(i), v = 1.6 * sin(z * 1.7); s.fill(curve([b(10, y + 16 - z * 2), b(44, y + 7 - z), b(80, y + 9 - z), b(120, y + 6 + v), b(165, y + 3), b(215, y - 3 - v), b(262, y - 13 - z), b(310, y - 31), b(345, 210), b(10, 210)], tension: 0.5), RAMP[i], in: body) }
  // ── 배와 주름: 두 가장자리를 따라 흐르다 꼬리 쪽에서 뾰족하게 모인다
  func low(_ f: Double, _ x: Double) -> P { let u = along(BELLY, x), v = max(u, along(KEEL, x)); return b(x, u + (v - u) * f) }; let steps = [50.0, 80, 100, 120, 144, 170, 200, 230, 256, 278, 294, 311, 330]
  func under(_ q: [P]) -> [Bool] { and(body, s.mask(curve(q + [b(345, 190), b(50, 190)], tension: 0.5))) }; let belly = under(steps.map { b($0, along(BELLY, $0)) })
  s.fill(belly, RAMP[10]); s.fill(and(belly, under(steps.map { low(0.34, $0) })), RAMP[9]); s.fill(and(belly, under(steps.map { low(0.72, $0) })), RAMP[8])
  let folds = scale > 0.95 ? 5 : 4; for i in 1...folds { let f = Double(i) / Double(folds + 1), x0 = 138 + 6 * Double(i % 2), x1 = 279 - 5 * Double(i); s.line((0...7).map { low(f, x0 + (x1 - x0) * Double($0) / 7) }, f < 0.36 ? RAMP[9] : f < 0.7 ? RAMP[8] : RAMP[7], in: belly) }
  // ── 별자리: 별을 이은 선이 만든 칸마다 빛이 한 단계씩 달라진다
  let night = and(body, not(belly)), base = s.px
  for (c, up) in CELLS { let z = s.mask(poly(c.map { b(NODES[$0].0, NODES[$0].1) })), q = up + (sin(a + Double(c[0] + c[1] * 2)) > 0.6 ? 1 : 0); for i in 0..<(w * h) where z[i] && night[i] { if let k = RAMP.firstIndex(of: base[i] & 0xffffff) { s.dot(i % w, i / w, RAMP[min(6, k + q)]) } } }
  // 몸 안의 잔별: 은하수처럼 가운데로 모인다
  for i in 0..<Int(150 * scale) { let x = 36 + 262 * rnd(i, 1), mid = along([(36, 74), (90, 90), (160, 80), (230, 76), (300, 90)], x), y = mid + 30 * (rnd(i, 2) + rnd(i, 3) - 1), c = b(x, y), on = sin(a * Double(1 + i % 2) + 6.28 * rnd(i, 4)) > -0.3, k = rnd(i, 5); if hypot(x - 250, y - 101) < 11 { continue }; s.dot(Int(c.x), Int(c.y), k > 0.86 ? (on ? 0xffffff : 0x9fb4ff) : k > 0.68 ? (on ? 0xffd9f4 : 0xc673d6) : k > 0.4 ? 0x9fb4ff : 0x5f67c8, in: night) }
  for (u, v) in TIES { ray(b(NODES[u].0, NODES[u].1), b(NODES[v].0, NODES[v].1), 0x7f9cf4, in: night) }
  // ── 이마의 각진 빛
  s.fill(poly([b(190, 45), b(214, 43), b(238, 46), b(222, 52)]), ICE[0], in: night); s.fill(poly([b(238, 46), b(257, 49), b(274, 57), b(290, 67), b(270, 64), b(252, 58)]), ICE[1], in: night); s.fill(poly([b(287, 66), b(301, 76), b(311, 89), b(293, 79)]), ICE[2], in: night)
  // ── 입
  s.line([b(311, 90), b(288, 99.5), b(269, 108), b(253, 112.5), b(240, 109)], INK, in: body)
  // ── 테두리 빛
  let all = or(or(body, tail), spikes); s.outline(all) { x, y in Double(y) < b((Double(x) - ox) / scale, 88).y ? (Double(x) > ox + 190 * scale ? ICE[3] : ICE[2]) : RAMP[5] }
  // ── 가까운 지느러미: 긴 칼날
  let fin = s.mask(curve([f(178, 119), f(194, 113), f(208, 120), f(208, 137), f(196, 156), f(176, 172), f(148, 186), f(112, 196), f(76, 200), f(104, 186), f(130, 169), f(150, 151), f(166, 134)], tension: 0.5))
  s.fill(fin, RAMP[3]); for (q, c) in [([f(176, 112), f(192, 116), f(170, 158), f(120, 190), f(64, 206), f(140, 150)], 1), ([f(192, 110), f(202, 114), f(186, 154), f(140, 186), f(100, 200), f(168, 160)], 2), ([f(150, 146), f(168, 170), f(130, 196), f(104, 180)], 4), ([f(134, 160), f(146, 190), f(112, 202), f(96, 180)], 6), ([f(116, 172), f(124, 200), f(64, 206), f(84, 184)], 8), ([f(98, 184), f(102, 202), f(64, 206)], 9)] as [([P], Int)] { s.fill(poly(q), RAMP[c], in: fin) }
  ray(f(195, 120), f(150, 173), 0x7f9cf4, in: fin); ray(f(150, 173), f(88, 197), 0xffd2d4, in: fin); s.outline(fin) { x, y in y > 0 && x > 0 && fin[y * w + x - 1] && Double(x) - ox > 100 * scale ? ICE[1] : body[y * w + x] ? RAMP[0] : RAMP[4] }
  plus(f(195, 120), 1, 0xffffff, 0xffeeb4, 0); plus(f(150, 173), 1, 0xffffff, 0xffeeb4, 0)
  // ── 별: 별자리의 별은 얼음빛, 꼬리와 수정 끝은 금빛
  for (i, n) in NODES.enumerated() { let on = sin(a + Double(i) * 1.9) > -0.5; plus(b(n.0, n.1), on ? n.2 : 1, 0xffffff, 0xd6f3ff, 0x97c8f8) }
  for (i, c) in [t(-59, 28.5), t(95, -0.5)].enumerated() { plus(c, sin(a + Double(i) * 2) > -0.4 ? 2 : 1, 0xffffff, 0xffeeb4, 0xf6b96c) }
  func at(_ q: P) -> (Int, Int) { (Int(q.x.rounded(.down)), Int(q.y.rounded(.down))) }
  return (s, [at(b(252, 101)), at(b(236, 47)), at(b(284, 62))] + NODES.map { at(b($0.0, $0.1)) })
}
