import Foundation

// These are the explicit reader-publication and provider-completion boundaries.
// Production Request, state decisions, fragments, hydrate, controller identity,
// repository, models, paragraph ranges and annotation contexts are compiled.
struct ContentToken: Sendable { let id = UUID() }
struct ContentLoadCoordinator {
    var token: ContentToken?
    func currentRequestToken() -> ContentToken? { token }
}
enum ReaderState { case ready, error(String) }
struct ReaderBook { var id: Int; var backendLocator: TextLocator? }
@MainActor final class ReaderViewModel {
    var currentLocator: TextLocator?
    var currentBook: ReaderBook?
    var selectedTextVersion: LibraryTextVersionSelection?
    var contentLoadCoordinator = ContentLoadCoordinator()
    var loadedBackendContentToken: ContentToken?
    var state: ReaderState = .ready
    var currentContentId = 7
    var currentReaderTextMode: LibraryReaderTextMode = .source
    var contentText = "ש\u{05C1}\u{05B0} מקור ראשי unchanged"
    var hasCurrentBackendContent = true
    init(backend: BackendID) {
        let locator = Self.locator(backend, work: "original-work", unit: 7)
        currentLocator = locator
        currentBook = ReaderBook(id: 19, backendLocator: locator)
        let token = ContentToken()
        contentLoadCoordinator.token = token
        loadedBackendContentToken = token
    }
    static func locator(_ backend: BackendID, work: String, unit: Int) -> TextLocator {
        TextLocator(backend: backend, workKey: work,
                    position: backend == .otzaria ? .legacyLine(unit) : .canonicalRef("\(work) \(unit)"))
    }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var generation: UInt64 = 1
}

import SwiftUI
struct CompileOnlyStudyPreferences { var commentaryFontSize: Double = 18 }
extension ReaderViewModel { var studyLayoutPreferences: CompileOnlyStudyPreferences { .init() } }
struct StudyWorkspaceText {
    let locale: Locale
    func callAsFunction(_ english: String, _ hebrew: String) -> String { english }
}
struct LibraryStudyColumns<Content: View>: View {
    let count: Int
    let content: Content
    init(count: Int, @ViewBuilder content: () -> Content) {
        self.count = count; self.content = content()
    }
    var body: some View { content }
}
struct LibraryStudyAnnotatedText: View {
    let context: LibraryStudyTextContext
    let reader: ReaderViewModel
    let fontSize: CGFloat
    let sourceIsCurrent: () -> Bool
    let onTap: ((Int) -> Void)?
    var body: some View { EmptyView() }
}
