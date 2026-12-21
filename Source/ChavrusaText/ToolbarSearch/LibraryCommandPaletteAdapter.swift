import CommandPalette
import SwiftUI

struct LibraryCommandPaletteAdapter: View {
    @Bindable var manager: iOSNavigationManager
    var isActive = true
    var drawsSurface = true
    let onDismiss: () -> Void
    @Environment(\.locale) private var locale

    /// The library screen keeps its own text, so typing here does not also
    /// filter the shelves behind the window. The reader shares the catalogue's.
    var sharesCatalogueQuery = true

    private static let booksSection = "ספרים"
    private static let passagesSection = "מקורות"
    @State private var bookCommands: [Command] = []
    @State private var localQuery = ""
    @State private var passages: [LibraryPassageMatch] = []

    private var query: String { sharesCatalogueQuery ? manager.libraryViewModel.searchQuery : localQuery }

    private var commands: [Command] {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // The row answers what was typed, so it carries that text and ranks first.
        return passages.filter { $0.query == typed }.map { passage in
            Command(passage.query, id: "passage:" + passage.locator.persistenceKey, subtitle: passage.detail,
                    section: Self.passagesSection, symbol: "text.book.closed") {
                passage.open(using: manager)
            }
        } + bookCommands
    }

    private func loadBooks() {
        // This is the original library's canonical filtered book membership, not another
        // search model or a second search-history store. IDs include the canonical locator.
        let books = manager.libraryViewModel.bookLookup.values.map(\.book)
        var seen = Set<String>()
        bookCommands = books.sorted { $0.book.localizedStandardCompare($1.book) == .orderedAscending }.compactMap { book in
            let id = book.backendLocator?.persistenceKey ?? "book:\(book.id)"
            guard seen.insert(id).inserted else { return nil }
            return Command(book.book, id: id, section: Self.booksSection, symbol: "book.closed") {
                manager.openBook(book)
            }
        }
    }

    var body: some View {
        palette
            .onChange(of: manager.libraryViewModel.displayedCategories.map(ObjectIdentifier.init), initial: true) { _, _ in loadBooks() }
            .task(id: query) {
                let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard LibraryPassageMatch.mayNamePassage(typed) else { passages = []; return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                let found = await LibraryPassageMatch.find(typed)
                guard !Task.isCancelled else { return }
                passages = found
                for index in found.indices.prefix(3) {
                    guard let detail = await found[index].loadDetail(), !Task.isCancelled,
                          passages.indices.contains(index), passages[index].locator == found[index].locator else { continue }
                    passages[index].detail = detail
                }
            }
    }

    private var palette: some View {
        CommandPaletteView(
            commands: commands,
            placeholder: StudyWorkspaceText(locale: locale)("Book, chapter or verse…", "ספר, פרק או פסוק…"),
            initialQuery: query,
            autofocus: true,
            isActive: isActive,
            drawsSurface: drawsSurface,
            showsFooter: false,
            showsEscapeBadge: false,
            queryBinding: sharesCatalogueQuery ? Bindable(manager.libraryViewModel).searchQuery : $localQuery,
            displaySectionTitle: { title in
                if title == Self.booksSection {
                    return String(localized: "Books", locale: locale)
                }
                if title == Self.passagesSection {
                    return StudyWorkspaceText(locale: locale)("Exact Location", "מיקום מדויק")
                }
                if title.caseInsensitiveCompare("Recent") == .orderedSame {
                    return StudyWorkspaceText(locale: locale)("Recent", "אחרונים")
                }
                return title
            },
            onDismiss: onDismiss
        )
        .accessibilityIdentifier("reader-library-command-palette")
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: .init("ChavrusaCommandPaletteEscapeObservation"))) {
            LibraryCommandPaletteEscapeObservation.recordField($0)
        }
        .onAppear { LibraryCommandPaletteEscapeObservation.recordHost(.adapterAppeared) }
        .onDisappear { LibraryCommandPaletteEscapeObservation.recordHost(.adapterDisappeared) }
        #endif
    }
}

/// One exact place in a book ("בראשית ג ה", "ברכות ב א") recognised by the
/// app's existing reference resolver; there is no second parser here.
@MainActor
struct LibraryPassageMatch {
    let query: String
    let locator: TextLocator
    let book: BooksData
    var detail: String?

    /// A book's name alone is already covered by the book list.
    static func mayNamePassage(_ text: String) -> Bool {
        text.count >= 4 && text.count <= 120 && text.contains(where: \.isWhitespace)
    }

    static func find(_ text: String) async -> [LibraryPassageMatch] {
        let backend = BackendCoordinator.shared.activeBackendID
        #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
        if backend == .sefariaEmbedded, BackendComposition.hasMountedEditions,
           let match = await installedEditionMatch(text) {
            return [match]
        }
        #endif
        guard !Task.isCancelled else { return [] }
        var locators = await resolve(text, backend: backend)
        if locators.isEmpty, backend == .sefariaEmbedded {
            // Both Sefaria sources use the same canonical references.
            locators = await resolve(text, backend: .sefaria).map {
                TextLocator(backend: .sefariaEmbedded, workKey: $0.workKey, position: $0.position)
            }
        }
        guard BackendCoordinator.shared.activeBackendID == backend else { return [] }
        return locators.filter { !LibraryReadingUnitPolicy.isWorkRoot($0) }.prefix(8).compactMap { locator in
            guard let book = MaktabahBackendAdapter.resolveBook(for: locator, in: LibraryCatalogStore.shared) else { return nil }
            return LibraryPassageMatch(query: text, locator: locator, book: book, detail: book.book)
        }
    }

    #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
    private static func installedEditionMatch(_ text: String) async -> LibraryPassageMatch? {
        let coordinator = BackendCoordinator.shared
        guard let catalog = try? await coordinator.catalog(for: .sefariaEmbedded) else { return nil }
        let works = catalog.flatMap(installedWorks)
        guard let provisional = SefariaRef.localReference(text, works: works),
              case .canonicalRef(let reference) = provisional.position,
              let locator = try? await coordinator.editionLocator(from: provisional, reference: reference),
              let section = try? await coordinator.section(at: locator), section.origin == .offline,
              let segment = section.segments.first(where: { $0.locator == locator }),
              coordinator.activeBackendID == .sefariaEmbedded, !Task.isCancelled,
              let book = MaktabahBackendAdapter.resolveBook(for: locator, in: LibraryCatalogStore.shared)
        else { return nil }
        let detail = preview(reference: segment.heRef ?? section.heRef ?? reference, text: segment.primaryText)
        return LibraryPassageMatch(query: text, locator: locator, book: book, detail: detail)
    }

    private static func installedWorks(_ node: LibraryCatalogNode) -> [LibraryWork] {
        if let work = node.work, work.locator.archiveSelection != nil { return [work] }
        return node.children.flatMap(installedWorks)
    }
    #endif

    private static func resolve(_ text: String, backend: BackendID) async -> [TextLocator] {
        let found = try? await MaktabahBackgroundLibraryService.shared.resolveReference(text, backend: backend)
        return (found ?? []).compactMap { try? ActionAppIdentityBridge.appLocator($0.reference) }
    }

    /// The place's own name and opening words, once they are available.
    func loadDetail() async -> String? {
        guard locator.archiveSelection == nil,
              let section = try? await MaktabahBackgroundLibraryService.shared.text(at: locator, maximumSegments: 1)
        else { return nil }
        return Self.preview(reference: section.heRef ?? section.displayRef, text: section.segments.first?.primaryText ?? "")
    }

    private static func preview(reference: String, text: String) -> String {
        let opening = text.replacingOccurrences(of: "<[^>]+>|&[a-z]+;", with: " ", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).prefix(10).joined(separator: " ")
        return [reference, opening].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The reader resolves the registered place into its section and marks it,
    /// exactly as it does for a search result.
    func open(using manager: iOSNavigationManager) {
        guard let contentID = try? LegacyIdentityRegistry.shared.id(for: locator) else { return }
        manager.openBook(book, initialContentId: contentID)
    }
}

#if DEBUG
/// Passive, bounded, disposable-fixture trace. Release has no observer or writer.
@MainActor
enum LibraryCommandPaletteEscapeObservation {
    enum HostStage: String {
        case adapterAppeared = "adapter.appeared"
        case adapterDisappeared = "adapter.disappeared"
        case readerOpenEnter = "reader.open.enter"
        case readerOpenReturned = "reader.open.returned"
        case readerCloseEnter = "reader.close.enter"
        case readerCloseReturned = "reader.close.returned"
        case readerStateChanged = "reader.state.changed"
        case viewerOpenEnter = "viewer.open.enter"
        case viewerOpenReturned = "viewer.open.returned"
        case viewerCloseEnter = "viewer.close.enter"
        case viewerCloseReturned = "viewer.close.returned"
        case viewerStateChanged = "viewer.state.changed"
    }

    private static let fieldStages: Set<String> = [
        "field.attached", "field.focus.before", "field.focus.after",
        "field.didBegin", "field.didEnd", "field.dismantle.before", "field.dismantle.after",
        "key.commands", "key.can.escape", "key.presses", "key.insert.escape", "key.command.escape",
        "dismiss.enter", "dismiss.admitted", "dismiss.resigned", "dismiss.returned"
    ]
    private static let fieldFlags = [
        "firstResponder", "windowAttached", "keyWindow", "sceneForeground", "hasCallback", "wantsFocus"
    ]
    private static let repeatedStages: Set<String> = [
        "key.commands", "key.can.escape", "field.focus.before", "field.focus.after"
    ]
    private static var lastRepeated: [String: String] = [:]
    private static var eventCount = 0

    private static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["OTZARIA_DATA_PROFILE"] == "miniTest10"
            && OtzariaDataProfileRegistry.activeProfileID == "miniTest10"
            && ProcessInfo.processInfo.arguments.contains("-CommandPaletteEscapeTraceEnabled")
            && UserDefaults.standard.bool(forKey: "CommandPaletteEscapeTraceEnabled")
            && UserDefaults.standard.string(forKey: "studyWorkspaceTestingNamespace")
                .flatMap(UUID.init(uuidString:)) != nil
    }

    static func recordField(_ notification: Notification) {
        guard isEnabled, let values = notification.userInfo,
              let stage = values["stage"] as? String, fieldStages.contains(stage),
              Set(values.keys.compactMap { $0 as? String }).count == values.count,
              Set(values.keys.compactMap { $0 as? String })
                .isSubset(of: Set(fieldFlags + ["stage", "accepted", "escapeKeyCode"])) else { return }
        var flags: [String: Bool] = [:]
        for name in fieldFlags {
            guard let value = values[name] as? Bool else { return }
            flags[name] = value
        }
        if values["accepted"] != nil {
            guard let accepted = values["accepted"] as? Bool else { return }
            flags["accepted"] = accepted
        }
        var code: Int?
        if values["escapeKeyCode"] != nil {
            guard let observed = values["escapeKeyCode"] as? Int, observed == 41,
                  stage == "key.insert.escape" || stage == "key.command.escape"
                    || (stage == "key.presses" && flags["accepted"] == true) else { return }
            code = observed
        }
        record(stage: stage, flags: flags, escapeKeyCode: code)
    }

    static func recordHost(_ stage: HostStage, presented: Bool? = nil, focus: Bool? = nil) {
        guard isEnabled else { return }
        var flags: [String: Bool] = [:]
        if let presented { flags["presented"] = presented }
        if let focus { flags["quickFieldFocused"] = focus }
        record(stage: stage.rawValue, flags: flags)
    }

    private static func record(stage: String, flags: [String: Bool], escapeKeyCode: Int? = nil) {
        let flagsText = flags.keys.sorted().map { "\($0)=\(flags[$0] == true ? 1 : 0)" }.joined(separator: " ")
        let suffix = flagsText + (escapeKeyCode.map { " escapeKeyCode=\($0)" } ?? "")
        if repeatedStages.contains(stage) {
            guard lastRepeated[stage] != suffix else { return }
            lastRepeated[stage] = suffix
        }
        // Bound diagnostics independently of keyboard/UI correctness. A capped
        // trace is incomplete evidence; it never changes a branch or acceptance.
        guard eventCount < 256 else {
            if eventCount == 256 {
                OtzariaFileLogger.shared.log("[NativePaletteEscape] pid=\(ProcessInfo.processInfo.processIdentifier) stage=trace.limit")
                eventCount += 1
            }
            return
        }
        eventCount += 1
        OtzariaFileLogger.shared.log(
            "[NativePaletteEscape] pid=\(ProcessInfo.processInfo.processIdentifier) seq=\(eventCount) stage=\(stage) \(suffix)")
    }
}
#endif

/// The owner's compactSearchField, with only library-domain text/icon/binding substituted.
struct SafariLibrarySearchField: View {
    @Binding var query: String
    var quickAddressFocused: FocusState<Bool>.Binding
    let onExpand: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "books.vertical")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search Library", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused(quickAddressFocused)
                // A native toolbar's TextField consumes its ancestor's tap.
                // Observe the same tap without replacing the original field
                // or changing the supplied source's appearance/focus behavior.
                .simultaneousGesture(TapGesture().onEnded { _ in onExpand() })
                .submitLabel(.search)
                .onSubmit(onExpand)
                .accessibilityLabel(Text("Search Library"))
                .accessibilityIdentifier("reader-library-search-field")
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .contentShape(RoundedRectangle(cornerRadius: 26))
        .onTapGesture(perform: onExpand)
        .modifier(SafariGlass(radius: 26))
    }
}


/// The owner's stable outer-shell morph, mounted over the existing whole split
/// view. The outer bounds/corners morph continuously; expanded content fades
/// out through the original native teardown. The native Button activates compact
/// mode, and the original CommandPalette owns expanded input/results.
struct ReaderLibrarySearchMorph: View {
    let manager: iOSNavigationManager
    @Bindable var sidebar: ReaderSidebarPageCoordinator
    var sharesCatalogueQuery = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var contentLayoutDirection
    @State private var motionOffset: CGSize = .zero
    @State private var motionStretch = CGSize(width: 1, height: 1)

    private var isExpanded: Bool { sidebar.librarySearchIsPresented }
    private var morphAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.86)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { sidebar.dismissLibrarySearch() }
                    .allowsHitTesting(isExpanded)
                    .accessibilityHidden(true)

                if let frames = sidebar.librarySearchFrames, sidebar.navigationChrome.isVisible {
                    let compact = frames.anchor.offsetBy(
                        dx: -frames.container.minX, dy: -frames.container.minY)
                    let expandedWidth = min(CGFloat(640), max(0, geometry.size.width - 24))
                    let expandedX = min(max(12, compact.midX - expandedWidth / 2),
                                        max(12, geometry.size.width - expandedWidth - 12))
                    let expandedY = max(0, compact.minY)
                    let expandedHeight = min(CGFloat(560), max(0, geometry.size.height - expandedY - 12))

                    searchShell(compact: compact, expandedWidth: expandedWidth, expandedHeight: expandedHeight)
                        // Only the positioning container uses physical left-origin
                        // coordinates. Original content keeps its scene direction.
                        .environment(\.layoutDirection, contentLayoutDirection)
                        .scaleEffect(
                            x: reduceMotion || !isExpanded ? 1 : motionStretch.width,
                            y: reduceMotion || !isExpanded ? 1 : motionStretch.height,
                            anchor: .top)
                        .scaleEffect(!reduceMotion && !isExpanded && sidebar.librarySearchIsPressed ? 1.01 : 1)
                        // UIWindow coordinates have a physical left origin.
                        // The enclosing layout is explicitly LTR so SwiftUI
                        // cannot mirror this measured physical window center.
                        .position(
                            x: (isExpanded ? expandedX + expandedWidth / 2 : compact.midX)
                                + (reduceMotion || !isExpanded ? 0 : motionOffset.width),
                            y: (isExpanded ? expandedY + expandedHeight / 2 : compact.midY)
                                + (reduceMotion || !isExpanded ? 0 : motionOffset.height))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .background {
                ReaderToolbarFrameReader(tracksPosition: isExpanded) { owner, frame, window in
                    sidebar.observeLibrarySearchContainer(owner: owner, frame: frame, window: window)
                }
                .accessibilityHidden(true)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        // Include the native toolbar in this overlay's genuine hit-test bounds.
        // Keyboard avoidance remains active; only container top safe area expands.
        .ignoresSafeArea(.container, edges: .top)
        .allowsHitTesting(isExpanded)
        .animation(morphAnimation, value: isExpanded)
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: sidebar.librarySearchIsPressed)
        .onChange(of: isExpanded) { _, expanded in
            if !expanded {
                motionOffset = .zero
                motionStretch = CGSize(width: 1, height: 1)
            }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                motionOffset = .zero
                motionStretch = CGSize(width: 1, height: 1)
            }
        }
        .onDisappear { sidebar.dismissLibrarySearch() }
    }

    private func searchShell(compact: CGRect, expandedWidth: CGFloat, expandedHeight: CGFloat) -> some View {
        let radius = isExpanded ? CGFloat(28) : compact.height / 2
        return ZStack(alignment: .topLeading) {
            // Preserve the one outer morph shell while giving the original
            // native input a real teardown. Opacity/AX hiding alone leaves its
            // UIKit subtree attached and discoverable after a close.
            if isExpanded {
                VStack(spacing: 0) {
                    LibrarySearchMotionHandle(offset: $motionOffset, stretch: $motionStretch)
                        .frame(height: 16)
                    LibraryCommandPaletteAdapter(manager: manager, isActive: isExpanded, drawsSurface: false, onDismiss: {
                        sidebar.dismissLibrarySearch()
                    }, sharesCatalogueQuery: sharesCatalogueQuery)
                    .frame(height: max(0, expandedHeight - 16), alignment: .top)
                }
                .frame(width: expandedWidth, height: expandedHeight, alignment: .topLeading)
                .opacity(isExpanded ? 1 : 0)
                .allowsHitTesting(isExpanded)
                .accessibilityHidden(!isExpanded)
                .transition(.opacity)
            }

            compactContents(width: compact.width)
                .frame(width: compact.width, height: compact.height)
                .opacity(isExpanded ? 0 : 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(width: isExpanded ? expandedWidth : compact.width,
               height: isExpanded ? expandedHeight : compact.height,
               alignment: .topLeading)
        .modifier(SafariGlass(radius: radius))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        // This visual shell has no separate semantic identity. Propagating an
        // outer identifier overwrites the original CommandPalette container.
        // While compact, the genuine native toolbar Button owns accessibility.
        .accessibilityHidden(!isExpanded)
    }

    private func compactContents(width: CGFloat) -> some View {
        HStack(spacing: 10) {
            if width >= 130 {
                if width >= 200 {
                    Image(systemName: "books.vertical")
                        .foregroundStyle(.secondary)
                }
                Group {
                    if !sharesCatalogueQuery || manager.libraryViewModel.searchQuery.isEmpty {
                        Text("Search Library")
                    } else {
                        Text(verbatim: manager.libraryViewModel.searchQuery)
                    }
                }
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
            }
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, width >= 130 ? 14 : 0)
    }
}

/// The library screen's field: a real toolbar button that reserves the place
/// and takes the tap, while ReaderLibrarySearchMorph draws the glass and grows
/// it into the results window.
struct LibrarySearchToolbarField: View {
    let search: ReaderSidebarPageCoordinator
    let width: CGFloat

    var body: some View {
        Button { search.presentLibrarySearch() } label: {
            Color.clear
                .frame(width: width, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(LibrarySearchPressStyle { search.librarySearchIsPressed = $0 })
        .background {
            ReaderToolbarFrameReader(tracksPosition: true) { owner, frame, window in
                search.observeLibrarySearchAnchor(owner: owner, frame: frame, window: window)
            }
            .accessibilityHidden(true)
        }
        .accessibilityLabel(Text("Search Library"))
        .accessibilityIdentifier("library-search-field")
    }
}
