// 터미널 한 칸을 화면처럼 쓴다: 그림을 보내고, 누름·크기·보임 신호를 읽는다.
import CryptoKit
import Foundation

enum Event { case click(Int, Int), resized, shown(Bool), lost }

final class Term {
  private(set) var cols = 0, rows = 0, cellW = 0, cellH = 0, visible = true, waiting = false
  var width: Int { cols * cellW }; var height: Int { rows * cellH }
  var onEvent: (Event) -> Void = { _ in }
  private var saved = termios(), reader: DispatchSourceRead?, signals: [DispatchSourceSignal] = [], patience: DispatchSourceTimer?, background = "", next = (w: 0, h: 0), pending: [UInt8] = []
  private let out = DispatchQueue(label: "term.out", qos: .utility)

  func start(background: String, title: String) {
    self.background = background; tcgetattr(0, &saved); var raw = saved; cfmakeraw(&raw); tcsetattr(0, TCSANOW, &raw)
    // 별도 화면, 커서 숨김, 바탕색, 누름(픽셀 자리), 크기 알림
    write("\u{1b}[?1049h\u{1b}[?25l\u{1b}]11;\(background)\u{1b}\\\u{1b}]2;\(title)\u{1b}\\\u{1b}[2J\u{1b}[?1000h\u{1b}[?1006h\u{1b}[?1016h\u{1b}[?2048h")
    let r = DispatchSource.makeReadSource(fileDescriptor: 0, queue: .main); r.setEventHandler { [weak self] in self?.read() }; r.resume(); reader = r
    for (s, quit) in [(SIGWINCH, false), (SIGTERM, true), (SIGHUP, true)] {
      signal(s, SIG_IGN); let q = DispatchSource.makeSignalSource(signal: s, queue: .main); q.setEventHandler { [weak self] in if quit { self?.stop(); exit(0) } else { self?.measure() } }; q.resume(); signals.append(q)
    }
    signal(SIGPIPE, SIG_IGN); measure()
  }
  func stop() { write("\u{1b}_Ga=d,d=A,q=2\u{1b}\\\u{1b}[?1000l\u{1b}[?1006l\u{1b}[?1016l\u{1b}[?2048l\u{1b}]111\u{1b}\\\u{1b}[?25h\u{1b}[?1049l"); out.sync {}; tcsetattr(0, TCSANOW, &saved) }

  /// 갈아타기 전에 보내던 것을 마저 보내고 화면 설정을 되돌린다. 화면은 지우지 않는다.
  func settle() { patience?.cancel(); out.sync {}; tcsetattr(0, TCSANOW, &saved) }

  /// herdr가 컴퓨터를 껐다 켠 뒤 같은 자리에서 이 프로그램을 다시 살리도록 등록한다.
  func registerResume(_ argv: [String]) {
    guard let token = ProcessInfo.processInfo.environment["OSC7577_TOKEN"], !token.isEmpty else { return }
    let body = "pid=\(getpid()):time=\(Int(Date().timeIntervalSince1970)):argv=\(argv.map { Data($0.utf8).base64EncodedString() }.joined(separator: ","))"
    write("\u{1b}]7577;\(body):mac=\(SHA256.hash(data: Data((body + ":" + token).utf8)).map { String(format: "%02x", $0) }.joined())\u{1b}\\")
  }

  private static let sizes = "\u{1b}[16t\u{1b}[18t"             // 글자 칸 크기, 칸 수
  func measure() { write(Term.sizes) }
  func write(_ s: String) { push([UInt8](s.utf8)) }
  private func push(_ d: [UInt8]) {
    out.async { d.withUnsafeBytes { p in
      var o = 0
      while o < p.count {
        let n = Darwin.write(1, p.baseAddress! + o, p.count - o)
        if n > 0 { o += n } else if errno == EAGAIN { var f = pollfd(fd: 1, events: Int16(POLLOUT), revents: 0); poll(&f, 1, 1000) } else if errno != EINTR { return }
      }
    } }
  }

  // ── 그림 ─────────────────────────────────────────────
  /// 그림 하나를 픽셀 자리 (x, y)에 놓는 신호. 음수 층(z)이라 글자 밑에 깔린다.
  func picture(_ png: [UInt8], id: Int, x: Int, y: Int, z: Int, old: Int?) -> [UInt8] {
    let b = [UInt8](Data(png).base64EncodedData()); var p = [UInt8]("\u{1b}[\(y / cellH + 1);\(x / cellW + 1)H".utf8), o = 0; p.reserveCapacity(b.count + b.count / 4096 * 12 + 160)
    repeat {
      let e = min(o + 4096, b.count), head = o == 0 ? "a=T,f=100,i=\(id),p=1,C=1,z=\(z),X=\(x % cellW),Y=\(y % cellH),q=2," : ""
      p += [UInt8]("\u{1b}_G\(head)m=\(e < b.count ? 1 : 0);".utf8); p += b[o..<e]; p += [0x1b, 0x5c]; o = e
    } while o < b.count
    if let old { p += Term.drop(old) }; return p
  }
  static let clear = [UInt8]("\u{1b}_Ga=d,d=A,q=2\u{1b}\\".utf8)
  static func drop(_ id: Int) -> [UInt8] { [UInt8]("\u{1b}_Ga=d,d=I,i=\(id),q=2\u{1b}\\".utf8) }

  /// 보내고 답을 기다린다. 바닥 그림(keep)을 제자리에 다시 놓아 보게 해서, 창이 새로 붙어 그림을 잃었으면 바로 안다.
  func send(_ bytes: [UInt8], keep: Int) {
    probe = [UInt8]("\(Term.sizes)\u{1b}[H\u{1b}_Ga=p,i=\(keep),p=1,C=1,z=-30\u{1b}\\".utf8); push(bytes + probe); expect()
  }
  private var probe: [UInt8] = []
  private func expect() {
    waiting = true; patience?.cancel(); let t = DispatchSource.makeTimerSource(queue: .main); t.schedule(deadline: .now() + 1.6, leeway: .milliseconds(200))
    t.setEventHandler { [weak self] in guard let self else { return }; if self.visible { self.visible = false; self.onEvent(.shown(false)) }; self.push(self.probe); self.expect() }; t.resume(); patience = t      // 답이 없으면 아무도 보고 있지 않다. 가끔 두드려만 본다
  }
  private func answered(_ found: Bool) {
    guard waiting else { return }
    waiting = false; patience?.cancel(); patience = nil
    if !visible { visible = true; write("\u{1b}]11;\(background)\u{1b}\\"); onEvent(.shown(true)) } else if !found { onEvent(.lost) }
  }

  // ── 신호 읽기 ─────────────────────────────────────────
  private func read() {
    var b = [UInt8](repeating: 0, count: 8192); let n = Darwin.read(0, &b, b.count); if n <= 0 { if n == 0 { stop(); exit(0) }; return }
    pending += b[0..<n]; var i = 0; let d = pending
    loop: while i < d.count {
      guard d[i] == 0x1b else { i += 1; continue }; guard i + 1 < d.count else { break }
      var j = i + 2
      if d[i + 1] == 0x5b { while j < d.count, !(0x40...0x7e).contains(d[j]) { j += 1 }; guard j < d.count else { break }; csi(String(decoding: d[(i + 2)..<j], as: UTF8.self), d[j]); i = j + 1 }
      else if [0x5f, 0x5d, 0x50].contains(d[i + 1]) {
        while j < d.count, d[j] != 7, !(d[j] == 0x1b && j + 1 < d.count && d[j + 1] == 0x5c) { j += 1 }; guard j < d.count, d[j] == 7 || j + 1 < d.count else { break loop }
        if d[i + 1] == 0x5f { let s = String(decoding: d[(i + 2)..<j], as: UTF8.self); if s.hasPrefix("G") { answered(s.hasSuffix(";OK")) } }; i = d[j] == 7 ? j + 1 : j + 2
      } else { i += 2 }
    }
    pending = Array(d[min(i, d.count)...])
  }
  private func csi(_ body: String, _ end: UInt8) {
    if body.hasPrefix("<") { let v = body.dropFirst().split(separator: ";").compactMap { Int($0) }; if v.count == 3, v[0] & 0b1100011 == 0, end == 0x4d { onEvent(.click(v[1], v[2])) }; return }
    guard end == 0x74 else { return }; let v = body.split(separator: ";").compactMap { Int($0) }; guard v.count >= 3 else { return }
    if v[0] == 6 { next = (v[2], v[1]) } else if v[0] == 48 { measure() }
    else if v[0] == 8, v[1] > 0, v[2] > 0, next.w > 0, (v[2], v[1]) != (cols, rows) || next != (cellW, cellH) { (cols, rows) = (v[2], v[1]); (cellW, cellH) = next; write("\u{1b}]11;\(background)\u{1b}\\\u{1b}[2J"); onEvent(.resized) }
  }
}
