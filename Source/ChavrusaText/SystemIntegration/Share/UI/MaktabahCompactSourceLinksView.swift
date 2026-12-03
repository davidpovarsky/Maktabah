#if os(iOS)
import SwiftUI

/// Bounded source metadata from the original TOC and relationship providers.
/// Selecting a row loads the same original compact reader, within this host.
struct MaktabahCompactSourceLinksView: View {
    @Bindable var model: MaktabahCompactShareModel
    let panel: MaktabahCompactShareModel.SourcePanel

    var body: some View {
        Group {
            if model.isLoadingSourceEntries && model.sourceEntries.isEmpty {
                ProgressView(MaktabahShareCopy.loading)
            } else if let error = model.sourceEntriesError {
                ContentUnavailableView {
                    Label(MaktabahShareCopy.failure, systemImage: "book.closed")
                } description: {
                    Text(error)
                } actions: {
                    Button(MaktabahShareCopy.retry) { model.loadSourceEntries() }
                }
            } else if model.sourceEntries.isEmpty {
                ContentUnavailableView(panel == .contents ? MaktabahShareCopy.noContents : MaktabahShareCopy.noRelated,
                                       systemImage: panel == .contents ? "list.bullet" : "link")
            } else {
                List {
                    ForEach(model.sourceEntries) { entry in
                        Button { model.openSourceEntry(entry) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(entry.title).foregroundStyle(Color.accentColor)
                                if let subtitle = entry.subtitle, !subtitle.isEmpty {
                                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .themeListRowBackground()
                        .accessibilityIdentifier("system-share-source-entry-" + entry.locator.persistenceKey)
                    }
                    if model.sourceEntriesTruncated {
                        if model.sourceEntryLimit < 100 {
                            Button(MaktabahShareCopy.more) { model.loadSourceEntries(loadMore: true) }
                                .disabled(model.isLoadingSourceEntries)
                        } else {
                            Text(MaktabahShareCopy.boundedSources)
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if model.isLoadingSourceEntries { ProgressView(MaktabahShareCopy.loading) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .themeBackground()
        .navigationTitle(panel == .contents ? MaktabahShareCopy.contents : MaktabahShareCopy.related)
        .navigationBarTitleDisplayMode(.inline)
        .task { model.loadSourceEntries() }
        .onDisappear { model.cancelSourceEntries() }
        .accessibilityIdentifier("system-share-source-links")
    }
}
#endif
