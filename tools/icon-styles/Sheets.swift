import AppKit
import SwiftUI

// sheets ASSETS.bundle OUTDIR: the pictures for the owner, from the real symbols.
let assets = Bundle(path: CommandLine.arguments[1])!
let out = URL(fileURLWithPath: CommandLine.arguments[2])

struct Look {
    let paper: Color, card: Color, ink: Color, soft: Color, accent: Color
    static let light = Look(paper: .init(red: 0.973, green: 0.949, blue: 0.902), card: .init(red: 0.996, green: 0.984, blue: 0.957),
                            ink: .init(red: 0.2, green: 0.15, blue: 0.11), soft: .init(red: 0.47, green: 0.4, blue: 0.33), accent: .init(red: 0.612, green: 0.478, blue: 0.306))
    static let dark = Look(paper: .init(red: 0.11, green: 0.098, blue: 0.086), card: .init(red: 0.165, green: 0.149, blue: 0.129),
                           ink: .init(red: 0.93, green: 0.89, blue: 0.83), soft: .init(red: 0.68, green: 0.62, blue: 0.55), accent: .init(red: 0.913, green: 0.756, blue: 0.603))
}

let hebrew = ["library": "ספרייה", "book": "ספר", "openBook": "המשך קריאה", "contents": "תוכן עניינים", "search": "חיפוש", "note": "הערה",
              "addNote": "הוספת הערה", "history": "היסטוריה", "bookmark": "סימנייה", "studyPanel": "חלונית לימוד", "layout": "פריסת הלימוד",
              "profile": "פרופיל", "settings": "הגדרות", "share": "שיתוף", "addOns": "תוספים", "navon": "נבון"]
let directions = [("line", "א", "קו דק", "קו עדין ומעוגל, שקט ואחיד. הקרוב ביותר לסמלים של אפל."),
                  ("tone", "ב", "קו עם גוון", "קו מעט מלא יותר, ובתוכו מילוי רך של צבע האפליקציה."),
                  ("scribe", "ג", "יד סופר", "עבה לרוחב ודק לאורך, כמו באות עברית, עם שדרות, מסגרת וסימנייה של ספר.")]

func icon(_ style: String, _ name: String, _ size: CGFloat) -> some View {
    Image("\(style).\(name)", bundle: assets).font(.system(size: size))
}

func grid<T, C: View>(_ items: [T], _ columns: Int, spacing: CGFloat, @ViewBuilder cell: @escaping (T) -> C) -> some View {
    Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
        ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
            GridRow { ForEach(start ..< min(start + columns, items.count), id: \.self) { cell(items[$0]) } }
        }
    }
}

struct Half: View {
    let style: String, look: Look, title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.system(size: 17, weight: .medium)).foregroundStyle(look.soft)
            grid(names, 4, spacing: 12) { name in
                VStack(spacing: 10) {
                    icon(style, name, 50).foregroundStyle(look.accent).frame(height: 64)
                    HStack(spacing: 8) {
                        icon(style, name, 20).foregroundStyle(look.accent).frame(width: 28, height: 26)
                        Text(hebrew[name]!).font(.system(size: 15)).foregroundStyle(look.ink).fixedSize()
                    }
                }
                .frame(width: 142, height: 124).background(look.card, in: .rect(cornerRadius: 16))
            }
        }
        .padding(30).background(look.paper)
    }
}

struct StyleSheet: View {
    let direction: (String, String, String, String)
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("כיוון \(direction.1): \(direction.2)").font(.system(size: 34, weight: .bold)).foregroundStyle(Look.light.ink)
                Text(direction.3).font(.system(size: 18)).foregroundStyle(Look.light.soft)
                Text("הציור הקטן ליד כל שם הוא בגודל האמיתי במסך.").font(.system(size: 15)).foregroundStyle(Look.light.soft)
            }
            .padding(30)
            HStack(spacing: 0) { Half(style: direction.0, look: .light, title: "מצב בהיר"); Half(style: direction.0, look: .dark, title: "מצב כהה") }
        }
        .background(Look.light.paper)
    }
}

struct Compare: View {
    let look: Look
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("שלושת הכיוונים זה מול זה").font(.system(size: 32, weight: .bold)).foregroundStyle(look.ink)
            Grid(horizontalSpacing: 14, verticalSpacing: 18) {
                GridRow { Text(""); ForEach(names, id: \.self) { Text(hebrew[$0]!).font(.system(size: 13)).foregroundStyle(look.soft).fixedSize().frame(width: 84) } }
                ForEach(directions, id: \.0) { d in
                    GridRow {
                        Text("\(d.1). \(d.2)").font(.system(size: 17, weight: .semibold)).foregroundStyle(look.ink).frame(width: 120, alignment: .leading)
                        ForEach(names, id: \.self) { icon(d.0, $0, 38).foregroundStyle(look.accent).frame(height: 56) }
                    }
                }
            }
        }
        .padding(34).background(look.paper)
    }
}

let sections: [(MaayanotIcon, String)] = [
    (.library, "ספרייה וספרים"), (.contents, "קריאה ולימוד"), (.kindCommentary, "סוגי מקורות"), (.studyLayout, "פריסות לימוד"),
    (.search, "חיפוש"), (.addNote, "הערות וסימונים"), (.history, "מדפים"), (.allTabs, "כרטיסיות וקבוצות"), (.assistant, "נבון ותוספים"),
    (.settings, "הגדרות ופרופילים"), (.add, "פעולות"), (.back, "מעבר ותנועה"), (.selected, "מצב"),
]

struct WholeList: View {
    var groups: [(String, [MaayanotIcon])] {
        var result: [(String, [MaayanotIcon])] = []
        for icon in MaayanotIcon.allCases {
            if let start = sections.first(where: { $0.0 == icon }) { result.append((start.1, [])) }
            result[result.count - 1].1.append(icon)
        }
        return result
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 6) {
                Text("הסמלים של מעיינות").font(.system(size: 36, weight: .bold)).foregroundStyle(Look.light.ink)
                Text("כל המשמעויות ברשימה המרכזית, עם הסמל שמוצג היום.").font(.system(size: 18)).foregroundStyle(Look.light.soft)
            }
            ForEach(groups, id: \.0) { group in
                VStack(alignment: .leading, spacing: 12) {
                    Text(group.0).font(.system(size: 21, weight: .semibold)).foregroundStyle(Look.light.accent)
                    grid(group.1, 7, spacing: 10) { item in
                        VStack(spacing: 10) {
                            Image(icon: item).font(.system(size: 28)).foregroundStyle(Look.light.accent).frame(height: 36)
                            Text(item.meaning).font(.system(size: 14)).foregroundStyle(Look.light.ink)
                                .multilineTextAlignment(.center).lineLimit(2).frame(height: 36, alignment: .top)
                        }
                        .padding(.horizontal, 6).frame(width: 158, height: 106).background(Look.light.card, in: .rect(cornerRadius: 14))
                    }
                }
            }
        }
        .padding(36).background(Look.light.paper)
    }
}

@MainActor func save(_ view: some View, _ name: String) {
    let renderer = ImageRenderer(content: view.environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he")))
    renderer.scale = 2
    let picture = NSBitmapImageRep(cgImage: renderer.cgImage!)
    try! picture.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
}
MainActor.assumeIsolated {
    save(WholeList(), "central-list")
    for d in directions { save(StyleSheet(direction: d), "style-\(d.0)") }
    save(Compare(look: .light), "styles-compare-light"); save(Compare(look: .dark), "styles-compare-dark")
}
