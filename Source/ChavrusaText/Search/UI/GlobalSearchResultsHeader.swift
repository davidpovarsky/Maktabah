import SwiftUI
import UIKit

/// Title, count and the original's book filter. Sorting stays in the one Sort
/// chip above (`global-search-header-sort`); a second sort menu here repeated it.
struct GlobalSearchResultsHeader: View {
    @Bindable var session: UnifiedSearchSessionController
    /// While a new search keeps the previous results on screen, their count.
    var heldSummary: String? = nil
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var fieldHeight: CGFloat = 36
    private var text: StudyWorkspaceText { .appLanguage }

    /// Beside the title where there is room; under it on an iPhone and at
    /// large text sizes, so the title and count are never cut off.
    static func filterBesideTitle(_ width: UserInterfaceSizeClass?, _ typeSize: DynamicTypeSize) -> Bool {
        width == .regular && !typeSize.isAccessibilitySize
    }

    var body: some View {
        Group {
            if Self.filterBesideTitle(horizontalSizeClass, typeSize) {
                HStack(alignment: .center, spacing: 12) {
                    title
                    Spacer(minLength: 8)
                    filter.frame(width: 240)
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    title
                    filter
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        // The keyboard takes room from the results, never from the header.
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.appBackground)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("global-search-results-header")
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text("Search Results", "תוצאות חיפוש")).font(.headline)
            Text(heldSummary ?? session.loadedResultsSummary)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("global-search-count")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The original's filter of the loaded results by book name, in the same
    /// system field `.searchable` draws there.
    private var filter: some View {
        ResultsBookFilterField(text: $session.resultKitabFilter, prompt: String(localized: .filterByBooks))
            // A compact field that still grows with the text size, in a 44 pt
            // tap target: the system field alone keeps a fixed height and cuts
            // large text off.
            .frame(height: fieldHeight)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityIdentifier("global-search-result-filter")
    }
}

/// A plain system search field: its own magnifier, clear button and keyboard.
/// It is not the main search field, which carries submit, routing and diagnostics.
private struct ResultsBookFilterField: UIViewRepresentable {
    @Binding var text: String
    let prompt: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeUIView(context: Context) -> UISearchTextField {
        let field = UISearchTextField()
        field.delegate = context.coordinator
        field.returnKeyType = .done
        field.enablesReturnKeyAutomatically = false
        field.autocorrectionType = .no
        field.font = .preferredFont(forTextStyle: .subheadline)
        field.adjustsFontForContentSizeCategory = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UISearchTextField, context: Context) {
        context.coordinator.text = $text
        if field.text != text { field.text = text }
        if field.placeholder != prompt { field.placeholder = prompt }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        @objc func changed(_ field: UITextField) { text.wrappedValue = field.text ?? "" }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return false
        }

        func textFieldShouldClear(_ field: UITextField) -> Bool {
            text.wrappedValue = ""
            return true
        }
    }
}
