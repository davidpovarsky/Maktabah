import Foundation
var g = SystemRandomNumberGenerator()
struct LCG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s } }
var r = LCG(s: 7)
let letters = Array("אבגדהוזחטיכלמנסעפצקרשת")
let titles = (0..<8372).map { _ in (0..<Int.random(in: 2...4, using: &r)).map { _ in String((0..<Int.random(in: 2...6, using: &r)).map { _ in letters.randomElement(using: &r)! }) }.joined(separator: " ") }
func time(_ n: String, _ f: () -> Void) { var a: [Double] = []; for _ in 0..<5 { let t = ContinuousClock().measure(f); a.append(Double(t.components.attoseconds)/1e15 + Double(t.components.seconds)*1000) }; print(n, "median ms", (a.sorted()[2]*10).rounded()/10) }
time("sort titles") { _ = titles.sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
let cmds = titles.enumerated().map { Command($1, id: "b\($0)", section: "ספרים", symbol: "book") {} }
time("rows, blank") { _ = CommandPaletteResults.rows(for: CommandPaletteResults.sections(for: "", in: cmds, recentIDs: [])) }
time("rows, typed") { _ = CommandPaletteResults.rows(for: CommandPaletteResults.sections(for: "ברכות", in: cmds, recentIDs: [])) }
time("exact filter") { _ = titles.filter { $0.localizedStandardContains("ברכות") } }
var bad = 0
for v in (0x20...0x7E).map({ $0 }) + (0x5D0...0x5EA).map({ $0 }) { let s = String(UnicodeScalar(UInt32(v))!); if (v < 0x41 || v > 0x5A), s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) != s { bad += 1 } }
print("characters the fast path would fold wrongly:", bad)
