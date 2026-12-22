import SwiftUI
import UIKit

/// A native search field placed in content: `.searchable` would create another navigation field.
struct NativeGlobalSearchField: UIViewRepresentable {
    @Binding var text: String
    /// While true the magnifier travels its small circle.
    var isSearching = false
    @Environment(\.maktabahNativeRoutingSession) private var nativeSession
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISearchTextField {
        let field = GlobalSearchTextField()
        field.delegate = context.coordinator
        field.nativeAttachmentDidChange = { [weak coordinator = context.coordinator] field in
            coordinator?.nativeStateChanged(field)
        }
        field.nativeOriginalLayoutDidChange = { [weak coordinator = context.coordinator] field in
            coordinator?.nativeLayoutChanged(field)
        }
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.setSearchPlaceholder(StudyWorkspaceText.appLanguage("Search inside the books", "חיפוש בטקסט הספרים"))
        field.accessibilityLabel = field.placeholder
        field.accessibilityIdentifier = "global-search-query"
        field.returnKeyType = .search
        field.enablesReturnKeyAutomatically = true
        field.makeSearchIconSubmit()
        field.clearButtonMode = .whileEditing
        field.textAlignment = .natural
        field.autocorrectionType = .no
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        #if DEBUG
        Self.configureFontDiagnostics(field)
        #endif
        return field
    }

    func updateUIView(_ field: UISearchTextField, context: Context) {
        context.coordinator.parent = self
        context.coordinator.bindNativeField(field, session: nativeSession)
        if field.text != text, field.markedTextRange == nil { field.text = text }
        (field as? GlobalSearchTextField)?.setSearching(isSearching,
                                                        reduceMotion: context.environment.accessibilityReduceMotion)
        #if DEBUG
        Self.configureFontDiagnostics(field)
        #endif
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISearchTextField, context: Context) -> CGSize? {
        CGSize(width: max(0, proposal.width ?? max(44, uiView.intrinsicContentSize.width)),
               height: max(44, uiView.intrinsicContentSize.height))
    }

    static func dismantleUIView(_ field: UISearchTextField, coordinator: Coordinator) {
        coordinator.unbindNativeField(field)
        (field as? GlobalSearchTextField)?.nativeAttachmentDidChange = nil
        (field as? GlobalSearchTextField)?.nativeOriginalLayoutDidChange = nil
        #if DEBUG
        (field as? GlobalSearchTextField)?.nativeFontDiagnosticNamespace = nil
        (field as? GlobalSearchTextField)?.nativeFontDiagnosticSink = nil
        #endif
    }
    #if DEBUG
    @MainActor private static func fontDiagnosticNamespace() -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-GlobalSearchFontDiagnosticsEnabled"),
              arguments.indices.contains(flag + 1), arguments[flag + 1] == "YES",
              UserDefaults.standard.bool(forKey: "GlobalSearchFontDiagnosticsEnabled"),
              OtzariaDataProfileRegistry.activeProfileID == "miniTest10",
              let raw = UserDefaults.standard.string(forKey: "studyWorkspaceTestingNamespace"),
              let namespace = UUID(uuidString: raw) else { return nil }
        return namespace.uuidString
    }

    @MainActor private static func configureFontDiagnostics(_ field: UISearchTextField) {
        guard let field = field as? GlobalSearchTextField else { return }
        guard fontDiagnosticNamespace() != nil else {
            field.nativeFontDiagnosticNamespace = nil
            field.nativeFontDiagnosticSink = nil
            return
        }
        field.nativeFontDiagnosticNamespace = { fontDiagnosticNamespace() }
        field.nativeFontDiagnosticSink = { OtzariaFileLogger.shared.log($0) }
    }
    #endif

    @MainActor final class Coordinator: NSObject, UITextFieldDelegate {
        private weak var nativeSession: MaktabahNativeSceneSession?
        private weak var nativeField: UISearchTextField?

        func bindNativeField(_ field: UISearchTextField, session: MaktabahNativeSceneSession?) {
            guard nativeField !== field || nativeSession !== session else { return }
            if let previous = nativeField { nativeSession?.detachSearchField(previous) }
            nativeField = field; nativeSession = session
            session?.attachSearchField(field)
        }

        func unbindNativeField(_ field: UISearchTextField) {
            guard nativeField === field else { return }
            nativeSession?.detachSearchField(field)
            nativeField = nil; nativeSession = nil
        }

        func nativeStateChanged(_ field: UISearchTextField) {
            guard nativeField === field else { return }
            nativeSession?.searchFieldStateDidChange(field)
        }
        func nativeLayoutChanged(_ field: UISearchTextField) {
            guard nativeField === field else { return }
            nativeSession?.searchFieldDidLayout(field)
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if let field = textField as? UISearchTextField { nativeStateChanged(field) }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            if let field = textField as? UISearchTextField { nativeStateChanged(field) }
        }

        var parent: NativeGlobalSearchField
        init(_ parent: NativeGlobalSearchField) { self.parent = parent }

        @objc func changed(_ field: UISearchTextField) {
            parent.text = field.text ?? ""
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.text = textField.text ?? ""
            textField.resignFirstResponder()
            parent.onSubmit()
            return false
        }

        func textFieldShouldClear(_ textField: UITextField) -> Bool {
            parent.text = ""
            return true
        }
    }
}

/// UISearchTextField keeps every touch for its text; its icon is a button here.
class SubmittingSearchField: UISearchTextField {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if isUserInteractionEnabled, !isHidden, let button = leftView as? UIButton,
           convert(button.bounds, from: button).insetBy(dx: -4, dy: -8).contains(point) { return button }
        return super.hitTest(point, with: event)
    }
}

extension UISearchTextField {
    /// The magnifying glass runs the search, exactly like Return.
    func makeSearchIconSubmit() {
        var look = UIButton.Configuration.plain()
        look.image = UIImage(systemName: "magnifyingglass")
        look.preferredSymbolConfigurationForImage = .init(textStyle: .body)
        look.contentInsets = .init(top: 8, leading: 10, bottom: 8, trailing: 6)
        look.baseForegroundColor = .label
        let button = UIButton(configuration: look, primaryAction: UIAction { [weak self] _ in
            guard let self else { return }
            if text?.isEmpty != false { becomeFirstResponder() }
            else { _ = delegate?.textFieldShouldReturn?(self) }
        })
        button.accessibilityLabel = MaayanotName.search.text
        button.accessibilityIdentifier = "search-field-submit"
        button.sizeToFit()
        leftView = button
        leftViewMode = .always
    }
}

/// The search field of the open book: the system field, without the routing
/// that belongs to the Search tab's field.
struct BookSearchField: UIViewRepresentable {
    @Binding var text: String
    let prompt: String
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISearchTextField {
        let field = SubmittingSearchField()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.accessibilityIdentifier = "book-search-query"
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.returnKeyType = .search
        field.enablesReturnKeyAutomatically = true
        field.clearButtonMode = .whileEditing
        field.textAlignment = .natural
        field.autocorrectionType = .no
        field.makeSearchIconSubmit()
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UISearchTextField, context: Context) {
        context.coordinator.parent = self
        if field.text != text, field.markedTextRange == nil { field.text = text }
        if field.placeholder != prompt { field.placeholder = prompt; field.accessibilityLabel = prompt }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISearchTextField, context: Context) -> CGSize? {
        CGSize(width: max(0, proposal.width ?? uiView.intrinsicContentSize.width),
               height: max(44, uiView.intrinsicContentSize.height))
    }

    @MainActor final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: BookSearchField
        init(_ parent: BookSearchField) { self.parent = parent }

        @objc func changed(_ field: UISearchTextField) { parent.text = field.text ?? "" }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.text = textField.text ?? ""
            textField.resignFirstResponder()
            parent.onSubmit()
            return false
        }
    }
}

/// Keep both editable text and its native placeholder on the current trait's
/// body font. UISearchTextField's internal placeholder label can otherwise keep
/// its earlier font while the surrounding SwiftUI layout changes Dynamic Type.
private final class GlobalSearchTextField: SubmittingSearchField {
    var nativeAttachmentDidChange: (@MainActor (UISearchTextField) -> Void)?
    var nativeOriginalLayoutDidChange: (@MainActor (UISearchTextField) -> Void)?
    #if DEBUG
    var nativeFontDiagnosticNamespace: (@MainActor () -> String?)?
    var nativeFontDiagnosticSink: (@MainActor (String) -> Void)?
    private var nativeFontDiagnosticRecorder: GlobalSearchFontDiagnosticRecorder?
    private var nativeFontDiagnosticLayoutPending = false

    private func observeNativeFonts(_ phase: GlobalSearchFontDiagnosticRecorder.Phase) {
        guard let namespace = nativeFontDiagnosticNamespace?(),
              let sink = nativeFontDiagnosticSink, let window else { return }
        if nativeFontDiagnosticRecorder?.namespace != namespace {
            nativeFontDiagnosticRecorder = GlobalSearchFontDiagnosticRecorder(namespace: namespace)
        }
        nativeFontDiagnosticRecorder?.observe(window: window, field: self, phase: phase, sink: sink)
    }
    #endif
    override init(frame: CGRect) {
        super.init(frame: frame)
        configureDynamicType()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureDynamicType()
    }

    private func configureDynamicType() {
        adjustsFontForContentSizeCategory = true
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
            (field: GlobalSearchTextField, _: UITraitCollection) in
            field.updateScaledTypography()
            #if DEBUG
            field.nativeFontDiagnosticLayoutPending = true
            field.observeNativeFonts(.trait)
            #endif
        }
        updateScaledTypography()
    }

    func setSearchPlaceholder(_ value: String) {
        placeholder = value
        updateScaledTypography()
    }

    // MARK: Searching magnifier

    /// The search icon (the submit button) travels a small circle without
    /// turning while a search runs, in the tint colour, and glides back to its
    /// place when it ends (owner-approved demo, 2026-12-22). Only the icon's
    /// layer moves: the text, the cursor and the field stay still.
    private var isSearchingLens = false
    private var lensReduceMotion = false
    private var lensObservers: [NSObjectProtocol] = []
    private static let lensKey = "maayanot.searching-lens"

    func setSearching(_ searching: Bool, reduceMotion: Bool) {
        guard searching != isSearchingLens || reduceMotion != lensReduceMotion else { return }
        isSearchingLens = searching
        lensReduceMotion = reduceMotion
        if let button = leftView as? UIButton {
            UIView.animate(withDuration: 0.2) {
                button.configuration?.baseForegroundColor = searching ? self.tintColor : .label
            }
        }
        if SearchPlaceholderTiming.lensMoves(isSearching: searching, reduceMotion: reduceMotion) {
            startLens()
        } else {
            stopLens(animated: !reduceMotion)
        }
    }

    private func startLens() {
        guard window != nil, let layer = leftView?.layer else { return }
        layer.removeAnimation(forKey: Self.lensKey)
        let steps = 24
        let animation = CAKeyframeAnimation(keyPath: "transform.translation")
        animation.values = (0...steps).map { step in
            let point = SearchPlaceholderTiming.lensOffset(at: Double(step) / Double(steps) * SearchPlaceholderTiming.lensRound)
            return NSValue(cgSize: CGSize(width: point.x, height: point.y))
        }
        animation.calculationMode = .linear
        animation.duration = SearchPlaceholderTiming.lensRound
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: Self.lensKey)
    }

    /// From wherever it is on its circle back to its place, without a jump.
    private func stopLens(animated: Bool) {
        guard let layer = leftView?.layer, layer.animation(forKey: Self.lensKey) != nil else { return }
        let current = (layer.presentation()?.value(forKeyPath: "transform.translation") as? NSValue)?.cgSizeValue ?? .zero
        layer.removeAnimation(forKey: Self.lensKey)
        guard animated, current != .zero else { return }
        let back = CABasicAnimation(keyPath: "transform.translation")
        back.fromValue = NSValue(cgSize: current)
        back.toValue = NSValue(cgSize: .zero)
        back.duration = SearchPlaceholderTiming.lensReturn
        back.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(back, forKey: Self.lensKey + ".return")
    }

    /// Off screen or in the background the icon rests; it moves again when
    /// it comes back while the search is still running.
    private func observeLensLifecycle() {
        guard lensObservers.isEmpty else { return }
        let center = NotificationCenter.default
        lensObservers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopLens(animated: false) }
            },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, SearchPlaceholderTiming.lensMoves(isSearching: self.isSearchingLens,
                                                                      reduceMotion: self.lensReduceMotion) else { return }
                    self.startLens()
                }
            },
        ]
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopLens(animated: false)
        } else {
            observeLensLifecycle()
            if SearchPlaceholderTiming.lensMoves(isSearching: isSearchingLens, reduceMotion: lensReduceMotion) { startLens() }
        }
        updateScaledTypography()
        nativeAttachmentDidChange?(self)
        #if DEBUG
        nativeFontDiagnosticLayoutPending = true
        observeNativeFonts(.mount)
        #endif
    }

    private func updateScaledTypography() {
        let bodyFont = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
        font = bodyFont
        if let placeholder {
            attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [
                .font: bodyFont,
                .foregroundColor: UIColor.placeholderText
            ])
        }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // This is an actual original UIKit layout publication. The retained
        // entry request never calls setNeedsLayout or manufactures this event.
        defer { nativeOriginalLayoutDidChange?(self) }
        #if DEBUG
        defer {
            if nativeFontDiagnosticLayoutPending {
                nativeFontDiagnosticLayoutPending = false
                observeNativeFonts(.layout)
            }
        }
        #endif
        // UISearchTextField creates its placeholder UILabel lazily. Its font
        // must retain Dynamic Type metadata as well as tracking visual size;
        // updating attributedPlaceholder alone leaves that native label opted
        // out of the system accessibility text-size audit.
        guard let placeholder, let bodyFont = font else { return }
        var descendants = subviews
        while let view = descendants.popLast() {
            descendants.append(contentsOf: view.subviews)
            guard let label = view as? UILabel, label.text == placeholder else { continue }
            label.adjustsFontForContentSizeCategory = true
            if label.font != bodyFont { label.font = bodyFont }
        }
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width, height: max(44, max(size.height, ceil(font?.lineHeight ?? 0) + 20)))
    }
}
#if DEBUG
/// Passive, bounded metadata of the field's actual window. This is not an
/// accessibility audit and never identifies a label as passing or failing one.
/// It reads no text, query, accessibility label/value, or attributed string.
@MainActor private final class GlobalSearchFontDiagnosticRecorder {
    enum Phase: String { case mount, trait, layout }
    let namespace: String
    private var observing = false
    private var snapshots = 0
    private var limitRecorded = false
    private var previous: Data?
    private static let nodeLimit = 768
    private static let labelLimit = 64
    private static let snapshotLimit = 32
    private static let byteLimit = 65_536
    private static let knownIdentifiers: Set<String> = [
        "global-search-screen", "global-search-header", "global-search-query",
        "global-search-history", "global-search-history-heading",
        "global-search-books", "global-search-mode", "global-search-options"
    ]

    init(namespace: String) { self.namespace = namespace }

    func observe(window: UIWindow, field: UISearchTextField, phase: Phase,
                 sink: @MainActor (String) -> Void) {
        guard !observing, field.window === window else { return }
        guard snapshots < Self.snapshotLimit else {
            if !limitRecorded {
                limitRecorded = true
                let notice: [String: Any] = ["event": "snapshot_limit", "namespace": namespace,
                    "truncatedSnapshots": true, "snapshotLimit": Self.snapshotLimit,
                    "phase": phase.rawValue, "fieldCategory": field.traitCollection.preferredContentSizeCategory.rawValue]
                if let bytes = try? JSONSerialization.data(withJSONObject: notice, options: [.sortedKeys]) {
                    sink("[GlobalSearchFontDiagnostics] " + String(decoding: bytes, as: UTF8.self))
                }
            }
            return
        }
        observing = true
        defer { observing = false }
        var stack: [(view: UIView, path: String, depth: Int, hidden: Bool, alpha: CGFloat, scope: String)] =
            [(window, "0", 0, false, 1, "unidentified")]
        var rows: [[String: Any]] = []
        var visited = 0, labels = 0
        var nodesTruncated = false, labelsTruncated = false
        while visited < Self.nodeLimit, let node = stack.popLast() {
            visited += 1
            let hidden = node.hidden || node.view.isHidden
            let alpha = node.alpha * node.view.alpha
            let identifier = node.view.accessibilityIdentifier
            let scope = identifier.flatMap { Self.knownIdentifiers.contains($0) ? $0 : nil } ?? node.scope
            if let label = node.view as? UILabel {
                labels += 1
                if rows.count < Self.labelLimit {
                    let font: UIFont? = label.font
                    let rect = label.convert(label.bounds, to: window)
                    rows.append([
                        "path": node.path, "class": String(NSStringFromClass(type(of: label)).prefix(160)),
                        "knownScope": scope, "hiddenOnPath": hidden, "effectiveAlpha": Self.number(alpha),
                        "isAccessibilityElement": label.isAccessibilityElement,
                        "windowIntersection": rect.intersects(window.bounds), "windowFrame": Self.rect(rect),
                        "contentSizeCategory": label.traitCollection.preferredContentSizeCategory.rawValue,
                        "adjustsFontForContentSizeCategory": label.adjustsFontForContentSizeCategory,
                        "fontName": Self.boundedString(font?.fontName),
                        "fontPointSize": Self.number(font?.pointSize), "fontLineHeight": Self.number(font?.lineHeight),
                        "fontTextStyle": Self.boundedString(font?.fontDescriptor.object(forKey: .textStyle) as? String)
                    ])
                } else { labelsTruncated = true }
            }
            let children = node.view.subviews
            if node.depth >= 24 { nodesTruncated = nodesTruncated || !children.isEmpty; continue }
            for index in children.indices.reversed() {
                guard stack.count + visited < Self.nodeLimit else { nodesTruncated = true; break }
                stack.append((children[index], node.path + "/" + String(index), node.depth + 1, hidden, alpha, scope))
            }
        }
        nodesTruncated = nodesTruncated || !stack.isEmpty
        var record: [String: Any] = [
            "event": "font_snapshot", "schemaVersion": 1, "namespace": namespace,
            "fieldCategory": field.traitCollection.preferredContentSizeCategory.rawValue,
            "windowCategory": window.traitCollection.preferredContentSizeCategory.rawValue,
            "windowIsKey": window.isKeyWindow, "windowBounds": Self.rect(window.bounds),
            "windowHasScene": window.windowScene != nil,
            "windowSceneForeground": window.windowScene?.activationState == .foregroundActive,
            "nodesVisited": visited, "labelsObserved": labels, "nodeLimit": Self.nodeLimit,
            "labelLimit": Self.labelLimit, "truncatedNodes": nodesTruncated,
            "truncatedLabels": labelsTruncated, "metadataStringsLimitedTo": 160, "labels": rows
        ]
        guard let signature = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]),
              signature != previous else { return }
        record["phase"] = phase.rawValue
        record["snapshot"] = snapshots + 1
        var bytes = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        while let data = bytes, data.count > Self.byteLimit, !rows.isEmpty {
            rows.removeLast()
            record["labels"] = rows
            record["truncatedLabels"] = true
            record["truncatedBytes"] = true
            bytes = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        }
        guard let bytes, bytes.count <= Self.byteLimit else { return }
        previous = signature
        snapshots += 1
        sink("[GlobalSearchFontDiagnostics] " + String(decoding: bytes, as: UTF8.self))
    }

    private static func number(_ value: CGFloat?) -> Any {
        guard let value, value.isFinite else { return NSNull() }
        return Double(value)
    }
    private static func boundedString(_ value: String?) -> Any {
        guard let value else { return NSNull() }
        return String(value.prefix(160))
    }
    private static func rect(_ rect: CGRect) -> [Any] {
        [number(rect.minX), number(rect.minY), number(rect.width), number(rect.height)]
    }
}
#endif
