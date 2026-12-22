//
//  iOSTagFilterHeaderView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 22/08/26.
//

import UIKit

/// A chip in front of the tags. It opens a menu, or is removed by a tap.
struct NotesFilterChip {
    let id: String
    let title: String
    let isActive: Bool
    var image: UIImage?
    var menu: UIMenu?
    var onTap: (() -> Void)?
}

struct TagFilterHeaderConfiguration {
    var filterChips: [NotesFilterChip] = []
    let allTags: [String]
    let selectedTags: Set<String>
    let isAndMode: Bool
    let onFilterTap: () -> Void
    let onModeTap: () -> Void
    let onTagToggle: (String) -> Void
}

final class iOSTagFilterHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "iOSTagFilterHeaderView"

    private let containerStack = UIStackView()
    private let filterButton = UIButton(type: .system)
    private let modeButton = UIButton(type: .system)
    private let chipsScrollView = UIScrollView()
    private let chipsStackView = UIStackView()
    private let filterStackView = UIStackView()
    private let contentStackView = UIStackView()
    private var filterButtons: [String: UIButton] = [:]

    private var onFilterTap: (() -> Void)?
    private var onModeTap: (() -> Void)?
    private var onTagToggle: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }

    private func setupViews() {
        let isRTL = effectiveUserInterfaceLayoutDirection == .rightToLeft

        containerStack.axis = .horizontal
        containerStack.spacing = 8
        containerStack.alignment = .center
        containerStack.distribution = .fill
        containerStack.translatesAutoresizingMaskIntoConstraints = false

        // Filter Button
        var filterConfig = UIButton.Configuration.plain()
        filterConfig.image = UIImage(systemName: "tag")
        filterConfig.contentInsets = .init(top: 6, leading: 6, bottom: 6, trailing: 6)
        filterButton.configuration = filterConfig
        filterButton.addTarget(self, action: #selector(filterButtonAction), for: .touchUpInside)
        filterButton.setContentHuggingPriority(.required, for: .horizontal)
        filterButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        // Mode Button (AND / OR)
        modeButton.addTarget(self, action: #selector(modeButtonAction), for: .touchUpInside)
        modeButton.setContentHuggingPriority(.required, for: .horizontal)
        modeButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        // Chips Scroll View
        chipsScrollView.showsHorizontalScrollIndicator = false
        chipsScrollView.showsVerticalScrollIndicator = false
        chipsScrollView.alwaysBounceHorizontal = false
        chipsScrollView.translatesAutoresizingMaskIntoConstraints = false
        // A mirrored scroll view starts at the first chip in a right-to-left app.
        if isRTL { chipsScrollView.transform = CGAffineTransform(scaleX: -1, y: 1) }

        chipsStackView.axis = .horizontal
        chipsStackView.spacing = 6
        chipsStackView.alignment = .center
        chipsStackView.translatesAutoresizingMaskIntoConstraints = false

        filterStackView.axis = .horizontal
        filterStackView.spacing = 6
        contentStackView.axis = .horizontal
        contentStackView.spacing = 6
        contentStackView.translatesAutoresizingMaskIntoConstraints = false
        contentStackView.addArrangedSubview(filterStackView)
        contentStackView.addArrangedSubview(chipsStackView)
        if isRTL { contentStackView.transform = CGAffineTransform(scaleX: -1, y: 1) }

        chipsScrollView.addSubview(contentStackView)
        NSLayoutConstraint.activate([
            contentStackView.topAnchor.constraint(equalTo: chipsScrollView.contentLayoutGuide.topAnchor),
            contentStackView.bottomAnchor.constraint(equalTo: chipsScrollView.contentLayoutGuide.bottomAnchor),
            contentStackView.leadingAnchor.constraint(equalTo: chipsScrollView.contentLayoutGuide.leadingAnchor),
            contentStackView.trailingAnchor.constraint(equalTo: chipsScrollView.contentLayoutGuide.trailingAnchor),
            contentStackView.heightAnchor.constraint(equalTo: chipsScrollView.frameLayoutGuide.heightAnchor),
        ])

        containerStack.addArrangedSubview(chipsScrollView)
        containerStack.addArrangedSubview(modeButton)
        containerStack.addArrangedSubview(filterButton)

        addSubview(containerStack)
        NSLayoutConstraint.activate([
            containerStack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            containerStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            // The safe area keeps the row clear of a sidebar that floats over the list.
            containerStack.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: ListLayoutMetrics.defaultPadding),
            containerStack.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -ListLayoutMetrics.defaultPadding),
            containerStack.heightAnchor.constraint(greaterThanOrEqualToConstant: 36),
        ])
    }

    func configure(with config: TagFilterHeaderConfiguration) {
        self.onFilterTap = config.onFilterTap
        self.onModeTap = config.onModeTap
        self.onTagToggle = config.onTagToggle

        isHidden = config.allTags.isEmpty && config.filterChips.isEmpty
        filterButton.isHidden = config.allTags.isEmpty
        modeButton.isHidden = config.allTags.isEmpty
        configureFilterChips(config.filterChips)

        // Update mode button appearance
        modeButton.configurationUpdateHandler = { button in
            var modeConfig: UIButton.Configuration = config.isAndMode ? .filled() : .plain()
            modeConfig.image = UIImage(systemName: "line.3.horizontal.decrease")
            modeConfig.contentInsets = .init(top: 6, leading: 6, bottom: 6, trailing: 6)
            modeConfig.cornerStyle = .capsule
            button.configuration = modeConfig
        }

        // Incrementally update chips in stack view
        let existingButtons = chipsStackView.arrangedSubviews.compactMap { $0 as? UIButton }
        let existingTitles = Set(existingButtons.compactMap { $0.configuration?.title })
        let newTagsSet = Set(config.allTags)

        // Remove stale chips
        for btn in existingButtons {
            if let title = btn.configuration?.title, !newTagsSet.contains(title) {
                chipsStackView.removeArrangedSubview(btn)
                btn.removeFromSuperview()
            }
        }

        // Add new chips
        for tag in config.allTags where !existingTitles.contains(tag) {
            let isSelected = config.selectedTags.contains(tag)
            let chip = makeChipButton(tag: tag, isSelected: isSelected)
            let insertIdx = chipsStackView
                .arrangedSubviews.compactMap { ($0 as? UIButton)?.configuration?.title }.enumerated()
                .first { tag.localizedCaseInsensitiveCompare($0.element) == .orderedAscending }?
                .offset ?? chipsStackView.arrangedSubviews.count
            chipsStackView.insertArrangedSubview(chip, at: insertIdx)
        }

        // Sync selection state of all chips
        for view in chipsStackView.arrangedSubviews {
            guard let btn = view as? UIButton, let title = btn.configuration?.title else { continue }
            let isSelected = config.selectedTags.contains(title)
            if btn.isSelected != isSelected {
                btn.isSelected = isSelected
            }
            btn.setNeedsUpdateConfiguration()
        }

        modeButton.setNeedsUpdateConfiguration()
    }

    /// Buttons are kept and updated, so that a refresh does not close an open menu.
    private func configureFilterChips(_ chips: [NotesFilterChip]) {
        for (id, button) in filterButtons where !chips.contains(where: { $0.id == id }) {
            button.removeFromSuperview()
            filterButtons[id] = nil
        }
        for (index, chip) in chips.enumerated() {
            let button = filterButtons[chip.id] ?? UIButton(type: .system)
            filterButtons[chip.id] = button
            var config: UIButton.Configuration = chip.isActive ? .filled() : .bordered()
            config.cornerStyle = .capsule
            config.buttonSize = .medium
            config.title = chip.title
            config.image = chip.image
            config.imagePadding = 6
            if chip.menu != nil { config.indicator = .popup }
            button.configuration = config
            button.menu = chip.menu
            button.showsMenuAsPrimaryAction = chip.menu != nil
            button.removeAction(identifiedBy: .init(chip.id), for: .touchUpInside)
            if let onTap = chip.onTap {
                button.addAction(UIAction(identifier: .init(chip.id)) { _ in onTap() }, for: .touchUpInside)
            }
            button.accessibilityIdentifier = "annotations-filter-" + chip.id
            button.accessibilityTraits = chip.isActive ? [.button, .selected] : .button
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.setContentHuggingPriority(.required, for: .horizontal)
            filterStackView.insertArrangedSubview(button, at: index)
        }
        filterStackView.isHidden = chips.isEmpty
    }

    private func makeChipButton(tag: String, isSelected: Bool) -> UIButton {
        let btn = UIButton(type: .system)
        btn.isSelected = isSelected
        btn.configurationUpdateHandler = { [weak self] button in
            guard let self else { return }
            button.configuration = updateChipAppearance(
                tag: tag, isSelected: button.isSelected
            )
        }
        btn.setContentHuggingPriority(.required, for: .horizontal)
        btn.setContentCompressionResistancePriority(.required, for: .horizontal)
        btn.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            onTagToggle?(tag)
        }, for: .touchUpInside)

        return btn
    }

    private func updateChipAppearance(
        tag: String,
        isSelected: Bool
    ) -> UIButton.Configuration {
        var config: UIButton.Configuration = isSelected ? .filled() : .bordered()
        config.cornerStyle = .capsule
        config.title = tag
        config.buttonSize = .medium
        return config
    }

    @objc private func filterButtonAction() {
        onFilterTap?()
    }

    @objc private func modeButtonAction() {
        onModeTap?()
    }
}
