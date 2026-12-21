import Foundation

/// Join the original outer dismissal with removal of the actual chat child.
/// Retiring a tab has no continuation and does not dismiss the original Sheet.
struct OtzariaHanlinInspectorDismissalState {
    private(set) var closing = false
    private(set) var requiresOuterDismissal = false
    private(set) var outerDismissed = false
    private(set) var childAttached = false
    private var consumed = false

    mutating func attachChild() { childAttached = true }
    mutating func detachChild() { childAttached = false }
    mutating func requestClose(requiresOuter: Bool) {
        closing = true
        requiresOuterDismissal = requiresOuterDismissal || requiresOuter
    }
    mutating func observeOuterDismissal() { outerDismissed = true }
    mutating func takeCompletion() -> Bool? {
        guard closing, !childAttached, !consumed,
              !requiresOuterDismissal || outerDismissed else { return nil }
        consumed = true
        return requiresOuterDismissal
    }
}

#if os(iOS)
import SwiftUI
import UIKit
import TorahInspectorCore
import TorahInspectorUI
import HanlinHostContracts

/// Closures belong to the original Reader workspace, which owns the real Sheet.
/// Reopening uses its normal visibility setter after actual dismissal.
@MainActor
struct OtzariaHanlinInspectorScope {
    let presentationID: UUID
    let validateOriginalSource: () throws -> Void
    let validatePresented: () throws -> Void
    let dismissOriginal: (_ preservingSource: Bool) -> Void
    let reopenOriginal: () throws -> Void
}

/// Retained by the original Reader workspace. No chat, registry or agent is
/// created until a current Kit intention and both actual UIKit mounts exist.
@MainActor
final class OtzariaHanlinInspectorPresenter {
    let id = UUID()
    private weak var sourceView: UIView?
    private var sourcePresentationID: UUID?
    private weak var candidate: OtzariaHanlinInspectorController?
    private weak var owner: OtzariaHanlinChatOwner?
    private var mount: OtzariaHanlinInspectorMount?
    private var attemptedContextID: UUID?

    func observeSource(_ view: UIView, window: UIWindow?, presentationID: UUID) {
        if window == nil {
            guard sourceView === view, sourcePresentationID == presentationID else { return }
            sourceView = nil
        } else {
            sourceView = view
            sourcePresentationID = presentationID
        }
        mount?.nativeMountChanged()
        candidate?.scheduleAdmission()
    }

    func observeCandidate(_ controller: OtzariaHanlinInspectorController) {
        candidate = controller
        controller.scheduleAdmission()
    }

    func admit(_ controller: OtzariaHanlinInspectorController) async {
        guard mount == nil, attemptedContextID != controller.context.id,
              controller.owner.canAdmitInspector,
              sourcePresentationID == controller.scope.presentationID,
              let sourceView, let window = sourceView.window,
              let parent = controller.parent, parent.viewIfLoaded?.window === window,
              controller.viewIfLoaded?.window === window,
              window.windowScene?.activationState == .foregroundActive else { return }
        do {
            try controller.context.validate()
            try controller.validateSource()
            try controller.scope.validateOriginalSource()
            try controller.scope.validatePresented()
        } catch { return }
        // One original factory attempt for this Kit intention; no render retries.
        attemptedContextID = controller.context.id
        let value: OtzariaHanlinInspectorMount
        do {
            value = try OtzariaHanlinInspectorMount(
                presenter: self, owner: controller.owner, controller: controller,
                sourceView: sourceView, window: window
            )
        } catch { controller.showUnavailable(); return }
        mount = value
        owner = controller.owner
        controller.mount = value
        if !(await controller.owner.openInInspector(value)) {
            controller.mount = nil
            release(value)
            controller.showUnavailable()
        }
        controller.renderOriginalChat()
    }

    func contextRetired(_ id: UUID) {
        guard mount?.context.id == id else { return }
        mount?.retireContext()
    }

    func validateMountedContext(_ id: UUID) throws {
        guard let original = mount, original.context.id == id else { throw HanlinHostError.staleContext }
        try original.validateMounted()
        guard mount === original else { throw HanlinHostError.staleContext }
    }

    func outerDidDismiss(presentationID: UUID) {
        guard mount?.scope.presentationID == presentationID else { return }
        mount?.outerDidDismiss()
    }

    func invalidate() {
        owner?.cancelInspectorReopen(presenterID: id)
        mount?.retireContext()
        sourceView = nil
        candidate = nil
    }

    fileprivate func sourceIsMounted(_ view: UIView, presentationID: UUID, window: UIWindow) -> Bool {
        sourceView === view && sourcePresentationID == presentationID && view.window === window
    }

    fileprivate func release(_ value: OtzariaHanlinInspectorMount) {
        if mount === value { mount = nil }
    }
}

@MainActor
final class OtzariaHanlinInspectorMount {
    let context: TorahInspectorAIContext
    let scope: OtzariaHanlinInspectorScope
    let presenterID: UUID
    let sourceKey: Data
    private let validateCapturedSource: () throws -> Void
    private let prepareOriginalTools: @MainActor (HanlinHostSession, OtzariaHanlinHostAdapter) async throws -> Void
    private weak var presenter: OtzariaHanlinInspectorPresenter?
    private weak var owner: OtzariaHanlinChatOwner?
    private weak var controller: OtzariaHanlinInspectorController?
    private weak var admittedParent: UIViewController?
    private final class ControllerIdentity {
        weak var value: UIViewController?
        init(_ value: UIViewController) { self.value = value }
    }
    private let admittedAncestry: [ControllerIdentity]
    private weak var sourceView: UIView?
    private weak var window: UIWindow?
    private weak var scene: UIWindowScene?
    private weak var chatChild: UIViewController?
    private var dismissal = OtzariaHanlinInspectorDismissalState()
    private(set) var completedOuterDismissal = false

    fileprivate init(presenter: OtzariaHanlinInspectorPresenter, owner: OtzariaHanlinChatOwner,
                     controller: OtzariaHanlinInspectorController, sourceView: UIView, window: UIWindow) throws {
        admittedAncestry = try Self.controllerAncestry(from: controller, in: window).map(ControllerIdentity.init)
        self.presenter = presenter; self.owner = owner; self.controller = controller
        self.admittedParent = controller.parent
        self.sourceView = sourceView; self.window = window; self.scene = window.windowScene
        context = controller.context; scope = controller.scope; presenterID = presenter.id
        sourceKey = controller.sourceKey; validateCapturedSource = controller.validateSource
        prepareOriginalTools = controller.prepareOriginalTools
    }

    func installReadOnlyTools(for identity: HanlinHostSession, host: OtzariaHanlinHostAdapter) async throws {
        try validateMounted()
        try await prepareOriginalTools(identity, host)
        try Task.checkCancellation()
        try validateMounted()
    }

    /// The original source can be checked while its Sheet is dismissed. This
    /// does not reuse the retired Kit context or grant the successor authority.
    func validateOriginalSource() throws {
        try validateCapturedSource()
        try scope.validateOriginalSource()
        guard scene?.activationState == .foregroundActive else {
            throw HanlinHostError.staleContext
        }
    }

    func validatesSameSource(as other: OtzariaHanlinInspectorMount) -> Bool {
        presenterID == other.presenterID && sourceKey == other.sourceKey
            && scene != nil && scene === other.scene
    }

    func validateAdmission() throws {
        try context.validate()
        try validateOriginalSource()
        try scope.validatePresented()
        guard !dismissal.closing, let sourceView, let window, let controller, let admittedParent,
              presenter?.sourceIsMounted(sourceView, presentationID: scope.presentationID, window: window) == true,
              controller.parent === admittedParent,
              admittedParent.children.contains(where: { $0 === controller }),
              let parentView = admittedParent.viewIfLoaded,
              let containerView = controller.viewIfLoaded,
              parentView.window === window, containerView.window === window,
              containerView.isDescendant(of: parentView),
              window.windowScene === scene else { throw HanlinHostError.staleContext }
        try validateVisibleAncestors(of: containerView, in: window)
        try validateVisibleAncestors(of: sourceView, in: window)
        let currentAncestry = try Self.controllerAncestry(from: controller, in: window)
        guard currentAncestry.count == admittedAncestry.count,
              zip(currentAncestry, admittedAncestry).allSatisfy({ $0.0 === $0.1.value }) else {
            throw HanlinHostError.staleContext
        }
        // Native/source validators may synchronously replace or retire a scope.
        try context.validate()
        guard !dismissal.closing else { throw HanlinHostError.staleContext }
    }

    func validateMounted() throws {
        try validateAdmission()
        guard let controller, let chatChild,
              chatChild.parent === controller,
              controller.children.contains(where: { $0 === chatChild }),
              let childView = chatChild.viewIfLoaded, let containerView = controller.viewIfLoaded,
              let window, childView.window === window, childView.isDescendant(of: containerView),
              !chatChild.isBeingDismissed, !chatChild.isMovingFromParent else {
            throw HanlinHostError.staleContext
        }
        try validateVisibleAncestors(of: childView, in: window)
        try context.validate()
        guard !dismissal.closing else { throw HanlinHostError.staleContext }
    }

    private func validateVisibleAncestors(of view: UIView, in window: UIWindow) throws {
        var candidate: UIView? = view
        while let current = candidate {
            guard !current.isHidden, current.alpha > 0 else { throw HanlinHostError.staleContext }
            if current === window { return }
            candidate = current.superview
        }
        throw HanlinHostError.staleContext
    }

    /// Follow real containment and, at the original Sheet boundary, its real
    /// modal presenter. A presented hosting controller need not be a root child.
    /// Retaining weak identities detects reparenting inside the same window.
    private static func controllerAncestry(from controller: UIViewController,
                                           in window: UIWindow) throws -> [UIViewController] {
        var result: [UIViewController] = []
        var candidate: UIViewController? = controller
        while let current = candidate {
            guard result.count < 64, !result.contains(where: { $0 === current }),
                  !current.isBeingDismissed, !current.isMovingFromParent else {
                throw HanlinHostError.staleContext
            }
            result.append(current)
            if let parent = current.parent {
                if let navigation = parent as? UINavigationController,
                   navigation.visibleViewController !== current { throw HanlinHostError.staleContext }
                if let tabs = parent as? UITabBarController,
                   tabs.selectedViewController !== current { throw HanlinHostError.staleContext }
                candidate = parent
            } else if current === window.rootViewController {
                return result
            } else if let presenter = current.presentingViewController,
                      presenter.presentedViewController === current {
                candidate = presenter
            } else { throw HanlinHostError.staleContext }
        }
        throw HanlinHostError.staleContext
    }

    /// Actual UIKit detachment invalidates the original authority immediately.
    /// Physical removal and the original writer still complete asynchronously.
    fileprivate func nativeMountChanged() {
        do { try validateAdmission() }
        catch { retireContext() }
    }

    fileprivate func willAttachChild(_ child: UIViewController) {
        dismissal.attachChild()
        chatChild = child
    }

    fileprivate func childDidDetach(_ child: UIViewController) {
        guard chatChild === child, child.parent == nil,
              child.viewIfLoaded?.superview == nil, child.viewIfLoaded?.window == nil else { return }
        chatChild = nil
        dismissal.detachChild()
        finishIfReady()
    }

    func requestClose(dismissOuter: Bool, preservingSource: Bool) {
        dismissal.requestClose(requiresOuter: dismissOuter)
        if dismissOuter { scope.dismissOriginal(preservingSource) }
        controller?.renderOriginalChat()
        finishIfReady()
    }

    func retireContext() {
        owner?.retireInspectorContext(contextID: context.id)
    }

    fileprivate func outerDidDismiss() {
        dismissal.observeOuterDismissal()
        // A swipe may finish before SwiftUI retires the Kit child.
        owner?.retireInspectorContext(contextID: context.id)
        controller?.renderOriginalChat()
        finishIfReady()
    }

    private func finishIfReady() {
        guard let requiresOuter = dismissal.takeCompletion() else { return }
        completedOuterDismissal = requiresOuter && dismissal.outerDismissed
        owner?.inspectorMountFinished(self, afterOuterDismissal: requiresOuter)
    }

    func release() { presenter?.release(self) }

    func reopenOriginal() throws {
        try validateOriginalSource()
        guard completedOuterDismissal else { throw HanlinHostError.staleContext }
        try scope.reopenOriginal()
    }
}

/// This view hosts the ORIGINAL OtzariaHanlinChatView and its ORIGINAL session.
/// It does not inspect source text, start a model turn or request read consent.
struct OtzariaHanlinInspectorChat: UIViewControllerRepresentable {
    let owner: OtzariaHanlinChatOwner
    let presenter: OtzariaHanlinInspectorPresenter
    let context: TorahInspectorAIContext
    let scope: OtzariaHanlinInspectorScope
    let sourceKey: Data
    let validateSource: @MainActor () throws -> Void
    let prepareOriginalTools: @MainActor (HanlinHostSession, OtzariaHanlinHostAdapter) async throws -> Void
    // Observation of the existing owner drives native child replacement.
    let presentation: OtzariaHanlinChatSession?
    let isPresented: Bool
    let canAdmit: Bool

    func makeUIViewController(context: Context) -> OtzariaHanlinInspectorController {
        OtzariaHanlinInspectorController(owner: owner, presenter: presenter, context: self.context,
            scope: scope, sourceKey: sourceKey, validateSource: validateSource,
            prepareOriginalTools: prepareOriginalTools)
    }
    func updateUIViewController(_ controller: OtzariaHanlinInspectorController, context: Context) {
        controller.renderOriginalChat()
        presenter.observeCandidate(controller)
    }
    static func dismantleUIViewController(_ controller: OtzariaHanlinInspectorController, coordinator: ()) {
        controller.retire()
    }
}

@MainActor
final class OtzariaHanlinInspectorController: UIViewController {
    let owner: OtzariaHanlinChatOwner
    let presenter: OtzariaHanlinInspectorPresenter
    let context: TorahInspectorAIContext
    let scope: OtzariaHanlinInspectorScope
    let sourceKey: Data
    let validateSource: () throws -> Void
    let prepareOriginalTools: @MainActor (HanlinHostSession, OtzariaHanlinHostAdapter) async throws -> Void
    fileprivate var mount: OtzariaHanlinInspectorMount?
    private var child: UIHostingController<OtzariaHanlinChatView>?
    private var childSessionID: UUID?
    private var admissionTask: Task<Void, Never>?
    private var unavailableLabel: UILabel?
    private var retired = false

    init(owner: OtzariaHanlinChatOwner, presenter: OtzariaHanlinInspectorPresenter,
         context: TorahInspectorAIContext, scope: OtzariaHanlinInspectorScope,
         sourceKey: Data, validateSource: @escaping () throws -> Void,
         prepareOriginalTools: @escaping @MainActor (HanlinHostSession, OtzariaHanlinHostAdapter) async throws -> Void) {
        self.owner = owner; self.presenter = presenter; self.context = context
        self.scope = scope; self.sourceKey = sourceKey; self.validateSource = validateSource
        self.prepareOriginalTools = prepareOriginalTools
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("Use the original Inspector factory.") }

    override func loadView() {
        let value = OtzariaHanlinInspectorContainerView()
        value.backgroundColor = .clear
        value.windowChanged = { [weak self] in
            self?.mount?.nativeMountChanged()
            self?.scheduleAdmission()
        }
        view = value
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        scheduleAdmission()
    }
    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        if parent == nil, isViewLoaded { retire() }
        else {
            mount?.nativeMountChanged()
            scheduleAdmission()
        }
    }

    func scheduleAdmission() {
        guard !retired, admissionTask == nil else { return }
        admissionTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.admissionTask = nil }
            guard !self.retired else { return }
            if self.mount == nil { await self.presenter.admit(self) }
            guard !self.retired, !Task.isCancelled else { return }
            self.renderOriginalChat()
        }
    }

    func renderOriginalChat() {
        guard !retired, owner.inspectorContextID == context.id,
              owner.isPresented, let session = owner.presentation, let mount else {
            removeOriginalChild()
            return
        }
        guard childSessionID != session.id else { return }
        removeOriginalChild()
        do { try mount.validateAdmission() } catch { return }
        unavailableLabel?.removeFromSuperview(); unavailableLabel = nil
        let original = UIHostingController(rootView: OtzariaHanlinChatView(session: session, owner: owner))
        mount.willAttachChild(original)
        child = original; childSessionID = session.id
        addChild(original)
        original.view.backgroundColor = .clear
        original.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(original.view)
        NSLayoutConstraint.activate([
            original.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            original.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            original.view.topAnchor.constraint(equalTo: view.topAnchor),
            original.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        original.didMove(toParent: self)
        // Reentrant native lifecycle callbacks may have revoked the owner.
        guard owner.isPresented, owner.inspectorContextID == context.id else {
            removeOriginalChild(); return
        }
    }

    fileprivate func showUnavailable() {
        guard !retired, unavailableLabel == nil else { return }
        let label = UILabel()
        label.text = String(localized: "\(MaayanotName.studyChat.text) could not open for this source. Choose another tool and try AI again.")
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0; label.textAlignment = .center
        label.textColor = .secondaryLabel
        label.accessibilityIdentifier = "otzaria-hanlin-inspector-unavailable"
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        unavailableLabel = label
    }

    private func removeOriginalChild() {
        guard let child else { return }
        // Clear the local slot before the callback so reentrant rendering cannot
        // recursively remove the same controller. The mount still records it as
        // attached until UIKit proves physical removal below.
        self.child = nil; childSessionID = nil
        // Synchronous authority revoke precedes the first physical removal.
        mount?.retireContext()
        let detach: () -> Void = { [self, child] in
            // A native connection/settings sheet belongs to this original
            // child too. Do not acknowledge detachment while it still presents.
            guard child.presentedViewController == nil else { return }
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
            mount?.childDidDetach(child)
        }
        if let presented = child.presentedViewController {
            presented.dismiss(animated: false, completion: detach)
        } else { detach() }
    }

    func retire() {
        guard !retired else { return }
        retired = true
        admissionTask?.cancel(); admissionTask = nil
        mount?.retireContext()
        removeOriginalChild()
    }
}

private final class OtzariaHanlinInspectorContainerView: UIView {
    var windowChanged: (() -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        windowChanged?()
    }
}
#endif
