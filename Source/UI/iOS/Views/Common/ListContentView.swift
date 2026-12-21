//
//  ListContentView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 10/06/26.
//

import UIKit

/// Tri-state checkbox untuk selection mode.
enum CheckboxState: Equatable {
    case unchecked
    case checked
    case partial
}

/// Leading accessory type untuk list items.
enum LeadingAccessoryType: Equatable {
    case none
    case icon(String) // SF Symbol name
    case checkbox(CheckboxState)

    var isCheckboxMode: Bool {
        if case .checkbox = self { return true }
        return false
    }
}

/// Callback untuk checkbox tap.
typealias CheckboxTapHandler = () -> Void

class ListContentView: UIView, UIContentView {
    private var appliedConfiguration: ListContentConfiguration?

    var configuration: UIContentConfiguration {
        get { appliedConfiguration ?? ListContentConfiguration(root: false) }
        set {
            guard let safeConfig = newValue as? ListContentConfiguration else { return }
            let oldConfig = appliedConfiguration // Simpan state sebelumnya
            appliedConfiguration = safeConfig
            apply(safeConfig, oldConfig: oldConfig) // Lempar ke apply
        }
    }

    private let label = UILabel()
    private let leadingIcon = UIImageView()
    private let checkboxButton = UIButton(type: .system)
    let chevronIcon = UIImageView()
    private var trailingConstraint: NSLayoutConstraint?
    private let mainStack = UIStackView()
    private let detailLabel = UILabel()
    private var leadingStack = UIStackView()

    /// Callback ketika checkbox diklik.
    var onCheckboxTap: CheckboxTapHandler?

    init(_ configuration: ListContentConfiguration) {
        appliedConfiguration = configuration
        super.init(frame: .zero)
        semanticContentAttribute = .unspecified
        setupViews()
        apply(configuration)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setupViews() {
        leadingStack = UIStackView(arrangedSubviews: [checkboxButton, leadingIcon])
        leadingStack.axis = .horizontal
        leadingStack.alignment = .center
        leadingStack.spacing = ListLayoutMetrics.imageGap
        leadingStack.translatesAutoresizingMaskIntoConstraints = false
        leadingStack.semanticContentAttribute = .unspecified

        [label, leadingStack, chevronIcon].forEach(mainStack.addArrangedSubview)
        mainStack.axis = .horizontal
        mainStack.alignment = .center
        mainStack.spacing = ListLayoutMetrics.imageGap
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.semanticContentAttribute = .unspecified

        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.textAlignment = .natural
        label.adjustsFontForContentSizeCategory = true

        leadingIcon.setContentHuggingPriority(.required, for: .horizontal)
        leadingIcon.contentMode = .scaleAspectFit
        checkboxButton.setContentHuggingPriority(.required, for: .horizontal)
        checkboxButton.contentMode = .scaleAspectFit
        chevronIcon.setContentHuggingPriority(.required, for: .horizontal)

        addSubview(mainStack)
        setupStackConstraints(mainStack: mainStack)

        checkboxButton.addTarget(self, action: #selector(checkboxTapped), for: .touchUpInside)
    }

    private func setupStackConstraints(mainStack: UIStackView) {
        let trailing = mainStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -ListLayoutMetrics.defaultPadding)
        trailingConstraint = trailing

        let topConstraint = mainStack.topAnchor.constraint(equalTo: topAnchor)
        let bottomConstraint = mainStack.bottomAnchor.constraint(equalTo: bottomAnchor)
        let leadingConstraint = mainStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: ListLayoutMetrics.defaultPadding)
        let heightConstraint = heightAnchor.constraint(greaterThanOrEqualToConstant: 50)

        [topConstraint, bottomConstraint, leadingConstraint, trailing, heightConstraint].forEach { $0.priority = .init(999) }

        NSLayoutConstraint.activate([
            topConstraint, bottomConstraint, leadingConstraint, trailing, heightConstraint,
            leadingIcon.widthAnchor.constraint(equalToConstant: ListLayoutMetrics.imageWidth),
            leadingIcon.heightAnchor.constraint(equalToConstant: ListLayoutMetrics.imageWidth),
            checkboxButton.widthAnchor.constraint(equalToConstant: ListLayoutMetrics.imageWidth),
            checkboxButton.heightAnchor.constraint(equalToConstant: ListLayoutMetrics.imageWidth),
            chevronIcon.widthAnchor.constraint(equalToConstant: ListLayoutMetrics.chevronWidth),
            chevronIcon.heightAnchor.constraint(equalToConstant: ListLayoutMetrics.chevronWidth),
        ])
    }

    @objc private func checkboxTapped() {
        onCheckboxTap?()
    }

    private func apply(_ config: ListContentConfiguration, oldConfig: ListContentConfiguration? = nil) {
        let isModeSwitching = window != nil &&
            oldConfig != nil &&
            oldConfig?.leadingAccessory.isCheckboxMode != config.leadingAccessory.isCheckboxMode

        let updateUI = { [weak self] in
            guard let self else { return }
            trailingConstraint?.constant = ListLayoutMetrics.contentTrailingOffset(
                isRoot: config.root,
                indentationLevel: config.indentationLevel
            )

            let order = config.startsWithAccessory
                ? [chevronIcon, leadingStack, label, detailLabel] : [label, leadingStack, chevronIcon]
            if mainStack.arrangedSubviews != order {
                order.forEach(mainStack.addArrangedSubview)
            }

            detailLabel.text = config.detail
            detailLabel.isHidden = config.detail == nil
            detailLabel.font = .preferredFont(forTextStyle: .subheadline)
            detailLabel.textColor = UIColor.label.withAlphaComponent(0.7)
            detailLabel.setContentHuggingPriority(.required, for: .horizontal)
            detailLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

            chevronIcon.isHidden = !config.root
            label.text = config.text
            if config.text.containsArabicCharacters {
                label.font = config.font
            } else {
                label.font = UIFont.systemFont(ofSize: config.font.pointSize, weight: .regular)
            }
            if let baseFont = label.font {
                label.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: baseFont, compatibleWith: traitCollection)
            }
            label.textColor = config.isDownloaded ? .secondaryLabel : .label
            label.numberOfLines = 0
            label.semanticContentAttribute = config.text.isParagraphRTL
                ? .forceRightToLeft
                : .forceLeftToRight

            applyAccessoryConfiguration(config)

            chevronIcon.image = UIImage(systemName: config.isExpanded ? "chevron.down" : "chevron.forward")?
                .withConfiguration(UIImage.SymbolConfiguration(pointSize: 13, weight: .bold))
            chevronIcon.tintColor = .tintColor
            chevronIcon.contentMode = .scaleAspectFit

            chevronIcon.transform = .identity

            layoutIfNeeded()
        }

        if isModeSwitching {
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) { updateUI() }
        } else if let old = oldConfig, old.leadingAccessory != config.leadingAccessory, window != nil {
            UIView.transition(with: checkboxButton, duration: 0.15, options: [.transitionCrossDissolve, .allowUserInteraction]) { updateUI() }
        } else {
            updateUI()
        }
    }

    private func applyAccessoryConfiguration(_ config: ListContentConfiguration) {
        switch config.leadingAccessory {
        case .none:
            leadingIcon.isHidden = true
            leadingIcon.alpha = 0
            checkboxButton.isHidden = true
            checkboxButton.alpha = 0

        case let .icon(symbolName):
            leadingIcon.isHidden = false
            leadingIcon.alpha = 1
            checkboxButton.isHidden = true
            checkboxButton.alpha = 0
            leadingIcon.image = UIImage(systemName: symbolName)
            leadingIcon.tintColor = .tintColor

        case let .checkbox(state):
            leadingIcon.isHidden = true
            leadingIcon.alpha = 0
            checkboxButton.isHidden = false
            checkboxButton.alpha = 1

            let imageName: String
            let tintColor: UIColor
            switch state {
            case .unchecked:
                imageName = "circle"
                tintColor = .secondaryLabel
            case .checked:
                imageName = config.isDownloaded ? "xmark.circle.fill" : "checkmark.circle.fill"
                tintColor = .tintColor
            case .partial:
                imageName = "minus.circle.fill"
                tintColor = .tintColor
            }
            checkboxButton.setImage(UIImage(systemName: imageName), for: .normal)
            checkboxButton.tintColor = tintColor
        }
    }
}

struct ListContentConfiguration: UIContentConfiguration, Equatable {
    var text: String = ""
    var font: UIFont = .arabicFont(size: 20)
    var isDownloaded: Bool = false
    var leadingAccessory: LeadingAccessoryType = .none
    var isExpanded: Bool = false
    let root: Bool
    var indentationLevel: Int = 0
    /// The original's order from the reading side: arrow, icon, name.
    var startsWithAccessory: Bool = false
    /// A short value at the far end, such as a count.
    var detail: String?

    func makeContentView() -> UIView & UIContentView {
        ListContentView(self)
    }

    func updated(for state: UIConfigurationState) -> ListContentConfiguration {
        self
    }
}
