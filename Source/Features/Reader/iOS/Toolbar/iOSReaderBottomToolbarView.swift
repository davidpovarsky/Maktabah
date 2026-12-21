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
    @Binding var showingAnnotationsList: Bool
    var textViewState = TextViewState.shared
    @State private var showingNavigation = false
    @State private var showingTOC = false

    @Environment(\.layoutDirection) private var layoutDirection

    var isDarkMode: Bool {
        textViewState.isDarkMode
    }

    var body: some View {
        Button {
            showingNavigation.toggle()
        } label: {
            ReaderNavigationDisplayLabel(viewModel: viewModel, fallback: viewModel.statusSubtitle)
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

        MaayanotHanlinToolbarButton()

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
