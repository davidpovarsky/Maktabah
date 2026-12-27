#if os(iOS)
import SwiftUI

/// Bounded source metadata from the original TOC and relationship providers.
/// Selecting a row loads the same original compact reader, within this host.
struct MaayanotCompactSourceLinksView: View {
    @Bindable var model: MaayanotCompactShareModel
    let panel: MaayanotCompactShareModel.SourcePanel

    var body: some View {
        Group {
            if model.isLoadingSourceEntries && model.sourceEntries.isEmpty {
                ProgressView(MaayanotShareCopy.loading)
            } else if let error = model.sourceEntriesError {
                ContentUnavailableView {
                    Label(MaayanotShareCopy.failure, icon: .book)
                } description: {
                    Text(error)
                } actions: {
                    Button(MaayanotShareCopy.retry, icon: .retry) { model.loadSourceEntries() }
                }
            } else if model.sourceEntries.isEmpty {
                ContentUnavailableView(panel == .contents ? MaayanotShareCopy.noContents : MaayanotShareCopy.noRelated,
                                       icon: panel == .contents ? .contents : .relatedSources)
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
                            Button(MaayanotShareCopy.more, icon: .loadMore) { model.loadSourceEntries(loadMore: true) }
                                .disabled(model.isLoadingSourceEntries)
                        } else {
                            Text(MaayanotShareCopy.boundedSources)
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if model.isLoadingSourceEntries { ProgressView(MaayanotShareCopy.loading) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .themeBackground()
        .navigationTitle(panel == .contents ? MaayanotShareCopy.contents : MaayanotShareCopy.related)
        .navigationBarTitleDisplayMode(.inline)
        .task { model.loadSourceEntries() }
        .onDisappear { model.cancelSourceEntries() }
        .accessibilityIdentifier("system-share-source-links")
    }
}
#endif
