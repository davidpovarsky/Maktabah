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
        if MaayanotApp.isIpad {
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

// MARK: - CommentaryBookmarksSection

/// Commentaries marked in the study layout. A tap opens the commentary at its place.
struct CommentaryBookmarksSection: View {
    let bookmarks: [LibraryStudyBookmarks.Bookmark]
    let onOpen: (LibraryStudyBookmarks.Bookmark) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let text = StudyWorkspaceText(locale: locale)
        Section(header: Text(text("Bookmarks", "סימניות")).modifier(PinnedHeadingBackground())) {
            ForEach(bookmarks) { bookmark in
                Button { onOpen(bookmark) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bookmark.title).font(.headline)
                        if !bookmark.excerpt.isEmpty {
                            Text(bookmark.excerpt).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button(text("Remove Bookmark", "הסרת הסימנייה"), icon: .delete, role: .destructive) {
                        LibraryStudyBookmarks.shared.remove(bookmark)
                    }
                }
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("commentary-bookmark-\(bookmark.id)")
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
