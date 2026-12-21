#if os(iOS)
import SwiftUI

/// Order, period and default choice of the well-known commentaries. The sources
/// give a title only, so an unknown work simply follows under "More".
struct LibraryStudyCommentator {
    enum Era: Int, CaseIterable {
        case targum, midrash, rishonim, acharonim, more

        func title(_ text: StudyWorkspaceText) -> String {
            switch self {
            case .targum: text("Translations", "תרגומים")
            case .midrash: text("Midrash", "מדרשים")
            case .rishonim: text("Early Commentators", "ראשונים")
            case .acharonim: text("Later Commentators", "אחרונים")
            case .more: text("More", "נוספים")
            }
        }
    }

    let english: String
    let hebrew: String
    let era: Era
    /// Shown until the reader makes a choice of their own.
    var isDefault = false

    /// The order of this list is the order on the page.
    private static let known: [LibraryStudyCommentator] = [
        .init(english: "Rashi", hebrew: "רש״י", era: .rishonim, isDefault: true),
        .init(english: "Onkelos", hebrew: "אונקלוס", era: .targum, isDefault: true),
        .init(english: "Tosafot", hebrew: "תוספות", era: .rishonim, isDefault: true),
        .init(english: "Ramban", hebrew: "רמב״ן", era: .rishonim, isDefault: true),
        .init(english: "Ibn Ezra", hebrew: "אבן עזרא", era: .rishonim, isDefault: true),
        .init(english: "Sforno", hebrew: "ספורנו", era: .rishonim, isDefault: true),
        .init(english: "Bartenura", hebrew: "ברטנורא", era: .rishonim, isDefault: true),
        .init(english: "Tosafot Yom Tov", hebrew: "תוספות יום טוב", era: .acharonim, isDefault: true),
        .init(english: "Rambam", hebrew: "רמב״ם", era: .rishonim),
        .init(english: "Metzudat David", hebrew: "מצודת דוד", era: .acharonim, isDefault: true),
        .init(english: "Metzudat Zion", hebrew: "מצודת ציון", era: .acharonim, isDefault: true),
        .init(english: "Hasagot HaRaavad", hebrew: "השגות הראב״ד", era: .rishonim, isDefault: true),
        .init(english: "Maggid Mishneh", hebrew: "מגיד משנה", era: .rishonim, isDefault: true),
        .init(english: "Kesef Mishneh", hebrew: "כסף משנה", era: .acharonim, isDefault: true),
        .init(english: "Lechem Mishneh", hebrew: "לחם משנה", era: .acharonim),
        .init(english: "Turei Zahav", hebrew: "טורי זהב", era: .acharonim, isDefault: true),
        .init(english: "Siftei Kohen", hebrew: "שפתי כהן", era: .acharonim),
        .init(english: "Magen Avraham", hebrew: "מגן אברהם", era: .acharonim, isDefault: true),
        .init(english: "Mishnah Berurah", hebrew: "משנה ברורה", era: .acharonim, isDefault: true),
        .init(english: "Rashbam", hebrew: "רשב״ם", era: .rishonim),
        .init(english: "Radak", hebrew: "רד״ק", era: .rishonim),
        .init(english: "Bekhor Shor", hebrew: "בכור שור", era: .rishonim),
        .init(english: "Chizkuni", hebrew: "חזקוני", era: .rishonim),
        .init(english: "Rabbeinu Bahya", hebrew: "רבנו בחיי", era: .rishonim),
        .init(english: "Saadia Gaon", hebrew: "ר׳ סעדיה גאון", era: .rishonim),
        .init(english: "Ralbag", hebrew: "רלב״ג", era: .rishonim),
        .init(english: "Abarbanel", hebrew: "אברבנאל", era: .rishonim),
        .init(english: "Tur HaAroch", hebrew: "הטור הארוך", era: .rishonim),
        .init(english: "Kitzur Baal HaTurim", hebrew: "בעל הטורים", era: .rishonim),
        .init(english: "Paaneach Raza", hebrew: "פענח רזא", era: .rishonim),
        .init(english: "Rashba", hebrew: "רשב״א", era: .rishonim),
        .init(english: "Ritva", hebrew: "ריטב״א", era: .rishonim),
        .init(english: "Meiri", hebrew: "מאירי", era: .rishonim),
        .init(english: "Rosh", hebrew: "רא״ש", era: .rishonim),
        .init(english: "Mizrachi", hebrew: "מזרחי", era: .acharonim),
        .init(english: "Gur Aryeh", hebrew: "גור אריה", era: .acharonim),
        .init(english: "Siftei Chakhamim", hebrew: "שפתי חכמים", era: .acharonim),
        .init(english: "Kli Yakar", hebrew: "כלי יקר", era: .acharonim),
        .init(english: "Or HaChaim", hebrew: "אור החיים", era: .acharonim),
        .init(english: "Aderet Eliyahu", hebrew: "אדרת אליהו", era: .acharonim),
        .init(english: "Minchat Shai", hebrew: "מנחת שי", era: .acharonim),
        .init(english: "Malbim", hebrew: "מלבי״ם", era: .acharonim),
        .init(english: "Haamek Davar", hebrew: "העמק דבר", era: .acharonim),
        .init(english: "HaKtav VeHaKabalah", hebrew: "הכתב והקבלה", era: .acharonim),
        .init(english: "Shadal", hebrew: "שד״ל", era: .acharonim),
        .init(english: "Rav Hirsch", hebrew: "רש״ר הירש", era: .acharonim),
        .init(english: "Torah Temimah", hebrew: "תורה תמימה", era: .acharonim),
        .init(english: "Maharsha", hebrew: "מהרש״א", era: .acharonim),
        .init(english: "Steinsaltz", hebrew: "ביאור שטיינזלץ", era: .acharonim),
        .init(english: "Cassuto", hebrew: "קאסוטו", era: .acharonim),
        .init(english: "Targum Jonathan", hebrew: "תרגום יונתן", era: .targum),
        .init(english: "Targum Jerusalem", hebrew: "תרגום ירושלמי", era: .targum),
        .init(english: "Tafsir Rasag", hebrew: "תפסיר רס״ג", era: .targum),
    ]

    private static let ranks: [String: Int] = {
        var result: [String: Int] = [:]
        for (index, item) in known.enumerated() {
            result[normalized(item.english)] = index
            result[normalized(item.hebrew)] = index
        }
        return result
    }()

    /// "תרגום אונקלוס על בראשית" → "אונקלוס"; "Rashi on Genesis" → "rashi".
    private static func normalized(_ title: String) -> String {
        var value = shortTitle(title).lowercased()
        value.removeAll { "\"'״׳".contains($0) }
        return value
    }

    /// Without the name of the book it comments on: the reader is in that book.
    static func shortTitle(_ title: String) -> String {
        var value = title
        for joint in [" על ", " on "] {
            if let range = value.range(of: joint), range.lowerBound > value.startIndex {
                value = String(value[..<range.lowerBound])
            }
        }
        if value.hasPrefix("תרגום אונקלוס") { value = "אונקלוס" }
        if value.hasPrefix("Onkelos") { value = "Onkelos" }
        return value
    }

    static func rank(of source: LibraryRelatedSource) -> Int? {
        rank(ofTitles: [source.collectiveTitle, source.heCollectiveTitle, source.heRef, source.displayRef])
    }

    static func rank(ofTitles titles: [String?]) -> Int? {
        titles.lazy.compactMap { $0 }.compactMap { ranks[normalized($0)] }.first
    }

    static func isDefault(rank: Int?) -> Bool { rank.map { known[$0].isDefault } ?? false }

    static func era(rank: Int?, category: String) -> Era {
        if let rank { return known[rank].era }
        let category = category.lowercased()
        if category.contains("targum") || category.contains("תרגו") { return .targum }
        if category.contains("midrash") || category.contains("מדרש") { return .midrash }
        return .more
    }
}

/// Which commentaries accompany the text. The same choice serves both layouts.
struct LibraryStudyCommentatorPicker: View {
    let groups: [LibraryStudyCommentaryGroup]
    let onDone: ([String]?) -> Void
    @State private var chosen: Set<String>
    @State private var usesDefault = false
    @State private var query = ""
    private let initial: Set<String>
    private let defaults: Set<String>
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(groups: [LibraryStudyCommentaryGroup], selected: [String], defaults: [String],
         onDone: @escaping ([String]?) -> Void) {
        self.groups = groups
        self.onDone = onDone
        self.initial = Set(selected)
        self.defaults = Set(defaults)
        _chosen = State(initialValue: Set(selected))
    }

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var visible: [LibraryStudyCommentaryGroup] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? groups : groups.filter { $0.title.localizedStandardContains(term) }
    }

    var body: some View {
        NavigationStack {
            ThemeList(isGrouped: true) {
                // The rows keep their place while the sheet is open.
                section(text("My Commentators", "המפרשים שלי"), visible.filter { initial.contains($0.id) })
                ForEach(LibraryStudyCommentator.Era.allCases, id: \.self) { era in
                    section(era.title(text), visible.filter { !initial.contains($0.id) && $0.era == era })
                }
                Section {
                    Button(text("Restore Default", "חזרה לברירת המחדל")) {
                        chosen = defaults
                        usesDefault = true
                    }
                }
            }
            .navigationTitle(text("Commentators", "מפרשים"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(text("Cancel", "ביטול"), role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("Done", "סיום")) {
                        if usesDefault { onDone(nil) }
                        else if chosen != initial { onDone(groups.map(\.id).filter(chosen.contains)) }
                        dismiss()
                    }
                    .accessibilityIdentifier("study-commentators-done")
                }
            }
        }
        .accessibilityIdentifier("study-commentators")
    }

    @ViewBuilder
    private func section(_ title: String, _ rows: [LibraryStudyCommentaryGroup]) -> some View {
        if !rows.isEmpty {
            Section(title) {
                ForEach(rows) { group in
                    Button {
                        usesDefault = false
                        if chosen.remove(group.id) == nil { chosen.insert(group.id) }
                    } label: {
                        HStack {
                            Text(group.title).foregroundStyle(Color.primary)
                            Spacer()
                            if chosen.contains(group.id) { Image(systemName: "checkmark").fontWeight(.semibold) }
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(chosen.contains(group.id) ? .isSelected : [])
                    .accessibilityIdentifier("study-commentary-choice-\(group.id)")
                }
            }
        }
    }
}

extension LibraryStudySourceBlock {
    /// "ח" of "בראשית א׳:ח׳". Otzaria's own text already carries its numbers.
    var number: String? {
        guard locator.backend != .otzaria, let colon = title.lastIndex(of: ":") else { return nil }
        let tail = title[title.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        guard !tail.isEmpty, tail.count <= 6 else { return nil }
        return tail.count == 2 && tail.hasSuffix("׳") ? String(tail.dropLast()) : tail
    }

    /// A book without chapters is written "מגילת אנטיוכוס ה׳"; `title` keeps the
    /// colon, which `number` is read from.
    var displayTitle: String {
        guard number != nil, let colon = title.lastIndex(of: ":"),
              case .canonicalRef(let ref) = locator.position, LibraryCanonicalAddress.depth(of: ref) == 1 else { return title }
        return title.replacingCharacters(in: colon...colon, with: " ")
    }
}

/// The verse number beside the text, on the first line's baseline.
struct LibraryStudyVerseNumber: View {
    let number: String
    let textSize: CGFloat
    var isCurrent = false

    var body: some View {
        Text("(\(number))")
            .font(Font(HebrewFont.font(named: HebrewFont.source.rawValue, size: textSize * 0.72, weight: isCurrent ? 700 : 400)))
            .foregroundStyle(isCurrent ? AnyShapeStyle(Color("HeaderColor")) : AnyShapeStyle(Color.primary.opacity(0.62)))
            .lineLimit(1)
            .fixedSize()
            // The text view's own top inset, and the difference in ascent.
            .padding(.top, 5 + textSize * 0.3)
    }
}
#endif
