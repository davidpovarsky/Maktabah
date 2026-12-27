#if canImport(UIKit)
import CoreText
import PDFKit
import Testing
import UIKit

@MainActor
struct ReadrPDFTestColumns {
    static let right = [
        "ולעמול ולתקן כמה ימים בכמה פעמים, אלא",
        "הששי כולל הכל ומתקן הכל והבן. עוד טעם",
        "נוסף, היות הששי רומז ליסוד, וזה עיקר וכל",
        "ענין הגלות והגאולה תלוי בו, כי הוא נקרא",
        "גואל (זוה״ק ח״ב קטו:) והיות הלימוד דוקא",
        "בלילה, הוא מטעם שהשכינה שולטת בלילה",
        "משקה של הפרי עצמו. ע״ש. ואין דבריו",
        "מוכרחים, והעיקר כמו שהבאנו מהא״ר"
    ]
    static let left = [
        "בלילה, דבר כפי עניינו. וכן אמרו רבותינו",
        "בפרקי דרבי אליעזר (פרק מו) וכו׳. עכ״ל.",
        "ומקור דברי רבינו האר״י ז״ל הוא בשער",
        "המצות (פר׳ ואתחנן דל״ה ע״ב) וז״ל: ובליל",
        "ששי תקרא כ״ו פסוקים מן הפרשה עצמה,",
        "אותם שאחרי כ״ו פסוקים ראשונים. אבל",
        "והרא״ש סוברים כן. ע״ש. ומיהו יש לעשות",
        "כמו שכתב מרן, שמערבו מעט מעט, שלא"
    ]

    let document: PDFDocument
    let wordBounds: [String: CGRect]

    init(mode: String) throws {
        let font = try #require(UIFont(name: "ArialMT", size: 12))
        let small = try #require(UIFont(name: "ArialMT", size: 9))
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = .rightToLeft
        let box = CGRect(x: 0, y: 0, width: 480, height: 680)
        var bounds: [String: CGRect] = [:]
        let data = UIGraphicsPDFRenderer(bounds: box).pdfData { renderer in
            renderer.beginPage()
            let context = renderer.cgContext
            context.translateBy(x: 0, y: box.height)
            context.scaleBy(x: 1, y: -1)
            func column(_ lines: [String], left: CGFloat, right: CGFloat) {
                for (row, text) in lines.enumerated() {
                    let y = 600 - CGFloat(row) * 16
                    var inParentheses = false
                    let runs = text.split(separator: " ").map { word -> (String, CTLine, CGRect) in
                        if word.hasPrefix("(") { inParentheses = true }
                        let attributes: [NSAttributedString.Key: Any] = [
                            .font: inParentheses ? small : font, .paragraphStyle: style
                        ]
                        if word.contains(")") { inParentheses = false }
                        let attributed = NSAttributedString(string: String(word), attributes: attributes)
                        let line = CTLineCreateWithAttributedString(attributed as CFAttributedString)
                        var ascent: CGFloat = 0, descent: CGFloat = 0
                        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
                        return (String(word), line, CGRect(x: 0, y: y - descent, width: width, height: ascent + descent))
                    }
                    let gap = (right - left - runs.reduce(0) { $0 + $1.2.width }) / CGFloat(runs.count - 1)
                    var x = right
                    var placed: [(CTLine, CGFloat)] = []
                    for (word, line, rect) in runs {
                        x -= rect.width
                        bounds[word] = rect.offsetBy(dx: x, dy: 0)
                        placed.append((line, x))
                        x -= gap
                    }
                    if mode == "visual" { placed.reverse() }
                    for (line, origin) in placed {
                        context.textMatrix = .identity
                        context.textPosition = CGPoint(x: origin, y: y)
                        CTLineDraw(line, context)
                    }
                }
            }
            column(Self.right, left: 250, right: 428)
            column(Self.left, left: 50, right: 228)
        }
        document = try #require(PDFDocument(data: data))
        wordBounds = bounds
    }
}
#endif
