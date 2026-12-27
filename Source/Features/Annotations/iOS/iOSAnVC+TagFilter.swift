//
//  iOSAnVC+TagFilter.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 22/08/26.
//

import SwiftUI

// MARK: - Tag Filter Header & Sheet

extension iOSAnnotationViewController {
    func configureTagFilterHeader(_ header: iOSTagFilterHeaderView?) {
        guard let header, let viewModel else { return }
        let config = TagFilterHeaderConfiguration(
            filterChips: filterChips(viewModel),
            allTags: viewModel.availableTags,
            selectedTags: viewModel.selectedTags,
            isAndMode: viewModel.tagFilterMode == .and,
            onFilterTap: { [weak self] in
                self?.presentTagFilterSheet()
            },
            onModeTap: { [weak self] in
                self?.viewModel?.toggleTagFilterMode()
            },
            onTagToggle: { [weak self] tag in
                self?.viewModel?.toggleTagSelection(tag)
            }
        )
        header.configure(with: config)
    }

    func updateTagFilterHeader() {
        guard isViewLoaded, let viewModel else { return }
        setFilterHeaderVisible(!viewModel.availableTags.isEmpty || !filterChips(viewModel).isEmpty)
        updateEmptyState()
        guard let header = collectionView.visibleSupplementaryViews(
            ofKind: UICollectionView.elementKindSectionHeader
        ).first as? iOSTagFilterHeaderView else {
            return
        }
        configureTagFilterHeader(header)
    }

    /// Below this a glance is quicker than a filter.
    private static let minimumCountForFilters = 4

    private func filterChips(_ viewModel: AnnotationViewModel) -> [NotesFilterChip] {
        let options = viewModel.filterOptions
        var chips: [NotesFilterChip] = []
        if viewModel.kindFilter != .all {
            chips.append(NotesFilterChip(
                id: "kind",
                title: String(localized: viewModel.kindFilter == .highlights ? .Annotation.filterHighlights : .Annotation.filterNotes),
                isActive: true,
                image: UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(scale: .small)),
                onTap: { [weak viewModel] in viewModel?.kindFilter = .all }
            ))
        }
        guard options.count >= Self.minimumCountForFilters || viewModel.hasActiveFilters else { return chips }
        if options.books.count > 1 || viewModel.selectedBookId != nil {
            chips.append(bookChip(viewModel, books: options.books))
        }
        if options.colors.count > 1 || viewModel.selectedColorHex != nil {
            chips.append(colorChip(viewModel, colors: options.colors))
        }
        return chips
    }

    private func bookChip(_ viewModel: AnnotationViewModel, books: [AnnotationViewModel.FilterOptions.Book]) -> NotesFilterChip {
        let selected = books.first { $0.id == viewModel.selectedBookId }
        let all = UIAction(title: MaayanotName.allBooks.text, image: UIImage(systemName: "books.vertical"), state: selected == nil ? .on : .off) { [weak viewModel] _ in
            viewModel?.selectedBookId = nil
        }
        let choices = books.map { book in
            UIAction(title: book.title, image: UIImage(systemName: "book.closed"), state: book == selected ? .on : .off) { [weak viewModel] _ in
                viewModel?.selectedBookId = book.id
            }
        }
        return NotesFilterChip(
            id: "book",
            title: selected?.title ?? String(localized: .Annotation.searchScopeBook),
            isActive: selected != nil,
            menu: UIMenu(children: [all, UIMenu(options: .displayInline, children: choices)])
        )
    }

    private func colorChip(_ viewModel: AnnotationViewModel, colors: [String]) -> NotesFilterChip {
        let selected = viewModel.selectedColorHex
        let all = UIAction(title: String(localized: .Annotation.filterAllColors), image: UIImage(systemName: "paintpalette"), state: selected == nil ? .on : .off) { [weak viewModel] _ in
            viewModel?.selectedColorHex = nil
        }
        let choices = colors.map { hex in
            UIAction(title: Self.colorName(hex), image: Self.swatch(hex), state: hex == selected ? .on : .off) { [weak viewModel] _ in
                viewModel?.selectedColorHex = hex
            }
        }
        return NotesFilterChip(
            id: "color",
            title: selected.map(Self.colorName) ?? String(localized: .Annotation.filterColor),
            isActive: selected != nil,
            image: selected.flatMap(Self.swatch),
            menu: UIMenu(children: [all, UIMenu(options: .displayInline, children: choices)])
        )
    }

    /// Black is how the original stores "the colour of the text".
    private static func color(_ hex: String) -> UIColor {
        hex == "#000000" ? .label : UIColor(hex: hex) ?? .label
    }

    private static func colorName(_ hex: String) -> String {
        hex == "#000000" ? String(localized: .Annotation.filterTextColor) : AnnotationColorName.name(for: color(hex))
    }

    private static func swatch(_ hex: String) -> UIImage? {
        UIImage(systemName: "circle.fill")?.withTintColor(color(hex), renderingMode: .alwaysOriginal)
    }

    // MARK: - Empty States

    /// Drawn behind the list, so the filter row stays in reach.
    func updateEmptyState() {
        guard isViewLoaded, let viewModel, collectionView != nil else { return }
        guard viewModel.state == .loaded, isListEmpty else {
            collectionView.backgroundView = nil
            return
        }
        var content = UIContentUnavailableConfiguration.empty()
        if viewModel.isFiltered {
            content.image = UIImage(systemName: "magnifyingglass")
            content.text = String(localized: .Annotation.noMatchTitle)
            content.secondaryText = String(localized: .Annotation.noMatchDescription)
            if viewModel.hasActiveFilters {
                content.button = .plain()
                content.button.title = String(localized: .Annotation.clearFilters)
                content.button.image = UIImage(systemName: "line.3.horizontal.decrease.circle")
                content.button.imagePadding = 6
                content.buttonProperties.primaryAction = UIAction { [weak viewModel] _ in viewModel?.clearFilters() }
            }
        } else {
            content.image = UIImage(systemName: "quote.closing")
            content.text = String(localized: .Annotation.emptyTitle)
            content.secondaryText = String(localized: .Annotation.emptyDescription)
        }
        if let current = collectionView.backgroundView as? UIContentUnavailableView {
            current.configuration = content
        } else {
            collectionView.backgroundView = UIContentUnavailableView(configuration: content)
        }
    }


    func presentTagFilterSheet() {
        guard let viewModel else { return }
        let allTags = viewModel.allTags
        guard !allTags.isEmpty else { return }

        let isAndMode = viewModel.tagFilterMode == .and
        let selectedTags = viewModel.selectedTags

        let filterView = TagFilterSelectionView(
            allTags: allTags,
            selectedTags: selectedTags,
            isAndMode: isAndMode,
            availableTagsProvider: { [weak viewModel] tags in
                viewModel?.availableTags(for: tags) ?? []
            },
            onToggle: { [weak self] tag in
                self?.viewModel?.toggleTagSelection(tag)
            },
            onSelectAll: { [weak viewModel] in
                guard let viewModel else { return }
                viewModel.selectedTags = Set(viewModel.availableTags)
            },
            onDeselectAll: { [weak viewModel] in
                viewModel?.selectedTags = []
            }
        )

        let hostingVC = UIHostingController(rootView: filterView)
        if let sheet = hostingVC.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        nativeRoutingOriginalModalWillPresent()
        present(hostingVC, animated: true)
    }
}
