#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import ChavrusaUIRoutingHost
import OtzariaUIRouting

/// Lifetime of the ORIGINAL iOSTOCView State, not another query or search UI.
/// The optional binding is metadata-only; all original setters still run.
@MainActor
final class MaktabahNativeTOCQueryOriginalField {
    let viewID = UUID()
    let queryPublication = MaktabahNativeTOCQueryPublication()
    let attachmentPublication = MaktabahNativeTOCQueryPublication()
    private(set) weak var model: BookTOCViewModel?
    private(set) weak var binding: MaktabahNativeTOCQueryFocusBinding?
    private(set) weak var controller: MaktabahNativeTOCQueryFieldController?
    private(set) var usesSharedSearch = false
    private(set) var originalCopyObserved = false
    private var readQuery: (@MainActor () -> String)?
    private var preparing = false

    func install(binding: MaktabahNativeTOCQueryFocusBinding?, model: BookTOCViewModel,
                 usesSharedSearch: Bool, readQuery: @escaping @MainActor () -> String) {
        guard !preparing else {
            attachmentPublication.invalidate()
            self.binding?.originalFieldRetired(self)
            return
        }
        preparing = true
        defer { preparing = false }
        if self.model != nil && (self.model !== model || self.binding !== binding
                                 || self.usesSharedSearch != usesSharedSearch) {
            attachmentPublication.invalidate()
            self.binding?.originalFieldRetired(self)
        }
        self.model = model; self.binding = binding
        self.usesSharedSearch = usesSharedSearch; self.readQuery = readQuery
    }

    func originalQuery() throws -> String {
        guard !preparing, let readQuery, model != nil else {
            throw UIRouteError(.staleState, "native_toc_query_original_state_missing")
        }
        return readQuery()
    }

    func originalQueryWillChange(_ value: String) {
        queryPublication.willPublish(.query(value))
    }
    func originalQueryDidChange(_ value: String) {
        queryPublication.didPublish(.query(value))
    }
    func originalViewWillDisappear() {
        attachmentPublication.invalidate()
        binding?.originalFieldRetired(self)
    }

    /// Called only around the existing initial/shared-copy callback; this code
    /// never sets text. Repeated callbacks cannot inherit the first allowance.
    func beginOriginalCopy(value: String) -> MaktabahNativeTOCQueryFocusBinding.OriginalCopy? {
        guard !originalCopyObserved else {
            queryPublication.invalidate()
            binding?.originalFieldRetired(self)
            return nil
        }
        originalCopyObserved = true // before any getter or owner callback
        do { return try binding?.beginOriginalQueryCopy(context: self, value: value) }
        catch {
            binding?.originalFieldRetired(self)
            return nil // preserve ORIGINAL UI even when qualification fails
        }
    }

    func endOriginalCopy(_ copy: MaktabahNativeTOCQueryFocusBinding.OriginalCopy?, actual: String) {
        guard let copy else { return }
        do { try binding?.endOriginalQueryCopy(copy, context: self, actual: actual) }
        catch { binding?.originalFieldRetired(self) }
    }

    func attach(_ candidate: MaktabahNativeTOCQueryFieldController) {
        if let controller, controller !== candidate {
            attachmentPublication.invalidate()
            binding?.originalFieldRetired(self)
        }
        controller = candidate
    }

    func originalNativeAttachmentWillChange(_ candidate: MaktabahNativeTOCQueryFieldController) {
        guard controller === candidate else { return }
        attachmentPublication.invalidate()
        binding?.originalFieldRetired(self)
    }

    func detach(_ candidate: MaktabahNativeTOCQueryFieldController) {
        guard controller === candidate else { return }
        // Revoke BEFORE callbacks. A later controller is a new capture lifetime.
        controller = nil
        attachmentPublication.invalidate()
        binding?.originalFieldRetired(self)
    }
}

struct MaktabahNativeTOCQueryCopy {
    let context: MaktabahNativeTOCQueryOriginalField
    let binding: MaktabahNativeTOCQueryFocusBinding?
    let model: BookTOCViewModel

    @MainActor
    func begin(value: String, read: @escaping @MainActor () -> String)
        -> MaktabahNativeTOCQueryFocusBinding.OriginalCopy? {
        context.install(binding: binding, model: model, usesSharedSearch: true, readQuery: read)
        return context.beginOriginalCopy(value: value)
    }
    @MainActor
    func end(_ copy: MaktabahNativeTOCQueryFocusBinding.OriginalCopy?, actual: String) {
        context.endOriginalCopy(copy, actual: actual)
    }
}

/// This representable adds only a noninteractive, non-accessible zero-effect
/// marker inside the ORIGINAL list. It does not make a search field/controller,
/// replace a delegate, or traverse another window.
struct MaktabahNativeTOCQueryField: UIViewControllerRepresentable {
    let original: MaktabahNativeTOCQueryOriginalField
    let binding: MaktabahNativeTOCQueryFocusBinding?
    let model: BookTOCViewModel
    let usesSharedSearch: Bool
    let readQuery: @MainActor () -> String

    func makeUIViewController(context: Context) -> MaktabahNativeTOCQueryFieldController {
        MaktabahNativeTOCQueryFieldController()
    }
    func updateUIViewController(_ controller: MaktabahNativeTOCQueryFieldController, context: Context) {
        controller.configure(original: original, binding: binding, model: model,
            usesSharedSearch: usesSharedSearch, readQuery: readQuery)
    }
    static func dismantleUIViewController(_ controller: MaktabahNativeTOCQueryFieldController, coordinator: ()) {
        controller.detach()
    }
}

@MainActor
final class MaktabahNativeTOCQueryFieldController: UIViewController {
    struct Snapshot {
        let controller: UISearchController
        let field: UISearchTextField
        let window: UIWindow
        let attachment: UUID
        let query: String
        let isActive: Bool
        let isFirstResponder: Bool
    }

    private final class Marker: UIView {
        weak var owner: MaktabahNativeTOCQueryFieldController?
        override func willMove(toWindow newWindow: UIWindow?) {
            owner?.willMove(to: newWindow)
            super.willMove(toWindow: newWindow)
        }
        override func didMoveToWindow() { super.didMoveToWindow(); owner?.didMove() }
        override func layoutSubviews() { super.layoutSubviews(); owner?.originalLayout() }
    }

    private(set) var attachment = UUID()
    private(set) weak var original: MaktabahNativeTOCQueryOriginalField?
    private weak var binding: MaktabahNativeTOCQueryFocusBinding?
    private weak var search: UISearchController?
    private weak var field: UISearchTextField?
    private weak var attachedWindow: UIWindow?
    private weak var observedMarkerWindow: UIWindow?
    private var hasObservedMarkerWindow = false
    private var active = true
    private var moving = false
    private var registering = false
    private var publishing = false
    private var layoutRevision: UInt64 = 0
    private var focusRequest: UUID?
    private var activationIssued = false
    private var focusIssued = false
    private var expectedBegin = false
    private var began = false

    override func loadView() {
        let marker = Marker()
        marker.owner = self
        marker.backgroundColor = .clear
        marker.isUserInteractionEnabled = false
        marker.isAccessibilityElement = false
        view = marker
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    init() { super.init(nibName: nil, bundle: nil) }

    func configure(original: MaktabahNativeTOCQueryOriginalField,
                   binding: MaktabahNativeTOCQueryFocusBinding?,
                   model: BookTOCViewModel, usesSharedSearch: Bool,
                   readQuery: @escaping @MainActor () -> String) {
        guard active else { return }
        if self.original !== original || self.binding !== binding {
            revokeRegistration()
            guard active else { return }
            self.original = original; self.binding = binding
        }
        let token = attachment
        original.install(binding: binding, model: model, usesSharedSearch: usesSharedSearch, readQuery: readQuery)
        guard active, attachment == token, self.original === original, self.binding === binding else { return }
        original.attach(self)
        guard active, attachment == token, original.controller === self else { return }
        registerIfSettled()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated); registerIfSettled(); requestOriginalLayout()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews(); registerIfSettled(); originalLayout()
    }

    fileprivate func willMove(to newWindow: UIWindow?) {
        guard observedMarkerWindow !== newWindow else { return }
        let hadWindow = hasObservedMarkerWindow
        if newWindow != nil { hasObservedMarkerWindow = true }
        observedMarkerWindow = newWindow
        moving = true
        // First cold attachment is checked against the retained root window.
        // Every later move closes State proof even before a search field exists.
        revokeRegistration(invalidateOriginalAttachment: hadWindow)
        // revokeRegistration rotates/clears before either original callback.
    }
    fileprivate func didMove() {
        moving = false
        registerIfSettled()
        requestOriginalLayout()
    }

    func detach() {
        guard active else { return }
        active = false
        let previous = original
        revokeRegistration()
        original = nil; binding = nil
        previous?.detach(self)
    }

    private func removeTargets() {
        field?.removeTarget(self, action: #selector(editingBegan), for: .editingDidBegin)
        field?.removeTarget(self, action: #selector(editingEnded), for: .editingDidEnd)
        field?.removeTarget(self, action: #selector(textChanged), for: .editingChanged)
    }

    private func revokeRegistration(invalidateOriginalAttachment: Bool = false) {
        let oldBinding = binding, oldOriginal = original, oldToken = attachment
        attachment = UUID()
        removeTargets()
        field = nil; search = nil; attachedWindow = nil
        focusRequest = nil; activationIssued = false; focusIssued = false
        expectedBegin = false; began = false
        if invalidateOriginalAttachment { oldOriginal?.originalNativeAttachmentWillChange(self) }
        oldBinding?.removeOriginalField(controller: self, context: oldOriginal, attachment: oldToken)
    }

    /// Only public ancestors of this exact original list are considered.
    private func originalSearchController() -> UISearchController? {
        var candidates: [UISearchController] = []
        var current: UIViewController? = self
        while let controller = current {
            if let candidate = controller.navigationItem.searchController,
               !candidates.contains(where: { $0 === candidate }) { candidates.append(candidate) }
            if let navigation = controller.navigationController,
               let top = navigation.topViewController,
               view.isDescendant(of: navigation.view),
               let candidate = top.navigationItem.searchController,
               !candidates.contains(where: { $0 === candidate }) { candidates.append(candidate) }
            current = controller.parent
        }
        return candidates.count == 1 ? candidates[0] : nil
    }

    private func registerIfSettled() {
        guard active, !moving, !registering, let original, let binding,
              original.controller === self, let window = viewIfLoaded?.window else { return }
        registering = true
        defer { registering = false }
        let token = attachment
        guard let candidate = originalSearchController() else { return }
        guard active, !moving, attachment == token, self.original === original,
              self.binding === binding, original.controller === self,
              viewIfLoaded?.window === window else { return }
        let textField = candidate.searchBar.searchTextField
        if let search, search !== candidate || field !== textField || attachedWindow !== window {
            revokeRegistration()
            return // replacement requires a later real layout, never outer rejoin
        }
        if search == nil {
            search = candidate; field = textField; attachedWindow = window
            textField.addTarget(self, action: #selector(editingBegan), for: .editingDidBegin)
            textField.addTarget(self, action: #selector(editingEnded), for: .editingDidEnd)
            textField.addTarget(self, action: #selector(textChanged), for: .editingChanged)
        }
        guard active, !moving, attachment == token, search === candidate, field === textField,
              self.original === original, self.binding === binding else { return }
        binding.attachOriginalField(controller: self, context: original, attachment: token)
    }

    /// No focus or activation is performed by discovery/body/layout metadata.
    func snapshot() throws -> Snapshot {
        guard active, !moving, let original, original.controller === self,
              let search, let field, let window = attachedWindow,
              viewIfLoaded?.window === window,
              originalSearchController() === search,
              search.searchBar.searchTextField === field else {
            throw UIRouteError(.staleState, "native_toc_query_field_attachment_changed")
        }
        let token = attachment
        let query = try original.originalQuery()
        let actualText = field.text ?? ""
        guard active, !moving, attachment == token, self.original === original,
              original.controller === self, self.search === search, self.field === field,
              attachedWindow === window, viewIfLoaded?.window === window,
              actualText.utf8.elementsEqual(query.utf8) else {
            throw UIRouteError(.staleState, "native_toc_query_field_source_changed")
        }
        return Snapshot(controller: search, field: field, window: window, attachment: token,
                        query: query, isActive: search.isActive, isFirstResponder: field.isFirstResponder)
    }

    func isSettledOriginalPresentation(in window: UIWindow) -> Bool {
        guard let value = try? snapshot(), value.window === window else { return false }
        return presentationBelongsToOriginalSearch(value)
    }

    /// One effect sequence from the already-applied ORIGINAL component owner.
    /// A genuine later UIKit layout may resume it; no time/Task manufactures one.
    func reveal(requestID: UUID, validate: @MainActor () throws -> Void) throws
        -> NativeComponentRenderResult {
        try reveal(requestID: requestID, beforeOriginalEffect: nil, validate: validate)
    }

    func reveal(requestID: UUID, beforeOriginalEffect: (@MainActor () throws -> Void)?,
                validate: @MainActor () throws -> Void) throws -> NativeComponentRenderResult {
        try validate()
        let value = try snapshot()
        let token = value.attachment
        if let focusRequest {
            guard focusRequest == requestID else { throw stale() }
        } else {
            focusRequest = requestID
        }
        func same() throws {
            guard active, !moving, attachment == token, focusRequest == requestID,
                  search === value.controller, field === value.field,
                  attachedWindow === value.window else { throw stale() }
        }
        try same()
        if !value.controller.isActive {
            guard !activationIssued else { return .awaitingOriginalLayout }
            activationIssued = true // consume the effect slot before callbacks
            try validate(); try same()
            try beforeOriginalEffect?(); try same()
            expectedBegin = true // eligible only immediately before the fixed effect
            value.controller.isActive = true
            try same(); try validate(); try same()
            return .awaitingOriginalLayout
        }
        if !value.field.isFirstResponder {
            guard !focusIssued else { return .awaitingOriginalLayout }
            focusIssued = true
            try validate(); try same()
            try beforeOriginalEffect?(); try same()
            expectedBegin = true // a validator's unrelated begin cannot borrow this
            let accepted = value.field.becomeFirstResponder()
            try same(); try validate(); try same()
            guard accepted else { throw UIRouteError(.unavailable, "native_toc_query_focus_refused") }
        }
        try validate(); try same()
        let after = try snapshot()
        guard after.controller === value.controller, after.field === value.field,
              after.attachment == token, after.isFirstResponder, after.isActive else {
            return .awaitingOriginalLayout
        }
        expectedBegin = false
        return .rendered
    }

    /// Metadata cleanup only; never resigns focus or dismisses the original UI.
    func releaseFocus(requestID: UUID) {
        guard focusRequest == requestID else { return }
        focusRequest = nil; activationIssued = false; focusIssued = false
        expectedBegin = false; began = false
    }

    @objc private func editingBegan() {
        guard active, !moving, let original, original.controller === self else { return }
        guard expectedBegin, !began, focusRequest != nil else {
            binding?.originalFieldRetired(original); return
        }
        expectedBegin = false; began = true // before any external callback
        // A focus event is not a layout receipt. Request the original UIKit
        // layout; only layoutSubviews/viewDidLayoutSubviews advance revision.
        requestOriginalLayout()
        binding?.originalFieldFocusChanged(controller: self, attachment: attachment)
    }
    @objc private func editingEnded() {
        guard active, !moving, let original, original.controller === self else { return }
        binding?.originalFieldRetired(original)
    }
    @objc private func textChanged() {
        // Original SwiftUI still owns its target/delegate and query setter.
        // This extra target only revokes retained metadata.
        guard active, !moving, let original, original.controller === self else { return }
        binding?.originalFieldRetired(original)
    }

    private func requestOriginalLayout() { viewIfLoaded?.setNeedsLayout() }

    fileprivate func originalLayout() {
        guard active, !moving, !publishing else { return }
        guard layoutRevision < .max else { binding?.originalFieldRetired(original); return }
        layoutRevision += 1
        publishing = true
        defer { publishing = false }
        let token = attachment
        binding?.originalFieldLayout(controller: self, attachment: token, revision: layoutRevision)
    }

    func evidence() -> NativeComponentEvidence? {
        guard let value = try? snapshot(), value.isActive, value.isFirstResponder,
              value.field.window === value.window,
              let scene = value.window.windowScene,
              scene.activationState == .foregroundActive,
              value.window.isKeyWindow, !value.window.isHidden,
              let sceneID = UIStableID(rawValue: scene.session.persistentIdentifier),
              presentationBelongsToOriginalSearch(value) else { return nil }
        let rect = value.field.convert(value.field.bounds, to: value.window)
        let area = rect.width * rect.height
        guard area.isFinite, area > 0 else { return nil }
        var visible = rect.intersection(value.window.bounds)
        var alpha: CGFloat = 1
        var current: UIView? = value.field
        while let view = current {
            guard !view.isHidden else { return nil }
            alpha *= view.alpha
            if view.clipsToBounds { visible = visible.intersection(view.convert(view.bounds, to: value.window)) }
            if let scroll = view as? UIScrollView {
                guard !scroll.isDragging, !scroll.isDecelerating else { return nil }
                visible = visible.intersection(scroll.convert(scroll.bounds.inset(by: scroll.adjustedContentInset), to: value.window))
            }
            current = view.superview
        }
        guard alpha >= 0.95, !visible.isNull, visible.width * visible.height >= area * 0.98,
              attachment == value.attachment else { return nil }
        return .init(anchor: MaktabahNativeTOCQueryFocusBinding.anchor, sceneID: sceneID, isVisible: true)
    }

    private func presentationBelongsToOriginalSearch(_ value: Snapshot) -> Bool {
        var current = value.window.rootViewController
        while let controller = current {
            if controller.isBeingPresented || controller.isBeingDismissed || controller.transitionCoordinator != nil { return false }
            guard let presented = controller.presentedViewController else { break }
            if presented !== value.controller &&
                !(value.field.isDescendant(of: presented.view) && view.isDescendant(of: presented.view)) { return false }
            current = presented
        }
        return active && !moving && attachment == value.attachment
    }

    private func stale() -> UIRouteError {
        // A released weak original is not an explicit global-retirement call.
        if let original { binding?.originalFieldRetired(original) }
        return UIRouteError(.staleState, "native_toc_query_focus_owner_changed")
    }
}
#endif
