//
//  AnnotationContentView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 10/06/26.
//

import UIKit

// MARK: - Annotation Content View

class AnnotationContentView: UIView, UIContentView {
    var configuration: UIContentConfiguration {
        didSet { apply(configuration) }
    }

    private let placeLabel = UILabel()
    private let contextLabel = UILabel()
    private let noteLabel = UILabel()
    private let tagsLabel = UILabel()
    private let mainStack = UIStackView()

    /// Small text that carries meaning needs more contrast than `.secondaryLabel` gives on paper.
    private static let quietText = UIColor.label.withAlphaComponent(0.7)

    init(_ configuration: UIContentConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)
        setupViews()
        apply(configuration)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setupViews() {
        contextLabel.lineBreakMode = .byTruncatingTail
        tagsLabel.textColor = Self.quietText

        mainStack.axis = .vertical
        mainStack.spacing = 6
        mainStack.alignment = .fill
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        [placeLabel, contextLabel, noteLabel, tagsLabel].forEach(mainStack.addArrangedSubview)
        mainStack.setCustomSpacing(4, after: placeLabel)

        addSubview(mainStack)
        let topC = mainStack.topAnchor.constraint(equalTo: topAnchor, constant: 12)
        let bottomC = mainStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        let heightC = heightAnchor.constraint(greaterThanOrEqualToConstant: 50)
        [topC, bottomC, heightC].forEach { $0.priority = .init(999) }

        NSLayoutConstraint.activate([
            topC, bottomC, heightC,
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: ListLayoutMetrics.defaultPadding),
            mainStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -ListLayoutMetrics.defaultPadding),
        ])

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitUserInterfaceStyle.self]) {
            (view: AnnotationContentView, _: UITraitCollection) in
            view.apply(view.configuration)
        }
    }

    private func apply(_ contentConfig: UIContentConfiguration) {
        guard let config = contentConfig as? AnnotationContentConfiguration,
              let ann = config.annotation
        else { return }

        // Large accessibility sizes show whole texts; cutting them would leave a few words.
        let isLarge = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        placeLabel.numberOfLines = isLarge ? 0 : 1
        contextLabel.numberOfLines = isLarge ? 0 : 2
        noteLabel.numberOfLines = isLarge ? 0 : 4
        tagsLabel.numberOfLines = isLarge ? 0 : 2

        let place = Self.place(for: ann, config: config)
        let subheadline = UIFont.preferredFont(forTextStyle: .subheadline)
        placeLabel.font = .systemFont(ofSize: subheadline.pointSize, weight: .semibold)
        placeLabel.textColor = place.isMissingBook ? .systemRed : Self.quietText
        // Without marked words the colour would not show at all; a dot carries it.
        if Self.isBlank(ann.context.readerPlainText), let text = place.text {
            placeLabel.attributedText = Self.colorDot(for: ann, font: placeLabel.font, then: text)
        } else {
            placeLabel.text = place.text
        }
        placeLabel.isHidden = place.text == nil

        let bookFont = UIFont(name: ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18) ?? .systemFont(ofSize: 18)
        contextLabel.attributedText = buildAttributedContext(
            for: ann, font: UIFontMetrics(forTextStyle: .body).scaledFont(for: bookFont)
        )
        // A note added to a whole passage has no marked words.
        contextLabel.isHidden = Self.isBlank(ann.context.readerPlainText)

        if let note = ann.note, !note.isEmpty {
            noteLabel.attributedText = NSAttributedString.autoDirectionString(
                note.truncatedForCellDisplay(maxCharacters: 350, maxNewlines: 5),
                font: .preferredFont(forTextStyle: .body),
                color: .label,
                lineBreakMode: .byTruncatingTail
            )
            noteLabel.isHidden = false
        } else {
            noteLabel.attributedText = nil
            noteLabel.isHidden = true
        }

        tagsLabel.attributedText = tagsText(ann.tags)
        tagsLabel.isHidden = ann.tags.isEmpty
    }

    private func tagsText(_ tags: [String]) -> NSAttributedString {
        let font = UIFont.preferredFont(forTextStyle: .footnote)
        let icon = NSTextAttachment()
        icon.image = UIImage(systemName: "tag.fill", withConfiguration: UIImage.SymbolConfiguration(font: font, scale: .small))?
            .withTintColor(tintColor, renderingMode: .alwaysOriginal)
        let text = NSMutableAttributedString(attachment: icon)
        text.append(NSAttributedString(string: "  " + tags.joined(separator: " · ")))
        text.addAttribute(.font, value: font, range: NSRange(location: 0, length: text.length))
        return text
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        apply(configuration)
    }

    /// Inside a book the place is enough; by tag or date the book leads it.
    static func place(for ann: Annotation, config: AnnotationContentConfiguration) -> (text: String?, isMissingBook: Bool) {
        let passage = ann.pageText ?? ann.backendLocator.flatMap { locator -> String? in
            // A line of Otzaria's needs the database, which a list cell must not read.
            guard locator.backend != .otzaria, let place = BookAnnotationsViewModel.passage(at: locator) else { return nil }
            // A note added with no verse selected belongs to the whole chapter; say so.
            if case let .canonicalRef(reference) = locator.position, !reference.contains(":") {
                return String(localized: .Annotation.wholeChapter(place))
            }
            return place
        }
        guard config.groupingMode != .book else { return (passage, false) }
        let title = config.bookTitle.flatMap { $0.isEmpty ? nil : $0 } ?? ann.resolvedBookTitle
        guard !title.isEmpty else { return (String(localized: "Unknown Book (\(ann.bkId))"), true) }
        return ([title, passage].compactMap(\.self).joined(separator: " "), false)
    }

    /// One sentence for VoiceOver: place, marked words, colour, note, tags.
    static func accessibilityLabel(for config: AnnotationContentConfiguration) -> String? {
        guard let ann = config.annotation else { return nil }
        let mark = ann.type == .underline
            ? String(localized: "Underline") : AnnotationColorName.name(for: UIColor(hex: ann.colorHex) ?? .label)
        var parts = [place(for: ann, config: config).text, ann.context.readerPlainText, mark]
        if let note = ann.note, !note.isEmpty { parts.append(note) }
        parts.append(contentsOf: ann.tags)
        return parts.compactMap(\.self).filter { !isBlank($0) }.joined(separator: ", ")
    }

    private static func colorDot(for ann: Annotation, font: UIFont, then text: String) -> NSAttributedString {
        let color = ann.colorHex == "#000000" ? UIColor.label : UIColor(hex: ann.colorHex) ?? .label
        let dot = NSTextAttachment()
        dot.image = UIImage(systemName: ann.type == .underline ? "underline" : "circle.fill",
                            withConfiguration: UIImage.SymbolConfiguration(font: font, scale: .small))?
            .withTintColor(color, renderingMode: .alwaysOriginal)
        let result = NSMutableAttributedString(attachment: dot)
        result.append(NSAttributedString(string: "  " + text))
        return result
    }

    /// Direction marks alone are not text.
    static func isBlank(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy {
            CharacterSet.whitespacesAndNewlines.contains($0) || $0.properties.generalCategory == .format
        }
    }

    private func buildAttributedContext(for ann: Annotation, font: UIFont) -> NSAttributedString {
        let displayContext = ann.context.readerPlainText.truncatedForCellDisplay(maxCharacters: 200, maxNewlines: 3)
        let color = PlatformColor.effectiveAnnotationColor(
            hex: ann.colorHex,
            isUnderline: ann.type == .underline,
            defaultHighlight: .systemYellow
        )
        return NSAttributedString.autoDirectionContextString(
            displayContext,
            font: font,
            mode: ann.type,
            effectiveColor: color,
            lineBreakMode: .byTruncatingTail
        )
    }
}

struct AnnotationContentConfiguration: UIContentConfiguration {
    var annotation: Annotation?
    var bookTitle: String?
    var groupingMode: AnnotationGroupingMode = .book

    func makeContentView() -> UIView & UIContentView {
        AnnotationContentView(self)
    }

    func updated(for state: UIConfigurationState) -> AnnotationContentConfiguration {
        self
    }
}

// MARK: - Item Types

enum AnnotationItem: Hashable, @unchecked Sendable {
    case group(SwiftUIAnnotationNode)
    case annotation(SwiftUIAnnotationNode)

    func hash(into hasher: inout Hasher) {
        switch self {
        case let .group(node):
            hasher.combine("group")
            hasher.combine(node.id)
            hasher.combine(node.title)
        case let .annotation(node):
            hasher.combine("ann")
            hasher.combine(node.id)
            hasher.combine(node.title)
            hasher.combine(node.bookTitle)
            if let ann = node.annotation {
                hasher.combine(ann.bkId)
                hasher.combine(ann.colorHex)
                hasher.combine(ann.note)
                hasher.combine(ann.tags)
                hasher.combine(ann.type)
            }
        }
    }

    static func == (lhs: AnnotationItem, rhs: AnnotationItem) -> Bool {
        switch (lhs, rhs) {
        case let (.group(a), .group(b)):
            a.id == b.id && a.title == b.title
        case let (.annotation(a), .annotation(b)):
            a.id == b.id &&
                a.title == b.title &&
                a.bookTitle == b.bookTitle &&
                a.annotation?.bkId == b.annotation?.bkId &&
                a.annotation?.type == b.annotation?.type &&
                a.annotation?.colorHex == b.annotation?.colorHex &&
                a.annotation?.note == b.annotation?.note &&
                a.annotation?.tags == b.annotation?.tags
        default: false
        }
    }
}

extension AnnotationItem {
    /// Mengambil data `SwiftUIAnnotationNode` secara langsung tanpa perlu switch-case manual lagi.
    var node: SwiftUIAnnotationNode {
        switch self {
        case let .group(node), let .annotation(node):
            node
        }
    }

    /// Opsional: Untuk ngecek instan apakah item ini bertindak sebagai Section/Grup
    var isGroup: Bool {
        if case .group = self {
            return true
        }
        return false
    }
}
