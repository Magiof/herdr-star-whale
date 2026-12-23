// 고래 그림책 만들기: book <whale.dat>  크기마다 헤엄 48장을 찍어 눌러 담는다
import Foundation

let FRAMES = 48, SCALES = [0.62, 0.72, 0.82, 0.94, 1.08, 1.24]
func le<T>(_ v: [T]) -> Data { v.withUnsafeBufferPointer { Data(buffer: $0) } }
func swap(_ c: UInt32) -> UInt32 { 0xff000000 | (c & 255) << 16 | c & 0xff00 | c >> 16 & 255 }

@main struct Book { static func main() throws {
  var all = [Data?](repeating: nil, count: SCALES.count); let lock = NSLock()
  DispatchQueue.concurrentPerform(iterations: SCALES.count) { n in
    let k = SCALES[n], w = Int(470 * k), h = Int(216 * k), ox = 152 * k, oy = 12 * k; var ink: [UInt32: UInt8] = [:], order: [UInt32] = [0], marks: [Int16] = [], offs: [UInt32] = [0], body = Data(), top = h, bottom = 0, count = 0
    for f in 0..<FRAMES {
      let (s, m) = grand(Double(f) / Double(FRAMES), w: w, h: h, scale: k, ox, oy); count = m.count; for q in m { marks += [Int16(q.0), Int16(q.1)] }
      var d = [UInt8](repeating: 0, count: w * h); for i in 0..<(w * h) where s.px[i] != 0 { let c = s.px[i] & 0xffffff; if let q = ink[c] { d[i] = q } else { ink[c] = UInt8(order.count); d[i] = UInt8(order.count); order.append(swap(c)) }; top = min(top, i / w); bottom = max(bottom, i / w) }
      var z = [UInt8](repeating: 0, count: w * h + 1024), len = uLongf(z.count); compress2(&z, &len, d, uLong(d.count), 9); body.append(contentsOf: z[0..<Int(len)]); offs.append(UInt32(body.count))
    }
    let sink = bottom + 1 - Int(13 * k); var out = le([Int32(FRAMES), Int32(w), Int32(h), Int32(order.count), Int32(count), Int32(top), Int32(sink), 0]); out.append(le(order + [UInt32](repeating: 0, count: 256 - order.count))); out.append(le(marks)); out.append(le(offs)); out.append(body)
    lock.withLock { all[n] = out; print("배율 \(k): \(w)×\(h) 점, 보이는 높이 \(sink - top)점, 색 \(order.count), \(out.count / 1024)KB") }
  }
  var head: [Int32] = [0x4c414857, Int32(SCALES.count)], at = 8 + SCALES.count * 8; for d in all { head += [Int32(at), Int32(d!.count)]; at += d!.count }
  var file = le(head); for d in all { file.append(d!) }; try file.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic); print("모두 \(file.count / 1024)KB")
} }
