#if os(iOS)
import SwiftUI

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
        .hostColors()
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
private extension View {
    /// The app's colours for this Hanlin screen. The Action and Share extensions
    /// compile this file too, but the app palette (MaayanotHanlinAppearance and
    /// the app theme colours) is built only into the app, so there it keeps the
    /// SDK's colours.
    @ViewBuilder func hostColors() -> some View {
        #if MAKTABAH_EXTENSION
        self
        #else
        maayanotHanlinColors()
        #endif
    }
}
#endif
