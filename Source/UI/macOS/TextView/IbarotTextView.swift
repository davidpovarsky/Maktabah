//
//  IbarotTextView.swift
//  maktab
//
//  Created by MacBook on 06/12/25.
//

@preconcurrency import Cocoa
@preconcurrency import Combine
import OSLog

class IbarotTextView: NSTextView {
    let state = TextViewState.shared
    let renderer = ArabicTextRenderer()
    var viewModel: ReaderViewModel?

    var onMakeAnnotationDraft: ((NSRange, NSColor, String) -> Annotation?)?
    var onAddAnnotation: ((NSRange, NSColor, AnnotationMode, String) -> Void)?
    var onUpdateAnnotation: ((Annotation) -> Void)?
    var onDeleteAnnotation: ((Int64) -> Void)?

    var annotations: [Annotation] {
        viewModel?.currentAnnotations ?? []
    }

    var diacriticsText: String? {
        viewModel?.diacriticsText ?? ""
    }

    private(set) var currentRenderResult: ArabicRenderResult?
    private(set) var footnoteRanges: [NSRange] = []
    private var annotationClickSetting: NSObjectProtocol?
    private var annotationCancellable: AnyCancellable?
    private let taskQueue = SerialTaskQueue()
    private var loadGeneration = 0
    private var progressOverlayTask: Task<Void, Never>?

    private struct BackendRenderReceipt: Sendable {
        let publication: MacReaderContentPublication
        let task: Task<Void, Never>
    }
    private var queuedBackendRender: BackendRenderReceipt?
    private var renderedBackendPublication: MacReaderContentPublication?
    private var renderedBackendIdentity: UUID?

    private enum AnnotationActionOwner: Sendable {
        case legacy
        case backend(MacReaderContentPublication, UUID)
    }

    private func captureAnnotationActionOwner() -> AnnotationActionOwner? {
        guard viewModel?.currentBook?.backendLocator != nil else { return .legacy }
        guard let publication = renderedBackendPublication, let identity = renderedBackendIdentity,
              let reader = viewModel, publication.isCurrent(in: reader),
              currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true else { return nil }
        return .backend(publication, identity)
    }

    private func annotationActionIsCurrent(_ owner: AnnotationActionOwner) -> Bool {
        switch owner {
        case .legacy:
            return viewModel?.currentBook?.backendLocator == nil
        case let .backend(publication, identity):
            guard let reader = viewModel else { return false }
            return renderedBackendIdentity == identity
                && renderedBackendPublication?.token == publication.token
                && publication.isCurrent(in: reader)
                && currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true
        }
    }

    private struct AnnotationMenuSelection {
        let owner: AnnotationActionOwner
        let displayedRange: NSRange
        let sourceRange: NSRange
    }

    private func annotationMenuSelectionIsCurrent(_ selection: AnnotationMenuSelection) -> Bool {
        guard annotationActionIsCurrent(selection.owner) else { return false }
        if case .backend = selection.owner {
            return selectedRange() == selection.displayedRange
                && sourceRange(forDisplayedRange: selection.displayedRange) == selection.sourceRange
        }
        return true
    }

    private func menuSelection(from sender: NSView) -> AnnotationMenuSelection? {
        var current: NSView? = sender
        while let view = current {
            if let selection = view.enclosingMenuItem?.representedObject as? AnnotationMenuSelection {
                return selection
            }
            current = view.superview
        }
        return nil
    }

    override var string: String {
        didSet {
            currentRenderResult = nil
            renderedBackendPublication = nil
            renderedBackendIdentity = nil
            let attributedString = NSMutableAttributedString(
                string: string,
                attributes: state.defaultAttributes
            )
            textStorage?.setAttributedString(attributedString)
        }
    }

    var bkId: Int? {
        viewModel?.currentBook?.id
    }

    var contentId: Int? {
        viewModel?.currentContentId
    }

    var page: Int? {
        viewModel?.currentPage
    }

    var part: Int? {
        viewModel?.currentPart
    }

    lazy var colorMenuView: AnnotationColorMenuView = {
        let view = AnnotationColorMenuView(target: self)
        let frame = view.frame
        let newFrame = NSRect(x: 16, y: frame.origin.y,
                              width: frame.width,
                              height: frame.height)
        view.frame = newFrame
        view.colorAction = #selector(menuDidSelectColor(_:))
        view.underlineAction = #selector(menuDidSelectUnderline(_:))
        return view
    }()

    private lazy var colorMenuItem: NSMenuItem = {
        let item = NSMenuItem()
        item.view = colorMenuView
        return item
    }()

    func contentKey() -> ContentKey? {
        guard let b = bkId, let c = contentId else { return nil }
        return ContentKey(bkId: b, contentId: c)
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        MainActor.assumeIsolated {
            initialize()
        }
    }

    private func annotationForClick(_ id: Int64) -> Annotation? {
        if viewModel?.usesSegmentAnnotations == true { return annotations.first { $0.id == id } }
        return AnnotationStore.shared.loadAnnotationById(id)
    }

    override func clicked(onLink link: Any, at charIndex: Int) {
        guard state.clickableAnnotation, let owner = captureAnnotationActionOwner() else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self, annotationActionIsCurrent(owner) else { return }
            // single click → tampilkan popover
            if let urlStr = link as? String,
               let id = Int64(urlStr),
               let ann = annotationForClick(id)
            {
                let charRange = NSRange(location: charIndex, length: 1)
                presentAnnotationEditor(ann, displayedRange: charRange)
            }
        }
    }

    override func printView(_ sender: Any?) {
        let attrString = attributedString()
        // Ambil print info default
        let printInfo = NSPrintInfo.shared
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = false
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.scalingFactor = 1.0

        // Buat NSTextView sementara untuk menggambar attributed string
        let tmpTextView = NSTextView(usingTextLayoutManager: true)
        tmpTextView.frame = NSRect(x: 0, y: 0, width: 600, height: 800)
        tmpTextView.textStorage?.setAttributedString(attrString)
        tmpTextView.textLayoutManager?.ensureFullDocumentLayout()

        // Jalankan print operation
        let op = NSPrintOperation(view: tmpTextView, printInfo: printInfo)

        /* Langsung ekspor ke pdf
         op.showsPrintPanel = false
         op.showsProgressPanel = false
         op.printInfo.dictionary()[NSPrintJobDisposition] = NSPrintJobDispositionSave
         op.printInfo.dictionary()[NSPrintJobSavingURL] = URL(fileURLWithPath: "/path/to/output.pdf")
         op.run()
         */

        if let window {
            op.runModal(
                for: window,
                delegate: nil,
                didRun: nil,
                contextInfo: nil
            )
        }

        op.cleanUp()
    }

    deinit {
        Logger.reader.debug("deinit IbarotTextView")
        if let annotationClickSetting {
            NotificationCenter.default.removeObserver(annotationClickSetting)
        }
        annotationClickSetting = nil
    }

    private func initialize() {
        setupTextView()

        annotationCancellable = AnnotationStore.shared.events
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                MainActor.assumeIsolated {
                    self?.handleAnnotationEvent(event)
                }
            }

        annotationClickSetting = NotificationCenter.default.addObserver(
            forName: .didChangeClickableAnnotation,
            object: nil,
            queue: .main,
            using: { [weak self] notification in
                guard let userInfo = notification.userInfo,
                      let enable = userInfo["enable"] as? Bool
                else { return }
                MainActor.assumeIsolated {
                    self?.editAnnotationOnClick(enable)
                }
            }
        )
    }

    private func setupTextView() {
        // Setup untuk teks Arab
        textLayoutManager?.delegate = self
        alignment = .natural // RTL untuk Arab
        isEditable = false
        isAutomaticLinkDetectionEnabled = false
        linkTextAttributes = [:]
        displaysLinkToolTips = false
        textContainerInset = NSSize(width: 8, height: 4)
        wantsLayer = true
        enclosingScrollView?.autohidesScrollers = true
        enclosingScrollView?.hasVerticalScroller = true
        enclosingScrollView?.hasHorizontalScroller = false

        linkTextAttributes = [
            .cursor: NSCursor.pointingHand,
        ]
    }

    func editAnnotationOnClick(_ enable: Bool) {
        guard let ts = textStorage else { return }

        // Collect all annotation ranges first
        var annotationRanges: [(id: Int64, range: NSRange)] = []
        let fullRange = NSRange(location: 0, length: ts.length)

        ts.enumerateAttribute(
            NSAttributedString.Key("annotationID"),
            in: fullRange,
            options: []
        ) { value, range, _ in
            if let id = value as? Int64 {
                annotationRanges.append((id, range))
            }
        }

        if enable {
            guard !annotations.isEmpty || !annotationRanges.isEmpty else {
                window?.invalidateCursorRects(for: self)
                return
            }
            refreshAnnotations()
        } else {
            guard !annotationRanges.isEmpty else {
                window?.invalidateCursorRects(for: self)
                return
            }
            ts.beginEditing()
            for annotation in annotationRanges {
                ts.removeAttribute(.link, range: annotation.range)
            }
            ts.endEditing()
        }

        textLayoutManager?.ensureFullDocumentLayout()
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    func loadText(_ text: String) {
        currentRenderResult = nil
        let attributedString = NSMutableAttributedString(
            string: text,
            attributes: state.defaultAttributes
        )
        textStorage?.setAttributedString(attributedString)
    }

    func preservingScrollPosition(_ action: () -> Void) {
        guard let scrollView = enclosingScrollView else {
            action()
            return
        }
        let percentage = scrollView.scrollPercentage
        let originX = scrollView.documentVisibleRect.origin.x
        action()
        textLayoutManager?.ensureFullDocumentLayout()
        scrollView.restoreScrollPosition(percentage: percentage, originX: originX)
    }

    func updateLineHeight() {
        guard let ts = textStorage else { return }
        preservingScrollPosition {
            renderer.updateLineHeight(in: ts)
        }
    }

    override func changeFont(_ sender: Any?) {
        guard let fontManager = sender as? NSFontManager else { return }
        let newFont = fontManager.convert(state.currentFont)
        let fontName = newFont.fontName
        state.setFont(fontName)
    }

    /// Fungsi yang diperbarui: menerima data dari viewModel
    func displayAuthor(_ attributedString: AttributedString) {
        currentRenderResult = nil
        do {
            let ns = try NSAttributedString(attributedString, including: \.appKit)
            textStorage?.setAttributedString(ns)
        } catch {
            Logger.reader.error("error converting NSAttributedString on displayAuthor: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func removeAnnotationsLinks(
        clickedCharIndex: Int?,
        removedLinks: inout [(range: NSRange, value: Any)]
    ) {
        guard state.clickableAnnotation,
              !annotations.isEmpty,
              let ts = textStorage
        else { return }

        // 1. Single clicked link
        if let charIndex = clickedCharIndex, charIndex < ts.length {
            var effRange = NSRange()
            if let val = ts.attribute(
                .link,
                at: charIndex,
                longestEffectiveRange: &effRange,
                in: NSRange(location: 0, length: ts.length)
            ) {
                removedLinks.append((effRange, val))
            }
        }

        // 2. Selected range links (if active)
        let sel = selectedRange()
        if sel.length > 0 {
            ts.enumerateAttribute(.link, in: sel, options: []) { value, range, _ in
                if let value, !removedLinks.contains(
                    where: { $0.range.location == range.location && $0.range.length == range.length }
                ) {
                    removedLinks.append((range, value))
                }
            }
        }

        if !removedLinks.isEmpty {
            ts.beginEditing()
            for linkInfo in removedLinks {
                ts.removeAttribute(.link, range: linkInfo.range)
            }
            ts.endEditing()
        }
    }

    private func insertRemovedLinks(removedLinks: [(range: NSRange, value: Any)],
                                    owner: AnnotationActionOwner?) {
        guard let owner, annotationActionIsCurrent(owner), state.clickableAnnotation, !annotations.isEmpty,
              let ts = textStorage, !removedLinks.isEmpty
        else { return }

        DispatchQueue.main.async { [weak self, weak ts] in
            guard let self, let ts, annotationActionIsCurrent(owner) else { return }
            ts.beginEditing()
            defer { ts.endEditing() }
            for linkInfo in removedLinks {
                guard annotationActionIsCurrent(owner) else { return }
                guard linkInfo.range.location + linkInfo.range.length <= ts.length else { continue }
                ts.addAttribute(.link, value: linkInfo.value, range: linkInfo.range)
            }
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let owner = captureAnnotationActionOwner()
        var removedLinks: [(range: NSRange, value: Any)] = []

        let pointInView = convert(event.locationInWindow, from: nil)
        let clickedCharIndex = characterIndexForPoint(pointInView)

        removeAnnotationsLinks(clickedCharIndex: clickedCharIndex, removedLinks: &removedLinks)

        defer {
            insertRemovedLinks(removedLinks: removedLinks, owner: owner)
        }

        guard let menu = super.menu(for: event),
              let owner, annotationActionIsCurrent(owner),
              contentKey() != nil, selectedRange().length > 0
        else {
            return menu
        }

        let filtered = filterMenuItems(menu)
        let selection = AnnotationMenuSelection(owner: owner, displayedRange: selectedRange(),
            sourceRange: sourceRange(forDisplayedRange: selectedRange()))
        let groupA = buildHighlightGroup(selection: selection)
        let editItems = buildNoteItem(clickedCharIndex: clickedCharIndex, selection: selection)
        let categorized = categorizeMenuItems(filtered)

        menu.removeAllItems()
        addItemsToMenu(
            menu,
            groupA: groupA,
            editItems: editItems,
            categorized: categorized
        )

        return menu
    }

    // MARK: - Private Helpers

    private func filterMenuItems(_ menu: NSMenu) -> [NSMenuItem] {
        let actionsToHide: Set<Selector> = [
            #selector(NSText.cut(_:)),
            #selector(NSText.paste(_:)),
            #selector(NSText.selectAll(_:)),
            #selector(NSTextView.startSpeaking(_:)),
            #selector(NSTextView.stopSpeaking(_:)),
            #selector(NSText.showGuessPanel(_:)),
            #selector(NSTextView.orderFrontSubstitutionsPanel(_:)),
            #selector(NSTextView.pasteAsPlainText(_:)),
        ]

        let identifierKeywords = [
            "cut", "paste", "selectall",
            "speech", "spelling", "substitution",
            "openlink", "copylink", "search",
        ]

        return menu.items.compactMap { item in
            guard !item.isSeparatorItem else { return nil }

            // 1. Action (paling stabil, RTL-safe)
            if let action = item.action, actionsToHide.contains(action) {
                return nil
            }

            // 2. Identifier (stabil, tidak dilokalisasi)
            if let id = item.identifier?.rawValue.lowercased(),
               identifierKeywords.contains(where: id.contains)
            {
                return nil
            }

            // 3. Struktur submenu sistem (Spelling / Speech)
            if item.hasSubmenu {
                return nil
            }

            return item.copy() as? NSMenuItem
        }
    }

    var isRtl: Bool {
        superview?.userInterfaceLayoutDirection == .rightToLeft
    }

    lazy var quoteImage: NSImage? = isRtl
        ? .init(
            systemSymbolName: "quote.opening",
            accessibilityDescription: nil
        )
        : NSImage(
            systemSymbolName: "quote.closing",
            accessibilityDescription: nil
        )

    private func buildNoteItem(clickedCharIndex: Int?, selection: AnnotationMenuSelection) -> [NSMenuItem] {
        let owner = selection.owner
        guard bkId != nil, contentId != nil else { return [] }
        var extraItems: [NSMenuItem] = []

        let displayedSelection = selectedRange()
        if let found = findAnnotationAtLocationOrSelection(clickedCharIndex: clickedCharIndex, displayedSelection: displayedSelection) {
            if let noteId = found.existing.id {
                extraItems.append(buildEditNoteItem(noteId: noteId, charIndex: found.charIndex, annotation: found.existing, owner: owner))
            }
            extraItems.append(buildDeleteItem(found.existing, owner: owner))
        } else {
            let noteItem = NSMenuItem(title: String(localized: .Annotation.addNote), action: #selector(annotateSelection(_:)), keyEquivalent: "")
            noteItem.image = quoteImage
            noteItem.representedObject = selection
            noteItem.target = self
            extraItems.append(noteItem)
        }

        return extraItems
    }

    private func findAnnotationAtLocationOrSelection(
        clickedCharIndex: Int?,
        displayedSelection: NSRange
    ) -> (existing: Annotation, charIndex: Int)? {
        if let charIndex = clickedCharIndex,
           let ts = textStorage,
           charIndex >= 0, charIndex < ts.length,
           let noteId = ts.attribute(NSAttributedString.Key("annotationID"), at: charIndex, effectiveRange: nil) as? Int64,
           let existing = annotations.first(where: { $0.id == noteId })
        {
            return (existing, charIndex)
        }

        let selection = sourceRange(forDisplayedRange: displayedSelection)
        if selection.length > 0 {
            let overlapping = overlappingAnnotation(in: selection)
            if let existing = overlapping {
                return (existing, displayedSelection.location)
            }
        }
        return nil
    }

    private struct CategorizedMenuItems {
        var standard: [NSMenuItem] = []
        var share: NSMenuItem?
        var remaining: [NSMenuItem] = []
    }

    private func categorizeMenuItems(_ filtered: [NSMenuItem]) -> CategorizedMenuItems {
        var result = CategorizedMenuItems()
        var hasAddedCopyWithReference = false

        for item in filtered {
            let title = item.title

            if item.action == #selector(NSText.copy(_:)) ||
                title.localizedStandardContains("Copy") ||
                title.localizedStandardContains("Salin") ||
                title.localizedStandardContains("نسخ")
            {
                item.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
                result.standard.append(item)
                if !hasAddedCopyWithReference {
                    hasAddedCopyWithReference = true
                    result.standard.append(.separator())
                    result.standard.append(buildCopyWithReferenceItem())
                }
            } else if title.localizedStandardContains("Look") ||
                title.localizedStandardContains("Cari") ||
                title.localizedStandardContains("بحث")
            {
                item.image = NSImage(systemSymbolName: "character.book.closed", accessibilityDescription: nil)
                result.standard.append(item)
            } else if title.localizedStandardContains("Translate") ||
                title.localizedStandardContains("Terjemah") ||
                title.localizedStandardContains("ترجمة")
            {
                item.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: nil)
                result.standard.append(item)
            } else if title.localizedStandardContains("Share") ||
                title.localizedStandardContains("Bagikan") ||
                title.localizedStandardContains("مشاركة")
            {
                item.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: nil)
                result.share = item
            } else {
                result.remaining.append(item)
            }
        }

        return result
    }

    private func buildCopyWithReferenceItem() -> NSMenuItem {
        let item = NSMenuItem(
            title: String(localized: .copyWithReference),
            action: #selector(IbarotTextVC.copyWith(_:)),
            keyEquivalent: ""
        )
        item.image = NSImage(
            systemSymbolName: "doc.on.clipboard",
            accessibilityDescription: nil
        )
        item.target = nil
        return item
    }

    private struct NoteMenuItemContext {
        let noteId: Int64
        let charIndex: Int
        let annotation: Annotation
        let owner: AnnotationActionOwner
    }

    private struct DeleteMenuItemContext {
        let id: Int64?
        let owner: AnnotationActionOwner
    }

    private func buildEditNoteItem(
        noteId: Int64,
        charIndex: Int,
        annotation: Annotation,
        owner: AnnotationActionOwner
    ) -> NSMenuItem {
        let item = NSMenuItem(
            title: String(localized: .Annotation.editNote),
            action: #selector(showNoteFromMenu(_:)),
            keyEquivalent: ""
        )
        item.image = NSImage(
            systemSymbolName: "quote.bubble",
            accessibilityDescription: ""
        )
        item.representedObject = NoteMenuItemContext(noteId: noteId, charIndex: charIndex, annotation: annotation, owner: owner)
        item.target = self
        return item
    }

    private func buildDeleteItem(_ annotation: Annotation, owner: AnnotationActionOwner) -> NSMenuItem {
        let title =
            annotation.note == nil
                ? String(localized: .Annotation.deleteHighlight) : String(localized: .Annotation.deleteHighlightNote)

        let item = NSMenuItem(
            title: title,
            action: #selector(deleteAnnotationMenuItem(_:)),
            keyEquivalent: ""
        )
        item.image = NSImage(
            systemSymbolName: "trash",
            accessibilityDescription: nil
        )
        item.representedObject = DeleteMenuItemContext(id: annotation.id, owner: owner)
        item.target = self

        return item
    }

    private func addItemsToMenu(
        _ menu: NSMenu,
        groupA: [NSMenuItem],
        editItems: [NSMenuItem],
        categorized: CategorizedMenuItems
    ) {
        // Add highlight group
        groupA.forEach { menu.addItem($0) }

        // Add edit note if exists
        if !editItems.isEmpty {
            editItems.forEach { menu.addItem($0) }
        }

        // Add standard items (Copy, Copy with reference, Look Up, Translate)
        if !categorized.standard.isEmpty {
            menu.addItem(.separator())
            categorized.standard.forEach { menu.addItem($0) }
        }

        // Find and add share item
        if let shareItem = categorized.share {
            menu.addItem(.separator())
            menu.addItem(shareItem)
        }

        // Add remaining items
        if !categorized.remaining.isEmpty {
            menu.addItem(.separator())
            categorized.remaining.forEach { menu.addItem($0) }
        }
    }

    private func characterIndexForPoint(_ point: NSPoint) -> Int? {
        guard let tlm = textLayoutManager else { return nil }

        let containerOrigin = textContainerOrigin
        let pointInTextContainer = NSPoint(
            x: point.x - containerOrigin.x,
            y: point.y - containerOrigin.y
        )

        guard let fragment = tlm.textLayoutFragment(for: pointInTextContainer) else { return nil }
        guard let textElement = fragment.textElement,
              let elementRange = textElement.elementRange else { return nil }

        let startLocation = tlm.documentRange.location
        let rangeStartOffset = tlm.offset(from: startLocation, to: elementRange.location)

        let fragmentFrame = fragment.layoutFragmentFrame
        let pointInFragment = CGPoint(
            x: pointInTextContainer.x - fragmentFrame.minX,
            y: pointInTextContainer.y - fragmentFrame.minY
        )

        for lineFragment in fragment.textLineFragments {
            let lineFrame = lineFragment.typographicBounds

            if pointInFragment.y >= lineFrame.minY, pointInFragment.y <= lineFrame.maxY {
                let pointInLine = CGPoint(
                    x: pointInFragment.x - lineFrame.minX,
                    y: pointInFragment.y - lineFrame.minY
                )

                let relativeCharIndex = lineFragment.characterIndex(for: pointInLine)
                return rangeStartOffset + relativeCharIndex
            }
        }

        return rangeStartOffset
    }

    @objc private func deleteAnnotationMenuItem(_ sender: NSMenuItem) {
        guard let context = sender.representedObject as? DeleteMenuItemContext,
              annotationActionIsCurrent(context.owner), let id = context.id else { return }
        onDeleteAnnotation?(id)
    }

    // MARK: - applyHighlightWithColor

    private func applyAnnotations(
        in selectedRange: NSRange,
        with color: NSColor,
        mode: AnnotationMode
    ) throws {
        guard let owner = captureAnnotationActionOwner() else { return }
        defer {
            if annotationActionIsCurrent(owner) {
                if selectedRange.length > 0 {
                    setSelectedRange(NSRange(location: selectedRange.location, length: 0))
                }
                colorMenuView.reloadColors()
            }
        }

        guard selectedRange.length > 0 else { return }

        let sourceSelection = sourceRange(forDisplayedRange: selectedRange)

        let overlapping = overlappingAnnotation(in: sourceSelection)

        if var existing = overlapping {
            existing.colorHex = color.hexString()
            existing.type = mode
            onUpdateAnnotation?(existing)
        } else {
            onAddAnnotation?(sourceSelection, color, mode, sourceTextForAnnotations())
        }
    }

    /// Highlight seleksi dengan warna dinamis.
    /// Setelah berhasil disimpan, warna di-push ke urutan pertama UserDefaults.
    func applyHighlightWithColor(_ color: NSColor) {
        let sel = selectedRange()
        do {
            try applyAnnotations(in: sel, with: color, mode: .highlight)
        } catch {
            Logger.annotations.error("Failed to save or update highlight: \(error.localizedDescription, privacy: .public)")
        }
    }

    @IBAction func underlineSelection(_ sender: Any?) {
        let sel = selectedRange()

        do {
            let color = UserDefaults.standard.recentUnderlineColors.first ?? .labelColor
            try applyAnnotations(in: sel, with: color, mode: .underline)
        } catch {
            Logger.annotations.error("Failed to save highlight: \(error.localizedDescription, privacy: .public)")
        }
    }

    @IBAction func annotateSelection(_ sender: Any?) {
        if let item = sender as? NSMenuItem, let selection = item.representedObject as? AnnotationMenuSelection {
            guard annotationMenuSelectionIsCurrent(selection) else { return }
        }
        guard captureAnnotationActionOwner() != nil else { return }
        let displayedSelection = selectedRange()
        let selection = sourceRange(forDisplayedRange: displayedSelection)
        guard selection.location != NSNotFound,
              selection.location >= 0,
              selection.length > 0,
              bkId != nil, contentId != nil,
              page != nil, part != nil
        else { return }

        let overlapping = overlappingAnnotation(in: selection)

        if let existing = overlapping {
            presentAnnotationEditor(existing, displayedRange: displayedSelection)
            return
        }

        guard let color = UserDefaults.standard.recentHighlightColors.first,
              let draft = onMakeAnnotationDraft?(selection, color, sourceTextForAnnotations()) else { return }
        presentAnnotationEditor(draft, displayedRange: displayedSelection)
    }

    func refreshAnnotations() {
        guard let ts = textStorage else { return }
        if viewModel?.usesSegmentAnnotations == true, captureAnnotationActionOwner() == nil { return }
        let rangesToClear = ts.findAnnotationRanges { $0 != nil }
        guard !rangesToClear.isEmpty || !annotations.isEmpty else { return }

        ts.beginEditing()
        ts.removeAnnotationAttributes(in: rangesToClear)
        renderer.applyAnnotations(
            annotations,
            to: ts,
            showHarakat: state.showHarakat,
            replacementEvents: currentRenderResult?.replacementEvents ?? [],
            cleaningEvents: annotationCleaningEvents
        )
        ts.endEditing()

        textLayoutManager?.ensureFullDocumentLayout()
        needsDisplay = true
    }

    func presentAnnotationEditor(
        _ annotation: Annotation,
        displayedRange: NSRange
    ) {
        let editor = AnnotationEditorVC()
        editor.annotation = annotation

        let pop = NSPopover()
        pop.contentViewController = editor
        pop.behavior = .transient

        editor.onSave = { [weak self, weak pop] updated in
            do {
                let store = AnnotationStore.shared
                if let id = updated.id {
                    // The store also publishes this value to its cache and CloudKit.
                    if let stored = try store.repository.loadAnnotationById(id) {
                        try store.updateAnnotation(CrossBackendAnnotationResolver.preservingCoordinates(
                            of: stored, in: updated))
                    }
                } else {
                    try store.addAnnotation(updated)
                }
            } catch {
                Logger.annotations.error("Gagal menyimpan/update anotasi: \(error.localizedDescription, privacy: .public)")
            }
            if let sel = self?.selectedRange(), sel.length > 0, NSEqualRanges(sel, displayedRange) {
                self?.setSelectedRange(NSRange(location: sel.location, length: 0))
            }
            pop?.performClose(nil)
        }

        editor.onDelete = { [weak pop] id in
            do {
                try AnnotationStore.shared.deleteAnnotation(id: id)
            } catch {
                Logger.annotations.error("Gagal menghapus anotasi: \(error.localizedDescription, privacy: .public)")
            }
            pop?.performClose(nil)
        }

        editor.onCancel = { [weak pop] in
            pop?.performClose(nil)
        }

        // firstRect(forCharacterRange:) returns a rect in screen coordinates —
        // the same API used by the system for autocomplete/tooltip, guaranteed precision.
        var actualRange = displayedRange
        let rectInWindow = firstRect(forCharacterRange: displayedRange, actualRange: &actualRange)
        let anchor: NSRect
        if let window {
            let rectInView = convert(window.convertFromScreen(rectInWindow), from: nil)
            anchor = rectInView == .zero ? bounds : rectInView
        } else {
            anchor = bounds
        }

        pop.show(relativeTo: anchor, of: self, preferredEdge: .maxY)
    }

    @objc private func showNoteFromMenu(_ sender: NSMenuItem) {
        if let context = sender.representedObject as? NoteMenuItemContext {
            guard annotationActionIsCurrent(context.owner) else { return }
            let charRange = NSRange(location: context.charIndex, length: 1)
            presentAnnotationEditor(context.annotation, displayedRange: charRange)
        }
    }

    private func overlappingAnnotation(in selection: NSRange) -> Annotation? {
        // remapSourceRange has already reversed vowel removal.
        let fullText = state.showHarakat || viewModel?.usesSegmentAnnotations == true
        return annotations.first {
            NSIntersectionRange(fullText ? $0.rangeDiacritics : $0.range, selection).length > 0
        }
    }

    private var annotationCleaningEvents: [TextDeltaEvent] {
        viewModel?.usesSegmentAnnotations == true ? (currentRenderResult?.cleaningEvents ?? []) : []
    }

    func displayedRange(for annotation: Annotation) -> NSRange {
        let range = state.showHarakat ? annotation.rangeDiacritics : annotation.range
        return displayedRange(forStoredRange: TextDeltaEvent.mapRange(range, with: annotationCleaningEvents))
    }

    private func displayedRange(forStoredRange range: NSRange) -> NSRange {
        currentRenderResult?.remapDisplayedRange(range) ?? range
    }

    private func sourceRange(forDisplayedRange range: NSRange) -> NSRange {
        currentRenderResult?.remapSourceRange(range) ?? range
    }

    private func sourceOffset(forDisplayedOffset offset: Int) -> Int {
        currentRenderResult?.sourceOffset(forDisplayedOffset: offset, affinity: .leading) ?? offset
    }

    private func sourceTextForAnnotations() -> String {
        currentRenderResult?.sourceText ?? string
    }

    func handleAnnotationEvent(_ event: AnnotationEvent) {
        guard let ts = textStorage else { return }

        // A sync event can lack a locator or refer to a different group on
        // this page. Only redraw marks resolved for this window's rendering.
        if viewModel?.usesSegmentAnnotations == true {
            refreshAnnotations()
            colorMenuView.reloadColors()
            return
        }
        switch event {
        case let .added(ann):
            applyAnnotationsToCurrentPage([ann], in: ts)
        case let .batchAdded(anns):
            applyAnnotationsToCurrentPage(anns, in: ts)
        case let .updated(ann):
            if let id = ann.id { removeAnnotationsFromCurrentPage([id], in: ts) }
            applyAnnotationsToCurrentPage([ann], in: ts)
        case let .batchUpdated(anns):
            let pageAnns = anns.filter(isCurrentPage)
            removeAnnotationsFromCurrentPage(pageAnns.compactMap(\.id), in: ts)
            applyAnnotationsToCurrentPage(pageAnns, in: ts)
        case let .deleted(id, _):
            removeAnnotationsFromCurrentPage([id], in: ts)
        case let .batchDeleted(ids, _):
            removeAnnotationsFromCurrentPage(ids, in: ts)
        case .treeInvalidated, .localEditorCommitted:
            refreshAnnotations()
            return
        }

        needsDisplay = true
        colorMenuView.reloadColors()
    }

    private func isCurrentPage(for annotation: Annotation) -> Bool {
        annotation.bkId == bkId && annotation.contentId == contentId
    }

    private func applyAnnotationsToCurrentPage(_ annotations: [Annotation], in ts: NSTextStorage) {
        let pageAnns = annotations.filter(isCurrentPage)
        guard !pageAnns.isEmpty else { return }
        ts.beginEditing()
        renderer.applyAnnotations(
            pageAnns,
            to: ts,
            showHarakat: state.showHarakat,
            replacementEvents: currentRenderResult?.replacementEvents ?? []
        )
        ts.endEditing()
    }

    private func removeAnnotationsFromCurrentPage(_ ids: [Int64], in ts: NSTextStorage) {
        guard !ids.isEmpty else { return }
        ts.beginEditing()
        for id in ids {
            performRemoveAttributes(forAnnotationId: id, in: ts)
        }
        ts.endEditing()
    }

    private func performRemoveAttributes(forAnnotationId id: Int64, in ts: NSTextStorage) {
        let rangesToClear = ts.findAnnotationRanges { ($0 as? Int64) == id }
        guard !rangesToClear.isEmpty else { return }
        ts.removeAnnotationAttributes(in: rangesToClear)
    }
}

extension IbarotTextView: TextViewRenderable {
    /// The original backend loader emits an empty payload before suspension.
    /// Cancel its predecessor's queue before removing the visible native body.
    func clearBackendPresentation() {
        taskQueue.cancelAll()
        loadGeneration &+= 1
        progressOverlayTask?.cancel()
        progressOverlayTask = nil
        queuedBackendRender = nil
        renderedBackendPublication = nil
        renderedBackendIdentity = nil
        footnoteRanges = []
        if let scrollView = enclosingScrollView {
            ReusableFunc.closeProgressWindow(scrollView.contentView)
        }
        string = ""
    }

    func loadIbarotText(
        _ text: String,
        options: IbarotTextOptions = .init()
    ) {
        guard let scrollView = enclosingScrollView else { return }
        let backendPublication: MacReaderContentPublication?
        if let content = options.content, content.backendLocator != nil {
            guard let reader = viewModel, let token = reader.loadedBackendContentToken,
                  let publication = MacReaderContentPublication(reader: reader, token: token,
                      version: reader.loadedBackendTextVersion, content: content) else { return }
            backendPublication = publication
        } else {
            backendPublication = nil
        }
        taskQueue.cancelAll()
        queuedBackendRender = nil
        renderedBackendPublication = nil
        renderedBackendIdentity = nil

        loadGeneration &+= 1
        let generation = loadGeneration
        scheduleProgressOverlay(for: scrollView, generation: generation)

        var scrollPercentage: CGFloat = 0
        var visibleRect: NSRect = .zero
        if options.keepScrollPosition == true {
            visibleRect = scrollView.documentVisibleRect
            scrollPercentage = scrollView.scrollPercentage
        }

        let targetBkId = options.content != nil ? bkId : (viewModel?.currentBook?.id ?? bkId)
        let targetContentId = options.content?.id ?? (viewModel?.currentContentId ?? contentId)
        let showHarakat = state.showHarakat
        let isMultiLanguage = options.isMultiLanguage ?? false
        let isImported = options.isImported ?? false
        let highlightColor = options.color ?? .header

        let renderTask = taskQueue.enqueue { [weak self, weak scrollView] in
            let renderResult: ArabicRenderResult? = if let self, !Task.isCancelled {
                renderer.render(
                    bookId: targetBkId,
                    contentId: targetContentId,
                    text: text,
                    highlightColor: highlightColor,
                    showHarakat: showHarakat,
                    isMultiLanguage: isMultiLanguage,
                    isImported: isImported
                )
            } else {
                nil
            }

            await MainActor.run { [weak self, weak scrollView] in
                guard let self else { return }
                let isCurrent = {
                    guard let publication = backendPublication else { return true }
                    guard let reader = self.viewModel else { return false }
                    return !Task.isCancelled && publication.isCurrent(in: reader)
                }
                // A backend body may be shown only for the publication that queued it.
                var applicable = renderResult
                if let publication = backendPublication, let rendered = renderResult,
                   !isCurrent() || !rendered.sourceText.utf8.elementsEqual(publication.content.nash.utf8) {
                    applicable = nil
                }
                handleRenderFinished(
                    generation: generation,
                    renderResult: applicable,
                    options: options,
                    scrollState: (scrollPercentage, visibleRect),
                    scrollView: scrollView,
                    validating: isCurrent
                )
                if let publication = backendPublication, applicable != nil, scrollView != nil,
                   generation == loadGeneration, isCurrent() {
                    renderedBackendPublication = publication
                    renderedBackendIdentity = UUID()
                }
            }
        }
        if let publication = backendPublication {
            queuedBackendRender = BackendRenderReceipt(publication: publication, task: renderTask)
        }
    }

    @MainActor
    private func handleRenderFinished(
        generation: Int,
        renderResult: ArabicRenderResult?,
        options: IbarotTextOptions,
        scrollState: (percentage: CGFloat, rect: NSRect),
        scrollView: NSScrollView?,
        validating isCurrent: (() -> Bool)? = nil
    ) {
        guard generation == loadGeneration else { return }
        progressOverlayTask?.cancel()
        progressOverlayTask = nil
        defer {
            if let contentView = scrollView?.contentView {
                ReusableFunc.closeProgressWindow(contentView)
            }
        }
        guard let renderResult, let scrollView, !Task.isCancelled else { return }
        applyRenderedContent(
            renderResult: renderResult,
            options: options,
            scrollPercentage: scrollState.percentage,
            visibleRect: scrollState.rect,
            scrollView: scrollView,
            validating: isCurrent
        )
    }

    private func scheduleProgressOverlay(for scrollView: NSScrollView, generation: Int) {
        progressOverlayTask?.cancel()
        progressOverlayTask = Task { @MainActor [weak self, weak scrollView] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self, let scrollView, generation == loadGeneration else { return }
            ReusableFunc.showProgressWindow(scrollView.contentView)
        }
    }

    @MainActor
    private func applyRenderedContent(
        renderResult: ArabicRenderResult,
        options: IbarotTextOptions,
        scrollPercentage: CGFloat,
        visibleRect: NSRect,
        scrollView: NSScrollView,
        validating isCurrent: (() -> Bool)? = nil
    ) {
        guard isCurrent?() ?? true, let textStorage else { return }

        currentRenderResult = renderResult
        footnoteRanges = renderResult.footnoteRanges
        let finalAttributedString = NSMutableAttributedString(attributedString: renderResult.attributedString)

        textStorage.beginEditing()
        if isCurrent?() ?? true {
            textStorage.setAttributedString(finalAttributedString)
        }
        if isCurrent?() ?? true {
            renderer.applyAnnotations(
                annotations, to: textStorage,
                showHarakat: state.showHarakat,
                replacementEvents: renderResult.replacementEvents,
                cleaningEvents: annotationCleaningEvents
            )
        }
        textStorage.endEditing()
        guard isCurrent?() ?? true else { return }

        if options.keepScrollPosition == true {
            scrollView.restoreScrollPosition(percentage: scrollPercentage, originX: visibleRect.origin.x)
        } else {
            scrollToBeginningOfDocument(nil)
        }
    }

    /// This awaits the task that actually applied the original attributed text.
    /// A completed section fetch or equal source bytes alone are insufficient.
    @MainActor
    private func awaitBackendRender(_ publication: MacReaderContentPublication) async -> Bool {
        guard let reader = viewModel, publication.isCurrent(in: reader),
              let receipt = queuedBackendRender, receipt.publication.token == publication.token else { return false }
        await withTaskCancellationHandler {
            await receipt.task.value
        } onCancel: {
            receipt.task.cancel()
        }
        if receipt.task.isCancelled, queuedBackendRender?.publication.token == publication.token {
            // A cancelled queue entry never reaches handleRenderFinished.
            progressOverlayTask?.cancel()
            progressOverlayTask = nil
            if let scrollView = enclosingScrollView {
                ReusableFunc.closeProgressWindow(scrollView.contentView)
            }
        }
        return !Task.isCancelled && !receipt.task.isCancelled
            && publication.isCurrent(in: reader)
            && renderedBackendPublication?.token == publication.token
            && currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true
    }

    @MainActor
    private final class BackendPresentationOutcome { var applied = false }

    /// Original AppKit presentation, sequenced after the matching original
    /// render task. The legacy TextViewRenderable entry points remain unchanged.
    @MainActor
    func restoreBackendPresentation(_ publication: MacReaderContentPublication,
                                    selection: NSRange?, query: String?, mode: SearchMode?,
                                    nearDistance: Int, scrollPosition: CGPoint?,
                                    annotation: Annotation? = nil, tocTitle: String? = nil) async -> Bool {
        guard await awaitBackendRender(publication), !Task.isCancelled,
              let reader = viewModel, publication.isCurrent(in: reader),
              renderedBackendPublication?.token == publication.token,
              currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true else { return false }
        // No suspension separates this ownership check from enqueue. A stale
        // presentation must not join a replacement's queue, whose predecessor
        // cancellation is intentionally retained by the original SerialTaskQueue.
        let outcome = BackendPresentationOutcome()
        let task = taskQueue.enqueue { [weak self] in
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, let reader = viewModel, let storage = textStorage,
                      let rendered = currentRenderResult else { return }
                let isCurrent = {
                    !Task.isCancelled && publication.isCurrent(in: reader)
                        && self.renderedBackendPublication?.token == publication.token
                        && self.currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true
                }
                guard isCurrent() else { return }
                if let selection, selection.location != NSNotFound, selection.location >= 0,
                   selection.length >= 0, selection.location <= storage.length,
                   selection.length <= storage.length - selection.location {
                    setSelectedRange(selection)
                    guard isCurrent() else { return }
                    if window?.isKeyWindow == true { window?.makeFirstResponder(self) }
                }
                guard isCurrent() else { return }
                let focusRange = reader.backendRenderModel?.renderedSegment(for: publication.focusLocator).map {
                    rendered.displayedRange(forSourceRange: $0.visualRange)
                }.flatMap { range -> NSRange? in
                    guard range.location != NSNotFound, range.location >= 0, range.length > 0,
                          range.location <= storage.length, range.length <= storage.length - range.location else { return nil }
                    return range
                }
                var matches: [NSRange] = []
                if let query, !query.isEmpty {
                    guard isCurrent() else { return }
                    matches = storage.highlightSearchText(searchText: query, mode: mode,
                        baseColor: .highlightText, nearDistance: nearDistance)
                }
                guard isCurrent() else { return }
                let target = focusRange.map { focus in
                    matches.first { NSIntersectionRange($0, focus).length > 0 } ?? focus
                } ?? matches.first
                if let target, annotation == nil || !reader.usesSegmentAnnotations {
                    scrollAndShowFindIndicator(for: target, validating: isCurrent)
                }
                guard isCurrent() else { return }
                if let annotation, annotation.bkId == reader.currentBook?.id,
                   let target = reader.annotationForJump(annotation),
                   reader.usesSegmentAnnotations || target.contentId == publication.content.id {
                    let range = displayedRange(for: target)
                    guard range.location != NSNotFound, range.location >= 0, range.length >= 0,
                          range.location <= storage.length, range.length <= storage.length - range.location else { return }
                    scrollAndShowFindIndicator(for: range, validating: isCurrent)
                }
                guard isCurrent() else { return }
                if focusRange == nil, let tocTitle, !tocTitle.isEmpty {
                    if let range = storage.string.findTOCMatchingRange(title: tocTitle) {
                        scrollAndShowFindIndicator(for: range, validating: isCurrent)
                    } else if isCurrent() {
                        scrollToBeginningOfDocument(nil)
                    }
                }
                guard isCurrent() else { return }
                if let scrollPosition { applyBackendScrollPosition(scrollPosition, validating: isCurrent) }
                guard isCurrent() else { return }
                outcome.applied = true
            }
        }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        return outcome.applied && !Task.isCancelled && !task.isCancelled
    }

    @MainActor
    private func applyBackendScrollPosition(_ position: CGPoint, validating isCurrent: () -> Bool) {
        guard isCurrent(), let scrollView = enclosingScrollView,
              position.y > 0, let tlm = textLayoutManager else { return }
        let viewportHeight = max(scrollView.contentView.bounds.height, 400)
        let targetY = position.y + viewportHeight
        tlm.enumerateTextLayoutFragments(from: tlm.documentRange.location, options: [.ensuresLayout]) { fragment in
            fragment.layoutFragmentFrame.maxY < targetY
        }
        guard isCurrent() else { return }
        scrollView.contentView.layoutSubtreeIfNeeded()
        guard isCurrent() else { return }
        scrollView.contentView.scroll(to: NSPoint(x: .zero, y: max(0, position.y)))
        guard isCurrent() else { return }
        scrollView.reflectScrolledClipView(scrollView.contentView)
        guard isCurrent() else { return }
        tlm.textViewportLayoutController.layoutViewport()
    }

    @MainActor
    func highlightAndScrollToAnns(_ ann: Annotation) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        taskQueue.enqueue { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner) else { return }
                let target = viewModel?.usesSegmentAnnotations == true ? viewModel?.annotationForJump(ann) : ann
                guard let target else { return }
                let r = displayedRange(for: target)
                scrollAndShowFindIndicator(for: r, validating: {
                    !Task.isCancelled && self.annotationActionIsCurrent(owner)
                })
            }
        }
    }

    @MainActor
    func highlightAndScrollToText(_ searchText: String, mode: SearchMode?, nearDistance: Int) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        taskQueue.enqueue { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner),
                      let firstRange = textStorage?.highlightSearchText(
                    searchText: searchText,
                    mode: mode,
                    baseColor: .highlightText,
                    nearDistance: nearDistance
                ).first else { return }
                scrollAndShowFindIndicator(for: firstRange, validating: {
                    !Task.isCancelled && self.annotationActionIsCurrent(owner)
                })
            }
        }
    }

    @MainActor
    func scrollToTOC(title: String) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        taskQueue.enqueue { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner) else { return }
                guard let text = textStorage?.string else { return }

                if let range = text.findTOCMatchingRange(title: title) {
                    scrollAndShowFindIndicator(for: range, validating: {
                        !Task.isCancelled && self.annotationActionIsCurrent(owner)
                    })
                } else if !Task.isCancelled, annotationActionIsCurrent(owner) {
                    scrollToBeginningOfDocument(nil)
                }
            }
        }
    }

    func scrollTo(_ scrollPos: CGPoint) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        await taskQueue.enqueue { [weak self] in
            guard let self else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner) else { return }
                if case .backend = owner {
                    applyBackendScrollPosition(scrollPos, validating: {
                        !Task.isCancelled && self.annotationActionIsCurrent(owner)
                    })
                    return
                }
                guard let scrollView = enclosingScrollView,
                      scrollPos.y > 0, let tlm = textLayoutManager
                else { return }

                let viewportHeight = max(scrollView.contentView.bounds.height, 400)
                let targetY = scrollPos.y + viewportHeight
                tlm.enumerateTextLayoutFragments(
                    from: tlm.documentRange.location, options: [.ensuresLayout]
                ) { fragment in
                    fragment.layoutFragmentFrame.maxY < targetY
                }
                scrollView.contentView.layoutSubtreeIfNeeded()
                scrollView.contentView.scroll(to: NSPoint(x: .zero, y: max(0, scrollPos.y)))
                scrollView.reflectScrolledClipView(scrollView.contentView)
                tlm.textViewportLayoutController.layoutViewport()
            }
        }.value
    }

    func restoreSelectedRange(_ range: NSRange) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        await taskQueue.enqueue { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner),
                      let ts = textStorage, ts.length > 0,
                      range.location != NSNotFound, range.length > 0
                else { return }

                let maxLen = ts.length
                guard range.location < maxLen else { return }
                let clampedLen = min(range.length, maxLen - range.location)
                guard clampedLen > 0 else { return }
                let validRange = NSRange(location: range.location, length: clampedLen)
                textLayoutManager?.ensureLayout(for: validRange)
                setSelectedRange(validRange)
                if window?.isKeyWindow == true {
                    window?.makeFirstResponder(self)
                }
            }
        }.value
    }

    private func scrollAndShowFindIndicator(for range: NSRange, validating isCurrent: (() -> Bool)? = nil) {
        guard isCurrent?() ?? true else { return }
        let totalLength = textStorage?.length ?? 0
        let targetEnd = min(range.location + range.length, totalLength)
        textLayoutManager?.ensureLayout(for: NSRange(location: 0, length: targetEnd))
        guard isCurrent?() ?? true else { return }
        scrollRangeToVisible(range)
        guard isCurrent?() ?? true else { return }
        enclosingScrollView?.contentView.layoutSubtreeIfNeeded()
        guard isCurrent?() ?? true else { return }
        textLayoutManager?.textViewportLayoutController.layoutViewport()
        guard isCurrent?() ?? true else { return }
        showFindIndicator(for: range)
    }
}

extension IbarotTextView {
    // MARK: - buildHighlightGroup (pengganti)

    /// Mengembalikan satu NSMenuItem dengan view horizontal (warna + underline).
    private func buildHighlightGroup(selection: AnnotationMenuSelection) -> [NSMenuItem] {
        if case .backend = selection.owner {
            // A retained menu must never acquire a later edition's selection.
            // Keep its original palette controls, with a distinct captured owner.
            let palette = AnnotationColorMenuView(target: self)
            let frame = palette.frame
            palette.frame = NSRect(x: 16, y: frame.origin.y, width: frame.width, height: frame.height)
            palette.colorAction = #selector(menuDidSelectColor(_:))
            palette.underlineAction = #selector(menuDidSelectUnderline(_:))
            let item = NSMenuItem()
            item.view = palette
            item.representedObject = selection
            return [item, .separator()]
        }
        colorMenuItem.representedObject = selection
        return [colorMenuItem, .separator()]
    }

    // MARK: - Actions dari AnnotationColorMenuView

    /// Dipanggil saat tombol warna ditekan di menu.
    /// sender.tag = index warna di UserDefaults.recentHighlightColors
    @objc func menuDidSelectColor(_ sender: NSButton) {
        guard let selection = menuSelection(from: sender),
              annotationMenuSelectionIsCurrent(selection) else { return }
        // Tutup menu dulu
        dismissMenu(sender)
        guard annotationMenuSelectionIsCurrent(selection) else { return }

        let colors = UserDefaults.standard.recentHighlightColors
        guard sender.tag < colors.count else { return }
        let color = colors[sender.tag]

        applyHighlightWithColor(color)
    }

    /// Dipanggil saat tombol underline ditekan di menu.
    @objc func menuDidSelectUnderline(_ sender: NSButton) {
        guard let selection = menuSelection(from: sender),
              annotationMenuSelectionIsCurrent(selection) else { return }
        dismissMenu(sender)
        guard annotationMenuSelectionIsCurrent(selection) else { return }
        underlineSelection(sender)
    }

    private func dismissMenu(_ sender: NSView) {
        var current: NSView? = sender
        while let superview = current?.superview {
            if let menuItem = current?.enclosingMenuItem,
               let menu = menuItem.menu
            {
                menu.cancelTracking() // Tutup paksa di sini
                break
            }
            current = superview
        }
    }
}
