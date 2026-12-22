#if os(iOS)
import SwiftUI
import HanlinPlatformContracts

/// Capture from the actual original compact reader once, then revalidate the
/// same source bytes before any inference. This view never auto-sends a prompt.
struct MaktabahHanlinSharePresentation: View {
    let reader: MaktabahCompactShareModel
    @State private var model: MaktabahCompactHanlinModel?
    @State private var error: String?

    var body: some View {
        Group {
            if let model { MaktabahCompactHanlinView(model: model) }
            else if let error {
                ContentUnavailableView(String(localized: "Passage unavailable", table: "SystemIntegration"),
                    systemImage: "book.closed", description: Text(error))
            } else { ProgressView() }
        }
        // The loading and error states have no Hanlin screen behind them yet.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .hanlinHostScreen()
        .maayanotHanlinColors()
        .task {
            guard model == nil, error == nil else { return }
            do {
                guard let locator = reader.preferredPassageLocator,
                      let section = reader.section,
                      let segment = section.segments.first(where: { $0.locator == locator }) else {
                    throw MaktabahHanlinFailure.changedPassage
                }
                let mode = TextViewState.shared.readerTextMode
                let text = LibraryPresentationPolicy.text(source: segment.sourceText,
                                                          translation: segment.translation, mode: mode)
                if let range = reader.selectedSourceRange {
                    guard reader.selectedLocator == locator, reader.selectedTextMode == mode,
                          let expected = reader.selectedText,
                          let actual = LibraryStudyTextRanges.substring(text, range: range),
                          LibraryStudyTextRanges.sameBytes(actual, expected) else { throw MaktabahHanlinFailure.changedPassage }
                } else if reader.selectedText != nil { throw MaktabahHanlinFailure.changedPassage }
                let selection = MaktabahHanlinPassageSelection(locator: locator, mode: mode,
                    expectedDigest: MaktabahHanlinPassageSelection.digest(text),
                    range: reader.selectedSourceRange, selectedText: reader.selectedText)
                let title = LibraryPresentationPolicy.prefersHebrew()
                    ? segment.heRef ?? section.heRef ?? section.displayRef : section.displayRef
                model = .init(selection: selection, title: title)
            } catch { self.error = MaktabahHanlinFailure.message(error) }
        }
        .onDisappear { model?.cancel() }
    }
}
#endif
