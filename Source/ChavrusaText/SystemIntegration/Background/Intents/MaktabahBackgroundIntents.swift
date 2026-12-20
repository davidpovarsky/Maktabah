#if os(iOS) && canImport(AppIntents)
import AppIntents
#if !MAKTABAH_EXTENSION || MAAYANOT_SYSTEM_ACTIONS
import iTorahShortcutsActions
#endif
import Foundation
import OtzariaActionCore
import MaktabahBackgroundCore

struct FindMaktabahBooksIntent: AppIntent {
    static let title = LocalizedStringResource("Find Books", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Find books in a selected library and return them without opening the app.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Library", table: "SystemIntegration"), default: .otzaria) var library: MaktabahLibrarySource
    @Parameter(title: LocalizedStringResource("Book Name", table: "SystemIntegration")) var query: String
    static var parameterSummary: some ParameterSummary { Summary("Find \(\.$query) in \(\.$library)", table: "SystemIntegration") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[MaktabahBackgroundBookEntity]> {
        let works = try await MaktabahBackgroundLibraryService.shared.books(matching: query, backend: library.backend)
        try Task.checkCancellation()
        return .result(value: try works.map { try MaktabahBackgroundBookEntity(work: $0) })
    }
}

struct ListMaktabahBooksIntent: AppIntent {
    static let title = LocalizedStringResource("Get Library Books", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Return a page of books from the original library catalog.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Library", table: "SystemIntegration"), default: .otzaria) var library: MaktabahLibrarySource
    @Parameter(title: LocalizedStringResource("Maximum Results", table: "SystemIntegration"), default: 25) var limit: Int
    @Parameter(title: LocalizedStringResource("Skip Books", table: "SystemIntegration"), default: 0) var offset: Int
    static var parameterSummary: some ParameterSummary {
        Summary("Get books from \(\.$library)", table: "SystemIntegration") { \.$limit; \.$offset }
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[MaktabahBackgroundBookEntity]> {
        let works = try await MaktabahBackgroundLibraryService.shared.books(in: library.backend, offset: offset, limit: limit)
        try Task.checkCancellation()
        return .result(value: try works.map { try MaktabahBackgroundBookEntity(work: $0) })
    }
}

struct ResolveMaktabahReferenceIntent: AppIntent {
    static let title = LocalizedStringResource("Find a Passage", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Resolve a reference using the selected library's original reference resolver.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Library", table: "SystemIntegration"), default: .otzaria) var library: MaktabahLibrarySource
    @Parameter(title: LocalizedStringResource("Reference", table: "SystemIntegration")) var reference: String
    static var parameterSummary: some ParameterSummary { Summary("Find \(\.$reference) in \(\.$library)", table: "SystemIntegration") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[MaktabahBackgroundLocationEntity]> {
        let values = try await MaktabahBackgroundLibraryService.shared.resolveReference(reference, backend: library.backend)
        return .result(value: try values.map { try MaktabahBackgroundLocationEntity(reference: $0.reference, title: $0.title ?? reference) })
    }
}

struct GetMaktabahPassageTextIntent: AppIntent {
    static let title = LocalizedStringResource("Get Passage Text", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Return the original source text of a passage without opening a reader.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Passage", table: "SystemIntegration")) var passage: MaktabahBackgroundLocationEntity
    @Parameter(title: LocalizedStringResource("Maximum Segments", table: "SystemIntegration"), default: 32) var maximumSegments: Int
    static var parameterSummary: some ParameterSummary { Summary("Get text of \(\.$passage)", table: "SystemIntegration") { \.$maximumSegments } }

    @MainActor private func passageResult() async throws -> (String, IntentDialog) {
        let section = try await MaktabahBackgroundLibraryService.shared.sourceText(at: passage.reference, maximumSegments: maximumSegments)
        let text = section.segments.map { $0.sourceText.readerPlainText }.joined(separator: "\n\n")
        let dialog: IntentDialog = section.truncated
            ? IntentDialog(LocalizedStringResource("Returned the requested excerpt. More text is available in this section.", table: "SystemIntegration"))
            : IntentDialog(LocalizedStringResource("Returned the passage text.", table: "SystemIntegration"))
        try Task.checkCancellation()
        return (text, dialog)
    }

    #if !MAKTABAH_EXTENSION || MAAYANOT_SYSTEM_ACTIONS
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetView {
        let (text, dialog) = try await passageResult()
        try Task.checkCancellation()
        let snippet = NativeSnippetContent.richItem(
            title: String(localized: "Get Passage Text", table: "SystemIntegration"), subtitle: "")
        return .result(value: text, dialog: dialog, view: NativeSnippetContentView(content: snippet))
    }
    #else
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let (text, dialog) = try await passageResult()
        return .result(value: text, dialog: dialog)
    }
    #endif
}

struct GetMaktabahContentsIntent: AppIntent {
    static let title = LocalizedStringResource("Get Book Contents", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Return chapter and passage references from a book's original table of contents.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Book", table: "SystemIntegration")) var book: MaktabahBackgroundBookEntity
    @Parameter(title: LocalizedStringResource("Maximum Results", table: "SystemIntegration"), default: 100) var limit: Int
    static var parameterSummary: some ParameterSummary { Summary("Get contents of \(\.$book)", table: "SystemIntegration") { \.$limit } }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[MaktabahBackgroundLocationEntity]> & ProvidesDialog {
        let page = try await MaktabahBackgroundLibraryService.shared.tableOfContents(for: book.reference, limit: limit)
        let values = try page.values.map { try MaktabahBackgroundLocationEntity(reference: $0.locator, title: $0.title) }
        let dialog: IntentDialog = page.truncated ? IntentDialog(LocalizedStringResource("Returned the first entries. More contents are available.", table: "SystemIntegration")) : IntentDialog(LocalizedStringResource("Returned the book contents.", table: "SystemIntegration"))
        return .result(value: values, dialog: dialog)
    }
}

struct SearchMaktabahLibraryIntent: AppIntent {
    static let title = LocalizedStringResource("Search Library Text", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Search the selected library's original engine and return passages and excerpts in the background.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Library", table: "SystemIntegration"), default: .otzaria) var library: MaktabahLibrarySource
    @Parameter(title: LocalizedStringResource("Search Text", table: "SystemIntegration")) var text: String
    @Parameter(title: LocalizedStringResource("Search Mode", table: "SystemIntegration"), default: .phrase) var mode: MaktabahBackgroundSearchMode
    @Parameter(title: LocalizedStringResource("Maximum Results", table: "SystemIntegration"), default: 25) var limit: Int
    @Parameter(title: LocalizedStringResource("Skip Matches", table: "SystemIntegration")) var offset: Int?
    @Parameter(title: LocalizedStringResource("Word Distance", table: "SystemIntegration"), default: 0) var wordDistance: Int
    @Parameter(title: LocalizedStringResource("Book", table: "SystemIntegration")) var book: MaktabahBackgroundBookEntity?
    static var parameterSummary: some ParameterSummary {
        Summary("Search \(\.$library) for \(\.$text)", table: "SystemIntegration") { \.$mode; \.$book; \.$limit; \.$offset; \.$wordDistance }
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[MaktabahBackgroundLocationEntity]> & ProvidesDialog {
        let scope = try book.map { [try $0.reference] } ?? []
        let query = ActionSearchQuery(backend: library.actionBackend, text: text, scopeWorkRefs: scope,
                                      searchMode: mode.source, wordDistance: wordDistance, offset: offset ?? 0, limit: limit)
        let page = try await MaktabahBackgroundLibraryService.shared.search(query)
        try Task.checkCancellation()
        let values = try page.hits.map { try MaktabahBackgroundLocationEntity(reference: $0.locator, title: $0.title, excerpt: $0.snippet) }
        let dialog: IntentDialog = page.nextOffset == nil ? IntentDialog(LocalizedStringResource("Returned the search results.", table: "SystemIntegration")) : IntentDialog(LocalizedStringResource("More matches are available.", table: "SystemIntegration"))
        return .result(value: values, dialog: dialog)
    }
}

struct GetMaktabahRelatedSourcesIntent: AppIntent {
    static let title = LocalizedStringResource("Get Related Sources", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Return related passages and commentaries from the original library relationship provider.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Passage", table: "SystemIntegration")) var passage: MaktabahBackgroundLocationEntity
    @Parameter(title: LocalizedStringResource("Maximum Results", table: "SystemIntegration"), default: 25) var limit: Int
    static var parameterSummary: some ParameterSummary { Summary("Get sources related to \(\.$passage)", table: "SystemIntegration") { \.$limit } }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[MaktabahBackgroundLocationEntity]> & ProvidesDialog {
        let page = try await MaktabahBackgroundLibraryService.shared.related(to: passage.reference, limit: limit)
        let values = try page.values.map {
            try MaktabahBackgroundLocationEntity(reference: $0.locator, title: $0.displayRef,
                                                   excerpt: $0.category + " · " + $0.relationshipType)
        }
        let dialog: IntentDialog = page.truncated ? IntentDialog(LocalizedStringResource("Returned the first related sources. More are available.", table: "SystemIntegration")) : IntentDialog(LocalizedStringResource("Returned the related sources.", table: "SystemIntegration"))
        return .result(value: values, dialog: dialog)
    }
}
#endif
