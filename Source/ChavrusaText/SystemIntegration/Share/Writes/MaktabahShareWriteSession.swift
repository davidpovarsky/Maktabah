#if os(iOS)
import CryptoKit
import Foundation
import Observation
import OtzariaActionCore

/// The Share host adds original write operations to the same compact browser.
/// It holds only an unsaved draft; the original repository owns every commit.
@MainActor @Observable
final class MaktabahShareWriteSession {
    let reader = MaktabahCompactShareModel()
    var draft: MaktabahBackgroundNoteDraft?
    var errorMessage: String?
    private(set) var isPreparing = false
    private(set) var isAddingFavorite = false
    var isBusy: Bool { isPreparing || isAddingFavorite }

    @ObservationIgnored private var preparation: Task<Void, Never>?
    @ObservationIgnored private var preparationGeneration = UUID()
    @ObservationIgnored private var favoriteTask: Task<Void, Never>?

    func prepareNote() {
        guard !isBusy, draft == nil else { return }
        do {
            let selection = try noteSelection()
            let note = initialNote
            let generation = UUID()
            preparationGeneration = generation
            isPreparing = true
            errorMessage = nil
            preparation = Task { [weak self] in
                guard let self else { return }
                do {
                    let value = try await MaktabahBackgroundUserDataService.shared.prepareNote(
                        at: selection.locator, note: note, selectedText: selection.text,
                        selectedRange: selection.range, textMode: selection.mode)
                    try Task.checkCancellation()
                    guard preparationGeneration == generation else { return }
                    guard value.sourceDigest == selection.sourceDigest else {
                        throw MaktabahUserDataWriteError.changedSource
                    }
                    draft = value
                    isPreparing = false
                } catch {
                    guard preparationGeneration == generation else { return }
                    isPreparing = false
                    if !(error is CancellationError) { errorMessage = message(error) }
                }
            }
        } catch { errorMessage = message(error) }
    }

    func addFavorite(onSaved: @escaping @MainActor (ActionUserDataMutationReceipt) -> Void) {
        guard !isBusy, draft == nil, let locator = reader.preferredPassageLocator else { return }
        do {
            let reference = try ActionAppIdentityBridge.actionRef(locator)
            isAddingFavorite = true
            errorMessage = nil
            favoriteTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let receipt = try await MaktabahBackgroundUserDataService.shared.setFavorite(true, at: reference)
                    // A durable COMMIT remains success even when the system
                    // dismisses the sheet while the original owner is returning.
                    isAddingFavorite = false
                    onSaved(receipt)
                } catch {
                    isAddingFavorite = false
                    errorMessage = message(error)
                }
            }
        } catch { errorMessage = message(error) }
    }

    func cancelPreparation() {
        preparation?.cancel()
        preparation = nil
        preparationGeneration = UUID()
        isPreparing = false
    }

    func cancelDraft() {
        cancelPreparation()
        draft = nil
    }

    func hostDidDisappear() {
        cancelPreparation()
        favoriteTask?.cancel()
        reader.cancelAll()
        // The original save owner checks cancellation before COMMIT. An
        // initiated write retains its actual outcome; dismissal is no rollback.
    }

    private var initialNote: String? {
        guard let input = reader.input else { return nil }
        let parts = [input.text, input.sourceURL?.absoluteString ?? ""]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        // Keep the supplied text intact. The original editor validates its
        // 64 KB save limit and lets the user shorten it without losing the draft.
        return parts.isEmpty ? nil : parts.joined(separator: "\n\n")
    }

    private struct NoteSelection {
        let locator: TextLocator
        let mode: LibraryReaderTextMode
        let text: String?
        let range: NSRange?
        let sourceDigest: String
    }

    private func noteSelection() throws -> NoteSelection {
        guard let locator = reader.preferredPassageLocator,
              let segment = reader.section?.segments.first(where: { $0.locator == locator }) else {
            throw MaktabahUserDataWriteError.missingSource
        }
        let mode = TextViewState.shared.readerTextMode
        let source = LibraryPresentationPolicy.text(source: segment.sourceText,
                                                    translation: segment.translation, mode: mode)
        let document = LibraryStudyTextRanges.DirectionalProjection(source).text
        let digest = SHA256.hash(data: Data(document.utf8)).map { String(format: "%02x", $0) }.joined()
        guard let rawRange = reader.selectedSourceRange else {
            return .init(locator: locator, mode: mode, text: nil, range: nil, sourceDigest: digest)
        }
        guard reader.selectedLocator == locator, reader.selectedTextMode == mode else {
            throw MaktabahUserDataWriteError.changedSource
        }
        guard let selected = LibraryStudyTextRanges.substring(source, range: rawRange),
              let expected = reader.selectedText,
              LibraryStudyTextRanges.sameBytes(selected, expected),
              let prefix = LibraryStudyTextRanges.substring(source,
                range: NSRange(location: 0, length: rawRange.location)) else {
            throw MaktabahUserDataWriteError.changedSource
        }
        // The original text view returns RAW source coordinates. The original
        // annotation document removes only bidi controls. Project the prefix
        // and the exact selected slice, never search for a repeated occurrence.
        let projected = LibraryStudyTextRanges.DirectionalProjection(selected).text
        let offset = LibraryStudyTextRanges.DirectionalProjection(prefix).text.utf16.count
        guard !projected.isEmpty else { throw MaktabahUserDataWriteError.missingSource }
        return .init(locator: locator, mode: mode, text: projected,
            range: NSRange(location: offset, length: projected.utf16.count), sourceDigest: digest)
    }

    private func message(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? MaktabahShareCopy.failure
    }
}
#endif
