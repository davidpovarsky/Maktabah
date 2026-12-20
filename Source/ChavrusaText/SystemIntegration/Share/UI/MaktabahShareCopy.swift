import Foundation

enum MaktabahShareCopy {
    private static func text(_ key: String, _ fallback: String) -> String {
        NSLocalizedString(key, tableName: "SystemIntegration", bundle: .main, value: fallback, comment: "")
    }
    static var title: String { text("share.title", "מעיינות") }
    static var search: String { text("share.search", "חיפוש") }
    static var library: String { text("share.library", "ספרייה") }
    static var query: String { text("share.query", "חיפוש בספרים") }
    static var source: String { text("share.source", "מקור") }
    static var backend: String { text("share.backend", "ספרייה") }
    static var cancel: String { text("share.cancel", "ביטול") }
    static var stop: String { text("share.stop", "עצור") }
    static var retry: String { text("share.retry", "נסה שוב") }
    static var loading: String { text("share.loading", "טוען…") }
    static var searching: String { text("share.searching", "מחפש…") }
    static var noResults: String { text("share.noResults", "לא נמצאו תוצאות") }
    static var enterQuery: String { text("share.enterQuery", "הקלידו מילים או בחרו ספר") }
    static var more: String { text("share.more", "תוצאות נוספות") }
    static var copySource: String { text("share.copySource", "Copy Source") }
    static var useSelection: String { text("share.useSelection", "השתמש בטקסט שנבחר") }
    static var selected: String { text("share.selected", "נבחר קטע מהמקור") }
    static var clearSelection: String { text("share.clearSelection", "נקה בחירה") }
    static var failure: String { text("share.failure", "לא ניתן להשלים את הפעולה") }
    static var inputTooLarge: String { text("share.inputTooLarge", "הטקסט גדול מדי. שתפו קטע קצר יותר.") }
    static var unsupported: String { text("share.unsupported", "אפשר לשתף טקסט, קישור או קטע מסומן.") }
    static var longQuery: String { text("share.longQuery", "בחרו עד 512 תווים לחיפוש.") }
    static var phrase: String { text("share.phrase", "ביטוי מדויק") }
    static var contains: String { text("share.contains", "כל המילים") }
    static var mode: String { text("share.mode", "אופן החיפוש") }
    static var sourceUnavailable: String { text("share.sourceUnavailable", "המקור אינו זמין כעת.") }
    static var cancelled: String { text("share.cancelled", "הפעולה בוטלה") }
    static var contents: String { text("share.contents", "Contents") }
    static var related: String { text("share.related", "Related Sources") }
    static var sourceActions: String { text("share.sourceActions", "Source Actions") }
    static var noContents: String { text("share.noContents", "No contents are available for this book.") }
    static var noRelated: String { text("share.noRelated", "No related sources were found for this passage.") }
    static var boundedSources: String { text("share.boundedSources", "Showing the first 100 entries.") }
    static var saveTitle: String { text("share.saveTitle", "Save in Otzaria") }
    static var addNote: String { text("share.addNote", "Add Note") }
    static var addFavorite: String { text("share.addFavorite", "Add to Favorites") }
    static var preparingNote: String { text("share.preparingNote", "Preparing Note") }
    static var saving: String { text("share.saving", "Saving") }
    static var close: String { text("share.close", "Close") }
}
