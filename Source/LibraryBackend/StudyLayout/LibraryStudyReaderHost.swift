#if os(iOS)
import SwiftUI

/// Additive content composition inside the original iOSReaderView. Navigation,
/// Inspector, toolbars, search and ordinary Book mode keep their existing owner.
struct LibraryStudyReaderHost<Original: View>: View {
    let viewModel: ReaderViewModel
    @ViewBuilder let original: () -> Original
    @Environment(iOSNavigationManager.self) private var navigation
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.layoutDirection) private var direction
    @Environment(\.locale) private var locale
    @State private var model = LibraryStudyLayoutController()
    @State private var retry = 0

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var preferences: LibraryStudyLayoutPreferences { viewModel.studyLayoutPreferences }
    private var selected: [String] { model.selectedGroupIDs(preferences) }
    private var belowSourceGroups: [String] {
        let choices = selected
        let keys = choices.map { Data($0.utf8) }
        let right = preferences.rightGroupID.map { Data($0.utf8) }
            .flatMap { keys.contains($0) ? $0 : nil } ?? keys.first
        let left = preferences.leftGroupID.map { Data($0.utf8) }
            .flatMap { keys.contains($0) ? $0 : nil } ?? keys.first { $0 != right }
        return zip(choices, keys).compactMap { id, key in key != right && key != left ? id : nil }
    }
    private var loadKey: String {
        "\(preferences.mode == .book)|\(LibraryStudyLayoutController.key(for: viewModel))|\(retry)"
    }

    var body: some View {
        Group {
            if preferences.mode == .book || !viewModel.studyLayoutAvailable {
                original()
            } else {
                GeometryReader { geometry in
                    let effective = effectiveMode(width: geometry.size.width)
                    let sourceIsCurrent = model.isCurrent(viewModel)
                    VStack(spacing: 0) {
                        if sourceIsCurrent {
                            contextBar(effective: effective)
                            Divider()
                        }
                        if !sourceIsCurrent || (model.isLoading && model.blocks.isEmpty) {
                            ProgressView(text("Loading text…", "טעינת הטקסט…"))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else if let error = model.error {
                            ContentUnavailableView {
                                Label(text("Text unavailable", "הטקסט אינו זמין"), systemImage: "book.closed")
                            } description: { Text(error) } actions: {
                                Button(text("Retry", "ניסיון נוסף")) { [sourceKey = loadKey] in
                                    guard isCurrent(sourceKey: sourceKey) else { return }
                                    reload()
                                }
                                Button(text("Return to Book", "חזרה לספר")) { [sourceKey = loadKey] in
                                    guard isCurrent(sourceKey: sourceKey) else { return }
                                    viewModel.setStudyLayoutMode(.book)
                                }
                            }
                        } else {
                            layout(effective, width: geometry.size.width)
                        }
                    }
                }
                .background(TextViewState.shared.backgroundColor.color)
                .accessibilityIdentifier("reader-study-surface-\(preferences.mode.rawValue)")
            }
        }
        .task(id: loadKey) {
            guard preferences.mode != .book, viewModel.studyLayoutAvailable else { return }
            await model.load(viewModel)
        }
        .onChange(of: preferences.mode) { old, new in
            if old != .book, new == .book { model.restoreOriginalReader(viewModel) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .libraryBackendDataDidReload)) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .activeLibraryBackendDidChange)) { _ in reload() }
    }

    private func effectiveMode(width: CGFloat) -> LibraryStudyLayoutMode {
        if dynamicType.isAccessibilitySize { return .integrated }
        let minimumSide = max(210, preferences.commentaryFontSize * 11)
        if preferences.mode == .page, width < minimumSide * 2 + 362 { return .integrated }
        if preferences.mode == .parallel, width < minimumSide + 326 { return .integrated }
        return preferences.mode
    }

    @ViewBuilder
    private func layout(_ mode: LibraryStudyLayoutMode, width: CGFloat) -> some View {
        switch mode {
        case .book: original()
        case .integrated:
            sourcePane(integrated: true, width: width)
        case .page:
            let minimumSide = max(210, preferences.commentaryFontSize * 11)
            let sideWidth = min((width - 362) / 2, max(minimumSide, width * preferences.sideFraction))
            HStack(spacing: 0) {
                commentaryPane(side: .left, width: sideWidth)
                    .frame(width: sideWidth).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(1)
                LibraryStudyPaneDivider(totalWidth: width, sign: 1, fraction: sideFraction)
                sourcePane(integrated: true, width: width - sideWidth * 2 - 32, groups: belowSourceGroups)
                    .frame(maxWidth: .infinity).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(3)
                LibraryStudyPaneDivider(totalWidth: width, sign: -1, fraction: sideFraction)
                commentaryPane(side: .right, width: sideWidth)
                    .frame(width: sideWidth).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(2)
            }
            .environment(\.layoutDirection, .leftToRight)
        case .parallel:
            let minimumSide = max(210, preferences.commentaryFontSize * 11)
            let commentaryWidth = min(width - 326, max(minimumSide, width * preferences.sideFraction * 2))
            HStack(spacing: 0) {
                commentaryPane(side: .all, width: commentaryWidth)
                    .frame(width: commentaryWidth).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(1)
                LibraryStudyPaneDivider(totalWidth: width * 2, sign: 1, fraction: sideFraction)
                sourcePane(integrated: false, width: width - commentaryWidth - 16)
                    .frame(maxWidth: .infinity).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(2)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func sourcePane(integrated: Bool, width: CGFloat, groups: [String]? = nil) -> some View {
        LibraryStudySourcePane(model: model, reader: viewModel, integrated: integrated,
            width: width, selectedGroups: groups ?? selected,
            sourceIsCurrent: { [sourceKey = loadKey] in isCurrent(sourceKey: sourceKey) },
            onOpen: { [sourceKey = loadKey] locator in
                open(locator, sourceKey: sourceKey)
            })
    }

    private func commentaryPane(side: LibraryStudyCommentaryPane.Side, width: CGFloat) -> some View {
        LibraryStudyCommentaryPane(model: model, reader: viewModel, side: side,
            selectedGroups: selected,
            sourceIsCurrent: { [sourceKey = loadKey] in isCurrent(sourceKey: sourceKey) },
            onOpen: { [sourceKey = loadKey] locator in
                open(locator, sourceKey: sourceKey)
            })
    }

    private var sideFraction: Binding<Double> {
        let sourceKey = loadKey
        return Binding(get: { preferences.sideFraction }, set: { value in
            guard isCurrent(sourceKey: sourceKey) else { return }
            var next = preferences; next.sideFraction = value; viewModel.studyLayoutPreferences = next
        })
    }

    private func contextBar(effective: LibraryStudyLayoutMode) -> some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(model.groups, id: \.byteID) { group in
                    Toggle(isOn: Binding(get: { selected.contains { $0.utf8.elementsEqual(group.id.utf8) } }, set: { [sourceKey = loadKey] enabled in
                        guard isCurrent(sourceKey: sourceKey),
                              model.groups.contains(where: { $0.byteID == group.byteID }) else { return }
                        var next = preferences
                        var ids = (next.selectedGroupIDs ?? selected).filter { !$0.utf8.elementsEqual(group.id.utf8) }
                        if enabled { ids.append(group.id) }
                        next.selectedGroupIDs = ids
                        viewModel.studyLayoutPreferences = next
                    })) {
                        Text(group.title + " (\(group.count))")
                    }
                    .accessibilityIdentifier("study-commentary-choice-\(group.id)")
                }
                if !model.groups.isEmpty {
                    Divider()
                    if selected.count > 1 {
                        let ordered = selected.map { (id: $0, byteID: Data($0.utf8)) }
                        Menu(text("Commentary Order", "סדר המפרשים")) {
                            ForEach(Array(ordered.enumerated()), id: \.element.byteID) { index, group in
                                let id = group.id
                                Menu(model.groups.first(where: { $0.byteID == group.byteID })?.title ?? id) {
                                    Button(text("Move Earlier", "הקדמה בסדר")) { [sourceKey = loadKey] in moveGroup(id, by: -1, sourceKey: sourceKey) }
                                        .disabled(index == 0)
                                    Button(text("Move Later", "דחייה בסדר")) { [sourceKey = loadKey] in moveGroup(id, by: 1, sourceKey: sourceKey) }
                                        .disabled(index == selected.count - 1)
                                }
                            }
                        }
                    }
                    Button(text("Default Commentaries", "מפרשי ברירת המחדל")) { [sourceKey = loadKey] in
                        guard isCurrent(sourceKey: sourceKey) else { return }
                        var next = preferences; next.selectedGroupIDs = nil; viewModel.studyLayoutPreferences = next
                    }
                    Button(text("Clear Selection", "ניקוי הבחירה")) { [sourceKey = loadKey] in
                        guard isCurrent(sourceKey: sourceKey) else { return }
                        var next = preferences; next.selectedGroupIDs = []; viewModel.studyLayoutPreferences = next
                    }
                }
            } label: {
                Label(text("Commentaries", "מפרשים") + " (\(selected.count))", systemImage: "text.book.closed")
            }
            .accessibilityIdentifier("study-commentary-selection")
            .disabled(model.groups.isEmpty)
            if model.isLoadingLinks { ProgressView().controlSize(.mini) }
            Spacer(minLength: 0)
            if effective != preferences.mode {
                Text(text("Adapted to available width", "פריסה מותאמת לרוחב המסך"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if model.linksError != nil {
                Button { [sourceKey = loadKey] in
                    guard isCurrent(sourceKey: sourceKey) else { return }
                    reload()
                } label: { Label(text("Retry", "ניסיון נוסף"), systemImage: "arrow.clockwise") }
            }
        }
        .font(.callout)
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private func reload() { model.retry(); retry += 1 }
    private func moveGroup(_ id: String, by delta: Int, sourceKey: String) {
        guard isCurrent(sourceKey: sourceKey) else { return }
        let visible = selected
        guard let index = visible.firstIndex(where: { $0.utf8.elementsEqual(id.utf8) }),
              visible.indices.contains(index + delta) else { return }
        let neighbor = visible[index + delta]
        var next = preferences
        // Reorder the visible pair in storage. A commentary unavailable in
        // this section remains selected at its saved position.
        var groups = next.selectedGroupIDs ?? visible
        guard let from = groups.firstIndex(where: { $0.utf8.elementsEqual(id.utf8) }),
              let to = groups.firstIndex(where: { $0.utf8.elementsEqual(neighbor.utf8) }) else { return }
        groups.swapAt(from, to)
        next.selectedGroupIDs = groups
        viewModel.studyLayoutPreferences = next
    }
    /// Retained controls belong to the same task identity as their source.
    /// Retry changes that identity even when the canonical reader source is equal.
    private func isCurrent(sourceKey: String) -> Bool {
        sourceKey == loadKey && preferences.mode != .book
            && viewModel.studyLayoutAvailable && model.isCurrent(viewModel)
    }
    private func open(_ locator: TextLocator, sourceKey: String) {
        guard isCurrent(sourceKey: sourceKey) else { return }
        navigation.openTorahInspectorLocationInNewTab(locator)
    }
}
#endif
