//
//  iOSTOCView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 28/05/26.
//

import OSLog
import SwiftUI

struct iOSTOCView: View {
    let tocViewModel: BookTOCViewModel
    let selectedId: Int?
    let bookTitle: String?
    let onClose: (() -> Void)?
    let onRetry: (() -> Void)?
    let embedsNavigationStack: Bool
    let onSelect: (Int, String) -> Void

    @State private var searchText = ""
    @State private var nativeQueryField = MaktabahNativeTOCQueryOriginalField()
    @State private var expandedPaths: Set<ObjectIdentifier> = []
    @State private var selectionScrollTask: Task<Void, Never>?
    @Environment(\.maktabahNativeRoutingSession) private var nativeRoutingSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutDirection) private var appLayoutDirection
    @Environment(\.readerSidebarOwnsToggle) private var sidebarOwnsToggle
    @Environment(\.readerSidebarUsesSharedSearch) private var sidebarUsesSharedSearch

    init(
        tocViewModel: BookTOCViewModel,
        selectedId: Int?,
        bookTitle: String? = nil,
        onClose: (() -> Void)? = nil,
        onRetry: (() -> Void)? = nil,
        embedsNavigationStack: Bool = true,
        onSelect: @escaping (Int, String) -> Void
    ) {
        self.tocViewModel = tocViewModel
        self.selectedId = selectedId
        self.bookTitle = bookTitle
        self.onClose = onClose
        self.onRetry = onRetry
        self.embedsNavigationStack = embedsNavigationStack
        self.onSelect = onSelect
    }

    init(
        tocViewModel: BookTOCViewModel,
        selectedId: Int?,
        bookTitle: String? = nil,
        onClose: (() -> Void)? = nil,
        onRetry: (() -> Void)? = nil,
        embedsNavigationStack: Bool = true,
        onSelect: @escaping (Int) -> Void
    ) {
        self.init(
            tocViewModel: tocViewModel,
            selectedId: selectedId,
            bookTitle: bookTitle,
            onClose: onClose,
            onRetry: onRetry,
            embedsNavigationStack: embedsNavigationStack,
            onSelect: { id, _ in onSelect(id) }
        )
    }

    var identifiableNodes: [TOCNode] {
        if searchText.isEmpty {
            return tocViewModel.tocNodes
        } else {
            let normalizedQuery = searchText.normalizeArabic(true)
            // perf: Use a single compactMap pass instead of chaining .map().filter().map()
            // to eliminate intermediate O(N) array allocations during real-time keystroke searches.
            return tocViewModel.tocRanges.compactMap { range in
                let node = range.node
                if node.bab.normalizeArabic(true).localizedStandardContains(normalizedQuery) {
                    return TOCNode(from: TOC(bab: node.bab, level: node.level, sub: node.sub, id: node.id))
                }
                return nil
            }
        }
    }

    func computeExpandedPaths() {
        guard let targetId = selectedId, let node = tocViewModel.findNodeById(targetId) else { return }
        if let path = tocViewModel.pathToNode(node) {
            expandedPaths = Set(path.map { ObjectIdentifier($0) })
        }
    }

    var body: some View {
        Group {
            if embedsNavigationStack {
                NavigationStack { contents }
            } else {
                contents
            }
        }
        .presentationBackground(Color.appBackground)
        .themeTint()
        .listStyle(.plain)
        .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
        #if DEBUG && targetEnvironment(simulator)
        .task { await SefariaTOCOwnerAcceptance.observe(tocViewModel, onRetry: onRetry) }
        #endif
    }

    private var contents: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                if let failure = tocViewModel.loadFailure {
                    ContentUnavailableView {
                        Label(String(localized: "Table of Contents Unavailable"),
                              systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(failure.message)
                    } actions: {
                        if let onRetry {
                            Button("Retry", action: onRetry)
                                .accessibilityIdentifier("toc-retry")
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("toc-failure")
                } else if (tocViewModel.isLoading || tocViewModel.loadingStatus == .loading || tocViewModel.loadingStatus == .idle) && identifiableNodes.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(String(localized: "Loading Table of Contents..."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("toc-loading")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .contain)
                } else if identifiableNodes.isEmpty, searchText.isEmpty {
                    ContentUnavailableView(
                        String(localized: "No Table of Contents"),
                        systemImage: "list.bullet.rectangle"
                    )
                    .accessibilityIdentifier("toc-empty")
                } else {
                    ScrollViewReader { proxy in
                        ThemeList(isGrouped: true) {
                            ForEach(identifiableNodes) { item in
                                TOCNodeRow(
                                    item: item,
                                    selectedId: selectedId,
                                    onSelect: onSelect,
                                    expandedPaths: userExpandedPaths
                                )
                            }
                        }
                        .environment(\.layoutDirection, .rightToLeft)
                        // Fixed above the scrolling rows. The paged sidebar shows its own, outside
                        // the page: in here it was drawn too high and cut by the page's edge.
                        .safeAreaInset(edge: .top, spacing: 0) {
                            if !sidebarUsesSharedSearch, searchText.isEmpty {
                                TOCStructurePicker(model: tocViewModel)
                                    .environment(\.layoutDirection, appLayoutDirection)
                            }
                        }
                        // The list stays, and with it the field that can clear the search.
                        .overlay {
                            if identifiableNodes.isEmpty { ContentUnavailableView.search(text: searchText) }
                        }
                        .modifier(MaktabahNativeTOCComponentContainer(
                            model: tocViewModel, selectedId: selectedId, searchText: $searchText,
                            expandedPaths: $expandedPaths, proxy: proxy,
                            cancelPendingSelectionScroll: cancelPendingSelectionScroll))
                        .accessibilityIdentifier("toc-content-list")
                        .background { MaktabahNativeTOCComponentMarker(anchor: .contents, model: tocViewModel) }
                        .background {
                            if let binding = nativeRoutingSession?.tocQueryFocusBinding {
                                MaktabahNativeTOCQueryField(original: nativeQueryField,
                                    binding: binding, model: tocViewModel,
                                    usesSharedSearch: sidebarUsesSharedSearch,
                                    readQuery: { searchText })
                            }
                        }
                        .modifier(ReaderSidebarContentsSearch(text: userSearchText,
                            nativeQuery: nativeRoutingSession?.tocQueryFocusBinding.map {
                                MaktabahNativeTOCQueryCopy(context: nativeQueryField,
                                    binding: $0, model: tocViewModel)
                            }))
                        .modifier(ReaderContentsTitleMode(isShared: sidebarUsesSharedSearch))
                        .modifier(ReaderContentsNavigationTitle(bookTitle: bookTitle))
                        .toolbar {
                            if !sidebarOwnsToggle {
                                ToolbarItem(placement: .topBarLeading) { closeButton }
                            }
                            if !sidebarUsesSharedSearch {
                                ToolbarItem(placement: .principal) {
                                    VStack(spacing: 1) {
                                        Text(MaayanotName.tableOfContents.text)
                                            .font(.headline)
                                        if let bookTitle, !bookTitle.isEmpty {
                                            Text(bookTitle)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                        .onAppear {
                            scrollSelected(proxy: proxy)
                        }
                        .onDisappear {
                            nativeQueryField.originalViewWillDisappear()
                            cancelPendingSelectionScroll()
                        }
                        .onChange(of: tocViewModel.tocRanges.count) { _, _ in
                            scrollSelected(proxy: proxy)
                        }
                        .onChange(of: tocViewModel.tocNodes.map(ObjectIdentifier.init)) { _, _ in
                            scrollSelected(proxy: proxy)
                        }
                        .onChange(of: selectedId) { _, _ in
                            scrollSelected(proxy: proxy)
                        }
                    }
                }
            }
        }
        .toolbar {
            // While loading, failed or empty there is no list to carry it.
            if !sidebarOwnsToggle, identifiableNodes.isEmpty, searchText.isEmpty {
                ToolbarItem(placement: .topBarLeading) { closeButton }
            }
        }
        .toolbarBackground(Color.appBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var closeButton: some View {
        Button {
            if let onClose { onClose() } else { dismiss() }
        } label: {
            ContentsToggleIcon(isOpen: true)
        }
        .accessibilityLabel(String(localized: "Close Table of Contents"))
        .accessibilityIdentifier("toc-close")
        .help(String(localized: "Close Table of Contents"))
    }

    /// Only ORIGINAL user edits retire the retained presentation. The component
    /// renderer uses the raw expansion binding for its one authorized reveal.
    private var userSearchText: Binding<String> {
        Binding(get: { searchText }, set: { value in
            nativeQueryField.originalQueryWillChange(value)
            defer { nativeQueryField.originalQueryDidChange(searchText) }
            guard value != searchText else { return }
            userTOCStateWillChange()
            searchText = value
        })
    }

    private var userExpandedPaths: Binding<Set<ObjectIdentifier>> {
        Binding(get: { expandedPaths }, set: { value in
            guard value != expandedPaths else { return }
            userTOCStateWillChange()
            expandedPaths = value
        })
    }

    private func userTOCStateWillChange() {
        cancelPendingSelectionScroll()
        nativeRoutingSession?.componentOwner(for: MaktabahNativeTOCComponents.destination)?.retirePresentation()
    }

    private func cancelPendingSelectionScroll() {
        selectionScrollTask?.cancel()
        selectionScrollTask = nil
    }

    private func scrollSelected(proxy: ScrollViewProxy) {
        cancelPendingSelectionScroll()
        computeExpandedPaths()
        guard let selectedId else { return }
        selectionScrollTask = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(300)) }
            catch { return }
            guard !Task.isCancelled else { return }
            withAnimation {
                proxy.scrollTo(selectedId, anchor: .center)
            }
            selectionScrollTask = nil
        }
    }
}

/// Chapters / Parashot: shown when the open book has more than one structure.
struct TOCStructurePicker: View {
    let model: BookTOCViewModel

    var body: some View {
        if model.navigationStructures.count > 1 {
            Picker("Structure", selection: Binding(
                get: { model.selectedStructureID },
                set: { model.selectStructure(id: $0) }
            )) {
                ForEach(model.navigationStructures) { structure in
                    Text(structure.title).tag(structure.id)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("toc-structure-picker")
            .background { MaktabahNativeTOCComponentMarker(anchor: .structure, model: model) }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Color.appBackground)
        }
    }
}

#Preview {
    let node1 = TOCNode(from: TOC(bab: "المقدمة (Tanpa Sub)", level: 1, sub: 0, id: 1))
    let node2 = TOCNode(from: TOC(bab: "كتاب الطهارة (Dengan Sub)", level: 1, sub: 0, id: 2))
    let node2_1 = TOCNode(from: TOC(bab: "باب الوضوء", level: 2, sub: 1, id: 3))
    let node2_2 = TOCNode(from: TOC(bab: "باب الغسل (Dengan Sub)", level: 2, sub: 1, id: 4))
    let node2_2_1 = TOCNode(from: TOC(bab: "فصل في موجبات الغسل", level: 3, sub: 2, id: 5))
    
    node2_2.children = [node2_2_1]
    node2.children = [node2_1, node2_2]
    
    let node3 = TOCNode(from: TOC(bab: "كتاب الصلاة", level: 1, sub: 0, id: 6))
    
    let mockNodes = [node1, node2, node3]
    
    let dummyVM = BookTOCViewModel(connFactory: { BookConnection() })
    dummyVM.tocNodes = mockNodes

    return iOSTOCView(
        tocViewModel: dummyVM,
        selectedId: 3,
        onSelect: { selectedId, title in
            Logger.reader.debug("Selected ID: \(selectedId), Title: \(title)")
        }
    )
}

#if DEBUG && targetEnvironment(simulator)
/// The only initiation is the mounted original TOC owner's existing reload
/// callback. TaskLocal inheritance must be observed by the real HTTP request;
/// no data, status or successful result can be supplied by this acceptance hook.
@MainActor
private enum SefariaTOCOwnerAcceptance {
    static func observe(_ owner: BookTOCViewModel, onRetry: (() -> Void)?) async {
        guard OtzariaDataProfileRegistry.activeProfileID == "miniTest10",
              let configuration = SefariaTOCTransportAcceptance.configuration,
              let onRetry else { return }
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        while !Task.isCancelled, ContinuousClock.now < deadline {
            if let nonce = SefariaTOCTransportAcceptance.command(configuration: configuration) {
                let roots = owner.navigationStructures.flatMap(\.nodes)
                guard !owner.isLoading, owner.loadingStatus == .loaded,
                      owner.loadFailure == nil, !roots.isEmpty,
                      roots.allSatisfy({ $0.locator.backend == .sefaria && $0.locator.workKey == "Genesis" }),
                      let context = SefariaTOCTransportAcceptance.arm(configuration: configuration,
                        nonce: nonce, ownerID: String(describing: ObjectIdentifier(owner))) else { return }
                SefariaTOCTransportAcceptance.$context.withValue(context) { onRetry() }
                return
            }
            do { try await Task.sleep(for: .milliseconds(100)) }
            catch { return }
        }
    }
}
#endif

/// The sidebar owns one title for both of its pages; only the standalone
/// contents sheet chooses its own compact title.
private struct ReaderContentsTitleMode: ViewModifier {
    let isShared: Bool
    func body(content: Content) -> some View {
        if isShared { content } else { content.navigationBarTitleDisplayMode(.inline) }
    }
}
