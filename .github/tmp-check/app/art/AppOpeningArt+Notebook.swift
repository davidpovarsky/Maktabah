#if os(iOS)
import UIKit

extension AppOpeningArt {
    /// The page lands, four rings lock onto it, and the pencil writes three lines from right to left and rests.
    static var notebook: Self {
        .init(name: text(hebrew: "מחברת", other: "Notebook"), launch: .init(opening: 0xec850a),
              paper: [.init(opening: 0xfea814), .init(opening: 0xda6401)], seconds: 1) { canvas in
            canvas.group({ .at(y: 520 * (1 - openingSpring(openingPart($0, 0, 0.32)))) }) { sheet in
                sheet.fill(changing: { t in
                    let p = openingEase(openingPart(t, 0.8, 0.98))
                    @MainActor func m(_ a: Double, _ b: Double) -> Double { openingMix(a, b, p) }
                    return .svg("M130 71H394Q424 71 424 101V\(m(421, 183))L\(m(394, 325)) \(m(451, 383))L\(m(394, 323)) 451H130Q100 451 100 421V101Q100 71 130 71Z")
                }, .gradient([.init(opening: 0xfffaf0), .init(opening: 0xfbd193)], from: .init(x: 100, y: 71), to: .init(x: 230, y: 451)))
                for y in rings { sheet.fill(.disc(133, y + 14, 15), .colour(.init(opening: 0x8a4a2c))) }
                for (y, right, from, to) in [(148.0, 369.0, 0.42, 0.53), (206, 369, 0.57, 0.67), (264, 315, 0.71, 0.79)] {
                    sheet.line(.svg("M\(right - 9) \(y + 9)H195"), .colour(.init(opening: 0xffc98a)), width: 19) { openingPart($0, from, to) }
                }
            }
            for (index, y) in rings.enumerated() {
                let late = Double(index) * 0.07
                canvas.fill(.box(63, y, 76, 28, 14), .gradient([.init(opening: 0xfff4ea), .init(opening: 0xa98877)], from: .init(x: 0, y: y), to: .init(x: 0, y: y + 28))) { t in
                    let p = openingSpring(openingPart(t, 0.2 + late, 0.42 + late))
                    return .at(x: -150 * (1 - p), opacity: min(1, p * 3))
                }
            }
            // Drawn upright with its point at the pivot.
            canvas.group(around: .init(x: 256, y: 400), { t in
                let tip = pencil(at: t)
                return .at(x: tip.x - 256, y: tip.y - 400, turn: 26, opacity: t > 0.28 ? 1 : 0)
            }) { pencil in
                pencil.fill(.joined(.box(230, 110, 52, 80, 26), .box(230, 136, 52, 202)), .gradient([.init(opening: 0xfff0d2), .init(opening: 0xf7b86a)], from: .init(x: 230, y: 0), to: .init(x: 282, y: 0)))
                pencil.fill(.svg("M230 338L256 400L282 338Z"), .colour(.init(opening: 0xffe2b4)))
                pencil.fill(.svg("M247 379L256 400L265 379Z"), .colour(.init(opening: 0xc86a12)))
            }
        }
    }

    private static let rings = [129.0, 207, 286, 364]

    private static func pencil(at t: Double) -> CGPoint {
        let stops: [(t: Double, x: Double, y: Double)] = [
            (0.28, 720, 60), (0.42, 369, 157), (0.53, 186, 157), (0.57, 369, 215), (0.67, 186, 215),
            (0.71, 315, 273), (0.79, 186, 273), (0.98, 335, 449),
        ]
        let next = min(stops.count - 1, max(1, stops.firstIndex { $0.t >= t } ?? stops.count - 1))
        let a = stops[next - 1], b = stops[next]
        var p = openingPart(t, a.t, b.t)
        if next == 1 || next == stops.count - 1 { p = openingEase(p) }
        return .init(x: openingMix(a.x, b.x, p), y: openingMix(a.y, b.y, p))
    }
}
#endif
