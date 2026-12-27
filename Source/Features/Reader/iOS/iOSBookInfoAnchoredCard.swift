//
//  iOSBookInfoAnchoredCard.swift
//  Maktabah-iOS
//

import SwiftUI
import UIKit

enum UnifiedBookInfoSegment: Int, CaseIterable, Identifiable {
    case details = 0
    case description = 1
    case credits = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .details: String(localized: "Details")
        case .description: String(localized: "Description")
        case .credits: String(localized: "Source and Licence")
        }
    }
}

/// Card view for book metadata presentation in native popover
struct iOSBookInfoCardView: View {
    let book: BooksData
    /// The reader showing the book: the credits are then those of the page itself.
    var reader: ReaderViewModel?

    @Environment(\.dismiss) private var dismiss

    @State private var workMetadata: LibraryWorkMetadata?
    @State private var unifiedSegment: UnifiedBookInfoSegment = .details
    @State private var selectedSegment: BookInfoSegment = .bithoqoh
    @State private var fullBookInfo: BooksData?
    @State private var author: Muallif?
    @State private var bookInfoTask: Task<Void, Never>?
    @State private var bookInfoLoadID: UUID?

    private var isUnified: Bool {
        workMetadata != nil || book.backendLocator != nil
    }

    private var currentText: String {
        if isUnified {
            guard let meta = workMetadata else { return "" }
            switch unifiedSegment {
            case .details:
                return meta.factualFields.map { "\($0.label): \($0.value)" }.joined(separator: "\n\n")
            case .description:
                return meta.description ?? ""
            case .credits:
                return ""
            }
        }
        switch selectedSegment {
        case .bithoqoh:
            return fullBookInfo?.bithoqoh ?? book.bithoqoh
        case .author:
            let authorName = (author?.namaLengkap ?? "")
            let authorInfo = (author?.info ?? "")
            if authorName.isEmpty {
                return authorInfo
            } else if authorInfo.isEmpty {
                return authorName
            } else {
                return "\(authorName)\n\n\(authorInfo)"
            }
        case .info:
            return fullBookInfo?.info ?? book.info
        }
    }

    private var displayTitle: String {
        guard let metadata = workMetadata else { return book.book }
        return LibraryPresentationPolicy.workTitle(title: metadata.title, heTitle: metadata.heTitle)
    }

    private var displaySubtitle: String {
        if let authors = workMetadata?.authors, !authors.isEmpty {
            return authors.joined(separator: ", ")
        }
        if let authorName = author?.namaLengkap, !authorName.isEmpty {
            return authorName
        }
        return String(localized: "Book Information")
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header: Title, Author and Material Circular Close button
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(displayTitle)
                        .font(.title2.bold())
                        .lineLimit(1)
                        .environment(\.layoutDirection,
                            LibraryPresentationPolicy.interfaceDirection(presentedText: displayTitle) == .rightToLeft
                                ? .rightToLeft : .leftToRight)

                    Text(displaySubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .environment(\.layoutDirection,
                            LibraryPresentationPolicy.interfaceDirection(presentedText: displaySubtitle) == .rightToLeft
                                ? .rightToLeft : .leftToRight)
                }

                Spacer(minLength: 8)

                Button {
                    dismiss()
                } label: {
                    Image(icon: .close)
                        .font(.headline)
                        .frame(width: 36, height: 36)
                        .background(
                            .thinMaterial,
                            in: Circle()
                        )
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
            }
            .padding(22)

            Divider()

            // Segmented Picker
            if isUnified {
                Picker("Book Info", selection: $unifiedSegment) {
                    ForEach(UnifiedBookInfoSegment.allCases) { segment in
                        Text(segment.title).tag(segment)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            } else {
                Picker("Book Info", selection: $selectedSegment) {
                    ForEach(BookInfoSegment.allCases) { segment in
                        Text(segment.title).tag(segment)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }

            // Content: fills remaining height
            if isUnified, unifiedSegment == .credits {
                BookCreditsView(book: book, reader: reader)
            } else if currentText.isEmpty {
                VStack {
                    Spacer()
                    Group {
                        if isUnified {
                            Text("No additional information")
                        } else {
                            Text(.noMetadata)
                        }
                    }
                        .foregroundColor(.secondary)
                        .font(.subheadline)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                AnchoredReadOnlyTextView(
                    text: currentText,
                    font: isUnified ? .systemFont(ofSize: 17) : .arabicFont(size: 20)
                )
            }
        }
        .frame(
            idealWidth: 430,
            maxWidth: 430,
            idealHeight: 430,
            maxHeight: 430
        )
        .presentationBackground(Color.appBackground)
        .onAppear {
            loadBookInfo()
        }
        .onChange(of: ObjectIdentifier(book)) { _, _ in
            loadBookInfo()
        }
        .onDisappear {
            cancelBookInfoLoad()
        }
    }

    private func cancelBookInfoLoad() {
        // Retire this exact presentation before cancelling its original task.
        bookInfoLoadID = nil
        let previous = bookInfoTask
        bookInfoTask = nil
        previous?.cancel()
    }

    private func loadBookInfo() {
        cancelBookInfoLoad()
        let loadID = UUID()
        bookInfoLoadID = loadID
        let sourceBook = book
        let sourceLocator = book.backendLocator
        let sourceBackend = BackendCoordinator.shared.activeBackendID
        let sourceGeneration = BackendCoordinator.shared.generation
        let workKey = book.backendLocator?.workKey ?? "book:\(book.id)"
        let isCurrent: @MainActor () -> Bool = {
            bookInfoLoadID == loadID && !Task.isCancelled
                && book === sourceBook && book.backendLocator == sourceLocator
                && BackendCoordinator.shared.activeBackendID == sourceBackend
                && BackendCoordinator.shared.generation == sourceGeneration
        }
        bookInfoTask = Task {
            guard isCurrent() else { return }
            if let meta = try? await BackendCoordinator.shared.workMetadata(for: workKey) {
                await MainActor.run {
                    guard isCurrent() else { return }
                    self.workMetadata = meta
                }
                return
            }
            // The original provider may finish with a stale/cancelled error.
            // Such a result cannot fall through into another backend's DB.
            guard isCurrent() else { return }
            if book.backendLocator == nil {
                await MainActor.run {
                    guard isCurrent() else { return }
                    let dm = LibraryCatalogStore.shared
                    let loadedAuthor = dm.getAuthor(book.muallif)
                    guard isCurrent() else { return }
                    author = loadedAuthor
                    guard isCurrent() else { return }
                    let loadedBook = dm.getBook([book.id]).first ?? book
                    guard isCurrent() else { return }
                    fullBookInfo = loadedBook
                    guard isCurrent() else { return }

                    dm.loadBookInfo(book.id) {
                        guard isCurrent() else { return nil }
                        if let updatedBook = dm.getBook([book.id]).first {
                            guard isCurrent() else { return nil }
                            fullBookInfo = updatedBook
                        }
                        return ()
                    }
                }
            }
        }
    }
}

/// Lightweight read-only text view using TextKit for zero-lag text rendering
private struct AnchoredReadOnlyTextView: UIViewRepresentable {
    let text: String
    var font: UIFont = .systemFont(ofSize: 17)

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.isScrollEnabled = true
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(
            top: 8, left: 18, bottom: 18, right: 18
        )
        textView.textAlignment = .natural
        textView.adjustsFontForContentSizeCategory = true
        textView.font = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: font, compatibleWith: textView.traitCollection
        )
        textView.textColor = .label
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        // The original text view keeps its scroll position when only the
        // font/category changes. UIKit scales the same original base font.
        uiView.font = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: font, compatibleWith: uiView.traitCollection
        )
        uiView.textAlignment = .natural
        if uiView.text != text {
            uiView.text = text
            uiView.setContentOffset(.zero, animated: false)
        }
    }
}

/// Where a book's text comes from and under which licence it is given. With a
/// reader these are the editions on the page; without one, the book's editions.
struct BookCreditsView: View {
    let book: BooksData
    var reader: ReaderViewModel?

    private enum Phase { case loading, loaded([LibraryTextCredit]), failed }
    @State private var phase = Phase.loading
    @State private var attempt = 0

    private var loadKey: [String] {
        ["\(book.id)", reader?.currentLocator?.persistenceKey ?? "", "\(reader?.hasCurrentBackendContent ?? false)", "\(attempt)"]
    }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                VStack(spacing: 12) {
                    Text("The source and licence could not be loaded.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Try Again", icon: .retry) { attempt += 1 }
                }
                .font(.subheadline)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded(let credits):
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(credits, id: \.self) { BookCreditCard(credit: $0) }
                    }
                    .padding(16)
                }
            }
        }
        .accessibilityIdentifier("book-credits")
        .task(id: loadKey) { await load() }
    }

    private func load() async {
        phase = .loading
        let coordinator = BackendCoordinator.shared
        do {
            var credits: [LibraryTextCredit] = []
            if let reader { credits = try await coordinator.credits(on: reader) }
            if credits.isEmpty {
                credits = try await coordinator.credits(for: book.backendLocator?.workKey ?? "book:\(book.id)")
            }
            guard !Task.isCancelled else { return }
            phase = .loaded(credits)
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed
        }
    }
}

private struct BookCreditCard: View {
    let credit: LibraryTextCredit

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(credit.role == .translation ? String(localized: "Translation") : String(localized: "Text"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Text(credit.editionName)
                .font(.headline)
            if let publisher = credit.publisher, publisher != credit.editionName {
                Text(publisher).font(.subheadline)
            }
            Text(credit.licenseText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            // Side by side when there is room, one under the other in large text.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { links }
                VStack(alignment: .leading, spacing: 8) { links }
            }
            .font(.subheadline)
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.appCellBackground, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var links: some View {
        if let url = credit.sourceURL, Self.isWeb(url) {
            Link("Open the Source", destination: url)
        }
        if let url = credit.licenseURL {
            Link("Licence Terms", destination: url)
        }
    }

    /// The address comes from the library's data: only web pages are opened.
    private static func isWeb(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "") && url.host() != nil
    }
}

extension LibraryTextCredit {
    /// The edition in the interface's language, or a plain statement that it is not known.
    var editionName: String {
        let names = LibraryPresentationPolicy.prefersHebrew() ? [heTitle, title] : [title, heTitle]
        return names.compactMap { $0 }.first ?? String(localized: "Edition not known")
    }

    /// What the licence allows, in words. A label we do not recognise is shown as
    /// its publisher wrote it; nothing is guessed.
    var licenseText: String {
        let name = [license.rawValue, licenseVersion].compactMap { $0 }.joined(separator: " ")
        switch license {
        case .publicDomain: return String(localized: "Public domain")
        case .cc0: return String(localized: "\(name): free for any use")
        case .ccBY: return String(localized: "\(name): free to use with credit")
        case .ccBYSA: return String(localized: "\(name): free to use with credit, under the same licence")
        case .ccBYND: return String(localized: "\(name): free to share with credit, unchanged")
        case .ccBYNC, .ccBYNCSA, .ccBYNCND: return String(localized: "\(name): not for commercial use")
        case .copyright: return String(localized: "All rights reserved")
        case .unknown:
            let label = rawLicense?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return label.isEmpty || label.lowercased() == "unknown"
                ? String(localized: "Licence not known") : String(localized: "Licence: \(label)")
        }
    }
}
