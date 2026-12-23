import CoreGraphics
import Foundation

// Original drawings for Maayanot, on a grid of 24 by 24 with y pointing down.
// A drawing is lines (drawn by the style's pen), solid shapes, and shapes in the
// second tone, which only the "tone" style has.

typealias Point = (Double, Double)

struct Drawing {
    var lines: [CGPath] = []
    var solids: [CGPath] = []
    var tones: [CGPath] = []
}

/// Straight sides with rounded corners.
func poly(_ points: [Point], _ radius: Double = 0, closed: Bool = true) -> CGPath {
    let p = points.map { CGPoint(x: $0.0, y: $0.1) }, path = CGMutablePath()
    func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { .init(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    if closed {
        path.move(to: middle(p[p.count - 1], p[0]))
        for i in p.indices { path.addArc(tangent1End: p[i], tangent2End: p[(i + 1) % p.count], radius: radius) }
        path.closeSubpath()
    } else {
        path.move(to: p[0])
        for i in 1 ..< p.count {
            if i < p.count - 1, radius > 0 { path.addArc(tangent1End: p[i], tangent2End: p[i + 1], radius: radius) }
            else { path.addLine(to: p[i]) }
        }
    }
    return path
}

func box(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double, _ radius: Double = 0) -> CGPath {
    poly([(x, y), (x2, y), (x2, y2), (x, y2)], radius)
}

func line(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double) -> CGPath { poly([(x, y), (x2, y2)], closed: false) }

func disc(_ x: Double, _ y: Double, _ r: Double) -> CGPath {
    CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil)
}

/// From one angle to another, in degrees, clockwise on the screen; 0 is to the right.
func arc(_ x: Double, _ y: Double, _ r: Double, _ from: Double, _ to: Double) -> CGPath {
    let path = CGMutablePath()
    path.addArc(center: .init(x: x, y: y), radius: r, startAngle: from * .pi / 180, endAngle: to * .pi / 180, clockwise: false)
    return path
}

/// "M x y C … L … Z", numbers separated by spaces.
func curve(_ text: String) -> CGPath {
    let path = CGMutablePath(); var words = text.split(separator: " ").map(String.init)[...]
    func point() -> CGPoint { .init(x: Double(words.removeFirst())!, y: Double(words.removeFirst())!) }
    var command = ""
    while let next = words.first {
        if Double(next) == nil { command = words.removeFirst() }
        switch command {
        case "M": path.move(to: point()); command = "L"
        case "L": path.addLine(to: point())
        case "C": let a = point(), b = point(); path.addCurve(to: point(), control1: a, control2: b)
        default: path.closeSubpath()
        }
    }
    return path
}

/// Four soft points: a spark.
func spark(_ x: Double, _ y: Double, _ tall: Double, _ wide: Double, waist: Double = 0.14) -> CGPath {
    let path = CGMutablePath(), a = tall * waist, b = wide * waist
    let tips = [(0, -tall), (wide, 0), (0, tall), (-wide, 0)].map { CGPoint(x: x + $0.0, y: y + $0.1) }
    path.move(to: tips[0])
    path.addCurve(to: tips[1], control1: .init(x: x + b, y: y - tall * 0.38), control2: .init(x: x + wide * 0.38, y: y - a))
    path.addCurve(to: tips[2], control1: .init(x: x + wide * 0.38, y: y + a), control2: .init(x: x + b, y: y + tall * 0.38))
    path.addCurve(to: tips[3], control1: .init(x: x - b, y: y + tall * 0.38), control2: .init(x: x - wide * 0.38, y: y + a))
    path.addCurve(to: tips[0], control1: .init(x: x - wide * 0.38, y: y - a), control2: .init(x: x - b, y: y - tall * 0.38))
    path.closeSubpath()
    return path
}

/// A wheel with soft teeth.
func wheel(_ x: Double, _ y: Double, _ r: Double, _ depth: Double, teeth: Int) -> CGPath {
    let path = CGMutablePath(), steps = teeth * 24
    for i in 0 ..< steps {
        let angle = Double(i) / Double(steps) * 2 * .pi
        // tanh flattens the top of each tooth and the bottom of each gap.
        let radius = r + depth * tanh(2.2 * cos(Double(teeth) * angle)) / tanh(2.2)
        let point = CGPoint(x: x + radius * sin(angle), y: y - radius * cos(angle))
        i == 0 ? path.move(to: point) : path.addLine(to: point)
    }
    path.closeSubpath()
    return path
}

let openPages = "M 12 6.4 C 9.8 4.9 6.8 4.3 3 4.5 L 3 18 C 6.8 17.8 9.8 18.4 12 19.9 C 14.2 18.4 17.2 17.8 21 18 L 21 4.5 C 17.2 4.3 14.2 4.9 12 6.4 Z"
let leaning: [Point] = [(7.0, 19.7), (2.96, 18.54), (6.54, 6.04), (10.58, 7.2)]

/// Plain rounded line. `r` rounds the corners a little more in the tone style.
func plain(_ name: String, _ r: Double = 1) -> Drawing {
    switch name {
    case "library":
        .init(lines: [box(15.2, 3.8, 19.8, 19.7, 1.2 * r), box(10.6, 6.6, 15.2, 19.7, 1.2 * r), poly(leaning, 1.2 * r),
                      line(15.2, 7.8, 19.8, 7.8), line(10.6, 15.9, 15.2, 15.9)],
              tones: [box(15.2, 3.8, 19.8, 19.7, 1.2 * r)])
    case "book":
        .init(lines: [box(4.4, 2.9, 19.6, 21.1, 2.1 * r), line(15.8, 2.9, 15.8, 21.1), line(7.8, 7.7, 12.4, 7.7), line(9, 10.8, 11.2, 10.8)],
              tones: [poly([(15.8, 2.9), (19.6, 2.9), (19.6, 21.1), (15.8, 21.1)], 1.2)])
    case "openBook":
        .init(lines: [curve(openPages), line(12, 6.4, 12, 19.9), curve("M 18.2 8.5 C 17 8.5 16 8.7 15 9.1"), curve("M 18.2 12 C 17 12 16 12.2 15 12.6")],
              tones: [curve("M 12 6.4 L 12 19.9 C 14.2 18.4 17.2 17.8 21 18 L 21 4.5 C 17.2 4.3 14.2 4.9 12 6.4 Z")])
    case "contents":
        .init(lines: [line(15.2, 6, 3.8, 6), line(15.2, 12, 7.2, 12), line(15.2, 18, 3.8, 18)],
              solids: [disc(19.6, 6, 1.25), disc(19.6, 12, 1.25), disc(19.6, 18, 1.25)],
              tones: [box(17, 2.4, 22.2, 21.6, 2.6)])
    case "search":
        .init(lines: [disc(10.6, 10.6, 7.1), line(15.8, 15.8, 20.8, 20.8)], tones: [disc(10.6, 10.6, 7.1)])
    case "note":
        .init(lines: [poly([(4.4, 3), (19.6, 3), (19.6, 21), (9.9, 21), (4.4, 15.5)], 1.7 * r), poly([(9.9, 20.6), (9.9, 15.5), (4.8, 15.5)], 1.2, closed: false),
                      line(15.8, 7.6, 8.2, 7.6), line(15.8, 11.5, 11, 11.5)],
              tones: [poly([(4.4, 3), (19.6, 3), (19.6, 21), (9.9, 21), (9.9, 15.5), (4.4, 15.5)], 1)])
    case "addNote":
        .init(lines: [poly([(11.6, 4.4), (3.4, 4.4), (3.4, 20.8), (19.8, 20.8), (19.8, 12.6)], 2.5 * r, closed: false),
                      poly([(18.4, 2.7), (21.5, 5.8), (12.9, 14.4), (9, 15.2), (9.8, 11.3)], 0.6)],
              tones: [poly([(18.4, 2.7), (21.5, 5.8), (12.9, 14.4), (9, 15.2), (9.8, 11.3)], 0.6)])
    case "history":
        .init(lines: [arc(12.3, 12.2, 8.8, -154, 164), poly([(3.5, 3.8), (4.1, 8.5), (8.8, 7.9)], closed: false), poly([(12.3, 7.4), (12.3, 12.6), (15.7, 14.6)], closed: false)],
              tones: [disc(12.3, 12.2, 8.8)])
    case "bookmark":
        .init(lines: [poly([(6, 3), (18, 3), (18, 21), (12, 16.6), (6, 21)], 1.3 * r)],
              tones: [poly([(6, 3), (18, 3), (18, 21), (12, 16.6), (6, 21)], 1.3 * r)])
    case "studyPanel":
        .init(lines: [box(2.7, 4.3, 21.3, 19.7, 2.6 * r), line(9.7, 4.3, 9.7, 19.7), line(5.6, 8.3, 6.9, 8.3), line(5.6, 11.4, 6.9, 11.4)],
              tones: [poly([(2.7, 4.3), (9.7, 4.3), (9.7, 19.7), (2.7, 19.7)], 1.6)])
    case "layout":
        .init(lines: [box(3.6, 2.8, 20.4, 21.2, 2.2 * r), box(8.4, 8, 15.6, 15.2, 1.1 * r), line(7.4, 5.4 + 0.1, 16.6, 5.5), line(7.4, 18.3, 16.6, 18.3)],
              tones: [box(8.4, 8, 15.6, 15.2, 1.1 * r)])
    case "profile":
        .init(lines: [disc(12, 12, 9.1), disc(12, 9.7, 3.1), curve("M 5.9 18.6 C 7.2 16.4 9.4 15.4 12 15.4 C 14.6 15.4 16.8 16.4 18.1 18.6")],
              tones: [disc(12, 9.7, 3.1), curve("M 5.9 18.6 C 7.2 16.4 9.4 15.4 12 15.4 C 14.6 15.4 16.8 16.4 18.1 18.6 C 14.6 22 9.4 22 5.9 18.6 Z")])
    case "settings":
        .init(lines: [wheel(12, 12, 8.4, 0.95, teeth: 8), disc(12, 12, 3)], tones: [wheel(12, 12, 8.4, 0.95, teeth: 8)])
    case "share":
        .init(lines: [line(12, 14.4, 12, 2.9), poly([(7.9, 6.9), (12, 2.8), (16.1, 6.9)], closed: false),
                      poly([(8, 10.4), (4.8, 10.4), (4.8, 21), (19.2, 21), (19.2, 10.4), (16, 10.4)], 2.1 * r, closed: false)],
              tones: [box(4.8, 10.4, 19.2, 21, 2.1 * r)])
    case "addOns":
        .init(lines: [box(3.2, 3.2, 10.2, 10.2, 1.8 * r), box(3.2, 13.8, 10.2, 20.8, 1.8 * r), box(13.8, 13.8, 20.8, 20.8, 1.8 * r),
                      line(17.3, 3.4, 17.3, 10), line(14, 6.7, 20.6, 6.7)],
              tones: [box(3.2, 13.8, 10.2, 20.8, 1.8 * r), box(13.8, 13.8, 20.8, 20.8, 1.8 * r), box(3.2, 3.2, 10.2, 10.2, 1.8 * r)])
    default: // navon
        .init(lines: [spark(10.8, 13, 8.4, 7.8)], solids: [spark(19, 5, 3.6, 3.2)], tones: [spark(10.8, 13, 8.4, 7.8)])
    }
}

/// Drawn as with a scribe's broad pen: thick across, thin down, and seforim with
/// raised bands, a framed cover and a ribbon.
func crafted(_ name: String) -> Drawing {
    switch name {
    case "library":
        .init(lines: [box(15.7, 3.4, 20.3, 18.6, 0.7), box(10.2, 6, 14, 18.6, 0.7), box(4.2, 4.6, 8.6, 18.6, 0.7),
                      line(15.7, 7, 20.3, 7), line(15.7, 14.6, 20.3, 14.6), line(4.2, 8.2, 8.6, 8.2), line(4.2, 11.4, 8.6, 11.4), line(2.4, 21, 21.6, 21)])
    case "book":
        .init(lines: [curve("M 17.6 3 L 5.6 3 C 4.9 3 4.4 3.5 4.4 4.2 L 4.4 19.8 C 4.4 20.5 4.9 21 5.6 21 L 17.6 21 C 20.2 19 20.2 5 17.6 3 Z"),
                      curve("M 16 3 C 16.5 9 16.5 15 16 21"), box(7.2, 6.4, 13.4, 17.6, 0.5)],
              solids: [poly([(10.3, 9.7), (12.0, 12), (10.3, 14.3), (8.6, 12)], 0.3)])
    case "openBook":
        .init(lines: [curve("M 12 6 C 9.6 3.9 6.4 3.7 2.8 4.6 L 2.8 17.2 C 6.4 16.3 9.6 16.6 12 18.6 C 14.4 16.6 17.6 16.3 21.2 17.2 L 21.2 4.6 C 17.6 3.7 14.4 3.9 12 6 L 12 18.6"),
                      curve("M 18.4 8 C 17 7.8 15.8 8 14.8 8.6"), curve("M 18.4 11.8 C 17 11.6 15.8 11.8 14.8 12.4"), curve("M 9.2 8.6 C 8.2 8 7 7.8 5.6 8")],
              solids: [poly([(7, 18), (9.4, 18.2), (9.4, 23), (8.2, 21.8), (7, 23)])])
    case "contents":
        .init(lines: [line(12.4, 5.2, 3.2, 5.2), line(12.4, 9.6, 5.6, 9.6), line(20.4, 14.2, 3.2, 14.2), line(20.4, 18.8, 7.6, 18.8)],
              solids: [box(15.4, 4.2, 21, 10.6, 0.8)])
    case "search":
        .init(lines: [disc(10.4, 10.2, 7), curve("M 6.8 9.6 C 7.1 8 8.2 6.8 9.8 6.4")], solids: [poly([(14.8, 16.1), (16.5, 14.4), (21.9, 19.5), (19.8, 21.7)], 0.8)])
    case "note":
        .init(lines: [curve("M 5.2 17.4 L 5.2 4.4 C 5.2 3.7 5.7 3.2 6.4 3.2 L 18.8 3.2 L 18.8 17.6 C 18.8 19.6 17.6 20.9 15.8 20.9 L 5 20.9 C 3.4 20.9 2.6 19.4 2.8 17.4 L 13.2 17.4 C 13 19.4 13.8 20.9 15.8 20.9"),
                      line(15.6, 7.4, 8.4, 7.4), line(15.6, 11, 10.8, 11)])
    case "addNote":
        .init(lines: [curve("M 11 5 L 5 5 C 4.3 5 3.8 5.5 3.8 6.2 L 3.8 19.6 C 3.8 20.3 4.3 20.8 5 20.8 L 18 20.8 C 18.7 20.8 19.2 20.3 19.2 19.6 L 19.2 13.6"), line(15.4, 17, 7.6, 17)],
              solids: [curve("M 21.9 2 C 17.4 3 13 6.6 10.4 11.4 L 9.2 14.6 L 12.4 13.3 C 17.4 10.8 21 6.6 21.9 2 Z")])
    case "history":
        .init(lines: [arc(12.4, 12.2, 8.6, -150, 160), poly([(12.4, 7), (12.4, 12.6), (16, 14.4)], closed: false)],
              solids: [poly([(3, 4.2), (8.4, 8.2), (2.9, 9.9)], 0.3)])
    case "bookmark":
        .init(lines: [curve("M 6.4 3.4 L 17.6 3.4 L 17.6 20.8 L 12 15.8 L 6.4 20.8 Z"), line(6.4, 7.2, 17.6, 7.2)])
    case "studyPanel":
        .init(lines: [box(2.8, 4.2, 21.2, 19.8, 0.9), line(10, 4.2, 10, 19.8), line(18.2, 8.6, 13, 8.6), line(18.2, 12, 13, 12), line(18.2, 15.4, 15, 15.4)],
              solids: [box(5, 7.4, 7.8, 10.2, 0.4)])
    case "layout":
        .init(lines: [box(3.4, 2.8, 20.6, 21.2, 0.9), line(17.6, 6.2, 6.4, 6.2), line(17.6, 18, 6.4, 18), line(17.6, 10.1, 17.2, 10.1), line(6.8, 10.1, 6.4, 10.1), line(17.6, 14, 17.2, 14), line(6.8, 14, 6.4, 14)],
              solids: [box(9.2, 9, 14.8, 15.2, 0.5)])
    case "profile":
        .init(lines: [disc(12, 7.8, 4.4), curve("M 3.8 20.6 C 4.4 16.6 7.6 14.8 12 14.8 C 16.4 14.8 19.6 16.6 20.2 20.6 Z")])
    case "settings":
        .init(lines: [wheel(12, 12, 8.3, 1.15, teeth: 8)], solids: [poly([(12, 8.4), (15.6, 12), (12, 15.6), (8.4, 12)], 0.6)])
    case "share":
        .init(lines: [curve("M 12 15 C 12 11 12 8 12 4.4"), curve("M 7.6 10.6 L 4.6 10.6 L 4.6 20.8 L 19.4 20.8 L 19.4 10.6 L 16.4 10.6")],
              solids: [curve("M 12 1.8 C 13.2 4 14.6 5.8 16.6 7.8 L 7.4 7.8 C 9.4 5.8 10.8 4 12 1.8 Z")])
    case "addOns":
        .init(lines: [box(3.4, 3.4, 10, 10, 0.7), box(3.4, 14, 10, 20.6, 0.7), box(14, 14, 20.6, 20.6, 0.7)],
              solids: [poly([(17.3, 2.2), (21.8, 6.7), (17.3, 11.2), (12.8, 6.7)], 0.7)])
    default: // navon: a spark over an open page
        .init(lines: [curve("M 2.8 16.4 C 6.4 15.6 9.6 16.4 12 19 C 14.4 16.4 17.6 15.6 21.2 16.4"), curve("M 2.8 20.2 C 6.4 19.4 9.8 20 12 22 C 14.2 20 17.6 19.4 21.2 20.2")],
              solids: [spark(12, 8, 6.6, 5.6, waist: 0.18)])
    }
}

let names = ["library", "book", "openBook", "contents", "search", "note", "addNote", "history", "bookmark",
             "studyPanel", "layout", "profile", "settings", "share", "addOns", "navon"]
