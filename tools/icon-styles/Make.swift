import CoreGraphics
import Foundation

// make-icons OUT: writes one symbol set per drawing and style into OUT/MaayanotIconStyles.xcassets.
// Every weight and size is drawn on its own, so the icons follow text weight as Apple's do.

struct Style {
    let id: String
    let pen: Double
    /// A broad pen: the thin side as a part of the thick one, and its angle.
    let nib: (thin: Double, angle: Double)?
    let draw: (String) -> Drawing
    let toned: Bool
}

let styles = [
    Style(id: "line", pen: 1.2, nib: nil, draw: { plain($0) }, toned: false),
    Style(id: "tone", pen: 1.6, nib: nil, draw: { plain($0, 1.35) }, toned: true),
    Style(id: "scribe", pen: 2.0, nib: (0.52, 72), draw: crafted, toned: false),
]
let weights: [(String, Double)] = [("Ultralight", 0.4), ("Thin", 0.55), ("Light", 0.78), ("Regular", 1), ("Medium", 1.14),
                                   ("Semibold", 1.3), ("Bold", 1.46), ("Heavy", 1.62), ("Black", 1.8)]
let sizes: [(String, scale: Double, baseline: Double)] = [("S", 0.79, 696), ("M", 1, 1126), ("L", 1.29, 1556)]
/// One grid step in the template, where text is 100 points high.
let step = 5.0, capHeight = 70.459

func outline(_ drawing: Drawing, _ style: Style, _ weight: Double) -> CGPath {
    let width = style.pen * weight
    var all: CGPath = CGMutablePath()
    for path in drawing.lines {
        var turn = CGAffineTransform.identity
        if let nib = style.nib {
            // The pen's long side lies along `angle`.
            turn = CGAffineTransform(rotationAngle: -nib.angle * .pi / 180).concatenating(.init(scaleX: 1, y: 1 / nib.thin))
        }
        var back = turn.inverted()
        let pen = path.copy(using: &turn)!.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4)
        all = all.union(pen.copy(using: &back)!.normalized())
    }
    for path in drawing.solids {
        // Solid shapes grow a little with the weight, too.
        let grown = path.union(path.copy(strokingWithWidth: max(0.01, 0.5 * weight), lineCap: .round, lineJoin: .round, miterLimit: 4))
        all = all.union(grown)
    }
    return all
}

func text(_ path: CGPath, _ k: Double, _ dx: Double, _ dy: Double) -> String {
    var out = ""
    func p(_ q: CGPoint) -> String { String(format: "%.2f %.2f", q.x * k + dx, q.y * k + dy) }
    path.applyWithBlock { e in
        let q = e.pointee.points
        switch e.pointee.type {
        case .moveToPoint: out += "M" + p(q[0])
        case .addLineToPoint: out += "L" + p(q[0])
        case .addQuadCurveToPoint: out += "Q" + p(q[0]) + " " + p(q[1])
        case .addCurveToPoint: out += "C" + p(q[0]) + " " + p(q[1]) + " " + p(q[2])
        default: out += "Z"
        }
    }
    return out
}

func template(_ drawing: Drawing, _ style: Style) -> String {
    var guides = "", symbols = ""
    for (name, _, baseline) in sizes {
        guides += "<line id=\"Baseline-\(name)\" x1=\"263\" x2=\"3036\" y1=\"\(baseline)\" y2=\"\(baseline)\"/>\n"
        guides += "<line id=\"Capline-\(name)\" x1=\"263\" x2=\"3036\" y1=\"\(baseline - capHeight)\" y2=\"\(baseline - capHeight)\"/>\n"
    }
    for (size, scale, baseline) in sizes {
        for (i, weight) in weights.enumerated() {
            let k = step * scale, left = 340 + Double(i) * 297 - 12 * k, top = baseline - capHeight / 2 - 12 * k
            for (side, x) in [("left", left), ("right", left + 24 * k)] {
                guides += "<line id=\"\(side)-margin-\(weight.0)-\(size)\" x1=\"\(x)\" x2=\"\(x)\" y1=\"\(baseline - 95)\" y2=\"\(baseline + 24)\"/>\n"
            }
            symbols += "<g id=\"\(weight.0)-\(size)\">\n"
            if style.toned, !drawing.tones.isEmpty {
                var tone: CGPath = CGMutablePath(); for t in drawing.tones { tone = tone.union(t) }
                symbols += "<path class=\"monochrome-0 multicolor-0:tintColor hierarchical-0:tertiary SFSymbolsPreviewWireframe\" d=\"\(text(tone, k, left, top))\"/>\n"
                symbols += "<path class=\"monochrome-1 multicolor-1:tintColor hierarchical-1:primary SFSymbolsPreviewWireframe\" d=\"\(text(outline(drawing, style, weight.1), k, left, top))\"/>\n"
            } else {
                symbols += "<path class=\"monochrome-0 multicolor-0:tintColor hierarchical-0:primary SFSymbolsPreviewWireframe\" d=\"\(text(outline(drawing, style, weight.1), k, left, top))\"/>\n"
            }
            symbols += "</g>\n"
        }
    }
    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <!--Drawn for Maayanot by tools/icon-styles; change the drawing there, not here.-->
    <svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
    <style>.monochrome-0 {fill:#000000;opacity:\(style.toned ? 0.25 : 1)} .monochrome-1 {fill:#000000} .multicolor-0\\:tintColor {fill:#007AFF} .multicolor-1\\:tintColor {fill:#007AFF} .hierarchical-0\\:tertiary {fill:#ACACAC} .hierarchical-0\\:primary {fill:#212121} .hierarchical-1\\:primary {fill:#212121} .SFSymbolsPreviewWireframe {fill:none;opacity:1.0;stroke:black;stroke-width:0.5}</style>
    <g id="Notes"><rect height="2200" id="artboard" style="fill:white;opacity:1" width="3300" x="0" y="0"/>
    <text id="template-version" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1933)">Template v.5.0</text></g>
    <g id="Guides">
    \(guides)</g>
    <g id="Symbols">
    \(symbols)</g>
    </svg>

    """
}

let catalog = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("MaayanotIconStyles.xcassets")
let info = "\"info\" : { \"author\" : \"xcode\", \"version\" : 1 }"
func write(_ text: String, _ url: URL) {
    try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! text.write(to: url, atomically: true, encoding: .utf8)
}
try? FileManager.default.removeItem(at: catalog)
write("{ \(info) }\n", catalog.appendingPathComponent("Contents.json"))
for style in styles {
    for name in names {
        let set = catalog.appendingPathComponent("\(style.id).\(name).symbolset")
        write(template(style.draw(name), style), set.appendingPathComponent("\(name).svg"))
        write("{ \(info), \"symbols\" : [ { \"filename\" : \"\(name).svg\", \"idiom\" : \"universal\" } ] }\n", set.appendingPathComponent("Contents.json"))
    }
}
print(styles.count * names.count, "symbol sets")
