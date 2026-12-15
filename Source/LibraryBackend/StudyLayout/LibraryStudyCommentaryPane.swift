#if os(iOS)
import SwiftUI

struct LibraryStudyCommentaryPane: View {
    enum Side { case left, right, all }
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    let side: Side
    let selectedGroups: [String]
    let sourceIsCurrent: () -> Bool
    let onOpen: (TextLocator) -> Void
    @Environment(\.locale) private var locale
    @State private var visibleSourceID: String?
    @State private var followsSource = true

    private var preferences: LibraryStudyLayoutPreferences { reader.studyLayoutPreferences }
    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var rightGroup: String? {
        preferences.rightGroupID.flatMap { id in selectedGroups.first { $0.utf8.elementsEqual(id.utf8) } }
            ?? selectedGroups.first
    }
    private var groupIDs: [String] {
        switch side {
        case .right: return rightGroup.map { [$0] } ?? []
        case .left:
            if let selected = leftGroup { return [selected] }
            let right = rightGroup.map { Data($0.utf8) }
            return selectedGroups.first { Data($0.utf8) != right }.map { [$0] } ?? []
        case .all:
            if let selected = leftGroup { return [selected] }
            return selectedGroups
        }
    }
    private var leftGroup: String? {
        preferences.leftGroupID.flatMap { id in selectedGroups.first { $0.utf8.elementsEqual(id.utf8) } }
    }
    private var rows: [LibraryStudySourceBlock] {
        model.displayedBlocks(groups: groupIDs)
    }
    private var selection: Binding<Data> {
        let sourceKey = model.requestKey
        let groupKeys = selectedGroups.map { Data($0.utf8) }
        return Binding(get: {
            let id = side == .right ? rightGroup : leftGroup
            return id.map { Data($0.utf8) } ?? Data()
        }, set: { value in
            // A menu callback belongs to the source and choices that presented it.
            guard sourceIsCurrent(), model.requestKey == sourceKey,
                  model.isCurrent(reader),
                  model.selectedGroupIDs(preferences).map({ Data($0.utf8) }) == groupKeys,
                  value.isEmpty || groupKeys.contains(value) else { return }
            let id = value.isEmpty ? nil : String(decoding: value, as: UTF8.self)
            var next = preferences
            switch side {
            case .right: next.rightGroupID = id
            case .left, .all: next.leftGroupID = id
            }
            reader.studyLayoutPreferences = next
            followsSource = true
            visibleSourceID = model.paneTarget(for: preferences.activeSourceLocator, groups: groupIDs)
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Picker(text("Commentary", "פירוש"), selection: selection) {
                    if side == .left { Text(text("Automatic", "אוטומטי")).tag(Data()) }
                    if side == .all { Text(text("All Selected", "כל הנבחרים")).tag(Data()) }
                    ForEach(model.groups.filter { group in
                        selectedGroups.contains { $0.utf8.elementsEqual(group.id.utf8) }
                    }, id: \.byteID) { group in
                        Text(group.title).tag(group.byteID)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .accessibilityIdentifier("study-pane-commentary-\(String(describing: side))")
                Spacer(minLength: 0)
                if !followsSource, preferences.syncEnabled {
                    Button {
                        guard sourceIsCurrent() else { return }
                        followsSource = true
                        follow()
                    } label: { Image(systemName: "link") }
                    .accessibilityLabel(text("Return to source synchronization", "חזרה לסנכרון עם המקור"))
                    .accessibilityIdentifier("study-resume-sync-\(String(describing: side))")
                }
            }
            .font(.callout).padding(.horizontal, 8).padding(.vertical, 6)
            Divider()
            if rows.isEmpty, !model.isLoadingLinks {
                ContentUnavailableView(text("No commentary selected", "אין פירוש להצגה"),
                    systemImage: "text.book.closed", description: Text(text(
                        "Choose a commentary available for this section.", "בחרו פירוש הזמין בקטע הזה.")))
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(rows) { block in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(block.title).font(.caption).foregroundStyle(.secondary)
                                    .accessibilityAddTraits(.isHeader)
                                LibraryStudyLinkedTexts(links: model.displayedLinks(for: block.locator, groups: groupIDs),
                                    model: model, reader: reader, columns: 1, onOpen: onOpen)
                                Divider()
                            }
                            .padding(.horizontal, 12)
                            .id(block.id)
                            .accessibilityIdentifier("study-commentary-row-\(String(describing: side))-\(block.id)")
                        }
                    }
                    .padding(.vertical, 12)
                    .scrollTargetLayout()
                }
                .scrollPosition(id: $visibleSourceID, anchor: .top)
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting, sourceIsCurrent() { followsSource = false }
                }
                .accessibilityIdentifier("study-commentary-scroll-\(String(describing: side))")
            }
        }
        .onAppear { follow() }
        .onChange(of: preferences.activeSourceLocator) { _, _ in follow() }
        .onChange(of: groupIDs.map { Data($0.utf8) }) { _, _ in follow() }
        .onChange(of: model.graph) { _, _ in follow() }
        .onChange(of: preferences.syncEnabled) { _, enabled in
            if enabled, sourceIsCurrent() { followsSource = true; follow() }
        }
    }

    private func follow() {
        guard sourceIsCurrent(), followsSource, preferences.syncEnabled else { return }
        let target = model.paneTarget(for: preferences.activeSourceLocator, groups: groupIDs)
        if target != visibleSourceID { visibleSourceID = target }
    }
}
#endif
