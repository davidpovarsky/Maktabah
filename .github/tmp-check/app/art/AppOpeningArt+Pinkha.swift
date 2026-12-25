#if os(iOS)
import UIKit

extension AppOpeningArt {
    /// The pulsing circle of the launch opens into a page. Two more pages slide out behind it, the corners fold and
    /// the lines appear.
    static var pinkha: Self {
        .init(name: "Pinkha", launch: .init(opening: 0x884ee1), paper: [.init(opening: 0xa670f7), .init(opening: 0x6a2dcb)], seconds: 1) { canvas in
            @MainActor func fold(_ t: Double) -> Double { openingEase(openingPart(t, 0.5, 0.68)) }
            @MainActor func behind(_ box: CGRect, from: Double, _ over: Double, _ fill: [UIColor], _ corner: UIColor) {
                @MainActor func shape(_ t: Double) -> Leaf {
                    let p = openingEase(openingPart(t, from, from + over))
                    return .init(x: openingMix(70, box.minX, p), y: openingMix(194, box.minY, p), width: openingMix(269, box.width, p),
                                 height: openingMix(251, box.height, p), corner: 28, cut: openingMix(28, 82, fold(t)), round: 1 - fold(t))
                }
                @MainActor func seen(_ t: Double) -> Double { t > from ? 1 : 0 }
                canvas.fill(changing: { shape($0).page }, .gradient(fill, from: .init(x: box.minX, y: box.minY), to: .init(x: box.minX, y: box.maxY))) { .at(opacity: seen($0)) }
                canvas.fill(changing: { shape($0).fold }, .colour(corner)) { .at(opacity: seen($0) * fold($0)) }
            }
            behind(.init(x: 158, y: 72, width: 282, height: 311), from: 0.5, 0.4, [.init(opening: 0xcdb3f9), .init(opening: 0x8a5fe0)], .init(opening: 0xb996f5))
            behind(.init(x: 106, y: 129, width: 291, height: 274), from: 0.52, 0.34, [.init(opening: 0xdfcdfc), .init(opening: 0xa78af0)], .init(opening: 0xc9b0f9))
            @MainActor func front(_ t: Double) -> Leaf {
                let p = openingEase(openingPart(t, 0.32, 0.52))
                let pulse = 62 + 26 * sin(openingPart(t, 0, 0.32) * .pi * 2 - 1.2)
                let corner = openingMix(pulse, 28, p)
                return .init(x: openingMix(256 - pulse, 70, p), y: openingMix(256 - pulse, 194, p), width: openingMix(2 * pulse, 269, p),
                             height: openingMix(2 * pulse, 251, p), corner: corner, cut: openingMix(corner, 82, fold(t)), round: 1 - fold(t))
            }
            canvas.fill(changing: { front($0).page }, .gradient([.init(opening: 0xfbf8ff), .init(opening: 0xd3bcfa)], from: .init(x: 70, y: 194), to: .init(x: 200, y: 445)))
            canvas.fill(changing: { front($0).fold }, .colour(.init(opening: 0xe6d6fd))) { .at(opacity: fold($0)) }
            for (index, line) in [(263.0, 72.0), (310, 160), (358, 160)].enumerated() {
                let late = Double(index) * 0.07
                canvas.line(.svg("M\(114 + line.1) \(line.0 + 9)H132"), .colour(.init(opening: 0x9a78dd)), width: 18) {
                    openingEase(openingPart($0, 0.7 + late, 0.86 + late))
                }
            }
        }
    }

    /// A page whose upper right corner is round at first and then cut off, always with the same number of points.
    private struct Leaf {
        var x, y, width, height, corner, cut, round: Double

        var page: CGPath {
            let path = CGMutablePath(), k = 0.4477
            let right = x + width, bottom = y + height
            path.move(to: .init(x: x + corner, y: y))
            path.addLine(to: .init(x: right - cut, y: y))
            // Between a quarter circle and the straight cut.
            path.addCurve(to: .init(x: right, y: y + cut),
                          control1: .init(x: right - cut * openingMix(0.6667, k, round), y: y + cut * openingMix(0.3333, 0, round)),
                          control2: .init(x: right - cut * openingMix(0.3333, 0, round), y: y + cut * openingMix(0.6667, k, round)))
            path.addLine(to: .init(x: right, y: bottom - corner))
            path.addCurve(to: .init(x: right - corner, y: bottom), control1: .init(x: right, y: bottom - corner * k), control2: .init(x: right - corner * k, y: bottom))
            path.addLine(to: .init(x: x + corner, y: bottom))
            path.addCurve(to: .init(x: x, y: bottom - corner), control1: .init(x: x + corner * k, y: bottom), control2: .init(x: x, y: bottom - corner * k))
            path.addLine(to: .init(x: x, y: y + corner))
            path.addCurve(to: .init(x: x + corner, y: y), control1: .init(x: x, y: y + corner * k), control2: .init(x: x + corner * k, y: y))
            path.closeSubpath()
            return path
        }

        var fold: CGPath {
            let left = x + width - cut, low = y + cut, soft = min(22, cut / 2)
            return .svg("M\(left) \(y)V\(low - soft)Q\(left) \(low) \(left + soft) \(low)H\(x + width)Z")
        }
    }
}
#endif
