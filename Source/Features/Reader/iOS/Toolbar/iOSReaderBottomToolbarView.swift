//
//  iOSReaderBottomToolbarView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 28/05/26.
//

import SwiftUI

struct iOSReaderBottomToolbarView: View {
    @Bindable var viewModel: ReaderViewModel
    var onShowTableOfContents: (() -> Void)? = nil
    var tableOfContentsIsPresented = false
    /// The reader's width, for the place label's share of the bar.
    var readerWidth: CGFloat = 0
    @Binding var showingAnnotationsList: Bool
    var textViewState = TextViewState.shared
    @State private var showingNavigation = false
    @State private var showingTOC = false

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var isDarkMode: Bool {
        textViewState.isDarkMode
    }

    var body: some View {
        Button {
            showingNavigation.toggle()
        } label: {
            placeLabel
        }
        .popover(isPresented: $showingNavigation) {
            iOSReaderNavigationPopoverView(viewModel: viewModel)
                .presentationCompactAdaptation(.popover)
        }
        .onChange(of: showingNavigation) { _, newValue in
            viewModel.isShowingNavigationPopover = newValue
        }

        Spacer()

        Group {
            if layoutDirection == .rightToLeft {
                prevButton
                nextButton
            } else {
                nextButton
                prevButton
            }
        }

        Spacer()

        Button(action: {
            showingAnnotationsList = true
        }) {
            Image(systemName: "quote.closing")
        }
        .accessibilityLabel(MaayanotName.annotations.text)
        .help(MaayanotName.annotations.text)

        // On the iPhone the original's buttons fill the bar: one more folds the contents button into a "…"
        // that opens nothing. The assistant is the last row of the reader's own menu there.
        if UIDevice.current.userInterfaceIdiom != .phone {
            MaayanotHanlinToolbarButton()
        }

        Button(action: {
            if let onShowTableOfContents {
                onShowTableOfContents()
            } else {
                showingTOC = true
            }
        }) {
            Image(systemName: "list.bullet")
        }
        .accessibilityLabel(
            tableOfContentsIsPresented
                ? String(localized: "Close Table of Contents")
                : MaayanotName.tableOfContents.text
        )
        .accessibilityIdentifier("reader-toc-toggle")
        .help(MaayanotName.tableOfContents.text)
        .sheet(isPresented: Binding(
            get: { onShowTableOfContents == nil && showingTOC },
            set: { showingTOC = $0 }
        )) {
            iOSTOCView(
                tocViewModel: viewModel.tocViewModel,
                selectedId: viewModel.tocViewModel.findNode(
                    forContentId: viewModel.currentContentId
                )?.id,
                onRetry: viewModel.currentBook.map { book in
                    { viewModel.loadTOC(book: book) }
                },
                onSelect: { id, title in
                    viewModel.didSelectTOCNode(id: id, title: title)
                    showingTOC = false
                }
            )
        }
    }

    /// The label gives way to the buttons. A name such as "ברכות דף קכ״ב" at its full width folded the iPhone's
    /// notes and contents buttons into a "…" that opens nothing; beside the iPad's open contents, a longer place
    /// pushed the contents button off the screen. The header shows the full place.
    private var placeLabel: some View {
        let status = viewModel.statusSubtitle
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        return ViewThatFits(in: .horizontal) {
            ReaderNavigationDisplayLabel(viewModel: viewModel, fallback: status)
                .lineLimit(1)
            ReaderNavigationDisplayLabel(viewModel: viewModel, fallback: status, showsWorkTitle: false)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .truncationMode(.middle)
        }
        .frame(maxWidth: Self.labelWidth(reader: readerWidth, isPhone: isPhone,
                                         largeText: dynamicTypeSize > .large))
        .accessibilityElement(children: isPhone ? .ignore : .combine)
        .accessibilityLabel(status, isEnabled: isPhone)
    }

    /// What the buttons with their groups, gaps and the bar's own margins leave. The iPhone's four were measured
    /// with iOS 27.2: 290 folds the bar there. The iPad's five take 410 of a 514 pt reader (picture of app 14).
    static func labelWidth(reader: CGFloat, isPhone: Bool, largeText: Bool) -> CGFloat {
        max(narrowestLabel, reader - (isPhone ? 300 : 410) - (largeText ? 20 : 0))
    }
    /// What is left of a 375 pt screen, the narrowest iPhone iOS 27 runs on.
    private static let narrowestLabel: CGFloat = 55

    private var nextButton: some View {
        Button(action: { viewModel.goToNextPage() }) {
            Image(systemName: "chevron.left")
        }
        .accessibilityLabel(String(localized: "Next Page"))
        .help(String(localized: "Next Page"))
        .keyboardShortcut(.leftArrow, modifiers: [])
    }

    private var prevButton: some View {
        Button(action: { viewModel.goToPrevPage() }) {
            Image(systemName: "chevron.right")
        }
        .accessibilityLabel(String(localized: "Previous Page"))
        .help(String(localized: "Previous Page"))
        .keyboardShortcut(.rightArrow, modifiers: [])
    }
}

#Preview {
    let mockBook = BooksData(
        id: 1,
        book: "Sahih al-Bukhari",
        archive: 0,
        muallif: 1
    )
    let mockViewModel = ReaderViewModel(book: mockBook)
    return iOSReaderBottomToolbarView(viewModel: mockViewModel, showingAnnotationsList: .constant(false))
}
