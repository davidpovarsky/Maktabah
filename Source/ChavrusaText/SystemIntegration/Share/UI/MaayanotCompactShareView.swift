#if os(iOS)
import SwiftUI
import UIKit
import OtzariaActionCore

/// Compact layout composed of the original result row and original text renderer.
struct MaayanotCompactShareView: View {
    @Bindable var model: MaayanotCompactShareModel
    let cancel: () -> Void
    var finish: ((String) -> Void)? = nil
    var saveNote: (() -> Void)? = nil
    var addFavorite: (() -> Void)? = nil
    @State private var showsPassageQuestion = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Picker(MaayanotShareCopy.backend, selection: $model.backend) {
                        ForEach(BackendID.allCases) { backend in
                            Text(LibraryPresentationPolicy.prefersHebrew()
                                ? backend.displayName : backend.englishDisplayName).tag(backend)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("system-share-backend")
                    Picker(MaayanotShareCopy.title, selection: $model.surface) {
                        Text(MaayanotShareCopy.search).tag(MaayanotCompactShareModel.Surface.search)
                        Text(MaayanotShareCopy.library).tag(MaayanotCompactShareModel.Surface.library)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)

                if model.isLoadingInput {
                    ProgressView(MaayanotShareCopy.loading).frame(maxHeight: .infinity)
                } else if model.surface == .search {
                    search
                } else {
                    catalog
                }
            }
            .background(Color.appBackground)
            .navigationTitle(saveNote == nil ? MaayanotShareCopy.title : MaayanotShareCopy.saveTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(MaayanotShareCopy.cancel, action: cancel)
                        .accessibilityIdentifier("system-share-cancel")
                }
            }
            .navigationDestination(isPresented: $model.showReader) { reader }
        }
        .applyIpadColorScheme(isIpad: UIDevice.current.userInterfaceIdiom == .pad,
                              isDarkMode: TextViewState.shared.isDarkMode)
        .onChange(of: model.backend) { _, _ in model.backendDidChange() }
        .onChange(of: model.surface) { _, surface in
            if surface == .library { model.loadCatalog() }
        }
        .onChange(of: model.showReader) { _, visible in
            if !visible { model.dismissReader() }
        }
        .accessibilityIdentifier("system-share-root")
    }

    private var search: some View {
        VStack(spacing: 8) {
            HStack {
                TextField(MaayanotShareCopy.query, text: $model.query, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .onSubmit { model.search() }
                    .accessibilityIdentifier("system-share-query")
                Button { model.search() } label: {
                    Image(icon: .search)
                }
                .accessibilityLabel(MaayanotShareCopy.search)
                .accessibilityIdentifier("system-share-submit")
                .disabled(model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal)
            Picker(MaayanotShareCopy.mode, selection: $model.searchMode) {
                Text(MaayanotShareCopy.phrase).tag(OtzariaActionCore.ActionSearchQuery.Mode.phrase)
                Text(MaayanotShareCopy.contains).tag(OtzariaActionCore.ActionSearchQuery.Mode.contains)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            if let error = model.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
                    .accessibilityIdentifier("system-share-error")
            }

            if model.isSearching {
                HStack {
                    ProgressView(MaayanotShareCopy.searching)
                    Button(MaayanotShareCopy.stop, icon: .stop) { model.stopSearch() }
                }
                .padding(8)
            }

            if model.hits.isEmpty && !model.isSearching {
                ContentUnavailableView(
                    model.hasSearched ? MaayanotShareCopy.noResults : MaayanotShareCopy.enterQuery,
                    icon: .search)
            } else {
                List {
                    ForEach(model.hits, id: \.id) { hit in
                        Button { model.open(hit) } label: {
                            if let item = model.resultItem(hit) {
                                SearchResultRow(item: item)
                            } else {
                                Label(MaayanotShareCopy.sourceUnavailable, icon: .book)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("system-share-hit-\(hit.id)")
                        .listRowBackground(Color.appBackground)
                    }
                    if model.nextOffset != nil {
                        Button(MaayanotShareCopy.more, icon: .loadMore) { model.search(loadMore: true) }
                            .disabled(model.isSearching)
                            .accessibilityIdentifier("system-share-more")
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    @ViewBuilder private var catalog: some View {
        if model.isLoadingCatalog {
            ProgressView(MaayanotShareCopy.loading).frame(maxHeight: .infinity)
        } else if let error = model.catalogError {
            ContentUnavailableView {
                Label(MaayanotShareCopy.failure, icon: .library)
            } description: {
                Text(error)
            } actions: {
                Button(MaayanotShareCopy.retry, icon: .retry) { model.loadCatalog() }
            }
        } else {
            MaayanotCompactCatalogList(nodes: model.catalog, model: model)
        }
    }

    @ViewBuilder private var reader: some View {
        Group {
            if model.isReading {
                ProgressView(MaayanotShareCopy.loading)
            } else if let section = model.section {
                VStack(spacing: 0) {
                    if model.selectedText != nil {
                        HStack {
                            Text(MaayanotShareCopy.selected).font(.caption)
                                .accessibilityIdentifier("system-share-selection-witness")
                                .accessibilityValue(model.selectionAccessibilityValue)
                            Spacer()
                            Button(MaayanotShareCopy.clearSelection, icon: .cancel) { model.clearSelection() }
                                .font(.caption)
                        }
                        .padding(.horizontal)
                    }
                    LibraryCompactTextView(section: section, maximumSegments: 32,
                        isTruncated: model.isTruncated, mode: TextViewState.shared.readerTextMode,
                        selectionActions: { locator, range, text, _ in
                            [UIAction(title: MaayanotShareCopy.useSelection,
                                image: UIImage(icon: .textIntegrity)) { _ in
                                model.select(sourceText: text, range: range, locator: locator)
                            }]
                        })
                }
            } else {
                ContentUnavailableView {
                    Label(MaayanotShareCopy.sourceUnavailable, icon: .book)
                } description: {
                    Text(model.readerError ?? "")
                } actions: {
                    Button(MaayanotShareCopy.retry, icon: .retry) { model.retryReading() }
                }
            }
        }
        .navigationTitle(MaayanotShareCopy.source)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $model.sourcePanel) { panel in
            MaayanotCompactSourceLinksView(model: model, panel: panel)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(String(localized: "Ask about this passage", table: "SystemIntegration"), icon: .assistant) {
                        showsPassageQuestion = true
                    }
                    .accessibilityIdentifier("system-share-ask-passage")
                    // Saving retains the original read/copy action in this same host.
                    if saveNote != nil, let finish {
                        Button(MaayanotShareCopy.copySource, icon: .copyWithSource) {
                            if let text = model.returnedText { finish(text) }
                        }
                        .disabled(model.returnedText == nil)
                        .accessibilityIdentifier("system-share-use-source")
                    }
                    if let addFavorite {
                        Button(MaayanotShareCopy.addFavorite, icon: .addFavorite, action: addFavorite)
                            .accessibilityIdentifier("system-share-add-favorite")
                    }
                    Button(MaayanotShareCopy.contents, icon: .contents) {
                        model.sourcePanel = .contents
                    }
                    Button(MaayanotShareCopy.related, icon: .relatedSources) {
                        model.sourcePanel = .related
                    }
                } label: {
                    Label(MaayanotShareCopy.sourceActions, icon: .more)
                }
                .disabled(model.section == nil || model.isReading)
                .accessibilityIdentifier("system-share-source-actions")
            }
            ToolbarItem(placement: .confirmationAction) {
                if let saveNote {
                    Button(MaayanotShareCopy.addNote, action: saveNote)
                        .disabled(model.preferredPassageLocator == nil || model.isReading)
                        .accessibilityIdentifier("system-share-add-note")
                } else {
                    Button(MaayanotShareCopy.copySource) {
                        if let text = model.returnedText { finish?(text) }
                    }
                    .disabled(model.returnedText == nil || finish == nil)
                    .accessibilityIdentifier("system-share-use-source")
                }
            }
        }
        .accessibilityIdentifier("system-share-reader")
        .sheet(isPresented: $showsPassageQuestion) {
            MaayanotHanlinSharePresentation(reader: model)
        }
    }
}

private struct MaayanotCompactCatalogList: View {
    let nodes: [LibraryCatalogNode]
    let model: MaayanotCompactShareModel

    var body: some View {
        List(nodes, id: \.id) { node in
            if let work = node.work {
                Button { model.open(work.locator) } label: {
                    Label(model.title(node), icon: .book)
                }
                .buttonStyle(.plain)
            } else if !node.children.isEmpty {
                NavigationLink {
                    MaayanotCompactCatalogList(nodes: node.children, model: model)
                        .navigationTitle(model.title(node))
                } label: {
                    Label(model.title(node), icon: .folder)
                }
            } else {
                Label(model.title(node), icon: .folder)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
    }
}
#endif
