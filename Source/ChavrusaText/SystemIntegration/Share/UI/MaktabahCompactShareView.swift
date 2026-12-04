#if os(iOS)
import SwiftUI
import UIKit
import OtzariaActionCore

/// Compact layout composed of the original result row and original text renderer.
struct MaktabahCompactShareView: View {
    @Bindable var model: MaktabahCompactShareModel
    let cancel: () -> Void
    var finish: ((String) -> Void)? = nil
    var saveNote: (() -> Void)? = nil
    var addFavorite: (() -> Void)? = nil
    @State private var showsPassageQuestion = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Picker(MaktabahShareCopy.backend, selection: $model.backend) {
                        ForEach(BackendID.allCases) { backend in
                            Text(LibraryPresentationPolicy.prefersHebrew()
                                ? backend.displayName : backend.englishDisplayName).tag(backend)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("system-share-backend")
                    Picker(MaktabahShareCopy.title, selection: $model.surface) {
                        Text(MaktabahShareCopy.search).tag(MaktabahCompactShareModel.Surface.search)
                        Text(MaktabahShareCopy.library).tag(MaktabahCompactShareModel.Surface.library)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)

                if model.isLoadingInput {
                    ProgressView(MaktabahShareCopy.loading).frame(maxHeight: .infinity)
                } else if model.surface == .search {
                    search
                } else {
                    catalog
                }
            }
            .background(Color.appBackground)
            .navigationTitle(saveNote == nil ? MaktabahShareCopy.title : MaktabahShareCopy.saveTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(MaktabahShareCopy.cancel, action: cancel)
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
                TextField(MaktabahShareCopy.query, text: $model.query, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .onSubmit { model.search() }
                    .accessibilityIdentifier("system-share-query")
                Button { model.search() } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel(MaktabahShareCopy.search)
                .accessibilityIdentifier("system-share-submit")
                .disabled(model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal)
            Picker(MaktabahShareCopy.mode, selection: $model.searchMode) {
                Text(MaktabahShareCopy.phrase).tag(OtzariaActionCore.ActionSearchQuery.Mode.phrase)
                Text(MaktabahShareCopy.contains).tag(OtzariaActionCore.ActionSearchQuery.Mode.contains)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            if let error = model.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
                    .accessibilityIdentifier("system-share-error")
            }

            if model.isSearching {
                HStack {
                    ProgressView(MaktabahShareCopy.searching)
                    Button(MaktabahShareCopy.stop) { model.stopSearch() }
                }
                .padding(8)
            }

            if model.hits.isEmpty && !model.isSearching {
                ContentUnavailableView(
                    model.hasSearched ? MaktabahShareCopy.noResults : MaktabahShareCopy.enterQuery,
                    systemImage: "magnifyingglass")
            } else {
                List {
                    ForEach(model.hits, id: \.id) { hit in
                        Button { model.open(hit) } label: {
                            if let item = model.resultItem(hit) {
                                SearchResultRow(item: item)
                            } else {
                                Label(MaktabahShareCopy.sourceUnavailable, systemImage: "exclamationmark.book.closed")
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("system-share-hit-\(hit.id)")
                        .listRowBackground(Color.appBackground)
                    }
                    if model.nextOffset != nil {
                        Button(MaktabahShareCopy.more) { model.search(loadMore: true) }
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
            ProgressView(MaktabahShareCopy.loading).frame(maxHeight: .infinity)
        } else if let error = model.catalogError {
            ContentUnavailableView {
                Label(MaktabahShareCopy.failure, systemImage: "books.vertical")
            } description: {
                Text(error)
            } actions: {
                Button(MaktabahShareCopy.retry) { model.loadCatalog() }
            }
        } else {
            MaktabahCompactCatalogList(nodes: model.catalog, model: model)
        }
    }

    @ViewBuilder private var reader: some View {
        Group {
            if model.isReading {
                ProgressView(MaktabahShareCopy.loading)
            } else if let section = model.section {
                VStack(spacing: 0) {
                    if model.selectedText != nil {
                        HStack {
                            Text(MaktabahShareCopy.selected).font(.caption)
                                .accessibilityIdentifier("system-share-selection-witness")
                                .accessibilityValue(model.selectionAccessibilityValue)
                            Spacer()
                            Button(MaktabahShareCopy.clearSelection) { model.clearSelection() }
                                .font(.caption)
                        }
                        .padding(.horizontal)
                    }
                    LibraryCompactTextView(section: section, maximumSegments: 32,
                        isTruncated: model.isTruncated, mode: TextViewState.shared.readerTextMode,
                        selectionActions: { locator, range, text, _ in
                            [UIAction(title: MaktabahShareCopy.useSelection,
                                image: UIImage(systemName: "text.badge.checkmark")) { _ in
                                model.select(sourceText: text, range: range, locator: locator)
                            }]
                        })
                }
            } else {
                ContentUnavailableView {
                    Label(MaktabahShareCopy.sourceUnavailable, systemImage: "book.closed")
                } description: {
                    Text(model.readerError ?? "")
                } actions: {
                    Button(MaktabahShareCopy.retry) { model.retryReading() }
                }
            }
        }
        .navigationTitle(MaktabahShareCopy.source)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $model.sourcePanel) { panel in
            MaktabahCompactSourceLinksView(model: model, panel: panel)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(String(localized: "Ask about this passage", table: "SystemIntegration"), systemImage: "sparkles") {
                        showsPassageQuestion = true
                    }
                    .accessibilityIdentifier("system-share-ask-passage")
                    // Saving retains the original read/copy action in this same host.
                    if saveNote != nil, let finish {
                        Button(MaktabahShareCopy.copySource) {
                            if let text = model.returnedText { finish(text) }
                        }
                        .disabled(model.returnedText == nil)
                        .accessibilityIdentifier("system-share-use-source")
                    }
                    if let addFavorite {
                        Button(MaktabahShareCopy.addFavorite, systemImage: "star", action: addFavorite)
                            .accessibilityIdentifier("system-share-add-favorite")
                    }
                    Button(MaktabahShareCopy.contents, systemImage: "list.bullet") {
                        model.sourcePanel = .contents
                    }
                    Button(MaktabahShareCopy.related, systemImage: "link") {
                        model.sourcePanel = .related
                    }
                } label: {
                    Label(MaktabahShareCopy.sourceActions, systemImage: "ellipsis.circle")
                }
                .disabled(model.section == nil || model.isReading)
                .accessibilityIdentifier("system-share-source-actions")
            }
            ToolbarItem(placement: .confirmationAction) {
                if let saveNote {
                    Button(MaktabahShareCopy.addNote, action: saveNote)
                        .disabled(model.preferredPassageLocator == nil || model.isReading)
                        .accessibilityIdentifier("system-share-add-note")
                } else {
                    Button(MaktabahShareCopy.copySource) {
                        if let text = model.returnedText { finish?(text) }
                    }
                    .disabled(model.returnedText == nil || finish == nil)
                    .accessibilityIdentifier("system-share-use-source")
                }
            }
        }
        .accessibilityIdentifier("system-share-reader")
        .sheet(isPresented: $showsPassageQuestion) {
            MaktabahHanlinSharePresentation(reader: model)
        }
    }
}

private struct MaktabahCompactCatalogList: View {
    let nodes: [LibraryCatalogNode]
    let model: MaktabahCompactShareModel

    var body: some View {
        List(nodes, id: \.id) { node in
            if let work = node.work {
                Button { model.open(work.locator) } label: {
                    Label(model.title(node), systemImage: "book.closed")
                }
                .buttonStyle(.plain)
            } else if !node.children.isEmpty {
                NavigationLink {
                    MaktabahCompactCatalogList(nodes: node.children, model: model)
                        .navigationTitle(model.title(node))
                } label: {
                    Label(model.title(node), systemImage: "folder")
                }
            } else {
                Label(model.title(node), systemImage: "folder")
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
    }
}
#endif
