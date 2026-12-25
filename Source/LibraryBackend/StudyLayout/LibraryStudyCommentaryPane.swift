#if os(iOS)
import SwiftUI

struct LibraryStudyCommentaryPane: View {
    enum Side { case left, right, all }
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    let side: Side
    let width: CGFloat
    let selectedGroups: [String]
    /// The source its actions belong to; they are the same for the same key.
    let sourceKey: String
    let sourceIsCurrent: () -> Bool
    let onOpen: (TextLocator) -> Void
    let onRetry: () -> Void
    @Environment(\.locale) private var locale
    @State private var visibleSourceID: String?
    @State private var followsSource = true

    private var preferences: LibraryStudyLayoutPreferences { reader.studyLayoutPreferences }
    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var rightGroup: String? {
        preferences.rightGroupID.flatMap { selectedGroups.contains($0) ? $0 : nil } ?? selectedGroups.first
    }
    private var leftGroup: String? {
        preferences.leftGroupID.flatMap { selectedGroups.contains($0) ? $0 : nil }
    }
    private var showsAll: Bool { side == .all && preferences.showsAllInParallel && selectedGroups.count > 1 }
    private var groupIDs: [String] {
        switch side {
        case .right: return rightGroup.map { [$0] } ?? []
        case .left: return [leftGroup ?? selectedGroups.first { $0 != rightGroup }].compactMap { $0 }
        case .all: return showsAll ? selectedGroups : [leftGroup ?? selectedGroups.first].compactMap { $0 }
        }
    }
    private var rows: [LibraryStudySourceBlock] { model.displayedBlocks(groups: groupIDs) }
    private var name: String? {
        groupIDs.first.flatMap { id in model.groups.first { $0.id == id }?.title }
    }
    private var title: String {
        guard let name else { return text("Choose a Commentator", "בחירת מפרש") }
        let others = groupIDs.count - 1
        return others > 0 ? text("\(name) and \(others) more", "\(name) ועוד \(others)") : name
    }

    private static let everyone = "*"
    private var selection: Binding<String> {
        let sourceKey = model.requestKey
        return Binding(get: { showsAll ? Self.everyone : groupIDs.first ?? "" }, set: { value in
            // A menu callback belongs to the source and choices that presented it.
            guard sourceIsCurrent(), model.requestKey == sourceKey, model.isCurrent(reader),
                  model.selectedGroupIDs(preferences) == selectedGroups,
                  value == Self.everyone || selectedGroups.contains(value) else { return }
            var next = preferences
            if value == Self.everyone { next.showsAllInParallel = true }
            else if side == .right { next.rightGroupID = value }
            else { next.leftGroupID = value; next.showsAllInParallel = false }
            reader.studyLayoutPreferences = next
            followsSource = true
            visibleSourceID = model.paneTarget(for: preferences.activeSourceLocator, groups: groupIDs)
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if !rows.isEmpty { commentary } else { emptyState.frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .onAppear { follow() }
        .onChange(of: preferences.activeSourceLocator) { _, _ in follow() }
        .onChange(of: groupIDs) { _, _ in follow() }
        .onChange(of: model.graph) { _, _ in follow() }
        .onChange(of: model.followRequest) { _, _ in resume() }
        .onChange(of: preferences.syncEnabled) { _, enabled in
            if enabled { resume() }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Menu {
                Picker(text("Commentator", "מפרש"), selection: selection) {
                    ForEach(model.groups.filter { selectedGroups.contains($0.id) }) { group in
                        Text(group.title).tag(group.id)
                    }
                    if side == .all, selectedGroups.count > 1 {
                        Text(text("All My Commentators", "כל המפרשים שבחרתי")).tag(Self.everyone)
                    }
                }
                Divider()
                Button { reader.studyCommentatorsPresented = true } label: {
                    Label(text("Add or Remove Commentators…", "הוספה והסרה של מפרשים…"), icon: .commentators)
                }
                if groupIDs.count == 1, let link = currentLink {
                    Button { onOpen(link.source.locator) } label: {
                        Label(text("Open in a New Tab", "פתיחה בלשונית חדשה"), icon: .openInNewTab)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(title).font(.headline).lineLimit(1)
                    Image(icon: .expand).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .foregroundStyle(Color.primary)
            .accessibilityIdentifier("study-pane-commentary-\(String(describing: side))")
            Spacer(minLength: 0)
            if !followsSource, preferences.syncEnabled {
                Button(action: resume) {
                    Label(activeNumber.map { text("Back to \($0)", "חזרה ל־\($0)") }
                            ?? text("Back to the Text", "חזרה לטקסט"), icon: .returnToText)
                        .font(.footnote)
                }
                .accessibilityIdentifier("study-resume-sync-\(String(describing: side))")
            } else if let note = coverageNote {
                Text(note).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    .accessibilityIdentifier("study-coverage-\(String(describing: side))")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
    }

    private var activeNumber: String? {
        model.blocks.first { $0.locator == preferences.activeSourceLocator }?.number
    }
    private var currentLink: LibraryStudyLink? {
        let target = model.paneTarget(for: preferences.activeSourceLocator, groups: groupIDs)
        return rows.first { $0.id == target }.flatMap { model.displayedLinks(for: $0.locator, groups: groupIDs).first }
    }
    /// Without this the pane silently shows a comment on another verse.
    private var coverageNote: String? {
        guard groupIDs.count == 1, !rows.isEmpty, let number = activeNumber else { return nil }
        guard let block = model.coverage(of: preferences.activeSourceLocator, groups: groupIDs) else {
            return text("No comment on \(number)", "אין פירוש על \(number)")
        }
        guard block.locator != preferences.activeSourceLocator, let earlier = block.number else { return nil }
        return text("\(number) is explained at \(earlier)", "\(number) מפורש ב־\(earlier)")
    }

    // MARK: Content

    @ViewBuilder
    private var emptyState: some View {
        if model.isLoadingLinks || (model.graph == nil && model.linksError == nil) {
            ProgressView(text("Loading commentaries…", "טוען פירושים…"))
        } else if model.linksError != nil {
            ContentUnavailableView {
                Label(text("The commentaries could not be loaded", "טעינת הפירושים נכשלה"), icon: .connectionProblem)
            } actions: {
                Button(text("Try Again", "ניסיון נוסף"), action: onRetry)
            }
        } else {
            ContentUnavailableView {
                Label(name.map { text("\($0) has no comment here", "אין ל\($0) פירוש כאן") }
                        ?? text("No commentator chosen", "לא נבחרו מפרשים"), icon: .commentators)
            } actions: {
                Button(text("Choose Commentators", "בחירת מפרשים")) { reader.studyCommentatorsPresented = true }
            }
        }
    }

    private var commentary: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(rows) { block in
                    HStack(alignment: .top, spacing: 8) {
                        if let number = block.number {
                            LibraryStudyVerseNumber(number: number, textSize: preferences.commentarySize,
                                                    isCurrent: block.locator == currentRow)
                        }
                        LibraryStudyLinkedTexts(links: model.displayedLinks(for: block.locator, groups: groupIDs),
                            model: model, reader: reader, columns: 1, width: width - 72,
                            showsNames: groupIDs.count > 1, onOpen: onOpen)
                    }
                    .padding(.horizontal, 16)
                    .id(block.id)
                    .accessibilityIdentifier("study-commentary-row-\(String(describing: side))-\(block.id)")
                }
            }
            .padding(.vertical, 10)
            .scrollTargetLayout()
        }
        .scrollPosition(id: $visibleSourceID, anchor: .top)
        .onScrollPhaseChange { _, phase in
            if phase == .interacting, sourceIsCurrent() { followsSource = false }
        }
        .accessibilityIdentifier("study-commentary-scroll-\(String(describing: side))")
    }

    private var currentRow: TextLocator? {
        model.coverage(of: preferences.activeSourceLocator, groups: groupIDs)?.locator
    }

    private func resume() {
        guard sourceIsCurrent() else { return }
        followsSource = true
        follow()
    }

    private func follow() {
        guard sourceIsCurrent(), followsSource, preferences.syncEnabled else { return }
        let target = model.paneTarget(for: preferences.activeSourceLocator, groups: groupIDs)
        if target != visibleSourceID { visibleSourceID = target }
    }
}

/// The reader around it draws again for every window, menu and bar change. The
/// pane follows its own text and choices, so those must not reach each passage.
extension LibraryStudyCommentaryPane: @MainActor Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.reader === rhs.reader && lhs.side == rhs.side
            && lhs.width == rhs.width && lhs.selectedGroups == rhs.selectedGroups && lhs.sourceKey == rhs.sourceKey
    }
}
#endif
