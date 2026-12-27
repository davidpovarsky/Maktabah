import SwiftUI

/// Every icon our own screens show, in one place: one line per meaning.
///
/// To change an icon, change its line in `artwork` below. Screens name the
/// meaning (`Label("…", icon: .library)`), never the symbol.
///
/// - `.system("book.closed")` is one of Apple's symbols; the names are in the
///   SF Symbols app.
/// - `.drawn("name", fallback: "book.closed")` is our own drawing: a symbol image
///   set (`name.symbolset`) in an asset catalogue. It follows colour, text size and
///   weight as Apple's do. The fallback serves the few places that accept only
///   Apple's names (see `systemName`).
///
/// Two lines may share a symbol: they are different meanings and can part later.
/// Screens that come from the original Maktabah keep their own symbols, and
/// `Scripts/check-icon-literals.py` stops new symbol names in our own files.
enum MaayanotIcon: String, CaseIterable, Sendable {
    // Library and books
    case library, libraryFilled, book, bookFilled, bookLinked, openBook, continueReading, folder
    // Reading and study
    case contents, studyPanel, studyPanelOpen
    case sidebarOnLeft, sidebarOnRight
    case commentators, passage, relatedSources, addLink, noLinks, morePassageSources
    case foldPassage, unfoldPassage, translation, textSize, textIntegrity, board
    // Kinds of linked sources
    case kindCommentary, kindCommentaryGroup, kindTranslation, kindReference, kindSource, kindOther, kindOtherGroup
    // Study layouts
    case studyLayout, layoutBook, layoutMikraotGedolot, layoutPage, layoutParallel
    // Search
    case search, searchInText, searchOptions, filter, sort, stopSearch, searchFailed
    case searchData, searchDataMissing, rebuildIndex
    // Notes and marks
    case addNote, noteDraft, notesUnavailable, highlight, underline, markColor
    // Corrections of the text
    case suggestCorrection, photo
    // The note editor and its copies elsewhere
    case noteEditor, openLarge, hideNoteEditor, noteOwnerUnavailable, noteWindowClosed
    case iCloudInOrder, iCloudConflict, differentVersions, synchronize, synchronizeLinked, waitingForSync
    case receive, manageSharedCopy
    // Shelves
    case history, conversationHistory, bookmark, addFavorite, removeFavorite
    // Tabs and groups
    case allTabs, newTab, openInNewTab, duplicate, moveToGroup, closeOtherTabs, showAsGrid, showAsList
    // Assistant and add-ons
    case assistant, assistantSkills, studyChat, conversations, assistantTools, servers, send, stopAnswer
    case contentUnavailable, addOns
    // Settings and profiles
    case settings, manageProfiles
    // Actions
    case add, edit, delete, hide, close, cancel, copy, copyWithSource, share, save
    case download, downloads, retry, help, more, chooseDatabase, chooseFile
    // Moving about
    case back, backInHebrew, forward, returnToText, expand, collapse, collapsedInHebrew
    // State
    case selected, checked, unchecked, currentPage, otherPage, done, problem, warning, connectionProblem

    /// The list. The words beside each icon are its meaning, for the owner.
    private var entry: (artwork: Artwork, meaning: String) {
        switch self {
        // MARK: ספרייה וספרים
        case .library: (.system("books.vertical"), "ספרייה")
        case .libraryFilled: (.system("books.vertical.fill"), "ספרייה, מודגשת")
        case .book: (.system("book.closed"), "ספר")
        case .bookFilled: (.system("book.closed.fill"), "ספר, על כריכה")
        case .bookLinked: (.system("book.closed.fill"), "ספר שיש לו קישורים")
        case .openBook: (.system("book"), "פתיחת ספר")
        case .continueReading: (.system("book.pages"), "המשך קריאה")
        case .folder: (.system("folder"), "קטגוריה בספרייה")

        // MARK: קריאה ולימוד
        case .contents: (.system("list.bullet"), "תוכן עניינים")
        case .studyPanel: (.system("sidebar.trailing"), "חלונית הלימוד, סגורה")
        case .studyPanelOpen: (.system("rectangle.trailingthird.inset.filled"), "חלונית הלימוד, פתוחה")
        case .sidebarOnLeft: (.system("sidebar.left"), "סרגל צד משמאל")
        case .sidebarOnRight: (.system("sidebar.right"), "סרגל צד מימין")
        case .commentators: (.system("text.book.closed"), "מפרשים")
        case .passage: (.system("text.quote"), "קטע בספר")
        case .relatedSources: (.system("link"), "מקורות קשורים")
        case .addLink: (.system("link.badge.plus"), "אין קישורים")
        case .noLinks: (.system("link"), "אין מקורות לשורה")
        case .morePassageSources: (.system("plus.circle"), "מפרשים נוספים לקטע")
        case .foldPassage: (.system("rectangle.compress.vertical"), "קיפול קטע")
        case .unfoldPassage: (.system("rectangle.expand.vertical"), "פתיחת קטע מקופל")
        case .translation: (.system("globe"), "תרגום")
        case .textSize: (.system("textformat.size"), "גודל הטקסט")
        case .textIntegrity: (.system("text.badge.checkmark"), "בדיקת הטקסט")
        case .board: (.system("rectangle.and.pencil.and.ellipsis"), "לוח")

        // MARK: סוגי מקורות
        case .kindCommentary: (.system("text.book.closed"), "פירוש")
        case .kindCommentaryGroup: (.system("text.book.closed"), "קבוצת מפרשים")
        case .kindTranslation: (.system("character.book.closed"), "תרגום, כסוג מקור")
        case .kindReference: (.system("link"), "מראה מקום")
        case .kindSource: (.system("doc.text"), "מקור")
        case .kindOther: (.system("arrow.triangle.branch"), "מקור אחר")
        case .kindOtherGroup: (.system("books.vertical"), "קבוצת מקורות אחרים")

        // MARK: פריסות לימוד
        case .studyLayout: (.system("rectangle.3.group"), "פריסת הלימוד")
        case .layoutBook: (.system("book"), "פריסה: ספר")
        case .layoutMikraotGedolot: (.system("text.alignright"), "פריסה: מקראות גדולות")
        case .layoutPage: (.system("rectangle.split.3x1"), "פריסה: דף")
        case .layoutParallel: (.system("rectangle.split.2x1"), "פריסה: מקביל")

        // MARK: חיפוש
        case .search: (.system("magnifyingglass"), "חיפוש")
        case .searchInText: (.system("text.magnifyingglass"), "חיפוש בטקסט")
        case .searchOptions: (.system("slider.horizontal.3"), "אפשרויות וניהול")
        case .filter: (.system("line.3.horizontal.decrease"), "סינון")
        case .sort: (.system("arrow.up.arrow.down"), "מיון")
        case .stopSearch: (.system("stop.circle"), "החיפוש נעצר")
        case .searchFailed: (.system("exclamationmark.magnifyingglass"), "החיפוש נכשל")
        case .searchData: (.system("internaldrive"), "נתוני חיפוש")
        case .searchDataMissing: (.system("externaldrive.badge.exclamationmark"), "נתוני חיפוש חסרים")
        case .rebuildIndex: (.system("arrow.triangle.2.circlepath"), "בניית אינדקס")

        // MARK: הערות וסימונים
        case .addNote: (.system("square.and.pencil"), "הוספת הערה")
        case .noteDraft: (.system("note.text.badge.plus"), "טיוטת הערה")
        case .notesUnavailable: (.system("folder.badge.questionmark"), "ההערות אינן זמינות")
        case .highlight: (.system("highlighter"), "הדגשה")
        case .underline: (.system("underline"), "קו תחתון")
        case .markColor: (.system("circle.fill"), "צבע הסימון")

        // MARK: עורך ההערות והעותקים שלהן
        case .noteEditor: (.system("pencil.and.outline"), "עורך ההערות")
        case .openLarge: (.system("arrow.up.left.and.arrow.down.right"), "פתיחת ההערה בגדול")
        case .hideNoteEditor: (.system("rectangle.compress.vertical"), "הסתרת העורך")
        case .noteOwnerUnavailable: (.system("lock.doc"), "ההערה אינה זמינה לעריכה")
        case .noteWindowClosed: (.system("doc"), "חלון ההערה נסגר")
        case .iCloudInOrder: (.system("checkmark.icloud"), "אין התנגשויות ב-iCloud")
        case .iCloudConflict: (.system("exclamationmark.icloud"), "התנגשויות ב-iCloud")
        case .differentVersions: (.system("arrow.triangle.branch"), "יש שתי גרסאות להערה")
        case .synchronize: (.system("arrow.triangle.2.circlepath"), "עדכון העותק")
        case .synchronizeLinked: (.system("arrow.triangle.2.circlepath.circle"), "סנכרון הערה מקושרת")
        case .waitingForSync: (.system("clock"), "הסנכרון ממתין")
        case .receive: (.system("square.and.arrow.down"), "קבלת שינויים")
        case .manageSharedCopy: (.system("archivebox"), "ניהול העותק המשותף")

        // MARK: מדפים
        case .history: (.system("clock"), "היסטוריה")
        case .conversationHistory: (.system("clock.arrow.circlepath"), "שיחות קודמות")
        case .bookmark: (.system("bookmark"), "סימנייה")
        case .addFavorite: (.system("star"), "הוספה למועדפים")
        case .removeFavorite: (.system("star.slash"), "הסרה מהמועדפים")

        // MARK: כרטיסיות וקבוצות
        case .allTabs: (.system("square.on.square"), "כל הכרטיסיות")
        case .newTab: (.system("plus"), "כרטיסייה חדשה")
        case .openInNewTab: (.system("plus.square.on.square"), "פתיחה בכרטיסייה חדשה")
        case .duplicate: (.system("square.on.square"), "שכפול")
        case .moveToGroup: (.system("arrow.right.square"), "העברה לקבוצה")
        case .closeOtherTabs: (.system("rectangle.stack.badge.minus"), "סגירת שאר הכרטיסיות")
        case .showAsGrid: (.system("square.grid.2x2"), "תצוגת רשת")
        case .showAsList: (.system("list.bullet"), "תצוגת רשימה")

        // MARK: נבון ותוספים
        case .assistant: (.system("sparkles"), "נבון")
        case .assistantSkills: (.system("sparkles"), "כלים ומיומנויות")
        case .studyChat: (.system("bubble.left.and.text.bubble.right"), "שיחת לימוד")
        case .conversations: (.system("bubble.left.and.bubble.right"), "שיחות")
        case .assistantTools: (.system("wrench.and.screwdriver"), "כלי עזר")
        case .servers: (.system("server.rack"), "שרתים")
        case .send: (.system("arrow.up.circle.fill"), "שליחה")
        case .stopAnswer: (.system("stop.circle.fill"), "עצירת התשובה")
        case .contentUnavailable: (.system("rectangle.slash"), "התוכן אינו זמין")
        case .addOns: (.system("square.grid.2x2"), "תוספים")

        // MARK: הגדרות ופרופילים
        case .settings: (.system("gearshape"), "הגדרות")
        case .manageProfiles: (.system("person.crop.circle.badge.plus"), "ניהול פרופילים")

        // MARK: תיקוני טקסט
        case .suggestCorrection: (.system("character.cursor.ibeam"), "הצעת תיקון לטקסט")
        case .photo: (.system("photo"), "צילום מהספר")

        // MARK: פעולות
        case .add: (.system("plus"), "הוספה")
        case .edit: (.system("pencil"), "עריכה")
        case .delete: (.system("trash"), "מחיקה")
        case .hide: (.system("eye.slash"), "הסתרה")
        case .close: (.system("xmark"), "סגירה")
        case .cancel: (.system("xmark.circle"), "ביטול וניקוי")
        case .copy: (.system("doc.on.doc"), "העתקה")
        // As the original Maktabah's "Copy with reference"; a quotation mark is a passage.
        case .copyWithSource: (.system("doc.on.clipboard"), "העתקה עם מקור")
        case .share: (.system("square.and.arrow.up"), "שיתוף")
        case .save: (.system("square.and.arrow.down"), "שמירה")
        case .download: (.system("icloud.and.arrow.down"), "הורדה")
        case .downloads: (.system("arrow.down.circle"), "ספרים שהורדו")
        case .retry: (.system("arrow.clockwise"), "ניסיון חוזר")
        case .help: (.system("questionmark.circle"), "עזרה")
        case .more: (.system("ellipsis"), "עוד")
        case .chooseDatabase: (.system("externaldrive"), "בחירת מסד נתונים")
        case .chooseFile: (.system("folder"), "בחירת קובץ")

        // MARK: מעבר ותנועה
        case .back: (.system("chevron.backward"), "חזרה")
        // These two views are written in Hebrew only, so their arrows are fixed.
        case .backInHebrew: (.system("chevron.right"), "חזרה, במסך עברי קבוע")
        case .collapsedInHebrew: (.system("chevron.left"), "מקופל, במסך עברי קבוע")
        case .forward: (.system("chevron.forward"), "כניסה פנימה")
        case .returnToText: (.system("arrow.uturn.backward"), "חזרה לטקסט")
        case .expand: (.system("chevron.down"), "פתיחה")
        case .collapse: (.system("chevron.up"), "צמצום")

        // MARK: מצב
        case .selected: (.system("checkmark"), "נבחר")
        case .checked: (.system("checkmark.circle.fill"), "מסומן")
        case .unchecked: (.system("circle"), "לא מסומן")
        case .currentPage: (.system("circle.fill"), "העמוד הנוכחי")
        case .otherPage: (.system("circle"), "עמוד אחר")
        case .done: (.system("checkmark.circle"), "הושלם")
        case .problem: (.system("exclamationmark.circle"), "תקלה")
        case .warning: (.system("exclamationmark.triangle"), "אזהרה")
        case .connectionProblem: (.system("wifi.exclamationmark"), "הטעינה נכשלה")
        }
    }

    enum Artwork: Equatable, Sendable {
        case system(String)
        case drawn(String, fallback: String)
    }

    var artwork: Artwork { entry.artwork }
    /// What the icon stands for, in Hebrew. It is never shown in the app.
    var meaning: String { entry.meaning }

    /// For places that accept only one of Apple's names, such as the SDK's screens
    /// and the command palette. A drawing gives its fallback here.
    var systemName: String {
        switch artwork {
        case let .system(name), let .drawn(_, name): name
        }
    }
}

extension Image {
    init(icon: MaayanotIcon) {
        switch icon.artwork {
        case let .system(name): self.init(systemName: name)
        case let .drawn(name, _): self.init(name)
        }
    }
}

// The same forms as SwiftUI's `systemImage:`. As there, a literal title is
// translated and a string from a variable is shown as it is.
extension Label where Title == Text, Icon == Image {
    init(_ title: LocalizedStringKey, icon: MaayanotIcon) {
        self.init { Text(title) } icon: { Image(icon: icon) }
    }

    @_disfavoredOverload
    init(_ title: LocalizedStringResource, icon: MaayanotIcon) {
        self.init { Text(title) } icon: { Image(icon: icon) }
    }

    @_disfavoredOverload
    init(_ title: some StringProtocol, icon: MaayanotIcon) {
        self.init { Text(title) } icon: { Image(icon: icon) }
    }
}

// `@preconcurrency`, as on SwiftUI's own: a plain `() -> Void` is accepted as the action.
extension Button where Label == SwiftUI.Label<Text, Image> {
    @preconcurrency
    init(_ title: LocalizedStringKey, icon: MaayanotIcon, role: ButtonRole? = nil,
         action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, icon: icon) }
    }

    @_disfavoredOverload @preconcurrency
    init(_ title: some StringProtocol, icon: MaayanotIcon, role: ButtonRole? = nil,
         action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, icon: icon) }
    }
}

extension Menu where Label == SwiftUI.Label<Text, Image> {
    init(_ title: LocalizedStringKey, icon: MaayanotIcon, @ViewBuilder content: () -> Content) {
        self.init(content: content) { SwiftUI.Label(title, icon: icon) }
    }
}

extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    init(_ title: LocalizedStringKey, icon: MaayanotIcon, description: Text? = nil) {
        self.init { SwiftUI.Label(title, icon: icon) } description: { description }
    }

    @_disfavoredOverload
    init(_ title: some StringProtocol, icon: MaayanotIcon, description: Text? = nil) {
        self.init { SwiftUI.Label(title, icon: icon) } description: { description }
    }
}

#if canImport(UIKit)
extension UIImage {
    /// Nil only when the name is wrong, which `MaayanotIconTests` prevents.
    convenience init?(icon: MaayanotIcon, withConfiguration configuration: UIImage.Configuration? = nil) {
        switch icon.artwork {
        case let .system(name): self.init(systemName: name, withConfiguration: configuration)
        case let .drawn(name, _): self.init(named: name, in: .main, with: configuration)
        }
    }
}
#endif
