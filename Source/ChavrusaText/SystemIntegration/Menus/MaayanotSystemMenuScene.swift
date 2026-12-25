#if os(iOS)
import SwiftUI
import UIKit
import OtzariaUIRouting

/// Attach inside the ORIGINAL routing host's environment. This background view
/// observes its window and supplies a default responder when UIKit has no active responder.
@MainActor
struct MaayanotSystemMenuSceneRegistration: UIViewRepresentable {
    @Environment(\.maayanotNativeRoutingSession) private var session
    let manager: iOSNavigationManager

    func makeUIView(context: Context) -> MaayanotSystemMenuRegistrationView {
        let view = MaayanotSystemMenuRegistrationView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.update(manager: manager, session: session)
        return view
    }

    func updateUIView(_ view: MaayanotSystemMenuRegistrationView, context: Context) {
        view.update(manager: manager, session: session)
    }

    static func dismantleUIView(_ view: MaayanotSystemMenuRegistrationView, coordinator: ()) {
        view.menuContext.detach()
    }
}

@MainActor
final class MaayanotSystemMenuRegistrationView: UIView {
    let menuContext = MaayanotSystemMenuContext()
    private var defaultFocusPending = false

    override var canBecomeFirstResponder: Bool { true }

    /// An empty input view: iOS gives an opened menu a typing helper over the first responder, and with this
    /// plain view holding it the software keyboard came up over the reader when its menu was opened.
    private let noKeyboard = UIView()
    override var inputView: UIView? { noKeyboard }

    func update(manager: iOSNavigationManager, session: MaayanotNativeSceneSession?) {
        menuContext.update(view: self, manager: manager, session: session)
        scheduleDefaultFocus()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        menuContext.windowDidChange(self)

        let center = NotificationCenter.default
        center.removeObserver(self, name: UIWindow.didBecomeKeyNotification, object: nil)
        center.removeObserver(self, name: UIScene.didActivateNotification, object: nil)
        guard let window else { return }
        center.addObserver(self, selector: #selector(windowBecameActive(_:)),
                           name: UIWindow.didBecomeKeyNotification, object: window)
        if let scene = window.windowScene {
            center.addObserver(self, selector: #selector(windowBecameActive(_:)),
                               name: UIScene.didActivateNotification, object: scene)
        }
        scheduleDefaultFocus()
    }

    @objc private func windowBecameActive(_ notification: Notification) {
        scheduleDefaultFocus()
    }

    private func scheduleDefaultFocus() {
        guard !defaultFocusPending, window != nil else { return }
        defaultFocusPending = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { defaultFocusPending = false }
            guard let window, window.isKeyWindow,
                  window.windowScene?.activationState == .foregroundActive,
                  MaayanotSystemMenuRegistry.context(in: window) === menuContext,
                  MaayanotSystemMenuRegistry.responderWindow() == nil else { return }
            _ = becomeFirstResponder()
        }
    }
}

@MainActor
final class MaayanotSystemMenuContext {
    private(set) var lifetime = UUID()
    private(set) weak var view: UIView?
    private(set) weak var window: UIWindow?
    private(set) weak var manager: iOSNavigationManager?
    private(set) weak var session: MaayanotNativeSceneSession?
    private var actions: [UUID: Task<Void, Never>] = [:]

    func update(view: UIView, manager: iOSNavigationManager, session: MaayanotNativeSceneSession?) {
        if self.view !== view || self.manager !== manager || self.session !== session {
            retire()
            self.view = view; self.manager = manager; self.session = session
        }
        windowDidChange(view)
    }

    func windowDidChange(_ view: UIView) {
        guard self.view === view, self.window !== view.window else { return }
        retire()
        window = view.window
        if window != nil { MaayanotSystemMenuRegistry.register(self) }
    }

    func detach() {
        retire(); view = nil; window = nil; manager = nil; session = nil
    }

    private func retire() {
        actions.values.forEach { $0.cancel() }
        actions.removeAll()
        lifetime = UUID()
    }

    func source() -> MaayanotSystemMenuSource? {
        guard let window, let session, let manager,
              view?.window === window,
              MaayanotSystemMenuRegistry.context(in: window) === self,
              session.mounted, session.foreground,
              session.sceneID.rawValue == window.windowScene?.session.persistentIdentifier,
              let observation = try? session.retainOriginalWindowObservation(),
              (try? observation.validate()) === window,
              !BackendCoordinator.shared.isTransitioning else { return nil }
        return MaayanotSystemMenuSource(context: self, manager: manager,
            session: session, window: window, observation: observation)
    }

    /// Tasks belong to this concrete mounted source and are cancelled when it
    /// detaches or the original routing session is replaced.
    func perform(_ operation: @escaping @MainActor () async -> Void) {
        let id = UUID()
        actions[id] = Task { @MainActor [weak self] in
            defer { self?.actions.removeValue(forKey: id) }
            guard !Task.isCancelled else { return }
            await operation()
        }
    }
}

@MainActor
enum MaayanotSystemMenuRegistry {
    private final class Entry {
        weak var context: MaayanotSystemMenuContext?
        init(_ context: MaayanotSystemMenuContext) { self.context = context }
    }
    private static var entries: [ObjectIdentifier: Entry] = [:]

    static func register(_ context: MaayanotSystemMenuContext) {
        entries = entries.filter { $0.value.context?.window != nil }
        entries[ObjectIdentifier(context)] = Entry(context)
    }

    static func context(in window: UIWindow) -> MaayanotSystemMenuContext? {
        let candidates = entries.values.compactMap(\.context).filter {
            $0.window === window && $0.view?.window === window && $0.manager != nil && $0.session != nil
        }
        // A transient duplicate root is not permission to choose one owner.
        guard candidates.count == 1 else { return nil }
        return candidates[0]
    }

    static func focused() -> MaayanotSystemMenuContext? {
        responderWindow().flatMap { context(in: $0) }
    }

    static func responderWindow() -> UIWindow? {
        let probe = MaayanotSystemMenuFocusProbe()
        guard UIApplication.shared.sendAction(#selector(UIWindow.maayanotResolveSystemMenuWindow(_:)),
                                              to: nil, from: probe, for: nil) else { return nil }
        return probe.window
    }
}

@MainActor
final class MaayanotSystemMenuFocusProbe: NSObject {
    weak var window: UIWindow?
}

extension UIWindow {
    /// Only a window handles this probe as UIKit walks the active responder chain.
    @objc func maayanotResolveSystemMenuWindow(_ probe: MaayanotSystemMenuFocusProbe) {
        probe.window = self
    }
}

@MainActor
final class MaayanotSystemMenuSource {
    private weak var context: MaayanotSystemMenuContext?
    private weak var originalManager: iOSNavigationManager?
    private weak var originalSession: MaayanotNativeSceneSession?
    private weak var originalWindow: UIWindow?
    private let lifetime: UUID
    private let observation: MaayanotNativeWindowObservation
    let backend: BackendID
    let generation: UInt64

    init(context: MaayanotSystemMenuContext, manager: iOSNavigationManager,
         session: MaayanotNativeSceneSession, window: UIWindow,
         observation: MaayanotNativeWindowObservation) {
        self.context = context; originalManager = manager; originalSession = session
        originalWindow = window; lifetime = context.lifetime; self.observation = observation
        backend = BackendCoordinator.shared.activeBackendID
        generation = BackendCoordinator.shared.generation
    }

    func owner(requireFocus: Bool = false) -> iOSNavigationManager? {
        let coordinator = BackendCoordinator.shared
        guard let context, let manager = originalManager, let session = originalSession,
              let window = originalWindow,
              context.lifetime == lifetime, context.manager === manager,
              context.session === session, context.window === window, context.view?.window === window,
              MaayanotSystemMenuRegistry.context(in: window) === context,
              session.mounted, session.foreground,
              window.windowScene?.activationState == .foregroundActive, !window.isHidden,
              (try? observation.validate()) === window,
              coordinator.activeBackendID == backend, coordinator.generation == generation,
              !coordinator.isTransitioning,
              !requireFocus || MaayanotSystemMenuRegistry.focused() === context else { return nil }
        return manager
    }

    func isAvailable(destination: String) -> Bool {
        guard owner() != nil, let session = originalSession,
              let id = UIDestinationID(rawValue: destination) else { return false }
        return (destination == "native.settings" || session.isRootAvailable(id))
            && session.isPresentationReady(for: id)
    }

    func perform(_ operation: @escaping @MainActor (MaayanotSystemMenuSource) async -> Void) {
        guard owner(requireFocus: true) != nil, let context else { return }
        context.perform { [self] in
            guard self.owner(requireFocus: true) != nil else { return }
            await operation(self)
        }
    }
}
#endif
