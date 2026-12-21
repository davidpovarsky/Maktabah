import Foundation

#if canImport(TorahInspectorCore)
import TorahInspectorCore
#else
enum TorahRelationshipKind: String, Sendable, Codable {
    case commentary
    case quotingCommentary
    case link
}

enum TorahSourceCategory: String, Sendable, Codable {
    case commentary
    case quotingCommentary
    case tanakh
    case talmud
    case midrash
    case targum
    case halakhah
    case other
}
#endif

struct OtzariaRelationshipClassification: Equatable, Sendable {
    let relationshipKind: TorahRelationshipKind
    let semanticCategory: TorahSourceCategory
    let displayCategory: String
    let displayType: String
}

enum OtzariaRelationshipClassifier {
    private static let commentaryTypes: Set<String> = [
        "COMMENTARY", "SUPER_COMMENTARY", "PARSHANUT", "DIBUR_HAMATCHIL",
        "ELUCIDATION", "EXPLICATION", "FOOTNOTES"
    ]

    static func classify(
        rawConnectionType: String,
        matchedSide: Int,
        currentBookId: Int,
        currentBookIsBaseBook: Bool,
        linkedBookId: Int,
        linkedBookTitle: String,
        linkedBookIsBaseBook: Bool,
        linkedBookDependenceType: String?,
        linkedCategoryPath: [String],
        relation: OtzariaBookRelation = .unknown
    ) -> OtzariaRelationshipClassification {
        let normalizedType = rawConnectionType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        // Case 1: Commentary types
        if commentaryTypes.contains(normalizedType) {
            if relation == .elsewhere { return reference("מראה מקום", path: linkedCategoryPath) }
            if relation == .baseOfCurrent { return reference("מקור", path: linkedCategoryPath) }
            if matchedSide == 0 || relation == .commentsOnCurrent {
                // Current book is source (base text), linked book is target (commentary)
                return OtzariaRelationshipClassification(
                    relationshipKind: .commentary,
                    semanticCategory: .commentary,
                    displayCategory: "Commentary",
                    displayType: localizedType(normalizedType)
                )
            } else {
                // matchedSide == 1: Current book is target, linked book is source
                // If linked book is a base text (reader is in commentary looking at base text)
                if linkedBookIsBaseBook {
                    return reference("מקור", path: linkedCategoryPath)
                } else if currentBookIsBaseBook || linkedBookDependenceType == "commentary" || isCommentaryByPathOrTitle(path: linkedCategoryPath, title: linkedBookTitle) {
                    // Current book is base text, linked book is the commentary found via inverse link
                    return OtzariaRelationshipClassification(
                        relationshipKind: .commentary,
                        semanticCategory: .commentary,
                        displayCategory: "Commentary",
                        displayType: localizedType(normalizedType)
                    )
                } else {
                    return reference("מקור", path: linkedCategoryPath)
                }
            }
        }

        // Case 2: Specific canonical connection types
        switch normalizedType {
        case "TARGUM":
            if relation == .elsewhere { return reference("מראה מקום", path: linkedCategoryPath) }
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .targum,
                displayCategory: "Targum",
                displayType: "תרגום"
            )

        case "MIDRASH":
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .midrash,
                displayCategory: "Midrash",
                displayType: "מדרש"
            )

        case "EIN_MISHPAT", "SIFREI_MITZVOT":
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .halakhah,
                displayCategory: "Halakhah",
                displayType: normalizedType == "EIN_MISHPAT" ? "עין משפט" : "ספרי מצוות"
            )

        case "MESORAT_HASHAS", "MISHNAH_IN_TALMUD":
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .talmud,
                displayCategory: "Talmud",
                displayType: "מסורת הש״ס"
            )

        case "QUOTATION":
            // A book that quotes this passage does not explain it.
            return reference("ציטוט", path: linkedCategoryPath)

        case "SOURCE":
            return reference("מקור", path: linkedCategoryPath)

        case "REFERENCE":
            return reference("מראה מקום", path: linkedCategoryPath)

        default:
            // "OTHER", "LINKER", "RELATED": a mention, also when the book that
            // mentions the passage is a commentary on something else.
            return reference("קישור", path: linkedCategoryPath)
        }
    }

    /// The category is what readers see and what `classify(category:type:)`
    /// reads back, so it names the shelf and never the inner folder "מפרשים".
    private static func reference(_ type: String, path: [String]) -> OtzariaRelationshipClassification {
        // "Targum" is a translation of the open text, which a mention is not.
        let shelf = categoryFromPath(path) ?? .other
        let semantic = shelf == .targum ? .tanakh : shelf
        let category: String = switch semantic {
        case .tanakh: "Tanakh"
        case .talmud: path.first == "משנה" ? "Mishnah" : "Talmud"
        case .midrash: "Midrash"
        case .halakhah: "Halakhah"
        default: path.first ?? "Other"
        }
        return OtzariaRelationshipClassification(relationshipKind: .link, semanticCategory: semantic,
                                                 displayCategory: category, displayType: type)
    }

    /// The study order of the shelves; categories without a rank follow in catalogue order.
    static func shelfRank(ofCategory category: String) -> Int {
        ["Targum", "Tanakh", "Mishnah", "Talmud", "Midrash", "Halakhah"].firstIndex(of: category) ?? 6
    }

    static func classify(
        source: OtzariaLinkedSource,
        currentBookId: Int,
        currentBookIsBaseBook: Bool
    ) -> OtzariaRelationshipClassification {
        classify(
            rawConnectionType: source.rawConnectionType,
            matchedSide: source.matchedSide,
            currentBookId: currentBookId,
            currentBookIsBaseBook: currentBookIsBaseBook,
            linkedBookId: source.linkedBookId,
            linkedBookTitle: source.bookTitle,
            linkedBookIsBaseBook: source.linkedBookIsBaseBook,
            linkedBookDependenceType: source.linkedBookDependenceType,
            linkedCategoryPath: source.linkedCategoryPath,
            relation: source.relation
        )
    }

    /// The shelves Sefaria itself names in each link, with their Hebrew names there.
    private static let sefariaShelves: [String: (semantic: TorahSourceCategory, hebrew: String)] = [
        "Tanakh": (.tanakh, "תנ״ך"), "Targum": (.targum, "תרגום"), "Mishnah": (.talmud, "משנה"),
        "Tosefta": (.talmud, "תוספתא"), "Talmud": (.talmud, "תלמוד"), "Midrash": (.midrash, "מדרש"),
        "Halakhah": (.halakhah, "הלכה"), "Kabbalah": (.other, "קבלה"), "Liturgy": (.other, "סדר התפילה"),
        "Jewish Thought": (.other, "מחשבת ישראל"), "Chasidut": (.other, "חסידות"), "Musar": (.other, "ספרי מוסר"),
        "Responsa": (.other, "שו״ת"), "Second Temple": (.other, "בית שני"),
        "Reference": (.other, "מילונים וספרי יעץ"), "Essay": (.other, "מאמרים"), "Guides": (.other, "מדריכים")
    ]

    /// The heading of a shelf that has no category of its own in the panel.
    static func shelfTitle(ofCategory category: String, hebrew: Bool) -> String {
        guard hebrew, let shelf = sefariaShelves[category], shelf.semantic == .other else { return category }
        return shelf.hebrew
    }

    static func classify(category: String, type: String) -> OtzariaRelationshipClassification {
        // A named shelf is certain. The type only tells how the link was found:
        // "quotation_auto_tanakh" is a Hasidic book that quotes a verse.
        if let shelf = sefariaShelves[category] {
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: shelf.semantic,
                displayCategory: category,
                displayType: type.isEmpty ? "קישור" : type
            )
        }
        let tokens = "\(category) \(type)".lowercased()
        if tokens.contains("quoting commentary") || tokens.contains("ציטוט פירוש") {
            return OtzariaRelationshipClassification(
                relationshipKind: .quotingCommentary,
                semanticCategory: .quotingCommentary,
                displayCategory: "Quoting Commentary",
                displayType: "ציטוט פירוש"
            )
        }
        if tokens.contains("commentary")
            || tokens.contains("super_commentary")
            || tokens.contains("parshanut")
            || tokens.contains("dibur_hamatchil")
            || tokens.contains("elucidation")
            || tokens.contains("explication")
            || tokens.contains("footnotes")
            || tokens.contains("פירוש")
            || tokens.contains("מפרש")
            || tokens.contains("פרשנות")
            || tokens.contains("ביאור") {
            return OtzariaRelationshipClassification(
                relationshipKind: .commentary,
                semanticCategory: .commentary,
                displayCategory: "Commentary",
                displayType: "פירוש"
            )
        }
        if tokens.contains("targum") || tokens.contains("תרגום") {
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .targum,
                displayCategory: "Targum",
                displayType: "תרגום"
            )
        }
        if tokens.contains("midrash") || tokens.contains("מדרש") {
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .midrash,
                displayCategory: "Midrash",
                displayType: "מדרש"
            )
        }
        if tokens.contains("ein_mishpat") || tokens.contains("עין משפט") || tokens.contains("halakh") || tokens.contains("הלכה") {
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .halakhah,
                displayCategory: "Halakhah",
                displayType: "הלכה"
            )
        }
        if tokens.contains("mishnah") || tokens.contains("mesorat_hashas") || tokens.contains("מסורת הש״ס") || tokens.contains("talmud") || tokens.contains("תלמוד") {
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .talmud,
                displayCategory: "Talmud",
                displayType: "מסורת הש״ס"
            )
        }
        if tokens.contains("tanakh") || tokens.contains("תנ״ך") || tokens.contains("תנ\"ך") || tokens.contains("תורה") {
            return OtzariaRelationshipClassification(
                relationshipKind: .link,
                semanticCategory: .tanakh,
                displayCategory: "Tanakh",
                displayType: "תנ״ך"
            )
        }
        return OtzariaRelationshipClassification(
            relationshipKind: .link,
            semanticCategory: .other,
            displayCategory: category.isEmpty ? "Other" : category,
            displayType: type.isEmpty ? "קישור" : type
        )
    }

    private static func localizedType(_ type: String) -> String {
        switch type {
        case "COMMENTARY": return "פירוש"
        case "SUPER_COMMENTARY": return "סופר-פירוש"
        case "PARSHANUT": return "פרשנות"
        case "DIBUR_HAMATCHIL": return "דיבור המתחיל"
        case "ELUCIDATION": return "ביאור"
        case "EXPLICATION": return "הסבר"
        case "FOOTNOTES": return "הערות"
        default: return type
        }
    }

    private static func isCommentaryByPathOrTitle(path: [String], title: String) -> Bool {
        let pathJoined = path.joined(separator: " ").lowercased()
        if pathJoined.contains("פירוש") || pathJoined.contains("מפרש") || pathJoined.contains("פרשנות") || pathJoined.contains("commentary") {
            return true
        }
        let titleLower = title.lowercased()
        if titleLower.hasPrefix("פירוש ") || titleLower.contains(" על ") || titleLower.hasPrefix("חידושי ") || titleLower.hasPrefix("ביאור ") {
            return true
        }
        return false
    }

    private static func categoryFromPath(_ path: [String]) -> TorahSourceCategory? {
        // The library's own shelves come first: the words below also occur
        // inside other names ("משנה תורה", "על התורה").
        switch path.first?.replacingOccurrences(of: "\"", with: "״") {
        case "תנ״ך": return .tanakh
        case "משנה", "תוספתא", "תלמוד", "תלמוד בבלי", "תלמוד ירושלמי": return .talmud
        case "מדרש": return .midrash
        case "הלכה": return .halakhah
        case "קבלה", "חסידות", "מחשבת ישראל", "ספרי מוסר", "שו״ת": return nil
        default: break
        }
        let joined = path.joined(separator: " ").lowercased()
        if joined.contains("תנ״ך") || joined.contains("תנ\"ך") || joined.contains("תורה") || joined.contains("נביאים") || joined.contains("כתובים") || joined.contains("tanakh") {
            return .tanakh
        }
        if joined.contains("בבלי") || joined.contains("ירושלמי") || joined.contains("משנה") || joined.contains("תלמוד") || joined.contains("talmud") {
            return .talmud
        }
        if joined.contains("מדרש") || joined.contains("midrash") {
            return .midrash
        }
        if joined.contains("הלכה") || joined.contains("שולחן ערוך") || joined.contains("משנה תורה") || joined.contains("halakh") {
            return .halakhah
        }
        if joined.contains("תרגום") || joined.contains("targum") {
            return .targum
        }
        return nil
    }
}
