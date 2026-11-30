#if os(iOS) && canImport(AppIntents)
import AppIntents
import Foundation
import OtzariaActionCore

struct AddMaktabahNoteIntent: AppIntent {
    static let title = LocalizedStringResource("Add a Passage Note", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Save a passage note without opening the app.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Passage", table: "SystemIntegration")) var passage: MaktabahBackgroundLocationEntity
    @Parameter(title: LocalizedStringResource("Note", table: "SystemIntegration")) var note: String
    @Parameter(title: LocalizedStringResource("Selected Text", table: "SystemIntegration")) var selectedText: String?

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let receipt = try await MaktabahBackgroundUserDataService.shared.createNote(
            at: passage.reference, note: note, selectedText: selectedText)
        return .result(value: receipt.persistentIdentifier,
            dialog: IntentDialog(LocalizedStringResource("Saved the note.", table: "SystemIntegration")))
    }
}

struct SetMaktabahPassageFavoriteIntent: AppIntent {
    static let title = LocalizedStringResource("Set Passage Favorite", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Add or remove a passage in favorites without opening the app.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Passage", table: "SystemIntegration")) var passage: MaktabahBackgroundLocationEntity
    @Parameter(title: LocalizedStringResource("Favorite", table: "SystemIntegration"), default: true) var favorite: Bool

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        _ = try await MaktabahBackgroundUserDataService.shared.setFavorite(favorite, at: passage.reference)
        let dialog = favorite
            ? LocalizedStringResource("Added to favorites.", table: "SystemIntegration")
            : LocalizedStringResource("Removed from favorites.", table: "SystemIntegration")
        return .result(value: favorite, dialog: IntentDialog(dialog))
    }
}

struct SetMaktabahBookFavoriteIntent: AppIntent {
    static let title = LocalizedStringResource("Set Book Favorite", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource("Add or remove a book in favorites without opening the app.", table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Book", table: "SystemIntegration")) var book: MaktabahBackgroundBookEntity
    @Parameter(title: LocalizedStringResource("Favorite", table: "SystemIntegration"), default: true) var favorite: Bool

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let work = try await MaktabahBackgroundLibraryService.shared.work(for: book.reference)
        _ = try await MaktabahBackgroundUserDataService.shared.setFavorite(favorite,
            at: ActionAppIdentityBridge.actionRef(work.locator))
        let dialog = favorite
            ? LocalizedStringResource("Added to favorites.", table: "SystemIntegration")
            : LocalizedStringResource("Removed from favorites.", table: "SystemIntegration")
        return .result(value: favorite, dialog: IntentDialog(dialog))
    }
}
#endif
