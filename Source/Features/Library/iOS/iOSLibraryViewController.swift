import SwiftUI
import UIKit

// MARK: - View Controller

@MainActor
class iOSLibraryViewController: iOSHierarchicalCollectionViewController {
    var viewModel: LibraryViewModel? {
        willSet { if viewModel !== newValue { libraryNativePublication.retireSnapshot() } }
    }
    let libraryNativePublication = MaktabahNativeLibraryListPublication()
    override var nativeRoutingPublication: MaktabahNativeLibraryListPublication? { libraryNativePublication }
    weak var nativeRoutingBinding: MaktabahNativeLibrarySelectionBinding?
    weak var nativeRoutingQueryBinding: MaktabahNativeLibraryQueryBinding?
    var nativeRoutingOwner: UUID?
    var nativeRoutingLastLayout: String?
    var nativeRoutingRevealID: UUID?
    weak var nativeRoutingBookInfoCoverage: MaktabahNativeOriginalBookInformationCoverage?
    var onBookSelected: ((BooksData) -> Void)?
    var onSelectionChanged: (() -> Void)?
    var onDeleteBook: ((BooksData) -> Void)?
    var onDownloadBook: ((BooksData) -> Void)?

    /// As in the notes list. The system's own space here is 35 pt in some layouts
    /// and none in others; in the iPad sidebar it was an empty gap under the search field.
    override var topRowInset: CGFloat? { 5 }

    override func viewDidLoad() {
        super.viewDidLoad()
        collectionView.delegate = self
        // The iPhone's automatic edge is the soft one: rows stayed readable behind the title and the search
        // field. The iPad's is already this one.
        if UIDevice.current.userInterfaceIdiom == .phone { collectionView.topEdgeEffect.style = .hard }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        nativeRoutingPublishLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        nativeRoutingPublishLayout()
    }

    override func viewWillDisappear(_ animated: Bool) {
        let coverage = nativeRoutingBookInfoCoverage
        nativeRoutingBookInfoCoverage = nil
        libraryNativePublication.originalViewWillDisappear(
            controller: self, owner: nativeRoutingOwner, coverage: coverage)
        super.viewWillDisappear(animated)
    }

    // MARK: - Cell Registrations

    override func makeCategoryCellRegistration() -> UICollectionView.CellRegistration<UICollectionViewListCell, CategoryData> {
        UICollectionView.CellRegistration { [weak self] cell, indexPath, category in
            guard let self else { return }

            let isExpanded = isCategoryExpanded(at: indexPath)
            let isSelectionMode = viewModel?.isSelectionMode == true

            let config = ListContentConfiguration(
                text: category.name,
                font: font,
                leadingAccessory: categoryLeadingAccessory(for: category, isSelectionMode: isSelectionMode),
                isExpanded: isExpanded,
                root: true,
                indentationLevel: category.level
            )
            cell.contentConfiguration = config
            cell.accessories = []

            // Wire up checkbox tap handler for selection mode
            if let listContentView = cell.contentView as? ListContentView {
                listContentView.onCheckboxTap = isSelectionMode
                    ? { [weak self] in self?.handleCategorySelectionToggle(category) }
                    : nil
            }

            cell.applyThemeConfigurationUpdateHandler()
        }
    }

    override func makeBookCellRegistration() -> UICollectionView.CellRegistration<UICollectionViewListCell, BooksData> {
        UICollectionView.CellRegistration { [weak self] cell, _, book in
            guard let self else { return }

            let isDownloaded = viewModel?.isBookDownloaded(book) == true
            let isSelectionMode = viewModel?.isSelectionMode == true

            let isAuthorMode = viewModel?.viewMode == .author
            let indentationLevel: Int = if isAuthorMode {
                1
            } else {
                (LibraryCatalogStore.shared.categoryLevel(for: book) ?? 0) == 0 ? 1 : 2
            }

            let config = ListContentConfiguration(
                text: book.book,
                font: font,
                isDownloaded: isDownloaded && isSelectionMode,
                leadingAccessory: bookLeadingAccessory(for: book, isDownloaded: isDownloaded, isSelectionMode: isSelectionMode),
                isExpanded: false,
                root: false,
                indentationLevel: indentationLevel
            )
            cell.contentConfiguration = config
            cell.accessories = []

            // Wire up checkbox tap handler for selection mode
            if let listContentView = cell.contentView as? ListContentView {
                listContentView.onCheckboxTap = isSelectionMode
                    ? { [weak self] in self?.handleBookSelectionToggle(book) }
                    : nil
            }

            cell.applyThemeConfigurationUpdateHandler()
        }
    }

    private func categoryLeadingAccessory(for category: CategoryData, isSelectionMode: Bool) -> LeadingAccessoryType {
        guard isSelectionMode else {
            return .icon(viewModel?.viewMode == .author ? "person.fill" : "folder.fill")
        }
        return switch viewModel?.categorySelectionState(for: category) ?? .none {
        case .none: .checkbox(.unchecked)
        case .partial: .checkbox(.partial)
        case .all: .checkbox(.checked)
        }
    }

    private func bookLeadingAccessory(for book: BooksData, isDownloaded: Bool, isSelectionMode: Bool) -> LeadingAccessoryType {
        guard isSelectionMode else {
            return .icon(isDownloaded ? "book.fill" : "icloud.and.arrow.down")
        }
        return .checkbox(viewModel?.isBookSelected(book) == true ? .checked : .unchecked)
    }

    private func handleCategorySelectionToggle(_ category: CategoryData) {
        viewModel?.toggleCategorySelection(category)
        onSelectionChanged?()
        reconfigureCategories(includingBooks: getAllBooks(in: category))
    }

    private func handleBookSelectionToggle(_ book: BooksData) {
        viewModel?.toggleBookSelection(book)
        onSelectionChanged?()
        reconfigureCategories(includingBook: book)
    }

    func collectionView(_: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        guard let viewModel,
              let listCell = cell as? UICollectionViewListCell,
              var config = listCell.contentConfiguration as? ListContentConfiguration,
              let item = dataSource.itemIdentifier(for: indexPath)
        else { return }

        let isSelectionMode = viewModel.isSelectionMode
        let expectedAccessory: LeadingAccessoryType
        let expectedIsDownloaded: Bool
        let expectedTapHandler: (() -> Void)?

        switch item {
        case let .category(_, category):
            expectedIsDownloaded = false
            expectedAccessory = categoryLeadingAccessory(for: category, isSelectionMode: isSelectionMode)
            expectedTapHandler = isSelectionMode
                ? { [weak self] in self?.handleCategorySelectionToggle(category) }
                : nil
        case let .book(_, book):
            let isDownloaded = viewModel.isBookDownloaded(book)
            expectedIsDownloaded = isDownloaded && isSelectionMode
            expectedAccessory = bookLeadingAccessory(for: book, isDownloaded: isDownloaded, isSelectionMode: isSelectionMode)
            expectedTapHandler = isSelectionMode
                ? { [weak self] in self?.handleBookSelectionToggle(book) }
                : nil
        case .loadMore:
            return
        }

        if config.leadingAccessory != expectedAccessory || config.isDownloaded != expectedIsDownloaded {
            config.leadingAccessory = expectedAccessory
            config.isDownloaded = expectedIsDownloaded
            listCell.contentConfiguration = config
        }
        if let listContentView = listCell.contentView as? ListContentView {
            listContentView.onCheckboxTap = expectedTapHandler
        }
    }

    override func didSelectBook(_ book: BooksData) {
        if viewModel?.isSelectionMode == true {
            handleBookSelectionToggle(book)
        } else {
            onBookSelected?(book)
        }
    }

    override func didSelectLoadMore() {
        viewModel?.loadMoreAuthors()
    }

    // MARK: - Context Menu Actions

    override func contextMenuActions(for book: BooksData) -> [UIAction] {
        guard let viewModel, !viewModel.isSelectionMode else { return [] }

        let infoAction = makeBookInfoAction(for: book)
        // Every Otzaria book is in place: nothing to download, delete or select.
        guard !OtzariaLibraryPolicy.isEnabled else { return [infoAction] }

        let selectAction = UIAction(
            title: String(localized: "Select") + "...",
            image: UIImage(systemName: "checkmark.circle")
        ) { [weak self] _ in
            viewModel.enterSelectionMode(selecting: book)
            self?.onSelectionChanged?()
        }

        let isDownloaded = viewModel.isBookDownloaded(book)
        let isCustomBook = CoreBookOriginClassifier.shared.shouldRemoveBook(id: book.id)
        let mainAction: UIAction? = if viewModel.managesOfflineWorks || AppConfig.isUsingBundleMode {
            if isDownloaded || isCustomBook {
                UIAction(
                    title: String(localized: .Library.deleteDownload),
                    image: UIImage(systemName: "trash"),
                    attributes: .destructive
                ) { [weak self] _ in
                    self?.onDeleteBook?(book)
                }
            } else {
                UIAction(title: String(localized: "Download"), image: UIImage(systemName: "icloud.and.arrow.down")) { [weak self] _ in
                    self?.onDownloadBook?(book)
                }
            }
        } else if isCustomBook {
            UIAction(
                title: String(localized: .Library.deleteDownload),
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { [weak self] _ in
                self?.onDeleteBook?(book)
            }
        } else {
            nil
        }

        return [infoAction, mainAction, selectAction].compactMap(\.self)
    }
}
