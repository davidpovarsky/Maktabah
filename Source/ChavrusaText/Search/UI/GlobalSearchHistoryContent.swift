import SwiftUI
import UIKit

struct GlobalSearchHistoryContent: View {
    let session: UnifiedSearchSessionController
    @Bindable var viewModel: SearchViewModel
    let onSubmit: () -> Void

    var body: some View {
        List {
            Section {
                if viewModel.searchHistory.isEmpty {
                    ContentUnavailableView("Search Book Text", icon: .search,
                                           description: Text("Enter words and press Search.")
                                               .foregroundStyle(Color.primary))
                        // The separator starts at the text, so under a centred message it is a stray half line.
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(viewModel.searchHistory, id: \.self) { query in
                        Button {
                            session.query = query
                            onSubmit()
                        } label: {
                            Label(query, icon: .history)
                                .foregroundStyle(.primary)
                        }
                        .accessibilityIdentifier("global-search-history-\(query)")
                        .swipeActions {
                            Button("Delete", icon: .delete, role: .destructive) { viewModel.removeFromHistory(query) }
                        }
                    }
                }
            } header: {
                if !viewModel.searchHistory.isEmpty {
                    HStack {
                        NativeSearchHistoryHeading()
                        Spacer()
                        Button("Clear All", icon: .clearHistory) {
                            for query in viewModel.searchHistory { viewModel.removeFromHistory(query) }
                        }
                        .accessibilityIdentifier("global-search-history-clear")
                    }
                }
            }
            .listRowBackground(Color.appBackground)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.appBackground)
        .accessibilityIdentifier("global-search-history")
    }
}

/// A real UILabel supplies the heading's own accessibility frame. The native
/// List section host otherwise synthesizes a second, window-wide text element
/// even when its SwiftUI HStack uses `.contain` (Native run 44633736259).
private struct NativeSearchHistoryHeading: UIViewRepresentable {
    @Environment(\.locale) private var locale

    private var localizedTitle: String {
        var resource: LocalizedStringResource = "Recent Searches"
        resource.locale = locale
        return String(localized: resource)
    }

    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.text = localizedTitle
        label.font = UIFont.preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .label
        label.numberOfLines = 0
        label.textAlignment = .natural
        label.isAccessibilityElement = true
        label.accessibilityTraits.insert(.header)
        label.accessibilityIdentifier = "global-search-history-heading"
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        label.text = localizedTitle
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
        let width = max(0, proposal.width ?? uiView.intrinsicContentSize.width)
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: min(width, fitted.width), height: fitted.height)
    }
}
