#if os(iOS) && !MAKTABAH_EXTENSION
import AppIntents

/// Preconfigured shortcuts expose background work; existing navigation intents
/// and public deep links keep their original identities and availability.
struct MaktabahNativeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: FindMaktabahBooksIntent(),
            phrases: ["Find books in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Find Books", table: "SystemIntegration"),
            systemImageName: "books.vertical")
        AppShortcut(intent: ListMaktabahBooksIntent(),
            phrases: ["Get library books in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Get Library Books", table: "SystemIntegration"),
            systemImageName: "list.bullet")
        AppShortcut(intent: ResolveMaktabahReferenceIntent(),
            phrases: ["Find a passage in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Find a Passage", table: "SystemIntegration"),
            systemImageName: "text.book.closed")
        AppShortcut(intent: GetMaktabahPassageTextIntent(),
            phrases: ["Get passage text in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Get Passage Text", table: "SystemIntegration"),
            systemImageName: "text.alignright")
        AppShortcut(intent: GetMaktabahContentsIntent(),
            phrases: ["Get book contents in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Get Book Contents", table: "SystemIntegration"),
            systemImageName: "list.bullet.indent")
        AppShortcut(intent: SearchMaktabahLibraryIntent(),
            phrases: ["Search library text in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Search Library Text", table: "SystemIntegration"),
            systemImageName: "magnifyingglass")
        AppShortcut(intent: GetMaktabahRelatedSourcesIntent(),
            phrases: ["Get related sources in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Get Related Sources", table: "SystemIntegration"),
            systemImageName: "link")
        AppShortcut(intent: AddMaktabahNoteIntent(),
            phrases: ["Add a note in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Add a Passage Note", table: "SystemIntegration"),
            systemImageName: "square.and.pencil")
        AppShortcut(intent: SetMaktabahPassageFavoriteIntent(),
            phrases: ["Set a passage favorite in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Set Passage Favorite", table: "SystemIntegration"),
            systemImageName: "star")
        AppShortcut(intent: SetMaktabahBookFavoriteIntent(),
            phrases: ["Set a book favorite in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Set Book Favorite", table: "SystemIntegration"),
            systemImageName: "book.closed")
    }
}
#endif
