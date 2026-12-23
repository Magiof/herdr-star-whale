// 이 컴퓨터에서 도는 Claude 세션을 살펴본다. 상태 파일만 가볍게 읽고, 아무것도 저장하거나 보내지 않는다.
import Foundation

struct Session: Equatable { var id: String, name: String, folder: String, busy: Bool, asking: Bool }

/// 세션 기록의 끝부분만 이어 읽어, 답을 기다리는 물음이 있는지 본다.
private struct Tail {
  var offset: UInt64 = 0, open: Set<String> = [], rest = Data(), path = ""
  private static let kinds = [Data(#""AskUserQuestion""#.utf8), Data(#""ExitPlanMode""#.utf8)], said = Data(#""type":"assistant""#.utf8), human = Data(#""origin":{"kind":"human""#.utf8)
  mutating func read() {
    guard let f = FileHandle(forReadingAtPath: path), let end = try? f.seekToEnd() else { return }
    defer { try? f.close() }
    if end < offset { offset = 0; open = []; rest = Data() }
    var skip = false; if offset == 0, end > 1_500_000 { offset = end - 1_500_000; skip = true }
    guard end > offset, (try? f.seek(toOffset: offset)) != nil, let d = try? f.readToEnd() else { return }
    offset += UInt64(d.count); rest.append(d); var from = rest.startIndex
    while let cut = rest[from...].firstIndex(of: 10) { if !skip { take(rest[from..<cut]) }; skip = false; from = cut + 1 }
    rest = Data(rest[from...])
  }
  private mutating func take(_ line: Data) {
    if Tail.kinds.contains(where: { line.range(of: $0) != nil }), line.range(of: Tail.said) != nil, let j = try? JSONSerialization.jsonObject(with: line) as? [String: Any], j["isSidechain"] as? Bool != true {
      for c in (j["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? [] where c["type"] as? String == "tool_use" && ["AskUserQuestion", "ExitPlanMode"].contains(c["name"] as? String ?? "") { if let id = c["id"] as? String { open.insert(id) } }
      return
    }
    if open.isEmpty { return }
    if line.range(of: Tail.human) != nil { open = []; return }
    open = open.filter { line.range(of: Data("\"tool_use_id\":\"\($0)\"".utf8)) == nil }
  }
}

final class Claude {
  var onChange: ([Session]) -> Void = { _ in }, onFinish: () -> Void = {}, onCommits: (Int) -> Void = { _ in }
  private(set) var sessions: [Session] = []
  private var tails: [String: Tail] = [:], timer: DispatchSourceTimer?, counted = Date.distantPast, counting = false
  private let home = NSHomeDirectory(), desk = DispatchQueue(label: "claude", qos: .utility)

  func start() { let t = DispatchSource.makeTimerSource(queue: desk); t.schedule(deadline: .now(), repeating: 2, leeway: .milliseconds(500)); t.setEventHandler { [weak self] in self?.look() }; t.resume(); timer = t }

  private func look() {
    let dir = "\(home)/.claude/sessions"; var next: [Session] = []
    for n in ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).sorted() where n.hasSuffix(".json") {      // 이름이 .json으로 끝나는 상태 파일만 연다
      guard let d = FileManager.default.contents(atPath: "\(dir)/\(n)"), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let id = j["sessionId"] as? String, let pid = (j["pid"] as? NSNumber)?.int32Value, kill(pid, 0) == 0 || errno == EPERM else { continue }
      let state = (j["status"] as? String ?? "").lowercased(), wait = ["wait", "block", "input", "permission", "attention"].contains { state.contains($0) }, busy = ["busy", "working", "running"].contains(state)
      var asking = wait; if busy { asking = open(id) }
      next.append(Session(id: id, name: (j["name"] as? String ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " "), folder: j["cwd"] as? String ?? "", busy: busy && !asking, asking: asking))
    }
    tails = tails.filter { k, _ in next.contains { $0.id == k } }
    let before = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), ended = next.contains { !$0.busy && !$0.asking && before[$0.id]?.busy == true }
    if next != sessions { sessions = next; DispatchQueue.main.async { self.onChange(next) } }
    if ended { DispatchQueue.main.async { self.onFinish() } }
    if Date().timeIntervalSince(counted) > (ended ? 5 : 300) { count() }
  }
  private func open(_ id: String) -> Bool {
    var t = tails[id] ?? Tail()
    if t.path.isEmpty { let root = "\(home)/.claude/projects"; for f in (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? [] where FileManager.default.fileExists(atPath: "\(root)/\(f)/\(id).jsonl") { t.path = "\(root)/\(f)/\(id).jsonl"; break } }
    if !t.path.isEmpty { t.read() }; tails[id] = t; return !t.open.isEmpty
  }

  /// 세션이 열린 저장소에서 오늘 내가 남긴 커밋을 센다. 읽기만 한다.
  private func count() {
    counted = Date(); var roots = Set<String>()
    for s in sessions { var p = s.folder; while p.count > 1 { if FileManager.default.fileExists(atPath: p + "/.git") { roots.insert(p); break }; p = (p as NSString).deletingLastPathComponent } }
    var all = Set<String>(); for r in roots { guard let me = git(r, ["config", "user.email"]), !me.isEmpty else { continue }; all.formUnion((git(r, ["log", "--since=midnight", "--no-merges", "--fixed-strings", "--author=\(me)", "-60", "--format=%H"]) ?? "").split(separator: "\n").map(String.init)) }
    let n = all.count; DispatchQueue.main.async { self.onCommits(n) }
  }
  private func git(_ root: String, _ args: [String]) -> String? {
    let p = Process(), out = Pipe(); p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.arguments = ["--no-optional-locks", "-C", root] + args; p.standardInput = FileHandle.nullDevice; p.standardOutput = out; p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return nil }; let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return p.terminationStatus == 0 ? String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) : nil
  }
}
