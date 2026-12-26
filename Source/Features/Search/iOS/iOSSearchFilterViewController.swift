import SwiftUI
import UIKit

// MARK: - View Controller

class iOSSearchFilterViewController: iOSHierarchicalCollectionViewController {
    var selectedBookIds: Set<Int> = []

    var onSelectionChanged: ((Set<Int>) -> Void)?

    private var bookCache: [ObjectIdentifier: [BooksData]] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        collectionView.delegate = self
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
            (controller: iOSSearchFilterViewController, _: UITraitCollection) in
            controller.updateNativeSearchTypography()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        updateNativeSearchTypography()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // SwiftUI attaches the sidebar's native search controller after this
        // representable is created. Its placeholder label is also lazy.
        updateNativeSearchTypography()
    }

    private func updateNativeSearchTypography() {
        var controller: UIViewController? = self
        var updated: Set<ObjectIdentifier> = []
        func update(_ search: UISearchController?) {
            guard let field = search?.searchBar.searchTextField,
                  updated.insert(ObjectIdentifier(field)).inserted else { return }
            field.accessibilityIdentifier = "global-search-book-query"
            let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: field.traitCollection)
            field.adjustsFontForContentSizeCategory = true
            if field.font != font { field.font = font }
            // Keep the book filter's native placeholder opted into Dynamic
            // Type as well as its editable text. Only this field is visited;
            // unrelated toolbar/navigation labels keep their own text styles.
            guard let placeholder = field.placeholder else { return }
            var descendants = field.subviews
            while let view = descendants.popLast() {
                descendants.append(contentsOf: view.subviews)
                guard let label = view as? UILabel, label.text == placeholder else { continue }
                label.adjustsFontForContentSizeCategory = true
                if label.font != font { label.font = font }
            }
        }
        while let current = controller {
            update(current.navigationItem.searchController)
            controller = current.parent
        }
        update(navigationController?.visibleViewController?.navigationItem.searchController)
    }

    /// Reset cache saat categories berubah
    override func applyCategories(
        _ categories: [CategoryData],
        nativeSource: MaayanotNativeLibraryListPublication.CategoriesStamp? = nil
    ) {
        bookCache.removeAll()
        super.applyCategories(categories, nativeSource: nativeSource)
    }

    // MARK: - Cell Registrations

    override func makeCategoryCellRegistration() -> UICollectionView.CellRegistration<UICollectionViewListCell, CategoryData> {
        UICollectionView.CellRegistration { [weak self] cell, indexPath, category in
            guard let self else { return }

            let isExpanded = isCategoryExpanded(at: indexPath)

            let books = cachedBooks(for: category)
            let checkboxState = checkboxState(for: books)
            let leadingAccessory: LeadingAccessoryType = .checkbox(checkboxState)

            let config = ListContentConfiguration(
                text: category.name,
                font: font,
                leadingAccessory: leadingAccessory,
                isExpanded: isExpanded,
                root: true,
                indentationLevel: category.level
            )
            cell.contentConfiguration = config
            cell.accessories = []

            // Wire up checkbox tap handler
            if let listContentView = cell.contentView as? ListContentView {
                listContentView.onCheckboxTap = { [weak self] in
                    guard let self else { return }
                    let currentBooks = cachedBooks(for: category)
                    let allSelected = currentBooks.allSatisfy { [weak self] in
                        guard let self else { return false }
                        return selectedBookIds.contains($0.id)
                    }

                    var newSelection = selectedBookIds
                    if allSelected {
                        currentBooks.forEach { newSelection.remove($0.id) }
                    } else {
                        currentBooks.forEach { newSelection.insert($0.id) }
                    }

                    selectedBookIds = newSelection
                    onSelectionChanged?(selectedBookIds)
                    reconfigureCategories(includingBooks: currentBooks)
                }
            }

            cell.applyThemeConfigurationUpdateHandler()
        }
    }

    override func makeBookCellRegistration() -> UICollectionView.CellRegistration<UICollectionViewListCell, BooksData> {
        UICollectionView.CellRegistration { [weak self] cell, _, book in
            guard let self else { return }
            let isSelected = selectedBookIds.contains(book.id)
            cell.accessibilityIdentifier = "search-book-\(book.backendLocator?.persistenceKey ?? String(book.id))"
            let indentationLevel = LibraryCatalogStore.shared.categoryLevel(for: book)
            let config = ListContentConfiguration(
                text: book.book,
                font: font,
                leadingAccessory: .checkbox(isSelected ? .checked : .unchecked),
                isExpanded: false,
                root: false,
                indentationLevel: indentationLevel == 0 ? 1 : 2
            )
            cell.contentConfiguration = config
            cell.accessories = []

            // Wire up checkbox tap handler
            if let listContentView = cell.contentView as? ListContentView {
                listContentView.onCheckboxTap = { [weak self] in
                    self?.toggleBookSelection(book)
                }
            }

            cell.applyThemeConfigurationUpdateHandler()
        }
    }

    private func toggleBookSelection(_ book: BooksData) {
        if selectedBookIds.contains(book.id) {
            selectedBookIds.remove(book.id)
        } else {
            selectedBookIds.insert(book.id)
        }
        onSelectionChanged?(selectedBookIds)
        reconfigureCategories(includingBook: book)
    }

    func cachedBooks(for category: CategoryData) -> [BooksData] {
        let key = ObjectIdentifier(category)
        if let cached = bookCache[key] { return cached }
        let books = getAllBooks(in: category)
        bookCache[key] = books
        return books
    }

    override func didSelectBook(_ book: BooksData) {
        toggleBookSelection(book)
    }

    private func checkboxState(for books: [BooksData]) -> CheckboxState {
        guard !books.isEmpty else { return .unchecked }
        var hasSelected = false
        var hasUnselected = false
        for book in books {
            if selectedBookIds.contains(book.id) {
                hasSelected = true
            } else {
                hasUnselected = true
            }
            if hasSelected, hasUnselected {
                return .partial
            }
        }
        return hasSelected ? .checked : .unchecked
    }

    func collectionView(_: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        guard let listCell = cell as? UICollectionViewListCell,
              var config = listCell.contentConfiguration as? ListContentConfiguration,
              let item = dataSource.itemIdentifier(for: indexPath)
        else { return }

        let expectedAccessory: LeadingAccessoryType
        switch item {
        case let .category(_, category):
            expectedAccessory = .checkbox(checkboxState(for: cachedBooks(for: category)))
        case let .book(_, book):
            expectedAccessory = .checkbox(selectedBookIds.contains(book.id) ? .checked : .unchecked)
        case .loadMore:
            return
        }

        if config.leadingAccessory != expectedAccessory {
            config.leadingAccessory = expectedAccessory
            listCell.contentConfiguration = config
        }
    }
}

// MARK: - SwiftUI Wrapper

struct SearchFilterUIKitView: UIViewControllerRepresentable {
    @Bindable var viewModel: SearchViewModel
    var displayedCategories: [CategoryData]
    var updateTrigger: Int = 0
    var onTap: () -> Void = {}
    var onShowBookInfo: ((BooksData) -> Void)?

    func makeUIViewController(context: Context) -> iOSSearchFilterViewController {
        let vc = iOSSearchFilterViewController()
        vc.selectedBookIds = viewModel.selectedBookIds
        vc.onSelectionChanged = { ids in
            viewModel.setSelectedBooks(ids)
        }
        vc.onShowBookInfo = onShowBookInfo
        vc.additionalSafeAreaInsets.bottom = 50

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap)
        )
        tap.cancelsTouchesInView = false
        vc.view.addGestureRecognizer(tap)

        // Terapkan kategori awal
        context.coordinator.lastTrigger = updateTrigger
        vc.applyCategories(displayedCategories)

        return vc
    }

    func updateUIViewController(_ uiViewController: iOSSearchFilterViewController, context: Context) {
        uiViewController.onShowBookInfo = onShowBookInfo
        context.coordinator.onTap = onTap

        let structureChanged = context.coordinator.hasChanged(trigger: updateTrigger)

        if structureChanged {
            uiViewController.selectedBookIds = viewModel.selectedBookIds
            uiViewController.applyCategories(displayedCategories)
        } else if uiViewController.selectedBookIds != viewModel.selectedBookIds {
            uiViewController.selectedBookIds = viewModel.selectedBookIds
            let snapshot = uiViewController.dataSource.snapshot()
            uiViewController.reconfigureItems(snapshot.itemIdentifiers)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap)
    }

    // MARK: - Coordinator

    class Coordinator {
        var lastTrigger: Int = -1
        var onTap: () -> Void

        init(onTap: @escaping () -> Void) {
            self.onTap = onTap
        }

        @objc func handleTap() {
            onTap()
        }

        func hasChanged(trigger: Int) -> Bool {
            if trigger != lastTrigger {
                lastTrigger = trigger
                return true
            }
            return false
        }
    }
}

// MARK: - Search Filter Modal View

struct SearchFilterModalView: UIViewControllerRepresentable {
    @Bindable var session: UnifiedSearchSessionController
    @Bindable var viewModel: SearchViewModel
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UINavigationController {
        let filterVC = iOSSearchFilterViewController()
        filterVC.title = MaayanotName.filterByBooks.hebrew
        filterVC.selectedBookIds = session.selectedBookIds
        filterVC.onSelectionChanged = { [weak filterVC] ids in
            guard let filterVC else { return }
            session.selectedBookIds = ids
            viewModel.setSelectedBooks(ids)
            context.coordinator.updateToolbar(in: filterVC)
        }
        filterVC.onShowBookInfo = { [weak filterVC] book in
            // The root's info sheet cannot appear above this one, and an active
            // search field is itself a presented controller: present from the top.
            var presenter: UIViewController? = filterVC
            while let next = presenter?.presentedViewController { presenter = next }
            presenter?.present(UIHostingController(rootView: iOSBookInfoView(book: book)), animated: true)
        }
        filterVC.applyCategories(viewModel.displayedCategories)

        let searchController = UISearchController(searchResultsController: nil)
        searchController.searchBar.text = viewModel.filterText
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "חיפוש ספר"
        searchController.searchResultsUpdater = context.coordinator
        filterVC.navigationItem.searchController = searchController
        filterVC.navigationItem.hidesSearchBarWhenScrolling = false
        filterVC.definesPresentationContext = true

        let navController = UINavigationController(rootViewController: filterVC)
        context.coordinator.filterVC = filterVC
        context.coordinator.navController = navController
        context.coordinator.session = session
        context.coordinator.viewModel = viewModel
        context.coordinator.dismiss = { [weak navController] in
            navController?.dismiss(animated: true)
        }
        context.coordinator.updateToolbar(in: filterVC)

        return navController
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
        context.coordinator.session = session
        context.coordinator.viewModel = viewModel
        guard let filterVC = context.coordinator.filterVC else { return }

        let structureChanged = context.coordinator.hasChanged(trigger: viewModel.updateTrigger)
        if structureChanged {
            filterVC.selectedBookIds = session.selectedBookIds
            filterVC.applyCategories(viewModel.displayedCategories)
            context.coordinator.updateToolbar(in: filterVC)
        } else if filterVC.selectedBookIds != session.selectedBookIds {
            filterVC.selectedBookIds = session.selectedBookIds
            context.coordinator.updateToolbar(in: filterVC)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator: NSObject, UISearchResultsUpdating {
        weak var filterVC: iOSSearchFilterViewController?
        weak var navController: UINavigationController?
        var session: UnifiedSearchSessionController?
        var viewModel: SearchViewModel?
        var dismiss: (() -> Void)?
        var lastTrigger: Int = -1

        func hasChanged(trigger: Int) -> Bool {
            if trigger != lastTrigger {
                lastTrigger = trigger
                return true
            }
            return false
        }

        func updateSearchResults(for searchController: UISearchController) {
            let text = searchController.searchBar.text ?? ""
            if viewModel?.filterText != text {
                viewModel?.filterText = text
            }
        }

        func updateToolbar(in vc: iOSSearchFilterViewController) {
            let doneButton = UIBarButtonItem(
                title: "אישור",
                style: .done,
                target: self,
                action: #selector(handleDone)
            )
            doneButton.accessibilityIdentifier = "global-search-book-done"
            vc.navigationItem.rightBarButtonItem = doneButton

            if !(session?.selectedBookIds.isEmpty ?? true) {
                let clearButton = UIBarButtonItem(
                    title: "נקה הכל",
                    style: .plain,
                    target: self,
                    action: #selector(handleClear)
                )
                clearButton.accessibilityIdentifier = "global-search-book-clear"
                clearButton.tintColor = .systemRed
                vc.navigationItem.leftBarButtonItem = clearButton
            } else {
                vc.navigationItem.leftBarButtonItem = nil
            }
        }

        @objc func handleDone() {
            session?.showsBookFilterSheet = false
            dismiss?()
        }

        @objc func handleClear() {
            session?.clearFilter()
            viewModel?.setSelectedBooks([])
            if let filterVC {
                filterVC.selectedBookIds = []
                updateToolbar(in: filterVC)
                let snapshot = filterVC.dataSource.snapshot()
                filterVC.reconfigureItems(snapshot.itemIdentifiers)
            }
        }
    }
}
