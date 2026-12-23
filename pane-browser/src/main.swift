import Cocoa
if CommandLine.arguments.count > 2, CommandLine.arguments[1] == "--resolve" { for a in CommandLine.arguments.dropFirst(2) { print(a, "->", resolve(a)?.absoluteString ?? "nil") }; exit(0) }
if CommandLine.arguments.count > 3, CommandLine.arguments[1] == "--place" { print(herdrStatus().flatMap { myPlace(CGSize(width: Double(CommandLine.arguments[2])!, height: Double(CommandLine.arguments[3])!), $0) } as Any); exit(0) }
signal(SIGHUP, SIG_DFL)
var raw = termios(); tcgetattr(0, &raw); cfmakeraw(&raw); raw.c_lflag |= tcflag_t(ISIG); tcsetattr(0, TCSANOW, &raw)
print("\u{1b}[?25l\u{1b}[2J", terminator: ""); fflush(stdout)
let src = DispatchSource.makeReadSource(fileDescriptor: 0, queue: .main)
src.setEventHandler { var b = [UInt8](repeating: 0, count: 4096); if read(0, &b, 4096) <= 0 { exit(0) } }
src.resume()
let app = NSApplication.shared;  let d = App(); app.delegate = d; app.setActivationPolicy(.accessory); app.run()
