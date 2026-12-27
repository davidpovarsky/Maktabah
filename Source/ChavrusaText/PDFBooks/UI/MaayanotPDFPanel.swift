#if os(iOS)
import SwiftUI
import TorahPDFKit

/// The book's contents, its pages, and the reader's own notes in it.
struct MaayanotPDFPanel: View {
    let session: PDFReadingSession
    let edit: (PDFUserAnnotation) -> Void
    @State private var section: Section?
    @State private var failed = false
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    private enum Section: Hashable { case contents, pages, notes }

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    /// Many scans have no contents; the pages come first there.
    private var shown: Section { section ?? (session.outline.isEmpty ? .pages : .contents) }

    var body: some View {
        NavigationStack {
            Group {
                switch shown {
                case .contents: contents
                case .pages: pages
                case .notes: notes
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .themeBackground()
            .safeAreaInset(edge: .top, spacing: 0) {
                Picker(text("Show", "הצגה"), selection: Binding(get: { shown }, set: { section = $0 })) {
                    Text(text("Contents", "תוכן")).tag(Section.contents)
                    Text(text("Pages", "עמודים")).tag(Section.pages)
                    Text(text("Notes", "הערות")).tag(Section.notes)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal).padding(.vertical, 8)
                .background(Color.appBackground)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(text("Close", "סגירה"), icon: .close) { dismiss() }
                }
            }
        }
        .themeTint()
        .presentationDetents([.medium, .large])
        .alert(text("The change was not saved.", "השינוי לא נשמר."), isPresented: $failed) {
            Button(text("OK", "אישור"), role: .cancel) {}
        }
    }

    @ViewBuilder
    private var contents: some View {
        if session.outline.isEmpty {
            ContentUnavailableView(text("No Contents in This File", "אין בקובץ תוכן עניינים"), icon: .contents)
        } else {
            ThemeList {
                OutlineGroup(session.outline, children: \.children) { item in
                    Button { session.go(to: item); dismiss() } label: {
                        HStack {
                            Text(item.title).multilineTextAlignment(.leading)
                            Spacer(minLength: 12)
                            if let page = item.pageIndex {
                                Text(session.pageLabel(at: page)).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(item.pageIndex == nil)
                }
            }
        }
    }

    private var pages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 130), spacing: 16)], spacing: 16) {
                    ForEach(0..<session.pageCount, id: \.self) { index in
                        Button { session.go(toPage: index); dismiss() } label: {
                            MaayanotPDFPageThumbnail(session: session, index: index)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .onAppear { proxy.scrollTo(session.currentPageIndex, anchor: .center) }
        }
    }

    @ViewBuilder
    private var notes: some View {
        if session.annotations.isEmpty {
            ContentUnavailableView(text("No Highlights Yet", "אין עדיין הדגשות"), icon: .highlight,
                                   description: Text(text("Select text on a page to highlight it or add a note.",
                                                          "בחר טקסט בעמוד כדי להדגיש אותו או להוסיף הערה.")))
        } else {
            ThemeList {
                ForEach(session.annotations.sorted(by: Self.inBookOrder)) { annotation in
                    Button { session.go(to: annotation); dismiss() } label: {
                        MaayanotPDFAnnotationRow(annotation: annotation, page: session.pageLabel(at: annotation.anchor.pageIndex))
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button(text("Delete", "מחיקה"), icon: .delete, role: .destructive) {
                            Task {
                                do { try await session.remove(annotation.id) } catch { failed = true }
                            }
                        }
                        Button(text("Edit", "עריכה"), icon: .edit) { edit(annotation) }
                    }
                }
            }
        }
    }

    private static func inBookOrder(_ lhs: PDFUserAnnotation, _ rhs: PDFUserAnnotation) -> Bool {
        let left = (lhs.anchor.pageIndex, lhs.anchor.segments.first?.start ?? 0)
        let right = (rhs.anchor.pageIndex, rhs.anchor.segments.first?.start ?? 0)
        return left == right ? lhs.createdAt < rhs.createdAt : left < right
    }
}

private struct MaayanotPDFAnnotationRow: View {
    let annotation: PDFUserAnnotation
    let page: String
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Capsule().fill(Color(uiColor: UIColor(hex: annotation.colorHex) ?? .systemYellow)).frame(width: 4)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(annotation.anchor.quote).lineLimit(3)
                if let note = annotation.note, !note.isEmpty {
                    Text(note).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                }
                Text(StudyWorkspaceText(locale: locale).pdfPage(page)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct MaayanotPDFPageThumbnail: View {
    let session: PDFReadingSession
    let index: Int
    @State private var image: CGImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        let isCurrent = index == session.currentPageIndex
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(.white)
                if let image { Image(decorative: image, scale: scale).resizable().scaledToFit() }
            }
            .aspectRatio(0.7, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 4))
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.black.opacity(0.15)), lineWidth: isCurrent ? 3 : 0.7)
            }
            Text(session.pageLabel(at: index)).font(.caption.monospacedDigit())
                .foregroundStyle(isCurrent ? .primary : .secondary)
        }
        .contentShape(.rect)
        .task { image = await session.thumbnail(page: index, size: CGSize(width: 130 * scale, height: 186 * scale)) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
#endif
