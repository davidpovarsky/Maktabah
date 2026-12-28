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
/// - `.navonAppIcon` is the shape of Navon's own app icon, taken from HanlinSDK while the
///   app runs. When Navon's icon changes there, it changes here with the SDK.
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
    case foldPassage, unfoldPassage, showWhole, showInBox, translation, textSize, textIntegrity, board
    // Kinds of linked sources
    case kindCommentary, kindCommentaryGroup, kindTranslation, kindReference, kindSource, kindOther, kindOtherGroup
    // Study layouts
    case studyLayout, layoutBook, layoutCommentariesBelow, layoutPage, layoutParallel
    // Search
    case search, searchInText, searchOptions, filter, sort, stopSearch, searchFailed
    case searchData, searchDataMissing, rebuildIndex
    // Notes and marks
    case addNote, noteDraft, noteElsewhere, askElsewhere, taskElsewhere, shortcutActions, notesUnavailable, highlight, underline, markColor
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
    // Rows of menus and settings
    case groupBy, tag, timeline, bookPart, ascending, descending, reverseOrder
    case catalogueOrder, relevance, matchMode, exactPhrase, wordDistance, wordCount, allWords
    case anyWord, searchScope, sameParagraph, sameSection, excludeWords, prefixes, suffixes
    case spellingVariants, aramaic, quotationMarks, vowels, cantillation, noChoice, clearFilter
    case clearHistory, font, importFont, lineHeight, appearance, language, newFolder
    case moveToProfile, profile, groups, closeTab, previousTab, nextTab, openWindow
    case bookInfo, author, importBook, offlineLibrary, checkForUpdates, installUpdate, installedVersion
    case connect, model, sharedAccount, disconnect, endAccess, playTour, practice
    case resume, pause, stop, replay, explore, host, join
    case leave, present, otherComputer, reportProblem, launcherInToolbar, launcherFloating, launcherQuestionField
    case availableVersion, downloadSize, fuzzySearch, zayitSearch, mostWords, wordForms, identicalText
    case searchDictionary, repair, returnToPresenter, annotations, previousSection, nextSection, tocStructure
    case loadMore, refresh, provider, serviceAddress, openApp, appDefault, plainNote
    case formattedNote, blockEditor, documentType, editorPlacement, editorInSidebar, prepareNotes, convertNotes
    case reviewVersion, keepLocalVersion, keepBothVersions, sharedCopy, archive, restoreFromArchive, chiddush
    case article, research, chooseAction, copyStatus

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
        case .showWhole: (.system("arrow.up.and.down"), "הצגת הפירוש המלא")
        case .showInBox: (.system("arrow.down.and.line.horizontal.and.arrow.up"), "החזרת הפירוש לגובה קטן")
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
        case .layoutCommentariesBelow: (.system("text.alignright"), "פריסה: מפרשים מתחת לטקסט")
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
        case .noteElsewhere: (.system("note.text"), "הערה באפליקציית ההערות")
        case .askElsewhere: (.system("questionmark.bubble"), "שאלה באפליקציית ה-AI")
        case .taskElsewhere: (.system("checkmark.circle"), "משימה באפליקציית המשימות")
        case .shortcutActions: (.system("square.stack.3d.up"), "הפעולות של הקיצור iTorah")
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
        case .assistant: (.navonAppIcon, "נבון, וגם \"שאל את נבון\"")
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

        // MARK: שורות בתפריטים ובהגדרות
        case .groupBy: (.system("square.stack.3d.up"), "קיבוץ לפי")
        case .tag: (.system("tag"), "תגית")
        case .timeline: (.system("calendar.day.timeline.left"), "ציר זמן")
        case .bookPart: (.system("text.book.closed.fill"), "חלק בספר")
        case .ascending: (.system("arrow.up"), "סדר עולה")
        case .descending: (.system("arrow.down"), "סדר יורד")
        case .reverseOrder: (.system("arrow.up.arrow.down.circle"), "סדר הפוך")
        case .catalogueOrder: (.system("list.number"), "סדר הספרים")
        case .relevance: (.system("chart.bar"), "רלוונטיות")
        case .matchMode: (.system("text.badge.checkmark"), "אופן ההתאמה")
        case .exactPhrase: (.system("text.quote"), "צירוף מדויק")
        case .wordDistance: (.system("arrow.left.and.right"), "מרחק בין מילים")
        case .wordCount: (.system("number"), "מספר מילים")
        case .allWords: (.system("checklist"), "כל המילים")
        case .anyWord: (.system("checklist.unchecked"), "מילה כלשהי")
        case .searchScope: (.system("scope"), "טווח החיפוש")
        case .sameParagraph: (.system("paragraphsign"), "אותה פסקה")
        case .sameSection: (.system("list.bullet.indent"), "אותו סעיף")
        case .excludeWords: (.system("minus.circle"), "מילים לשלילה")
        case .prefixes: (.system("text.append"), "קידומות")
        case .suffixes: (.system("text.insert"), "סיומות")
        case .spellingVariants: (.system("character.cursor.ibeam"), "כתיב מלא וחסר")
        case .aramaic: (.system("character.bubble"), "ארמית")
        case .quotationMarks: (.system("quote.opening"), "גרשיים וראשי תיבות")
        case .vowels: (.system("textformat.abc.dottedunderline"), "ניקוד")
        case .cantillation: (.system("music.note"), "טעמים")
        case .noChoice: (.system("circle.slash"), "ללא")
        case .clearFilter: (.system("line.3.horizontal.decrease.circle"), "ניקוי הסינון")
        case .clearHistory: (.system("trash"), "ניקוי הכול")
        case .font: (.system("textformat"), "גופן")
        case .importFont: (.system("square.and.arrow.down.on.square"), "ייבוא גופן")
        case .lineHeight: (.system("arrow.up.and.down.text.horizontal"), "גובה השורה")
        case .appearance: (.system("paintpalette"), "מראה")
        case .language: (.system("character.book.closed.fill"), "שפה")
        case .newFolder: (.system("folder.badge.plus"), "תיקייה חדשה")
        case .moveToProfile: (.system("person.crop.circle.badge.checkmark"), "העברה לפרופיל")
        case .profile: (.system("person.crop.circle"), "פרופיל")
        case .groups: (.system("rectangle.stack"), "קבוצות")
        case .closeTab: (.system("xmark.square"), "סגירת כרטיסייה")
        case .previousTab: (.system("chevron.left.square"), "הכרטיסייה הקודמת")
        case .nextTab: (.system("chevron.right.square"), "הכרטיסייה הבאה")
        case .openWindow: (.system("macwindow.badge.plus"), "פתיחה בחלון חדש")
        case .bookInfo: (.system("info.circle"), "פרטי הספר")
        case .author: (.system("person"), "מחבר")
        case .importBook: (.system("square.and.arrow.down"), "ייבוא ספר")
        case .offlineLibrary: (.system("internaldrive"), "ספרייה ללא רשת")
        case .checkForUpdates: (.system("arrow.triangle.2.circlepath"), "בדיקת עדכונים")
        case .installUpdate: (.system("arrow.down.app"), "התקנת עדכון")
        case .installedVersion: (.system("checkmark.seal"), "הגרסה המותקנת")
        case .connect: (.system("link.circle"), "התחברות")
        case .model: (.system("cpu"), "מודל")
        case .sharedAccount: (.system("person.2"), "חשבון משותף")
        case .disconnect: (.system("xmark.icloud"), "ביטול החיבור")
        case .endAccess: (.system("lock"), "סיום הגישה לספר")
        case .playTour: (.system("play.circle"), "הפעלה אוטומטית")
        case .practice: (.system("hand.point.up.left"), "תרגול")
        case .resume: (.system("play"), "המשך")
        case .pause: (.system("pause"), "השהיה")
        case .stop: (.system("stop"), "עצירה")
        case .replay: (.system("arrow.counterclockwise"), "הפעלה מחדש")
        case .explore: (.system("map"), "שיטוט חופשי")
        case .host: (.system("person.wave.2"), "אירוח")
        case .join: (.system("person.badge.plus"), "כניסה")
        case .leave: (.system("rectangle.portrait.and.arrow.right"), "יציאה")
        case .present: (.system("rectangle.on.rectangle"), "הצגת מקור")
        case .otherComputer: (.system("desktopcomputer"), "הערות גם במחשב אחר")
        case .reportProblem: (.system("exclamationmark.bubble"), "דיווח על בעיה")
        case .launcherInToolbar: (.system("menubar.rectangle"), "כפתור העוזר: בסרגל הכלים")
        case .launcherFloating: (.system("capsule"), "כפתור העוזר: צף")
        case .launcherQuestionField: (.system("text.cursor"), "כפתור העוזר: שורת שאלה")
        case .availableVersion: (.system("seal"), "גרסה זמינה")
        case .downloadSize: (.system("arrow.down.doc"), "גודל ההורדה")
        case .fuzzySearch: (.system("character.bubble"), "חיפוש מקורב")
        case .zayitSearch: (.system("sparkles"), "חיפוש זית")
        case .mostWords: (.system("chart.pie"), "רוב המילים")
        case .wordForms: (.system("character.book.closed"), "צורות דקדוקיות של המילה")
        case .identicalText: (.system("equal.circle"), "טקסט זהה")
        case .searchDictionary: (.system("character.book.closed"), "מילון החיפוש")
        case .repair: (.system("wrench.adjustable"), "תיקון")
        case .returnToPresenter: (.system("arrow.uturn.backward"), "חזרה למציג")
        case .annotations: (.system("quote.closing"), "הערות וסימונים, כשם המסך")
        case .previousSection: (.system("chevron.up.square"), "הקטע הקודם בספר")
        case .nextSection: (.system("chevron.down.square"), "הקטע הבא בספר")
        case .tocStructure: (.system("list.bullet.indent"), "מבנה תוכן העניינים")
        case .loadMore: (.system("ellipsis.circle"), "תוצאות נוספות")
        case .refresh: (.system("arrow.clockwise"), "רענון הרשימה")
        case .provider: (.system("building.2"), "ספק של מודלים")
        case .serviceAddress: (.system("network"), "כתובת השירות")
        case .openApp: (.system("arrow.up.forward.app"), "פתיחת אפליקציה אחרת")
        case .appDefault: (.system("arrow.uturn.backward.circle"), "חזרה לברירת המחדל")
        case .plainNote: (.system("note.text"), "הערה רגילה")
        case .formattedNote: (.system("doc.richtext"), "הערה מעוצבת")
        case .blockEditor: (.system("square.grid.3x1.below.line.grid.1x2"), "עורך בלוקים")
        case .documentType: (.system("doc.text"), "סוג המסמך")
        case .editorPlacement: (.system("macwindow"), "היכן נפתח העורך")
        case .editorInSidebar: (.system("sidebar.trailing"), "העורך בחלונית הצד")
        case .prepareNotes: (.system("doc.badge.gearshape"), "הכנת הערות קיימות")
        case .convertNotes: (.system("arrow.2.squarepath"), "המרת הערות")
        case .reviewVersion: (.system("doc.text.magnifyingglass"), "קריאה ובדיקה של גרסה")
        case .keepLocalVersion: (.system("ipad.and.iphone"), "השארת הגרסה שבמכשיר")
        case .keepBothVersions: (.system("equal.circle"), "השארת שתי הגרסאות")
        case .sharedCopy: (.system("person.2.crop.square.stack"), "עותק משותף")
        case .archive: (.system("archivebox"), "העברה לארכיון")
        case .restoreFromArchive: (.system("tray.and.arrow.up"), "החזרה מהארכיון")
        case .chiddush: (.system("lightbulb"), "חידוש")
        case .article: (.system("newspaper"), "מאמר")
        case .research: (.system("graduationcap"), "מחקר")
        case .chooseAction: (.system("ellipsis.circle"), "הפעולה שתבוצע")
        case .copyStatus: (.system("info.circle"), "מצב העותק")
        }
    }

    enum Artwork: Equatable, Sendable {
        case system(String)
        case drawn(String, fallback: String)
        case navonAppIcon
    }

    var artwork: Artwork { entry.artwork }
    /// What the icon stands for, in Hebrew. It is never shown in the app.
    var meaning: String { entry.meaning }

    /// For places that accept only one of Apple's names, such as the SDK's screens
    /// and the command palette. A drawing gives its fallback here.
    var systemName: String {
        switch artwork {
        case let .system(name), let .drawn(_, name): name
        case .navonAppIcon: "sparkles"
        }
    }
}

extension Image {
    init(icon: MaayanotIcon) {
        switch icon.artwork {
        case let .system(name): self.init(systemName: name)
        case let .drawn(name, _): self.init(name)
        case .navonAppIcon:
            #if canImport(UIKit)
            if let shape = NavonAppIcon.shape { self.init(uiImage: shape) } else { self.init(systemName: icon.systemName) }
            #else
            self.init(systemName: icon.systemName)
            #endif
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

    @_disfavoredOverload
    init(_ title: some StringProtocol, icon: MaayanotIcon, @ViewBuilder content: () -> Content) {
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

extension Toggle where Label == SwiftUI.Label<Text, Image> {
    init(_ title: LocalizedStringKey, icon: MaayanotIcon, isOn: Binding<Bool>) {
        self.init(isOn: isOn) { SwiftUI.Label(title, icon: icon) }
    }

    @_disfavoredOverload
    init(_ title: some StringProtocol, icon: MaayanotIcon, isOn: Binding<Bool>) {
        self.init(isOn: isOn) { SwiftUI.Label(title, icon: icon) }
    }
}

extension Picker where Label == SwiftUI.Label<Text, Image> {
    init(_ title: LocalizedStringKey, icon: MaayanotIcon, selection: Binding<SelectionValue>,
         @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(title, icon: icon) }
    }

    @_disfavoredOverload
    init(_ title: some StringProtocol, icon: MaayanotIcon, selection: Binding<SelectionValue>,
         @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(title, icon: icon) }
    }
}

#if canImport(UIKit)
/// Navon's app icon as a one-colour picture for menus and bars.
enum NavonAppIcon {
    /// Nil when HanlinSDK's picture is missing, or has no transparent background to cut the shape from.
    static let shape: UIImage? = picture.flatMap { NavonAppIcon.shape(of: $0) }

    /// The SDK's resources are in the app and in most of its extensions; the others read the app's copy.
    private static var picture: CGImage? {
        let own = Bundle.main.bundleURL
        for place in [own, own.deletingLastPathComponent().deletingLastPathComponent()] {
            if let sdk = Bundle(url: place.appendingPathComponent("HanlinSDK_HanlinLocalization.bundle")),
               let image = UIImage(named: "applogo", in: sdk, compatibleWith: nil)?.cgImage { return image }
        }
        return nil
    }

    static func shape(of picture: CGImage, width: CGFloat = 24) -> UIImage? {
        // A small copy is enough to find where the drawing begins and ends.
        let side = 256
        var alpha = [UInt8](repeating: 0, count: side * side)
        let drawn = alpha.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        let filled = alpha.indices.filter { alpha[$0] > 8 }
        // An icon without a transparent background would become a plain square.
        guard drawn, !filled.isEmpty, filled.count < side * side * 9 / 10 else { return nil }
        let columns = filled.map { $0 % side }, rows = filled.map { $0 / side }
        let unit = CGFloat(picture.width) / CGFloat(side), unitY = CGFloat(picture.height) / CGFloat(side)
        let box = CGRect(x: CGFloat(columns.min()!) * unit, y: CGFloat(rows.min()!) * unitY,
                         width: CGFloat(columns.max()! - columns.min()! + 1) * unit,
                         height: CGFloat(rows.max()! - rows.min()! + 1) * unitY)
        guard let cut = picture.cropping(to: box) else { return nil }
        let scale = width / max(box.width, box.height)
        let size = CGSize(width: box.width * scale, height: box.height * scale)
        return UIGraphicsImageRenderer(size: size).image { _ in
            UIImage(cgImage: cut).draw(in: CGRect(origin: .zero, size: size))
        }.withRenderingMode(.alwaysTemplate)
    }
}

/// Lets `UIImage(icon:)` return a finished picture. An initializer of the class itself cannot,
/// and a picture built inside it would lose the mode that makes it follow the text's colour.
/// Not limited to classes on purpose: only then may the initializer replace `self`.
protocol MaayanotIconImage {}
extension UIImage: MaayanotIconImage {}

extension MaayanotIconImage {
    /// Nil only when the name is wrong, which `MaayanotIconTests` prevents.
    init?(icon: MaayanotIcon, withConfiguration configuration: UIImage.Configuration? = nil) {
        let image: UIImage? = switch icon.artwork {
        case let .system(name): UIImage(systemName: name, withConfiguration: configuration)
        case let .drawn(name, _): UIImage(named: name, in: .main, with: configuration)
        case .navonAppIcon:
            NavonAppIcon.shape ?? UIImage(systemName: icon.systemName, withConfiguration: configuration)
        }
        guard let image = image as? Self else { return nil }
        self = image
    }
}
#endif
