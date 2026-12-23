import Cocoa
import WebKit
let helperJS = """
const vis=e=>{const r=e.getBoundingClientRect(),s=getComputedStyle(e);return r.width>0&&r.height>0&&s.visibility!=='hidden'&&s.display!=='none'};
const find=k=>{const e=/^@?e\\d+$/.test(k)?(window.__pb||[])[+k.replace(/\\D/g,'')]:document.querySelector(k);if(!e||!e.isConnected)throw new Error('요소를 찾지 못했습니다: '+k);return e};
const name=e=>(e.getAttribute('aria-label')||(e.labels&&e.labels[0]&&e.labels[0].innerText)||e.innerText||e.placeholder||e.title||e.alt||e.name||'').trim().replace(/\\s+/g,' ').slice(0,80);
"""
let ops: [String: String] = [
  "eval": "return await (0,eval)(js)",
  "text": "return document.body.innerText",
  "snapshot": helperJS + "window.__pb=[];const o=[];for(const e of document.querySelectorAll('a[href],button,input,select,textarea,summary,[role=button],[role=link],[role=tab],[role=checkbox],[role=menuitem],[contenteditable=true],[onclick]')){if(!vis(e))continue;const i=window.__pb.push(e)-1;let t=(e.getAttribute('role')||e.tagName.toLowerCase())+(e.type&&e.tagName=='INPUT'?':'+e.type:'');let v=e.type=='password'?'':(e.type=='checkbox'||e.type=='radio')?(e.checked?' [checked]':''):('value' in e&&e.value&&e.tagName!='BUTTON'?' = '+String(e.value).slice(0,60):'');o.push('@e'+i+' '+t+' '+JSON.stringify(name(e))+v+(e.disabled?' [disabled]':''))}return document.title+'\\n'+location.href+'\\n'+o.join('\\n')",
  "click": helperJS + "const e=find(target);e.scrollIntoView({block:'center'});e.focus&&e.focus();e.click();return 'ok'",
  "fill": helperJS + "const e=find(target);e.scrollIntoView({block:'center'});e.focus();if(e.isContentEditable){e.textContent=value}else{const p=e.tagName=='TEXTAREA'?HTMLTextAreaElement:e.tagName=='SELECT'?HTMLSelectElement:HTMLInputElement;Object.getOwnPropertyDescriptor(p.prototype,'value').set.call(e,value)}e.dispatchEvent(new Event('input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}));return 'ok'",
]
final class Server {
  let path: String, src: DispatchSourceRead
  init?(_ app: App) {
    let dir = NSHomeDirectory() + "/.local/state/pane-browser"; try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    guard !myTerm.isEmpty else { return nil }
    path = dir + "/\(myTerm.replacingOccurrences(of: "/", with: "_")).sock"; unlink(path); let fd = socket(AF_UNIX, SOCK_STREAM, 0); var a = unixAddr(path)
    guard withUnsafePointer(to: &a, { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }) == 0, listen(fd, 8) == 0 else { return nil }
    chmod(path, 0o600); src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .global())
    src.setEventHandler { [weak app] in let c = accept(fd, nil, nil); guard c >= 0 else { return }
      var on: Int32 = 1; setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &on, 4); var tv = timeval(tv_sec: 5, tv_usec: 0); setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
      DispatchQueue.global().async { var d = Data(), b = [UInt8](repeating: 0, count: 65536)
        while !d.contains(10) { let n = read(c, &b, b.count); if n <= 0 { break }; d.append(contentsOf: b[0..<n]) }
        let q = (try? JSONSerialization.jsonObject(with: d)) as? Node ?? [:]
        let reply: (Node) -> Void = { r in DispatchQueue.global().async { var o = (try? JSONSerialization.data(withJSONObject: r)) ?? Data("{\"error\":\"답을 JSON으로 만들 수 없습니다\"}".utf8); o.append(10)
          o.withUnsafeBytes { p in var at = 0; while at < p.count { let n = write(c, p.baseAddress! + at, p.count - at); if n <= 0 { break }; at += n } }; close(c) } }
        DispatchQueue.main.async { if let app = app { app.handle(q, reply) } else { reply(["error": "closing"]) } } } }
    src.resume()
  }
  func stop() { unlink(path) }
}
extension App {
  func handle(_ q: Node, _ reply: @escaping (Node) -> Void) {
    let op = q["op"] as? String ?? ""
    switch op {
    case "open": openAny(q["url"] as? String ?? "", line: q["line"] as? Int ?? 0); reply(["result": "ok"])
    case "info": reply(["result": ["url": web.url?.absoluteString ?? "", "title": web.title ?? "", "loading": web.isLoading, "visible": shown, "tab": at + 1, "typing": editing, "key": panel.isKeyWindow, "file": tab.file ?? ""]])
    // 점검용: 주소창에 실제로 쳐서 Enter를 누른 것과 같은 길을 탄다
    case "address": finding = false; showTool(); panel.makeFirstResponder(addr); guard let e = addr.currentEditor() as? NSTextView else { reply(["error": "주소창이 입력 상태가 아닙니다"]); return }
      e.selectAll(nil); e.insertText(q["value"] as? String ?? "", replacementRange: e.selectedRange())
      e.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!); reply(["result": "ok"])
    // 파일 목록에서 이름으로 찾아 맨 위 것을 연다 (화면의 파일 찾기와 같은 길)
    case "find": drawerOpen(true); drawer.callAsyncJavaScript("await find(); const q=document.getElementById('q'); q.value=v; q.oninput(); const r=[...document.querySelectorAll('.r')].slice(0,5).map(x=>x.dataset.p); q.onkeydown({key:'Enter',preventDefault(){}}); q.value=''; draw(); return r.join('\\n')", arguments: ["v": q["value"] as? String ?? ""], in: nil, in: .page) { r in
      switch r { case .success(let v): reply(["result": v]); case .failure(let e): reply(["error": e.localizedDescription]) } }
    // 점검용: ⌘와 함께 키를 누른 것과 같은 길을 탄다. 값은 "글자 키번호"
    case "key": let a = (q["value"] as? String ?? "").split(separator: " ").map(String.init); guard a.count == 2, let k = UInt16(a[1]), let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: a[0], charactersIgnoringModifiers: a[0], isARepeat: false, keyCode: k) else { reply(["error": "예: key \"ㅔ 35\""]); return }
      reply(["result": panel.performKeyEquivalent(with: e) ? "처리됨" : "무시됨"])
    case "use": panel.makeKey(); reply(["result": "ok"])  // 점검용: 클릭해서 쓰기 시작한 것과 같다
    case "tabs": reply(["result": tabs.enumerated().map { "\($0.offset == at ? "*" : " ") \($0.offset + 1)  \($0.element.title)  \($0.element.file.map(files.short) ?? $0.element.web.url?.absoluteString ?? "")" }.joined(separator: "\n")])
    case "tab": let i = (Int(q["n"] as? String ?? "") ?? 0) - 1; if tabs.indices.contains(i) { select(i); reply(["result": "ok"]) } else { reply(["error": "그런 탭이 없습니다"]) }
    case "closetab": reply(["result": "ok"]); shut(at)
    case "files": drawerOpen(q["on"] as? Bool ?? drawer.isHidden); reply(["result": "ok"])
    case "picture": picture(q["path"] as? String ?? "") { reply($0 ? ["result": "ok"] : ["error": "캡처 실패"]) }
    case "back": web.goBack(); reply(["result": "ok"])
    case "forward": web.goForward(); reply(["result": "ok"])
    case "reload": web.reload(); reply(["result": "ok"])
    case "shot": web.takeSnapshot(with: nil) { i, e in
        guard let t = i?.tiffRepresentation, let p = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) else { reply(["error": e?.localizedDescription ?? "캡처 실패"]); return }
        do { try p.write(to: URL(fileURLWithPath: q["path"] as? String ?? "")); reply(["result": "ok"]) } catch { reply(["error": error.localizedDescription]) } }
    default:
      guard var js = ops[op] else { reply(["error": "모르는 명령: \(op)"]); return }
      var args = q; args["op"] = nil; if op == "eval" { js = "return await (\(q["js"] as? String ?? "")\n)"; args = [:] }
      web.callAsyncJavaScript(js, arguments: args, in: nil, in: op == "eval" ? .page : .defaultClient) { r in
        switch r { case .success(let v): reply(["result": JSONSerialization.isValidJSONObject([v]) ? v : "\(v)"])
        case .failure(let e): reply(["error": ((e as NSError).userInfo["WKJavaScriptExceptionMessage"] as? String) ?? e.localizedDescription]) } }
    }
  }
}
