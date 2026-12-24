//
//  HistoryFavoriteSections.swift
//  Maktabah-iOS
//
//  Reusable section components untuk Favorites dan History,
//  dipakai bersama oleh iPadLayout (sidebar) dan iOSHistoryView.
//

import SwiftUI

// MARK: - HistorySection

/// Section "History" dengan horizontal grid.
/// Tambahkan ke dalam `List` / `ThemeList` yang sudah ada.
struct HistorySection: View {
    let books: [BooksData]
    var viewModel: HistoryViewModel

    var body: some View {
        Section(header: Text(.Library.history).modifier(PinnedHeadingBackground())) {
            HistoryHorizontalGrid(books: books, viewModel: viewModel)
                .padding(.top, 12)
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    }
}

/// The heading stays under the iPhone's bar while its cards pass below it, and the system gives it no background:
/// a card's name showed through it. The page's colour from edge to edge continues the bar (`pageColouredBar`).
private struct PinnedHeadingBackground: ViewModifier {
    func body(content: Content) -> some View {
        if MaktabahApp.isIpad {
            content
        } else {
            content
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.appBackground)
                .listRowInsets(EdgeInsets())
        }
    }
}

// MARK: - FavoritesSection

/// Section "Favorite" dengan tap-to-open.
/// Tambahkan ke dalam `List` / `ThemeList` yang sudah ada.
struct FavoritesSection: View {
    let books: [BooksData]
    var viewModel: HistoryViewModel
    let onOpen: (BooksData) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var nameLine: CGFloat = 23

    var body: some View {
        Section(header: Text(.Library.favorites).modifier(PinnedHeadingBackground())) {
            ForEach(books, id: \.id) { book in
                BookCard(
                    book: book,
                    cardHeight: HistoryBookCardSize.height(typeSize, line: nameLine, names: [book.book]),
                    isFavorite: viewModel.isFavorite(book),
                    viewModel: viewModel, historySection: false
                ) {
                    onOpen(book)
                }
                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }
}

// MARK: - Sidebar Book Row

/// Compact row retained for the iPad sidebar, where opening a book must also
/// coordinate the split-view reader state maintained by `iPadLayout`.
struct BookRowView: View {
    let book: BooksData
    let isFavorite: Bool
    @ObservedObject var viewModel: HistoryViewModel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(book.book)
                    .font(book.book.containsArabicCharacters ? ReaderViewModel.kfgqpcList : .headline)
                    .foregroundColor(.primary)
                Spacer()
                Button {
                    viewModel.toggleFavorite(book)
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .foregroundColor(isFavorite ? .yellow : .gray)
                }
                .accessibilityLabel(
                    isFavorite
                        ? String(localized: "Remove Favorite")
                        : String(localized: "Add Favorite")
                )
                .help(
                    isFavorite
                        ? String(localized: "Remove Favorite")
                        : String(localized: "Add Favorite")
                )
                .buttonStyle(.plain)
            }
            .contentShape(Rectangle())
        }
    }
}

// MARK: - HistoryEmptyState

/// Placeholder saat tidak ada history maupun favorit.
struct HistoryEmptyState: View {
    let searchText: String

    var body: some View {
        if !searchText.isEmpty {
            Text("No results found for \"\(searchText)\"")
                .foregroundColor(.secondary)
        } else {
            Text("No recent history")
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - DonationHistoryButton

struct DonationHistoryButton: View {
    let cardHeight: CGFloat
    let action: () -> Void
    var donationManager = DonationManager.shared

    init(
        cardHeight: CGFloat = 50,
        action: (() -> Void)? = nil
    ) {
        self.cardHeight = cardHeight
        self.action = action ?? {
            DonationManager.shared.showDonationSheet = true
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            Button(action: action) {
                HStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "heart.fill")
                    Text(donationManager.hasDonated
                        ? .Donation.wishYouAllTheBest
                        : .Donation.supportDevelopment)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer()
                }
                .foregroundStyle(.tint)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(height: cardHeight)
                .background(
                    RoundedRectangle(cornerRadius: 30)
                        .fill(Color.appCellBackground)
                        .shadow(color: Color.black.opacity(0.03), radius: 4, x: 0, y: 2)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 30)
                        .stroke(Color(.secondarySystemFill), lineWidth: 0.3)
                )
            }
            .padding(.horizontal, MaktabahApp.isIpad ? 0 : 2)
            .buttonStyle(.plain)

            #if DEBUG
            if donationManager.hasDonated {
                Button {
                    donationManager.resetHasDonated()
                } label: {
                    Text(verbatim: "Reset Has Donated (Debug)")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)
            }
            #endif
        }
    }
}
