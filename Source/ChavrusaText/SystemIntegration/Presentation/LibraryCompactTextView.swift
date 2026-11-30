#if os(iOS)
import SwiftUI
import UIKit

/// Shared compact presentation for native extensions. Typography, text cleanup,
/// direction, selection and shaping remain in the original reader components.
/// This view does not create a ReaderViewModel or change a live reader's state.
@MainActor
struct LibraryCompactTextView: View {
    let section: LibraryTextSection
    var highlightTerms: [String] = []
    var maximumSegments: Int = 12
    var isTruncated: Bool = false
    var mode: LibraryReaderTextMode? = nil
    var selectionActions: ((TextLocator, NSRange, String, UITextView) -> [UIMenuElement])? = nil

    @Environment(\.locale) private var locale

    var body: some View {
        let segments = Array(section.segments.prefix(min(32, max(1, maximumSegments))))
        let textMode = mode ?? LibraryPresentationPolicy.defaultReaderMode(localeIdentifier: locale.identifier)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text(LibraryPresentationPolicy.reference(displayRef: section.displayRef,
                    heRef: section.heRef, localeIdentifier: locale.identifier))
                    .font(.headline)
                    .foregroundStyle(Color("HeaderColor"))
                    .accessibilityAddTraits(.isHeader)
                ForEach(segments) { segment in
                    let text = LibraryPresentationPolicy.text(source: segment.sourceText,
                        translation: segment.translation, mode: textMode)
                    LibraryStudyTextBlock(text: text, locator: segment.locator,
                        highlightTerms: highlightTerms,
                        direction: LibraryPresentationPolicy.interfaceDirection(presentedText: text,
                            localeIdentifier: locale.identifier),
                        accessibilityIdentifier: "compact-library-text-\(segment.id)",
                        selectionActions: selectionActions)
                }
                if isTruncated || segments.count < section.segments.count {
                    Text(String(localized: "preview.truncated", table: "SystemIntegration"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .background(TextViewState.shared.backgroundColor.color)
        .accessibilityIdentifier("compact-library-reader")
    }
}
#endif
