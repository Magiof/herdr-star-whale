// 별고래: herdr 터미널 한 칸에 사는 도트 고래.
//  일하는 Claude가 있으면 헤엄치고, 모두 쉬면 눈을 감고 잔다. 답을 기다리면 머리 위에 주황 별이 뜨고, 일이 끝나면 별을 뿜는다.
//  오늘 커밋할 때마다 몸의 별자리에서 별이 하나씩 금빛으로 켜진다.
import CoreGraphics
import Foundation

let edge = "#090b28", edgeInk: UInt32 = 0xff280b09

/// 고래가 놓일 자리(점). 넓은 칸에서는 왼쪽으로 조금 비켜 달을 바라본다.
func seat(_ whale: Whale, _ W: Int, _ H: Int) -> (x: Int, y: Int) { let spare = Int(Double(H) * 0.96) - whale.tall; return (Int(Double(W) * (W > H * 3 ? 0.47 : 0.5)) - Int(Double(whale.w) * 0.578), max(1, spare / 2) - whale.top) }

var peekUntil = Date.distantPast                              // kill -USR1을 받으면 20초 동안은 가려져 있어도 그린다(확인용)

/// herdr 창이 맨 앞인지, 다른 창에 완전히 가렸는지. 안 보이면 쉬려고 묻는다.
func glance() -> (front: Bool, hidden: Bool) {
  if getenv("STAR_WHALE_ALWAYS") != nil || Date() < peekUntil { return (true, false) }      // 시험용: 창이 가려져도 그린다
  guard CGDisplayIsAsleep(CGMainDisplayID()) == 0, let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return (false, true) }
  var above: [CGRect] = []
  for w in all where (w[kCGWindowLayer as String] as? Int) == 0 && (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.9 {
    guard let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.width > 300, r.height > 200 else { continue }
    if w[kCGWindowOwnerName as String] as? String == "Herdr" { return (above.isEmpty, above.contains { $0.insetBy(dx: -4, dy: -4).contains(r) }) }
    above.append(r)
  }
  return (false, true)
}

final class App {
  private let term = Term(), shelf: Shelf, claude = Claude(), folder: String; private var whale: Whale
  private var sky: Sky?, scale = 4, at = (x: 0, y: 0), slots: [Int: Int] = [:], turn = 0.0, last = Date(), clock: DispatchSourceTimer?, eyes: DispatchSourceTimer?, peek: DispatchSourceSignal?, fresh: DispatchSourceSignal?
  private var front = true, hidden = false, sessions: [Session] = [], gold = 0, spray: [Drop] = [], sprayAt = Date.distantPast, owed = false, blinkAt = 60, steps = 0, losses = 0, drift = 0

  init(folder: String) throws { self.folder = folder; shelf = try Shelf(folder + "/whale.dat"); whale = shelf.pick(400, 200).whale }

  func run() -> Never {
    term.onEvent = { [weak self] e in self?.hear(e) }; term.start(background: edge, title: "별고래"); term.registerResume([folder + "/bin/star-whale"])
    claude.onChange = { [weak self] in self?.sessions = $0; self?.speak(); self?.tick() }; claude.onCommits = { [weak self] in self?.gold = $0 }
    claude.onFinish = { [weak self] in guard let self else { return }; if self.hidden || !self.term.visible { self.owed = true } else { self.celebrate() } }; claude.start()
    let t = DispatchSource.makeTimerSource(queue: .main); t.schedule(deadline: .now(), repeating: 2, leeway: .milliseconds(500))
    t.setEventHandler { [weak self] in guard let self else { return }; let g = glance(), woke = self.hidden && !g.hidden, faster = g.front && !self.front; (self.front, self.hidden) = g; if woke || faster { self.last = Date(); if self.owed && woke { self.celebrate() }; self.tick() } }; t.resume(); eyes = t
    signal(SIGUSR1, SIG_IGN); let u = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main); u.setEventHandler { [weak self] in peekUntil = Date() + 20; self?.hidden = false; self?.front = true; self?.last = Date(); self?.tick() }; u.resume(); peek = u
    signal(SIGUSR2, SIG_IGN); let n = DispatchSource.makeSignalSource(signal: SIGUSR2, queue: .main); n.setEventHandler { [weak self] in guard let self else { return }; self.term.settle(); var a: [UnsafeMutablePointer<CChar>?] = [strdup(self.folder + "/bin/star-whale"), nil]; execv(a[0], &a) }; n.resume(); fresh = n      // 새로 만든 프로그램으로 제자리에서 갈아탄다
    dispatchMain()
  }

  private func hear(_ e: Event) {
    switch e {
    case .resized: hidden = false; build()                       // 크기가 바뀌었다면 누가 보고 있다. 가려졌는지는 2초 안에 다시 본다
    case .shown(true): slots = [:]; if owed { celebrate() }; speak(); last = Date(); tick()
    case .shown(false): clock?.cancel()
    case .lost: losses += 1; slots = [:]; speak(); if losses < 5 { tick() } else { losses = 0; DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.tick() } }
    case .click(let x, let y): let u = x / scale - at.x, v = y / scale - at.y; if u > whale.w / 6, u < whale.w, v > whale.top, v < whale.h { celebrate() }
    }
  }
  private func celebrate() { owed = false; if Date().timeIntervalSince(sprayAt) > 1.2 { spray = whale.fountain(room: Double(at.y + whale.spout)); sprayAt = Date(); tick() } }

  /// 그림을 그릴 높이. 글자 격자 아래 여백까지 구름바다를 이어 그린다(넘치는 부분은 칸 테두리가 자른다).
  private var high: Int { term.height + term.cellH * 3 / 2 }
  /// 칸 크기가 바뀌면 도트 크기와 하늘을 다시 정한다.
  private func build() {
    let W = term.width, H = high; guard W > 60, H > 40 else { return }
    (whale, scale) = shelf.pick(W, H); sky = Sky((W + scale - 1) / scale, (H + scale - 1) / scale, edge: edgeInk); slots = [:]; losses = 0; speak(); tick()
  }

  private var busy: Bool { sessions.contains { $0.busy } }
  private var asking: [Session] { sessions.filter(\.asking) }
  private var speed: Double { busy || !asking.isEmpty ? 7 : 3.2 }  // 한 해에 넘기는 장 수
  private func pace() -> Double? { !term.visible || hidden || sky == nil ? nil : !spray.isEmpty ? 1 / 14 : front ? 1 / speed : 2 / speed }
  private func schedule() {
    clock?.cancel(); guard let p = pace() else { return }
    let t = DispatchSource.makeTimerSource(queue: .main); t.schedule(deadline: .now() + p, leeway: .milliseconds(Int(p * 100))); t.setEventHandler { [weak self] in self?.tick() }; t.resume(); clock = t
  }

  /// 그림 하나를 새 번호로 깔고 옛 것을 걷는다. 그래야 깜빡이지 않는다.
  private func put(_ slot: Int, _ png: [UInt8], _ x: Int, _ y: Int, _ z: Int) -> [UInt8] { let old = slots[slot], id = old == slot ? slot + 1 : slot; slots[slot] = id; return term.picture(png, id: id, x: x, y: y, z: z, old: old) }

  private func tick() {
    defer { schedule() }
    guard !term.waiting, term.visible, !hidden, let sky else { return }      // 앞 장을 다 받을 때까지 다음 장을 보내지 않는다
    let now = Date(); turn += min(1, now.timeIntervalSince(last)) * speed; last = now; steps += 1
    let f = Int(turn) % whale.frames, age = now.timeIntervalSince(sprayAt); if !spray.isEmpty, age > 3.2 { spray = [] }
    if steps > blinkAt { blinkAt = steps + .random(in: 24...60) }
    let look: Look = !asking.isEmpty ? .waiting : !busy ? (spray.isEmpty ? .asleep : .awake) : steps == blinkAt ? .blink : .awake
    let t = now.timeIntervalSinceReferenceDate, home = seat(whale, sky.W, sky.H), free = max(0, min(14, (sky.W - whale.w) / 6)); at = (home.x + Int(Double(free) * sin(t * 2 * .pi / 64)), home.y)
    var bytes: [UInt8] = []; let fresh = slots.isEmpty
    if fresh { bytes += Term.clear + put(1, sky.whole(term.width, high, scale: scale), 0, 0, -30) }
    if let p = whale.picture(f, look, gold: gold, spray: spray, age: age, scale: scale, cut: (-at.x, -at.y, term.width / scale - at.x, high / scale - at.y)) { bytes += put(3, p.png, (at.x + p.x) * scale, (at.y + p.y) * scale, -10) }
    if fresh || (steps % 3 == 0 && spray.isEmpty) { if !fresh { drift += 1 }; let c = sky.front(drift, scale: scale); bytes += put(5, c.png, 0, c.y * scale, -5) }      // 앞 구름은 세 장에 한 번, 한 점씩 흘러간다
    if !sky.stars.isEmpty, spray.isEmpty { for _ in 0..<2 { let i = Int.random(in: 0..<sky.stars.count), s = sky.patch(i, [0.25, 0.5, 0.8, 1].randomElement()!, scale: scale); bytes += put(10 + i * 2, s.png, s.x * scale, s.y * scale, -20) } }
    term.send(bytes, keep: slots[1] ?? 1); if losses > 0, steps % 50 == 0 { losses = 0 }
  }

  /// 답을 기다리는 세션이 있으면 구름 위에 한 줄로 알린다.
  private func speak() {
    let a = asking, name = a.first.map { $0.name.isEmpty ? "이름 없는" : "‘\($0.name.count > 26 ? $0.name.prefix(25) + "…" : $0.name)’" } ?? ""
    let next = a.isEmpty ? "" : a.count == 1 ? "★ \(name) 세션이 답을 기다리고 있어요" : "★ \(name) 외 \(a.count - 1)개 세션이 답을 기다리고 있어요"; let wide = next.unicodeScalars.reduce(0) { $0 + ($1.value >= 0x1100 ? 2 : 1) }
    guard term.rows > 3 else { return }; term.write("\u{1b}[\(term.rows - 1);1H\u{1b}[2K" + (next.isEmpty ? "" : "\u{1b}[\(term.rows - 1);\(max(1, (term.cols - wide) / 2 + 1))H\u{1b}[1;38;2;255;214;150m\(next)\u{1b}[0m"))
  }
}

let args = CommandLine.arguments, folder = ((Bundle.main.executablePath ?? args[0]) as NSString).deletingLastPathComponent + "/.."
if args.count > 6, args[1] == "look" {                            // look <결과.png> <가로> <세로> <장> <상태> [커밋 수]: 터미널 없이 한 장을 뽑아 본다
  let W = Int(args[3])!, H = Int(args[4])!, (whale, s) = try Shelf(folder + "/whale.dat").pick(W, H), sky = Sky((W + s - 1) / s, (H + s - 1) / s, edge: edgeInk), at = seat(whale, sky.W, sky.H); var px = sky.px
  let look: Look = ["awake": .awake, "blink": .blink, "asleep": .asleep, "waiting": .waiting][args[6]] ?? .awake; whale.lay(Int(args[5])! % whale.frames, look, gold: args.count > 7 ? Int(args[7])! : 0, spray: args[6] == "spray" ? whale.fountain(room: Double(at.y + whale.spout)) : [], age: 1.25, on: &px, sky.W, sky.H, at.x, at.y); sky.layFront(Int(args[5])! / 3, on: &px)
  var out = [UInt8](repeating: 0, count: W * H * 3 + 4096); let n = pack_color(px, Int32(sky.W), Int32(W), Int32(H), Int32(s), &out, out.count); try Data(out[0..<n]).write(to: URL(fileURLWithPath: args[2])); print("도트 \(s)px, 고래 \(whale.w)×\(whale.h)점, 하늘 \(sky.W)×\(sky.H)점"); exit(0)
}
try App(folder: folder).run()
