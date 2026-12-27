#if os(iOS)
import SwiftUI
import TorahPDFKit

/// One PDF book, open for reading.
struct MaayanotPDFReaderView: View {
    let book: PDFBook
    @State private var session: PDFReadingSession?
    @State private var storageFailed = false
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        NavigationStack {
            Group {
                if let session {
                    content(session)
                } else if storageFailed {
                    ContentUnavailableView(text("Can't Open This Book", "לא ניתן לפתוח את הספר"), icon: .problem)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(book.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(text("Close", "סגירה"), icon: .close, action: close)
                        .accessibilityIdentifier("pdf-close")
                }
            }
        }
        .themeTint()
        .task {
            guard session == nil else { return }
            guard let store = try? MaayanotPDFLibrary.store() else { storageFailed = true; return }
            let opened = PDFReadingSession(book: book, store: store)
            session = opened
            await opened.open()
        }
        .accessibilityAction(.escape, close)
    }

    @ViewBuilder
    private func content(_ session: PDFReadingSession) -> some View {
        switch session.state {
        case .opening:
            ProgressView()
        case let .needsPassword(wrong):
            MaayanotPDFPasswordView(wrong: wrong) { await session.unlock(password: $0) }
        case .ready:
            MaayanotPDFReadingScreen(book: book, session: session)
        case let .failed(failure):
            ContentUnavailableView(text("Can't Open This Book", "לא ניתן לפתוח את הספר"), icon: .problem,
                                   description: Text(failure == .missingFile
                                       ? text("The file is no longer on this device.", "הקובץ כבר לא נמצא במכשיר.")
                                       : text("The file is damaged.", "הקובץ פגום.")))
        }
    }

    private func close() {
        Task {
            // The place is saved before the shelf is shown again.
            await session?.close()
            dismiss()
        }
    }
}

private struct MaayanotPDFPasswordView: View {
    let wrong: Bool
    let unlock: (String) async -> Void
    @State private var password = ""
    @State private var isChecking = false
    @FocusState private var focused: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let text = StudyWorkspaceText(locale: locale)
        VStack(spacing: 16) {
            Image(icon: .pdfLocked).font(.largeTitle).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(text("This book has a password", "הספר מוגן בסיסמה")).font(.headline)
            SecureField(text("Password", "סיסמה"), text: $password)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .submitLabel(.go)
                .onSubmit(submit)
                .accessibilityIdentifier("pdf-password")
            if wrong, !isChecking {
                Text(text("Wrong password. Try again.", "הסיסמה שגויה. נסה שוב.")).font(.footnote).foregroundStyle(.red)
            }
            Button(text("Open", "פתיחה"), action: submit)
                .buttonStyle(.borderedProminent)
                .disabled(password.isEmpty || isChecking)
        }
        .frame(maxWidth: 320)
        .padding()
        .onAppear { focused = true }
    }

    private func submit() {
        guard !password.isEmpty, !isChecking else { return }
        isChecking = true
        Task {
            await unlock(password)
            password = ""
            isChecking = false
        }
    }
}
#endif
