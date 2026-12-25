import AVFoundation
import AppKit
let a = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1]))
let gen = AVAssetImageGenerator(asset: asset)
gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
let H = 210.0; gen.maximumSize = CGSize(width: 400, height: H)
let done = DispatchSemaphore(value: 0)
Task {
    let length = try await asset.load(.duration).seconds
    func mean(_ i: CGImage) -> [Double] {
        var p = [UInt8](repeating: 0, count: 4 * 16 * 16)
        let c = CGContext(data: &p, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(i, in: CGRect(x: 0, y: 0, width: 16, height: 16)); return p.map(Double.init)
    }
    var frames: [(Double, CGImage)] = []; var t = 0.0
    while t < length { if let i = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 600)).image { frames.append((t, i)) }; t += 0.1 }
    guard let first = frames.first else { print("no frames"); done.signal(); return }
    let m0 = mean(first.1)
    let start = max(0, (frames.firstIndex { f in zip(mean(f.1), m0).map { abs($0 - $1) }.reduce(0, +) / 1024 > 12 } ?? 0) - 1)
    let shown = Array(frames[start..<min(start + 45, frames.count)])
    let w = Double(first.1.width) * H / Double(first.1.height), cols = 15, rows = (shown.count + cols - 1) / cols
    let c = CGContext(data: nil, width: Int(w + 4) * cols, height: Int(H + 4) * rows, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    for (k, f) in shown.enumerated() { c.draw(f.1, in: CGRect(x: Double(k % cols) * (w + 4), y: Double(rows - 1 - k / cols) * (H + 4), width: w, height: H)) }
    let jpg = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .jpeg, properties: [.compressionFactor: 0.6])!
    print("sheet frames \(frames.count) start \(start) length \(length)")
    print("B64BEGIN \(a[2])"); print(jpg.base64EncodedString(options: .lineLength76Characters)); print("B64END"); done.signal()
}
done.wait()
