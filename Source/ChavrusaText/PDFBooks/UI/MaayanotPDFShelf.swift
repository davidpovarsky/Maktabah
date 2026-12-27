#if os(iOS)
import SwiftUI
import TorahPDFKit
import UniformTypeIdentifiers

/// The PDF shelf on the library's home screen. With no books yet it is one row that adds the first.
struct MaayanotPDFShelf: View {
    @State private var model = MaayanotPDFShelfModel()
    @State private var showsAll = false
    @State private var showsImporter = false
    @State private var opened: PDFBook?
    @Environment(\.locale) private var locale

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.books.isEmpty {
                if model.hasLoaded { firstBookRow }
            } else {
                header
                row
            }
        }
        .modifier(MaayanotPDFImporting(model: model, isPresented: $showsImporter))
        .fullScreenCover(item: $opened, onDismiss: { Task { await model.reload() } }) { MaayanotPDFReaderView(book: $0) }
        .sheet(isPresented: $showsAll) { MaayanotPDFLibraryView() }
        .task { await model.follow() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library-pdf-shelf")
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button { showsAll = true } label: {
                HStack(spacing: 6) {
                    Text(text.pdfBooks).font(.title2.bold())
                    Image(icon: .forward).font(.subheadline.bold()).foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            MaayanotPDFAddButton(model: model, showsImporter: $showsImporter)
        }
        .padding(.horizontal, 16)
    }

    private var row: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                LazyHStack(alignment: .bottom, spacing: 16) {
                    ForEach(model.books.prefix(14)) { book in
                        MaayanotPDFCard(book: book, place: model.places[book.id], model: model, showsDetail: false) { opened = book }
                            .frame(width: 122)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 22)
                .padding(.top, 6)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            MaayanotShelfLedge().padding(.horizontal, 16)
        }
    }

    private var firstBookRow: some View {
        Button { showsImporter = true } label: {
            HStack(spacing: 12) {
                Image(icon: .pdfBook).font(.title3).foregroundStyle(.tint).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text.addPDF).font(.headline)
                    Text(text("Read, search and mark your own files", "קריאה, חיפוש והדגשה בקבצים שלך"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if model.isImporting { ProgressView() } else { Image(icon: .add).foregroundStyle(.secondary) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .background(Color.appCellBackground, in: .rect(cornerRadius: 20))
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .disabled(model.isImporting)
        .padding(.horizontal, 16)
        .accessibilityIdentifier("library-pdf-add-first")
    }
}

/// Every PDF book, opened from the shelf and from the library's menu.
struct MaayanotPDFLibraryView: View {
    @State private var model = MaayanotPDFShelfModel()
    @State private var showsImporter = false
    @State private var opened: PDFBook?
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 122, maximum: 150), spacing: 18)], spacing: 22) {
                    ForEach(model.books) { book in
                        MaayanotPDFCard(book: book, place: model.places[book.id], model: model, showsDetail: true) { opened = book }
                    }
                }
                .padding(16)
            }
            .overlay { empty }
            .themeBackground()
            .themeTint()
            .navigationTitle(text.pdfBooks)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(text("Close", "סגירה"), icon: .close) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    MaayanotPDFAddButton(model: model, showsImporter: $showsImporter)
                }
            }
        }
        .modifier(MaayanotPDFImporting(model: model, isPresented: $showsImporter))
        .fullScreenCover(item: $opened, onDismiss: { Task { await model.reload() } }) { MaayanotPDFReaderView(book: $0) }
        .task { await model.follow() }
        .accessibilityIdentifier("pdf-library")
    }

    @ViewBuilder
    private var empty: some View {
        if !model.hasLoaded {
            ProgressView()
        } else if model.books.isEmpty {
            ContentUnavailableView {
                Label(text("No PDF Books", "אין עדיין ספרי PDF"), icon: .pdfBook)
            } description: {
                Text(text("Files you add stay on this device.", "הקבצים שתוסיף נשמרים במכשיר הזה."))
            } actions: {
                Button(text.addPDF, icon: .add) { showsImporter = true }.disabled(model.isImporting)
            }
        }
    }
}

private struct MaayanotPDFAddButton: View {
    let model: MaayanotPDFShelfModel
    @Binding var showsImporter: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        Button { showsImporter = true } label: {
            if model.isImporting { ProgressView() } else {
                Label(StudyWorkspaceText(locale: locale).addPDF, icon: .add).labelStyle(.iconOnly)
            }
        }
        .frame(minWidth: 44, minHeight: 44)
        .disabled(model.isImporting)
        .accessibilityIdentifier("pdf-add")
    }
}

/// The file picker and the one alert of a PDF shelf.
private struct MaayanotPDFImporting: ViewModifier {
    @Bindable var model: MaayanotPDFShelfModel
    @Binding var isPresented: Bool
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        let text = StudyWorkspaceText(locale: locale)
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
                if case let .success(urls) = result { Task { await model.add(urls) } }
            }
            .alert(problemTitle(text), isPresented: Binding(get: { model.problem != nil },
                                                            set: { if !$0 { model.problem = nil } }),
                   presenting: model.problem) { _ in
                Button(text("OK", "אישור"), role: .cancel) {}
            } message: { Text(text.pdfProblem($0)) }
    }

    private func problemTitle(_ text: StudyWorkspaceText) -> String {
        if case .notAdded = model.problem { return text("Not Added", "לא נוסף") }
        return text.pdfBooks
    }
}

private struct MaayanotPDFCard: View {
    let book: PDFBook
    let place: PDFReadingPlace?
    let model: MaayanotPDFShelfModel
    let showsDetail: Bool
    let open: () -> Void
    @State private var renames = false
    @State private var confirmsDeletion = false
    @State private var newTitle = ""
    @Environment(\.locale) private var locale

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    private var detail: String? {
        guard book.pageCount > 0 else { return nil }
        if let place, place.pageIndex > 0 { return text.pdfPage("\(place.pageIndex + 1)", of: book.pageCount) }
        return book.pageCount == 1 ? text("1 page", "עמוד אחד") : text("\(book.pageCount) pages", "\(book.pageCount) עמודים")
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                MaayanotPDFCover(book: book).frame(height: 172)
                // A first page often has no readable title at this size.
                Text(book.title).font(.subheadline.weight(.medium)).lineLimit(showsDetail ? 2 : 1)
                if showsDetail, let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.bottom, showsDetail ? 0 : 8)
            .contentShape(.rect)
        }
        .buttonStyle(MaayanotCoverPressStyle())
        .contextMenu {
            Button(text("Open", "פתיחה"), icon: .openBook, action: open)
            Button(text("Rename", "שינוי שם"), icon: .edit) { newTitle = book.title; renames = true }
            Button(text("Delete", "מחיקה"), icon: .delete, role: .destructive) { confirmsDeletion = true }
        }
        .alert(text("Rename", "שינוי שם"), isPresented: $renames) {
            TextField(text("Name", "שם"), text: $newTitle)
            Button(text("Save", "שמירה")) { Task { await model.rename(book, to: newTitle) } }
            Button(text("Cancel", "ביטול"), role: .cancel) {}
        }
        .alert(text("Delete this book?", "למחוק את הספר?"), isPresented: $confirmsDeletion) {
            Button(text("Delete", "מחיקה"), role: .destructive) { Task { await model.delete(book) } }
            Button(text("Cancel", "ביטול"), role: .cancel) {}
        } message: {
            Text(text("Its highlights and notes are deleted too. The original file outside the app is not touched.",
                      "גם ההדגשות וההערות שבו יימחקו. הקובץ המקורי שמחוץ לאפליקציה לא ייפגע."))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(book.title)
        .accessibilityValue(detail ?? "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
    }
}
#endif
