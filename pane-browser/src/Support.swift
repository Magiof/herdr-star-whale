import Cocoa
import WebKit
// 터미널 칸 안에서 실행되고, 그 칸 위에 실제 웹뷰 창을 겹쳐 둔다. 칸이 닫히면 함께 끝난다.
func env(_ k: String, _ d: CGFloat) -> CGFloat { ProcessInfo.processInfo.environment[k].flatMap { Double($0) }.map { CGFloat($0) } ?? d }
let url = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "about:blank"
let logPath = ProcessInfo.processInfo.environment["PB_LOG"], myTerm = ProcessInfo.processInfo.environment["HC_TERMINAL_ID"] ?? ""
func log(_ s: String) { if let p = logPath, let h = FileHandle(forWritingAtPath: p) { h.seekToEndOfFile(); h.write((s + "\n").data(using: .utf8)!) } }

// 주소로 보이면 그대로 열고, 아니면 구글에서 검색한다.
func resolve(_ input: String) -> URL? {
  let t = input.trimmingCharacters(in: .whitespacesAndNewlines); if t.isEmpty { return nil }
  if t.range(of: "^(https?|file|about|data):", options: [.regularExpression, .caseInsensitive]) != nil, let u = URL(string: t) { return u }
  let host = String(t.prefix { !"/?#".contains($0) })
  if !t.contains(where: { $0.isWhitespace }) {
    if host.range(of: "^(localhost|[0-9]{1,3}(\\.[0-9]{1,3}){3})(:[0-9]+)?$", options: .regularExpression) != nil { return URL(string: "http://" + t) }
    if host.range(of: "^([\\p{L}0-9-]+\\.)+(\\p{L}{2,}|xn--[a-z0-9-]+)(:[0-9]+)?$", options: .regularExpression) != nil, let u = URL(string: "https://" + t) { return u }
  }
  return searchURL(t)
}
func searchURL(_ t: String) -> URL {
  var c = URLComponents(string: "https://www.google.com/search")!; c.queryItems = [URLQueryItem(name: "q", value: t)]
  c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B"); return c.url!
}

// 한글 입력 상태에서는 ⌘P가 "ㅔ"로 들어온다. 영문이 아니면 눌린 키의 자리로 글자를 정한다.
let keyLetters: [UInt16: String] = [0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v", 11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t", 31: "o", 32: "u", 34: "i", 35: "p", 37: "l", 38: "j", 40: "k", 45: "n", 46: "m"]
func shortcut(_ e: NSEvent) -> String? { let c = e.charactersIgnoringModifiers?.lowercased(); if let c = c, !c.isEmpty, c.allSatisfy({ $0.isASCII }) { return c }; return keyLetters[e.keyCode] ?? c }
final class Panel: NSPanel {
  override var canBecomeKey: Bool { true }
  var onKey: ((String) -> Bool)?, onUse: (() -> Void)?
  override func becomeKey() { super.becomeKey(); onUse?() }
  override func sendEvent(_ e: NSEvent) { if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(e.type) { onUse?() }; super.sendEvent(e) }
  override func performKeyEquivalent(with e: NSEvent) -> Bool {
    if e.modifierFlags.contains(.command), let c = shortcut(e) {
      let m: [String: Selector] = ["c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:)), "a": #selector(NSText.selectAll(_:))]
      if let s = m[c], NSApp.sendAction(s, to: nil, from: self) { return true }
      if onKey?(c) == true { return true }
    }
    return super.performKeyEquivalent(with: e)
  }
}
func readJSON(_ p: String) -> [String: Any]? { FileManager.default.contents(atPath: p).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }
let appHome = ProcessInfo.processInfo.environment["HERDR_APP_HOME"] ?? NSHomeDirectory() + "/.config/herdr-app"
func unixAddr(_ path: String) -> sockaddr_un { var a = sockaddr_un(); a.sun_family = sa_family_t(AF_UNIX); withUnsafeMutableBytes(of: &a.sun_path) { b in for (i, c) in path.utf8.prefix(103).enumerated() { b[i] = c } }; return a }
func herdrStatus() -> [String: Any]? {
  let fd = socket(AF_UNIX, SOCK_STREAM, 0); guard fd >= 0 else { return nil }; defer { close(fd) }
  var tv = timeval(tv_sec: 1, tv_usec: 0); setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
  var on: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, 4)
  var a = unixAddr(appHome + "/herdr-app.sock")
  guard withUnsafePointer(to: &a, { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }) == 0 else { return nil }
  let q = "{\"status\":{}}\n"; _ = q.withCString { write(fd, $0, strlen($0)) }
  var d = Data(), b = [UInt8](repeating: 0, count: 8192)
  while true { let n = read(fd, &b, b.count); if n <= 0 { break }; d.append(contentsOf: b[0..<n]); if b[n - 1] == 10 { break } }
  return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
}
typealias Node = [String: Any]
func num(_ v: Any?) -> CGFloat? { (v as? NSNumber).map { CGFloat($0.doubleValue) } }
// Herdr의 row/column 배치를 그대로 계산해 조건에 맞는 칸의 위치를 찾는다. z는 앱 배율.
func locate(_ n: Node, _ r: CGRect, _ z: CGFloat, _ hit: (Node) -> Bool) -> CGRect? {
  if hit(n) { return r }
  let kids = (n["children"] as? [Node] ?? []).filter { ($0["hidden"] as? Bool) != true }; if kids.isEmpty { return nil }
  if n["type"] as? String == "stack" { for k in kids { if let f = locate(k, r, z, hit) { return f } }; return nil }
  let row = n["type"] as? String == "row", gap = (num(n["gap"]) ?? 0) * z, total = (row ? r.width : r.height) - gap * CGFloat(kids.count - 1)
  let px = kids.map { k -> CGFloat? in num((k["size"] as? Node)?["px"]).map { max(min($0, num(k["max"]) ?? .infinity), num(k["min"]) ?? 0) * z } }
  let wt = kids.map { num(($0["size"] as? Node)?["weight"]) ?? 1 }
  let free = max(0, total - px.reduce(0) { $0 + ($1 ?? 0) }), sum = zip(px, wt).reduce(0) { $0 + ($1.0 == nil ? $1.1 : 0) }
  var at = row ? r.minX : r.minY
  for (i, k) in kids.enumerated() { let len = px[i] ?? (sum > 0 ? free * wt[i] / sum : 0)
    if let f = locate(k, row ? CGRect(x: at, y: r.minY, width: len, height: r.height) : CGRect(x: r.minX, y: at, width: r.width, height: len), z, hit) { return f }
    at += len + gap }
  return nil
}
// Herdr가 지금 화면에 쓰는 배치. star-desk 모드가 적어 준 것이 있으면 그것을, 없으면 저장된 배치를 쓴다.
let stateDir = NSHomeDirectory() + "/.local/state/pane-browser"
func live(_ st: Node) -> Node? { readJSON(stateDir + "/herdr.json").flatMap { $0["name"] as? String == st["layout"] as? String ? $0 : nil } }
func liveLayout(_ st: Node) -> Node? { live(st)?["layout"] as? Node ?? readJSON(appHome + "/layouts/\(st["layout"] as? String ?? "main").json") }
struct Place { var tab: String, rect: CGRect, pane = "" }
// 창 왼쪽 위를 (0,0)으로 한, 이 터미널 칸 안쪽(제목줄 제외) 위치
func myPlace(_ window: CGSize, _ st: Node) -> Place? {
  let z = num(st["zoom"]) ?? 1
  guard let docs = readJSON(NSHomeDirectory() + "/.local/state/herdr-core/default/docs.json"), let spaces = ((docs["herdr-app"] as? Node)?["value"] as? Node)?["spaces"] as? [Node],
    let layout = liveLayout(st) else { return nil }
  let mine: (Node) -> Bool = { ($0["content"] as? Node)?["terminal"] as? String == myTerm }
  for t in spaces.flatMap({ $0["tabs"] as? [Node] ?? [] }) {
    guard let root = t["root"] as? Node, let id = t["id"] as? String, locate(root, CGRect(x: 0, y: 0, width: 1, height: 1), 1, mine) != nil else { continue }
    var pane: Node = [:]
    guard let main = locate(layout, CGRect(origin: .zero, size: window), z, { n in guard let c = n["content"] as? Node, c["tab"] as? String == "active" else { return false }; pane = c["pane"] as? Node ?? [:]; return true }) else { return nil }
    let zoomed = ((readJSON(appHome + "/view.json")?["tabs"] as? Node)?[id] as? Node)?["zoomed"] as? String
    var full = root; if zoomed == nil, full["gap"] == nil { full["gap"] = pane["gap"] ?? 1 }
    var pid = ""; guard var r = locate(full, main, z, { if mine($0) { pid = $0["id"] as? String ?? ""; return true }; return false }) else { return nil }
    if let zp = zoomed { if zp != pid { return Place(tab: "", rect: .zero) }; r = main }
    return Place(tab: id, rect: CGRect(x: r.minX + 1, y: r.minY + 2, width: r.width - 2, height: r.height - 3), pane: pid)
  }
  return nil
}

// Herdr 현재 테마의 색을 읽는다. 못 읽으면 어두운 기본색.
struct Theme {
  var c: [String: String] = ["background": "#0b0d24", "surface": "#0f1230", "raised": "#1a1f4a", "border": "#1f2550", "foreground": "#dfe6ff", "muted": "#9fabe0", "dim": "#6f79b8", "accent": "#8cc4f4"]
  init() {
    let layout = herdrStatus()?["layout"] as? String ?? "main"
    let name = readJSON(appHome + "/layouts/\(layout).json")?["theme"] as? String ?? layout
    if let t = readJSON(appHome + "/themes/\(name).json") { if let v = t["background"] as? String { c["background"] = v }; for (i, v) in (t["ansi"] as? [String] ?? []).enumerated() { c["ansi\(i)"] = v }; for (k, v) in t["colors"] as? [String: String] ?? [:] { c[k] = v } }
  }
  subscript(_ k: String) -> NSColor { let h = UInt32((c[k] ?? "#888888").dropFirst().prefix(6), radix: 16) ?? 0; return NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
}
let theme = Theme()
final class IconButton: NSButton {
  private var over = false { didSet { layer?.backgroundColor = over && isEnabled ? theme["raised"].cgColor : nil } }
  override var isEnabled: Bool { didSet { contentTintColor = isEnabled ? theme["muted"] : theme["border"]; if !isEnabled { over = false } } }
  convenience init(_ sym: String, _ tip: String, _ t: AnyObject, _ a: Selector) {
    self.init(frame: .zero); image = NSImage(systemSymbolName: sym, accessibilityDescription: tip)?.withSymbolConfiguration(.init(pointSize: 11.5, weight: .medium))
    target = t; action = a; isBordered = false; imagePosition = .imageOnly; toolTip = tip; wantsLayer = true; layer?.cornerRadius = 6; contentTintColor = theme["muted"]
    translatesAutoresizingMaskIntoConstraints = false
    widthAnchor.constraint(equalToConstant: 26).isActive = true; heightAnchor.constraint(equalToConstant: 24).isActive = true
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }
  override func mouseEntered(with e: NSEvent) { over = true }
  override func mouseExited(with e: NSEvent) { over = false }
  override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
}
final class Field: NSTextField {
  var onFocus: (() -> Void)?
  override func becomeFirstResponder() -> Bool { if currentEditor() == nil { onFocus?() }; let r = super.becomeFirstResponder(); if r { currentEditor()?.selectAll(nil) }; return r }
}
