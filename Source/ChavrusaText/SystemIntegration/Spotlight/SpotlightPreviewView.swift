#if os(iOS)
import SwiftUI

@MainActor
struct SpotlightPreviewView: View {
    let item: SpotlightLibraryItem
    let section: LibraryTextSection?
    let highlightTerms: [String]
    var isTruncated: Bool = false
    let unavailableMessage: String?

    var body: some View {
        Group {
            if let section {
                LibraryCompactTextView(section: section, highlightTerms: highlightTerms, isTruncated: isTruncated)
            } else {
                List {
                    Section {
                        Label(item.title, systemImage: item.identity.kind == .category ? "books.vertical" : "book.closed")
                            .font(.title3.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Text(item.identity.backend.displayName).font(.subheadline).foregroundStyle(.secondary)
                        if let path = item.categoryTitles.first, !path.isEmpty {
                            Text(path.joined(separator: " › ")).font(.footnote).foregroundStyle(.secondary)
                        }
                        if let summary = item.summary, !summary.isEmpty { Text(summary) }
                    }
                    if !item.children.isEmpty {
                        Section(String(localized: "Library")) {
                            ForEach(item.children) { child in
                                Label(child.title, systemImage: child.identity.kind == .category ? "folder" : "book.closed")
                            }
                            if item.childCount > item.children.count {
                                Text(String(localized: "More items are available in this category."))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if let unavailableMessage {
                        Section {
                            Label(unavailableMessage, systemImage: "exclamationmark.circle")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .environment(\.layoutDirection, LibraryPresentationPolicy.prefersHebrew() ? .rightToLeft : .leftToRight)
        .accessibilityIdentifier("spotlight-library-preview")
    }
}
#endif
