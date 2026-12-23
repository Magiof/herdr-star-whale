import Cocoa
import WebKit
import UniformTypeIdentifiers

let uiDir = NSHomeDirectory() + "/.local/share/pane-browser/ui"
func run(_ args: [String], in dir: String? = nil) -> Data? {
  let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: args[0]); p.arguments = Array(args.dropFirst()); if let d = dir { p.currentDirectoryURL = URL(fileURLWithPath: d) }
  p.standardOutput = o; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
  do { try p.run() } catch { return nil }
  let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return p.terminationStatus == 0 ? d : nil
}
func text(_ d: Data?) -> String { String(decoding: d ?? Data(), as: UTF8.self) }

// 프로젝트 파일. 모두 읽기만 한다.
final class Files {
  let root: String, git: Bool; private(set) var marks: [String: String] = [:]
  init() { let cwd = FileManager.default.currentDirectoryPath, top = text(Pane.git(["rev-parse", "--show-toplevel"], cwd)).trimmingCharacters(in: .newlines); git = !top.isEmpty; root = git ? top : cwd }
  enum Pane { static func git(_ a: [String], _ dir: String) -> Data? { run(["/usr/bin/git", "--no-optional-locks", "-c", "core.quotePath=false"] + a, in: dir) } }
  func full(_ p: String) -> String { p.hasPrefix("/") ? p : root + (p.isEmpty ? "" : "/" + p) }
  func short(_ p: String) -> String { p.hasPrefix(root + "/") ? String(p.dropFirst(root.count + 1)) : p.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
  func ls(_ p: String) -> [[String: Any]] {
    let u = URL(fileURLWithPath: full(p)), all = (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
    var out: [(n: String, d: Bool)] = []
    for u in all { let n = u.lastPathComponent; if n == ".git" || n == ".DS_Store" { continue }; let v = try? u.resourceValues(forKeys: [.isDirectoryKey]); out.append((n, v?.isDirectory ?? false)) }
    out.sort { a, b in if a.d != b.d { return a.d }; return a.n.localizedStandardCompare(b.n) == .orderedAscending }
    return out.map { ["n": $0.n, "d": $0.d] as [String: Any] }
  }
  func files() -> [String] {
    if git { return text(Pane.git(["ls-files", "-co", "--exclude-standard", "-z"], root)).split(separator: "\0").map(String.init) }
    var out: [String] = []; let e = FileManager.default.enumerator(at: URL(fileURLWithPath: root), includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
    while let u = e?.nextObject() as? URL, out.count < 20000 { if u.lastPathComponent == "node_modules" { e?.skipDescendants(); continue }; if (try? u.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { out.append(short(u.path)) } }
    return out
  }
  func status() -> [String: String] {
    guard git else { return [:] }
    var out: [String: String] = [:], skip = false
    for l in text(Pane.git(["status", "--porcelain", "-uall", "-z"], root)).split(separator: "\0") { if skip { skip = false; continue }; let k = l.prefix(2); if k.contains("R") || k.contains("C") { skip = true }; out[String(l.dropFirst(3))] = k == "??" || k.contains("A") ? "N" : "M" }
    marks = out; return out
  }
  func read(_ p: String, _ sig: String?) -> [String: Any] {
    let path = full(p), at = try? FileManager.default.attributesOfItem(atPath: path), size = (at?[.size] as? Int) ?? 0
    let s = "\((at?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)-\(size)"; if s == sig { return ["same": true] }
    var r: [String: Any] = ["sig": s, "shown": short(path), "mark": ["M": "수정됨", "N": "새 파일"][marks[short(path)] ?? ""] ?? ""]
    if at == nil { r["error"] = "파일이 없습니다. 옮겨졌거나 지워진 것 같습니다" } else if size > 3_000_000 { r["error"] = "너무 큰 파일이라 여기서는 열지 않습니다 (\(size / 1_000_000)MB)" }
    else if let d = FileManager.default.contents(atPath: path) { if d.prefix(8000).contains(0) { r["error"] = "글자로 볼 수 없는 파일입니다" } else { r["text"] = String(decoding: d, as: UTF8.self) } }
    else { r["error"] = "이 파일을 읽을 권한이 없습니다" }
    return r
  }
}

// 앱 안의 화면(pane://ui/…)만 내준다. 일반 웹페이지에는 연결하지 않는다.
final class LocalPages: NSObject, WKURLSchemeHandler {
  func webView(_ w: WKWebView, start t: WKURLSchemeTask) {
    let u = t.request.url!, name = u.lastPathComponent, d = FileManager.default.contents(atPath: uiDir + "/" + name) ?? Data()
    t.didReceive(HTTPURLResponse(url: u, statusCode: d.isEmpty ? 404 : 200, httpVersion: nil, headerFields: ["Content-Type": name.hasSuffix(".js") ? "text/javascript; charset=utf-8" : "text/html; charset=utf-8", "Content-Security-Policy": "default-src 'none'; script-src pane: 'unsafe-inline'; style-src 'unsafe-inline'"])!)
    t.didReceive(d); t.didFinish()
  }
  func webView(_ w: WKWebView, stop t: WKURLSchemeTask) {}
}

final class Tab {
  let web: WKWebView, file: String?; var icon: NSImage?, obs: [NSKeyValueObservation] = [], typed: String?, iconFor = ""
  init(_ w: WKWebView, _ f: String?) { web = w; file = f }
  var title: String { if let f = file { return (f as NSString).lastPathComponent }; if let t = web.title, !t.isEmpty { return t }; return web.url?.host ?? "새 탭" }
}

final class TabButton: NSView {
  let icon = NSImageView(), label = NSTextField(labelWithString: ""), close = NSButton(); var on = false, over = false, pick: (() -> Void)?, shut: (() -> Void)?
  override init(frame: NSRect) {
    super.init(frame: frame); wantsLayer = true; layer?.cornerRadius = 7
    label.font = .systemFont(ofSize: 11.5); label.lineBreakMode = .byTruncatingTail; label.cell?.truncatesLastVisibleLine = true
    close.isBordered = false; close.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "탭 닫기")?.withSymbolConfiguration(.init(pointSize: 8, weight: .bold)); close.contentTintColor = theme["muted"]; close.target = self; close.action = #selector(x); close.toolTip = "탭 닫기 (⌘W)"
    icon.imageScaling = .scaleProportionallyDown
    for v in [icon, label, close] as [NSView] { addSubview(v) }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }
  required init?(coder: NSCoder) { nil }
  @objc func x() { shut?() }
  override func layout() { super.layout(); let h = bounds.height; icon.frame = NSRect(x: 8, y: (h - 13) / 2, width: 13, height: 13); let c = close.isHidden ? CGFloat(6) : 20
    label.frame = NSRect(x: 26, y: (h - 15) / 2, width: max(0, bounds.width - 26 - c), height: 15); close.frame = NSRect(x: bounds.width - 20, y: (h - 16) / 2, width: 16, height: 16) }
  func paint() { layer?.backgroundColor = on ? theme["raised"].cgColor : over ? theme["surface"].cgColor : nil; label.textColor = on ? theme["foreground"] : theme["muted"]; close.isHidden = !(on || over) || bounds.width < 56; needsLayout = true }
  override func mouseEntered(with e: NSEvent) { over = true; paint() }
  override func mouseExited(with e: NSEvent) { over = false; paint() }
  override func mouseDown(with e: NSEvent) { pick?() }
  override func otherMouseUp(with e: NSEvent) { if e.buttonNumber == 2 { shut?() } }
  override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
}
// 왼쪽: 파일 목록 버튼, 가운데: 탭들과 +, 오른쪽: 넓게 보기
final class TabBar: NSView {
  var tabs: [TabButton] = []; let left: IconButton, plus: IconButton, right: IconButton
  init(_ l: IconButton, _ p: IconButton, _ r: IconButton) { left = l; plus = p; right = r; super.init(frame: .zero); for b in [l, p, r] { b.translatesAutoresizingMaskIntoConstraints = true; b.removeConstraints(b.constraints); addSubview(b) } }
  required init?(coder: NSCoder) { nil }
  func set(_ t: [TabButton]) { for x in tabs where !t.contains(x) { x.removeFromSuperview() }; for x in t where x.superview == nil { addSubview(x) }; tabs = t; needsLayout = true }
  override func layout() { super.layout()
    let h = bounds.height, y = (h - 24) / 2; left.frame = NSRect(x: 6, y: y, width: 26, height: 24); right.frame = NSRect(x: bounds.width - 32, y: y, width: 26, height: 24)
    let room = bounds.width - 38 - 32 - 34, w = tabs.isEmpty ? 0 : min(190, max(34, room / CGFloat(tabs.count) - 3)); var x: CGFloat = 38
    for t in tabs { t.frame = NSRect(x: x, y: y - 1, width: w, height: 26); t.paint(); x += w + 3 }
    plus.frame = NSRect(x: min(x, bounds.width - 62), y: y, width: 26, height: 24) }
}

final class App: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, NSTextFieldDelegate, WKDownloadDelegate, WKScriptMessageHandlerWithReply {
  var panel: Panel!, addr = Field(), last = NSRect.zero, shown = false, lastHost = CGRect.zero, still = 0, status: Node?, spot: Place?, floats: [CGRect]?, hostSize = CGSize.zero, server: Server?
  let bg = DispatchQueue(label: "herdr"), io = DispatchQueue(label: "files", attributes: .concurrent), files = Files(), pages = LocalPages()
  var tabs: [Tab] = [], buttons: [TabButton] = [], at = 0, bar: TabBar!, tool = NSView(), pill = NSView(), hold = NSView(), drawer: WKWebView!, drawerW: NSLayoutConstraint!, toolH: NSLayoutConstraint!, line = NSView(), lineW: NSLayoutConstraint!
  var backB: IconButton!, fwdB: IconButton!, relB: IconButton!, filesB: IconButton!, zoomB: IconButton!, editing = false, finding = false, claimed = Date.distantPast, focused: Bool?, saved: URL?
  let zoom = env("PB_ZOOM", 0.8)
  var tab: Tab { tabs[at] }; var web: WKWebView { tab.web }

  // ---- 화면 구성
  func applicationDidFinishLaunching(_ n: Notification) {
    panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 800), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.level = .floating; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false; panel.hasShadow = false
    panel.appearance = NSAppearance(named: .darkAqua); panel.isOpaque = false; panel.backgroundColor = .clear
    panel.collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces, .ignoresCycle]
    let root = NSView(); root.wantsLayer = true; root.layer?.backgroundColor = theme["background"].cgColor; root.layer?.cornerRadius = 8; root.layer?.maskedCorners = [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]; root.layer?.masksToBounds = true
    filesB = IconButton("sidebar.left", "파일 목록 (⌘B)", self, #selector(toggleFiles)); zoomB = IconButton("arrow.up.left.and.arrow.down.right", "넓게 보기 / 되돌리기", self, #selector(wide))
    bar = TabBar(filesB, IconButton("plus", "새 탭 (⌘T)", self, #selector(newTab)), zoomB)
    backB = IconButton("chevron.left", "뒤로 (⌘[)", self, #selector(back)); fwdB = IconButton("chevron.right", "앞으로 (⌘])", self, #selector(fwd)); relB = IconButton("arrow.clockwise", "새로고침 (⌘R)", self, #selector(reload))
    let ext = IconButton("arrow.up.right", "기본 브라우저로 열기", self, #selector(external))
    addr.isBordered = false; addr.drawsBackground = false; addr.focusRingType = .none; addr.font = .systemFont(ofSize: 11.5); addr.textColor = theme["foreground"]; addr.alignment = .center; addr.cell?.usesSingleLineMode = true; addr.cell?.lineBreakMode = .byTruncatingTail; addr.delegate = self; hint("주소 또는 검색어")
    addr.onFocus = { [weak self] in guard let s = self else { return }; s.editing = true; s.addr.alignment = .left; if !s.finding { s.addr.stringValue = s.webAddress(full: true) }; s.pill.layer?.borderColor = theme["accent"].cgColor }
    pill.wantsLayer = true; pill.layer?.backgroundColor = theme["surface"].cgColor; pill.layer?.cornerRadius = 7; pill.layer?.borderWidth = 1; pill.layer?.borderColor = theme["border"].cgColor
    line.wantsLayer = true; line.layer?.backgroundColor = theme["accent"].cgColor; tool.clipsToBounds = true
    drawer = local("tree.html"); drawer.isHidden = true
    let edge = NSView(), side = NSView(); for v in [edge, side] { v.wantsLayer = true; v.layer?.backgroundColor = theme["border"].cgColor }
    for (v, p) in [(bar!, root), (tool, root), (drawer!, root), (hold, root), (edge, root), (side, root), (line, root), (pill, tool), (backB!, tool), (fwdB!, tool), (relB!, tool), (ext, tool), (addr, pill)] as [(NSView, NSView)] { v.translatesAutoresizingMaskIntoConstraints = false; p.addSubview(v) }
    lineW = line.widthAnchor.constraint(equalToConstant: 0); drawerW = drawer.widthAnchor.constraint(equalToConstant: 0); toolH = tool.heightAnchor.constraint(equalToConstant: 34)
    func pin(_ a: [NSLayoutConstraint]) { NSLayoutConstraint.activate(a) }
    pin([bar.topAnchor.constraint(equalTo: root.topAnchor), bar.leadingAnchor.constraint(equalTo: root.leadingAnchor), bar.trailingAnchor.constraint(equalTo: root.trailingAnchor), bar.heightAnchor.constraint(equalToConstant: 34),
      tool.topAnchor.constraint(equalTo: bar.bottomAnchor), tool.leadingAnchor.constraint(equalTo: hold.leadingAnchor), tool.trailingAnchor.constraint(equalTo: root.trailingAnchor), toolH,
      edge.topAnchor.constraint(equalTo: tool.bottomAnchor), edge.leadingAnchor.constraint(equalTo: hold.leadingAnchor), edge.trailingAnchor.constraint(equalTo: root.trailingAnchor), edge.heightAnchor.constraint(equalToConstant: 1)])
    pin([drawer.topAnchor.constraint(equalTo: bar.bottomAnchor), drawer.leadingAnchor.constraint(equalTo: root.leadingAnchor), drawer.bottomAnchor.constraint(equalTo: root.bottomAnchor), drawerW,
      side.leadingAnchor.constraint(equalTo: drawer.trailingAnchor), side.topAnchor.constraint(equalTo: bar.bottomAnchor), side.bottomAnchor.constraint(equalTo: root.bottomAnchor), side.widthAnchor.constraint(equalToConstant: 1),
      hold.topAnchor.constraint(equalTo: edge.bottomAnchor), hold.leadingAnchor.constraint(equalTo: side.trailingAnchor), hold.trailingAnchor.constraint(equalTo: root.trailingAnchor), hold.bottomAnchor.constraint(equalTo: root.bottomAnchor),
      line.topAnchor.constraint(equalTo: edge.topAnchor), line.leadingAnchor.constraint(equalTo: hold.leadingAnchor), line.heightAnchor.constraint(equalToConstant: 2), lineW])
    pin([backB.leadingAnchor.constraint(equalTo: tool.leadingAnchor, constant: 6), fwdB.leadingAnchor.constraint(equalTo: backB.trailingAnchor, constant: 2), relB.leadingAnchor.constraint(equalTo: fwdB.trailingAnchor, constant: 2),
      pill.leadingAnchor.constraint(equalTo: relB.trailingAnchor, constant: 8), pill.trailingAnchor.constraint(equalTo: ext.leadingAnchor, constant: -8), ext.trailingAnchor.constraint(equalTo: tool.trailingAnchor, constant: -6), pill.topAnchor.constraint(equalTo: tool.topAnchor, constant: 1), pill.heightAnchor.constraint(equalToConstant: 26),
      addr.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 10), addr.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -10), addr.centerYAnchor.constraint(equalTo: pill.centerYAnchor)] + [backB!, fwdB!, relB!, ext].map { $0.centerYAnchor.constraint(equalTo: pill.centerYAnchor) })
    panel.contentView = root
    panel.onKey = { [weak self] k in self?.key(k) ?? false }
    panel.onUse = { [weak self] in self?.claim() }; panel.initialFirstResponder = nil; panel.autorecalculatesKeyViewLoop = false; openAny(url)
    watch(); server = Server(self)
    Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.place() }
  }
  func hint(_ s: String) { addr.placeholderAttributedString = NSAttributedString(string: s, attributes: [.foregroundColor: theme["dim"], .font: NSFont.systemFont(ofSize: 11.5)]) }
  func key(_ k: String) -> Bool {
    switch k {
    case "l": finding = false; showTool(); panel.makeFirstResponder(addr); case "f": find(); case "t": newTab(); case "w": shut(at); case "r": web.reload(); case "b": toggleFiles(); case "p": drawerOpen(true); panel.makeFirstResponder(drawer); drawer.evaluateJavaScript("find()")
    case "[": web.goBack(); case "]": web.goForward(); case "{": select((at + tabs.count - 1) % tabs.count); case "}": select((at + 1) % tabs.count)
    case "=", "+": web.pageZoom += 0.1; case "-": web.pageZoom = max(0.3, web.pageZoom - 0.1); case "0": web.pageZoom = zoom
    case "1"..."9": let i = k == "9" ? tabs.count - 1 : Int(k)! - 1; if i < tabs.count { select(i) }
    default: return false }
    return true
  }

  // ---- 탭
  func style(_ c: WKWebViewConfiguration) {
    let bg = theme.c["surface"]!, css = "::-webkit-scrollbar{width:12px!important;height:12px!important;background-color:\(bg)!important}::-webkit-scrollbar-track,::-webkit-scrollbar-track-piece,::-webkit-scrollbar-corner{background-color:\(bg)!important}::-webkit-scrollbar-thumb{background-color:\(theme.c["input"] ?? theme.c["raised"]!)!important;border-radius:6px!important;border:3px solid \(bg)!important}"
    c.userContentController.addUserScript(WKUserScript(source: "(()=>{const s=document.createElement('style');s.textContent='\(css)';document.documentElement.append(s)})()", injectionTime: .atDocumentEnd, forMainFrameOnly: false))
    c.preferences.setValue(true, forKey: "developerExtrasEnabled")
  }
  func webConfig() -> WKWebViewConfiguration { let c = WKWebViewConfiguration(); style(c); c.applicationNameForUserAgent = "Version/26.0 Safari/605.1.15"; return c }
  func make(_ c: WKWebViewConfiguration) -> WKWebView { let w = WKWebView(frame: .zero, configuration: c); w.navigationDelegate = self; w.uiDelegate = self; w.allowsBackForwardNavigationGestures = true; w.pageZoom = zoom; w.underPageBackgroundColor = theme["background"]; return w }
  func local(_ page: String) -> WKWebView {
    let c = WKWebViewConfiguration(); style(c); c.setURLSchemeHandler(pages, forURLScheme: "pane"); c.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "pb")
    let vars = theme.c.map { "--\($0.key):\($0.value)" }.joined(separator: ";")
    c.userContentController.addUserScript(WKUserScript(source: "document.documentElement.style.cssText='\(vars);color-scheme:dark'", injectionTime: .atDocumentStart, forMainFrameOnly: true))
    let w = make(c); w.setValue(false, forKey: "drawsBackground"); w.load(URLRequest(url: URL(string: "pane://ui/" + page)!)); return w
  }
  @discardableResult func add(_ t: Tab, _ show: Bool = true) -> Tab {
    let i = tabs.isEmpty ? 0 : at + 1; tabs.insert(t, at: i); t.web.translatesAutoresizingMaskIntoConstraints = false; t.web.isHidden = true; hold.addSubview(t.web)
    NSLayoutConstraint.activate([t.web.topAnchor.constraint(equalTo: hold.topAnchor), t.web.leadingAnchor.constraint(equalTo: hold.leadingAnchor), t.web.trailingAnchor.constraint(equalTo: hold.trailingAnchor), t.web.bottomAnchor.constraint(equalTo: hold.bottomAnchor)])
    let up: () -> Void = { [weak self, weak t] in guard let s = self, let t = t else { return }; s.drawTabs(); if s.tabs.indices.contains(s.at), s.tab === t { s.sync() } }
    t.obs = [t.web.observe(\.title) { _, _ in up() }, t.web.observe(\.url) { _, _ in up() }, t.web.observe(\.canGoBack) { _, _ in up() }, t.web.observe(\.canGoForward) { _, _ in up() }, t.web.observe(\.estimatedProgress) { _, _ in up() }]
    let b = TabButton(frame: .zero); b.pick = { [weak self, weak t] in if let s = self, let i = s.tabs.firstIndex(where: { $0 === t }) { s.select(i) } }; b.shut = { [weak self, weak t] in if let s = self, let i = s.tabs.firstIndex(where: { $0 === t }) { s.shut(i) } }
    buttons.insert(b, at: i); if show || tabs.count == 1 { select(i) } else { if i <= at { at += 1 }; drawTabs() }
    return t
  }
  func select(_ i: Int) { finding = false; at = i; web.isHidden = false; panel.makeFirstResponder(web)  // 숨기기 전에 옮겨야 주소창이 선택되지 않는다
    for (j, t) in tabs.enumerated() where j != i { t.web.isHidden = true }; drawTabs(); sync(); showTool(); if let f = tab.file { reveal(f) } }
  func shut(_ i: Int) {
    if tabs.count == 1 { NSApp.terminate(nil); return }
    let t = tabs.remove(at: i); buttons.remove(at: i); t.obs = []; t.web.stopLoading(); t.web.removeFromSuperview(); if at > i || at >= tabs.count { at -= 1 }; select(at)
  }
  func drawTabs() { for (i, b) in buttons.enumerated() { let t = tabs[i]; b.on = i == at; b.label.stringValue = t.title; b.toolTip = t.file.map(files.short) ?? t.web.url?.absoluteString
      if let c = t.icon { b.icon.image = c; b.icon.contentTintColor = nil } else { b.icon.image = NSImage(systemSymbolName: t.file == nil ? "globe" : "doc.text", accessibilityDescription: nil); b.icon.contentTintColor = theme[t.file == nil ? "accent" : "ansi4"] } }
    bar.set(buttons) }
  func sync() {
    backB.isEnabled = web.canGoBack; fwdB.isEnabled = web.canGoForward; if !editing { addr.alignment = .center; addr.stringValue = webAddress(full: false) }
    lineW.constant = tab.file != nil || web.estimatedProgress >= 1 || !web.isLoading ? 0 : hold.bounds.width * web.estimatedProgress
    print("\u{1b}]0;\(tab.title.filter { !$0.unicodeScalars.contains { $0.value < 32 } })\u{07}", terminator: ""); fflush(stdout)
  }
  func showTool() { toolH.constant = tab.file == nil || finding ? 34 : 0 }
  func webAddress(full: Bool) -> String { guard let u = web.url, u.scheme != "about", u.scheme != "pane" else { return "" }; if u.isFileURL { return files.short(u.path) }; return full ? u.absoluteString : (u.host ?? "") + (u.port.map { ":\($0)" } ?? "") + (u.path == "/" ? "" : u.path) }
  @objc func newTab() { add(Tab(make(webConfig()), nil)); finding = false; panel.makeFirstResponder(addr) }
  // 주소, 검색어, 파일(뒤에 :줄번호 가능)을 알맞은 탭으로 연다
  func openAny(_ s: String, line n: Int = 0) {
    var p = s, n = n; if p.hasPrefix("file://"), let u = URL(string: p) { p = u.path }
    if p.hasPrefix("/") || p.hasPrefix("~/") {
      p = (p as NSString).expandingTildeInPath
      if !FileManager.default.fileExists(atPath: p), let r = p.range(of: ":[0-9]+(:[0-9]+)?$", options: .regularExpression) { n = Int(p[r].split(separator: ":")[0]) ?? 0; p.removeSubrange(r) }
      return openFile(p, n) }
    guard let u = resolve(s) else { if tabs.isEmpty { newTab(); drawerOpen(true) }; return }
    if let i = tabs.firstIndex(where: { $0.file == nil && $0.web.url == u }) { select(i); web.reload(); return }
    if tabs.isEmpty || tab.file != nil || (web.url != nil && web.url?.scheme != "about") { add(Tab(make(webConfig()), nil)) }
    tab.typed = nil; web.load(URLRequest(url: u))
  }
  func openFile(_ p: String, _ n: Int = 0) {
    var d: ObjCBool = false; if FileManager.default.fileExists(atPath: p, isDirectory: &d), d.boolValue { if tabs.isEmpty { newTab() }; drawerOpen(true); return }
    if ["png", "jpg", "jpeg", "gif", "webp", "svg", "ico", "heic", "bmp", "pdf", "html", "htm", "mp4", "mov", "mp3", "m4a", "wav"].contains((p as NSString).pathExtension.lowercased()) {
      let u = URL(fileURLWithPath: p); if let i = tabs.firstIndex(where: { $0.web.url == u }) { select(i); web.reload(); return }
      add(Tab(make(webConfig()), nil)).web.loadFileURL(u, allowingReadAccessTo: u.deletingLastPathComponent()); return }
    if let i = tabs.firstIndex(where: { $0.file == p }) { select(i); if n > 0 { web.evaluateJavaScript("jump(\(n))") }; return }
    var c = URLComponents(string: "code.html")!; c.queryItems = [URLQueryItem(name: "path", value: p), URLQueryItem(name: "line", value: "\(n)")]; c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    add(Tab(local(c.string!), p))
  }

  // ---- 파일 목록
  @objc func toggleFiles() { drawerOpen(drawer.isHidden) }
  func drawerOpen(_ on: Bool) { if !on, !tabs.isEmpty, !drawer.isHidden, !editing { panel.makeFirstResponder(web) }; drawer.isHidden = !on; drawerW.constant = on ? min(230, max(150, panel.frame.width * 0.36)) : 0; filesB.contentTintColor = theme[on ? "accent" : "muted"]; if on { drawer.evaluateJavaScript("refresh()"); if !tabs.isEmpty, let f = tab.file { reveal(f) } } }
  func reveal(_ f: String) { if !drawer.isHidden { drawer.callAsyncJavaScript("await reveal(p)", arguments: ["p": files.short(f)], in: nil, in: .page) } }
  @objc func wide() { bg.async { let id = text(run([NSHomeDirectory() + "/.local/bin/herdr-app", "ls"])); guard let o = try? JSONSerialization.jsonObject(with: Data(id.utf8)) as? Node else { return }
    for s in o["spaces"] as? [Node] ?? [] { for t in s["tabs"] as? [Node] ?? [] { for x in t["terminals"] as? [Node] ?? [] where x["terminal"] as? String == myTerm { _ = run([NSHomeDirectory() + "/.local/bin/herdr-app", "do", "pane.zoom", "{\"pane\":\"\(x["pane"] as? String ?? "")\"}"]) } } } } }
  func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
    guard m.frameInfo.isMainFrame, m.frameInfo.request.url?.scheme == "pane", let q = m.body as? Node, let op = q["op"] as? String else { return replyHandler(nil, "거절됨") }
    let p = q["path"] as? String ?? ""
    let work: (@escaping () -> Any) -> Void = { f in self.io.async { let v = f(); DispatchQueue.main.async { replyHandler(v, nil) } } }
    switch op {
    case "ls": work { self.files.ls(p) }
    case "files": work { self.files.files() }
    case "status": work { self.files.status() }
    case "read": let sig = q["sig"] as? String; work { self.files.read(p, sig) }
    case "open": openFile(files.full(p)); replyHandler(true, nil)
    case "copy": NSPasteboard.general.clearContents(); NSPasteboard.general.setString(files.short(files.full(p)), forType: .string); replyHandler(true, nil)
    case "finder": NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: files.full(p))]); replyHandler(true, nil)
    default: replyHandler(nil, "모르는 명령") }
  }

  // ---- 주소창
  @objc func back() { web.goBack() }
  @objc func fwd() { web.goForward() }
  @objc func reload() { web.reload() }
  @objc func external() { if let u = web.url, u.scheme != "about" { NSWorkspace.shared.open(u) } }
  func find() { finding = true; showTool(); hint("이 페이지에서 찾기"); panel.makeFirstResponder(addr); addr.stringValue = ""; addr.currentEditor()?.string = "" }
  func controlTextDidEndEditing(_ n: Notification) { editing = false; finding = false; hint("주소 또는 검색어"); pill.layer?.borderColor = theme["border"].cgColor; showTool(); sync() }
  func control(_ c: NSControl, textView t: NSTextView, doCommandBy s: Selector) -> Bool {
    if s == #selector(NSResponder.insertNewline(_:)) { let q = t.string
      if finding { let f = WKFindConfiguration(); f.wraps = true; web.find(q, configuration: f) { [weak self] r in self?.pill.layer?.borderColor = theme[r.matchFound ? "accent" : "ansi1"].cgColor }; return true }
      panel.makeFirstResponder(web); if q.hasPrefix("/") || q.hasPrefix("~/") { openAny(q) } else if let u = resolve(q) { tab.typed = q; web.load(URLRequest(url: u)) }; return true }
    if s == #selector(NSResponder.cancelOperation(_:)) { panel.makeFirstResponder(web); return true }; return false }

  // ---- 웹페이지가 부르는 것들
  func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? { add(Tab(make(c), nil)).web }
  func webViewDidClose(_ w: WKWebView) { if tabs.count > 1, let i = tabs.firstIndex(where: { $0.web === w }) { shut(i) } }
  func webView(_ w: WKWebView, didFinish n: WKNavigation!) { log("loaded \(w.title ?? "")"); guard let t = tabs.first(where: { $0.web === w }), t.file == nil, let u = w.url, u.scheme?.hasPrefix("http") == true, let h = u.host, t.iconFor != h else { return }
    t.iconFor = h; t.icon = nil
    w.callAsyncJavaScript("const l=[...document.querySelectorAll('link[rel~=icon]')].find(l=>!/svg/.test(l.type+l.href));return l?l.href:new URL('/favicon.ico',location.href).href", arguments: [:], in: nil, in: .defaultClient) { [weak self, weak t] r in
      guard case .success(let v) = r, let s = v as? String, let u = URL(string: s), u.scheme?.hasPrefix("http") == true else { return }
      URLSession(configuration: .ephemeral).dataTask(with: u) { d, _, _ in guard let d = d, let i = NSImage(data: d), i.isValid else { return }; DispatchQueue.main.async { if t?.iconFor == h { t?.icon = i; self?.drawTabs() } } }.resume() } }
  func ask(_ m: String, _ cancel: Bool, _ input: String? = nil, _ done: @escaping (Bool, String?) -> Void) {
    let a = NSAlert(); a.messageText = web.url?.host ?? ""; a.informativeText = m; a.addButton(withTitle: "확인"); if cancel { a.addButton(withTitle: "취소") }
    let f = input.map { v -> NSTextField in let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24)); f.stringValue = v; a.accessoryView = f; return f }
    a.beginSheetModal(for: panel) { done($0 == .alertFirstButtonReturn, f?.stringValue) }
  }
  func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler h: @escaping () -> Void) { ask(m, false) { _, _ in h() } }
  func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler h: @escaping (Bool) -> Void) { ask(m, true) { ok, _ in h(ok) } }
  func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt m: String, defaultText t: String?, initiatedByFrame f: WKFrameInfo, completionHandler h: @escaping (String?) -> Void) { ask(m, true, t ?? "") { ok, s in h(ok ? s : nil) } }
  func webView(_ w: WKWebView, runOpenPanelWith p: WKOpenPanelParameters, initiatedByFrame f: WKFrameInfo, completionHandler h: @escaping ([URL]?) -> Void) {
    let o = NSOpenPanel(); o.allowsMultipleSelection = p.allowsMultipleSelection; o.canChooseDirectories = p.allowsDirectories; o.beginSheetModal(for: panel) { h($0 == .OK ? o.urls : nil) } }
  func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler h: @escaping (WKNavigationActionPolicy) -> Void) {
    if w === drawer || tabs.contains(where: { $0.web === w && $0.file != nil }) { return h(a.request.url?.scheme == "pane" ? .allow : .cancel) }
    h(a.shouldPerformDownload ? .download : .allow) }
  func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler h: @escaping (WKNavigationResponsePolicy) -> Void) {
    let att = (r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") ?? false; h(att || !r.canShowMIMEType ? .download : .allow) }
  func webView(_ w: WKWebView, navigationAction a: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
  func webView(_ w: WKWebView, navigationResponse r: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }
  func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename n: String, completionHandler h: @escaping (URL?) -> Void) {
    let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0], base = (n as NSString).lastPathComponent as NSString; var u = dir.appendingPathComponent(base as String), i = 1
    while FileManager.default.fileExists(atPath: u.path) { u = dir.appendingPathComponent("\(base.deletingPathExtension) (\(i))" + (base.pathExtension.isEmpty ? "" : "." + base.pathExtension)); i += 1 }
    saved = u; h(u) }
  func downloadDidFinish(_ d: WKDownload) { if let u = saved { log("downloaded \(u.path)"); NSWorkspace.shared.activateFileViewerSelecting([u]) } }
  func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
    let c = (e as NSError).code; if c == NSURLErrorCancelled || (e as NSError).domain == "WebKitErrorDomain" { return }
    let t = tabs.first { $0.web === w }
    if let q = t?.typed, !q.contains("://"), c == NSURLErrorCannotFindHost || c == NSURLErrorDNSLookupFailed { t?.typed = nil; w.load(URLRequest(url: searchURL(q))); return }
    let m = e.localizedDescription.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
    w.loadHTMLString("<body style='background:\(theme.c["background"]!);color:\(theme.c["muted"]!);font:15px -apple-system;display:grid;place-items:center;height:90vh'><p>페이지를 열지 못했습니다. \(m)</p>", baseURL: nil)
  }

  // ---- Herdr 칸에 맞추기. 상태는 0.2초마다 별도 줄에서 읽는다
  func watch() { let host = hostSize; bg.async { let st = herdrStatus(), p = st.flatMap { host.width > 0 ? myPlace(host, $0) : nil }
    let f = st.flatMap(live).flatMap { $0["windows"] as? [Node] }.map { $0.map { CGRect(x: num($0["x"]) ?? 0, y: num($0["y"]) ?? 0, width: num($0["w"]) ?? 0, height: num($0["h"]) ?? 0) } }
    DispatchQueue.main.async { self.status = st; self.spot = p; self.floats = f; self.place(); self.follow(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.watch() } } } }
  // 브라우저를 쓰기 시작하면 Herdr의 선택 테두리도 이 칸으로 옮긴다
  func claim() {
    guard shown, let p = spot, !p.pane.isEmpty, status?["focused_pane"] as? String != p.pane, Date().timeIntervalSince(claimed) > 0.5 else { return }
    claimed = Date(); bg.async { _ = run([NSHomeDirectory() + "/.local/bin/herdr-app", "do", "pane.focus", "{\"terminal\":\"\(myTerm)\"}"]) } }
  // 반대로 Herdr에서 선택이 바뀌면 키보드 입력도 따라간다
  func follow() {
    guard shown, let p = spot, !p.pane.isEmpty, let now = status?["focused_pane"] as? String else { focused = nil; return }
    let was = focused; focused = now == p.pane; if was == focused || was == nil && focused == false { return }
    if focused == true { if !panel.isKeyWindow, NSWorkspace.shared.frontmostApplication?.localizedName == "Herdr" { panel.makeKey() } }
    else if panel.isKeyWindow, panel.attachedSheet == nil { panel.orderOut(nil); panel.orderFrontRegardless() } }
  func covered(_ r: CGRect) -> Bool {
    let o = (status?["overlays"] as? [Any] ?? []).filter { !"\($0)".contains("toast") }; if o.isEmpty { return false }
    if let f = floats, o.count == f.count, o.allSatisfy({ $0 as? String == "layout" }) { return f.contains { $0.intersects(r) } }  // 떠 있는 카드는 겹칠 때만
    return true }
  func place() {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [Node] ?? []
    let me = Int(getpid()); var above: [CGRect] = [], host: CGRect?
    for w in list where (w[kCGWindowLayer as String] as? Int) == 0 && (w[kCGWindowOwnerPID as String] as? Int) != me {
      guard let d = w[kCGWindowBounds as String], let r = CGRect(dictionaryRepresentation: d as! CFDictionary) else { continue }
      let owner = w[kCGWindowOwnerName as String] as? String
      if owner == "Herdr" { if r.height > 200 { host = r; break } } else if owner != "universalAccessAuthWarn" && owner != "PaneBrowser" { above.append(r) }
    }
    guard let h = host else { hide(); return }
    hostSize = h.size
    if h != lastHost { lastHost = h; still = 0; hide(); return }  // 창이 움직이는 동안은 숨긴다
    still += 1; if still < 3 { return }
    guard let p = spot, p.tab == status?["tab"] as? String, !covered(p.rect), p.rect.width > 80, p.rect.height > 80 else { hide(); return }
    let q = p.rect.offsetBy(dx: h.minX, dy: h.minY)  // Herdr의 테두리를 덮지 않게 안쪽으로 맞춘다
    let cg = CGRect(x: ceil(q.minX), y: ceil(q.minY), width: floor(q.maxX) - ceil(q.minX), height: floor(q.maxY) - ceil(q.minY))
    if above.contains(where: { $0.intersects(cg) }) { hide(); return }
    let f = NSRect(x: cg.minX, y: NSScreen.screens[0].frame.height - cg.maxY, width: cg.width, height: cg.height)
    if f != last { last = f; panel.setFrame(f, display: true); if !drawer.isHidden { drawerOpen(true) }; log("frame \(cg)") }
    if !shown { shown = true; log("show"); panel.orderFrontRegardless(); if !editing { panel.makeFirstResponder(web) } }
  }
  func hide() { if shown { shown = false; log("hide"); panel.orderOut(nil) } }
  func applicationWillTerminate(_ n: Notification) { server?.stop() }
  // 점검용: 창 전체 모습을 그림으로 저장한다
  func picture(_ path: String, _ done: @escaping (Bool) -> Void) {
    guard let v = panel.contentView else { return done(false) }; v.layoutSubtreeIfNeeded(); guard let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return done(false) }; v.cacheDisplay(in: v.bounds, to: r)
    var left = [web] + (drawer.isHidden ? [] : [drawer!])
    func next() { guard let w = left.popLast() else { done((try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))) != nil); return }
      w.takeSnapshot(with: nil) { i, _ in NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); i?.draw(in: w.convert(w.bounds, to: v)); NSGraphicsContext.restoreGraphicsState(); next() } }
    next()
  }
}
