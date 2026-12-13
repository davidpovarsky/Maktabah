#if os(iOS)
import SwiftUI
import UIKit
import OtzariaUIRouting

/// Attach inside the ORIGINAL routing host's environment. This background view
/// observes its window and supplies a default responder when UIKit has no active responder.
@MainActor
struct MaktabahSystemMenuSceneRegistration: UIViewRepresentable {
    @Environment(\.maktabahNativeRoutingSession) private var session
    let manager: iOSNavigationManager

    func makeUIView(context: Context) -> MaktabahSystemMenuRegistrationView {
        let view = MaktabahSystemMenuRegistrationView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.update(manager: manager, session: session)
        return view
    }

    func updateUIView(_ view: MaktabahSystemMenuRegistrationView, context: Context) {
        view.update(manager: manager, session: session)
    }

    static func dismantleUIView(_ view: MaktabahSystemMenuRegistrationView, coordinator: ()) {
        view.menuContext.detach()
    }
}

@MainActor
final class MaktabahSystemMenuRegistrationView: UIView {
    let menuContext = MaktabahSystemMenuContext()
    private var defaultFocusPending = false

    override var canBecomeFirstResponder: Bool { true }

    func update(manager: iOSNavigationManager, session: MaktabahNativeSceneSession?) {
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
                  MaktabahSystemMenuRegistry.context(in: window) === menuContext,
                  MaktabahSystemMenuRegistry.responderWindow() == nil else { return }
            _ = becomeFirstResponder()
        }
    }
}

@MainActor
final class MaktabahSystemMenuContext {
    private(set) var lifetime = UUID()
    private(set) weak var view: UIView?
    private(set) weak var window: UIWindow?
    private(set) weak var manager: iOSNavigationManager?
    private(set) weak var session: MaktabahNativeSceneSession?
    private var actions: [UUID: Task<Void, Never>] = [:]
    private var lastReaderOpenID: UUID?

    func update(view: UIView, manager: iOSNavigationManager, session: MaktabahNativeSceneSession?) {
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
        if window != nil { MaktabahSystemMenuRegistry.register(self) }
    }

    func detach() {
        retire(); view = nil; window = nil; manager = nil; session = nil
    }

    private func retire() {
        actions.values.forEach { $0.cancel() }
        actions.removeAll()
        lastReaderOpenID = nil
        lifetime = UUID()
    }

    func source() -> MaktabahSystemMenuSource? {
        guard let window, let session, let manager,
              view?.window === window,
              MaktabahSystemMenuRegistry.context(in: window) === self,
              session.mounted, session.foreground,
              session.sceneID.rawValue == window.windowScene?.session.persistentIdentifier,
              let observation = try? session.retainOriginalWindowObservation(),
              (try? observation.validate()) === window,
              !BackendCoordinator.shared.isTransitioning else { return nil }
        return MaktabahSystemMenuSource(context: self, manager: manager,
            session: session, window: window, observation: observation)
    }

    /// Tasks belong to this concrete mounted source and are cancelled when it
    /// detaches or the original routing session is replaced.
    func perform(readerOpen: Bool = false, _ operation: @escaping @MainActor () async -> Void) {
        let id = UUID()
        // A tab can become visible before its route releases the scene. Wait
        // for the previous reader action, without blocking other menu commands.
        let previous = readerOpen ? lastReaderOpenID.flatMap { actions[$0] } : nil
        if readerOpen { lastReaderOpenID = id }
        actions[id] = Task { @MainActor [weak self] in
            defer {
                self?.actions.removeValue(forKey: id)
                if self?.lastReaderOpenID == id { self?.lastReaderOpenID = nil }
            }
            if let previous { await previous.value }
            guard !Task.isCancelled else { return }
            await operation()
        }
    }
}

@MainActor
enum MaktabahSystemMenuRegistry {
    private final class Entry {
        weak var context: MaktabahSystemMenuContext?
        init(_ context: MaktabahSystemMenuContext) { self.context = context }
    }
    private static var entries: [ObjectIdentifier: Entry] = [:]

    static func register(_ context: MaktabahSystemMenuContext) {
        entries = entries.filter { $0.value.context?.window != nil }
        entries[ObjectIdentifier(context)] = Entry(context)
    }

    static func context(in window: UIWindow) -> MaktabahSystemMenuContext? {
        let candidates = entries.values.compactMap(\.context).filter {
            $0.window === window && $0.view?.window === window && $0.manager != nil && $0.session != nil
        }
        // A transient duplicate root is not permission to choose one owner.
        guard candidates.count == 1 else { return nil }
        return candidates[0]
    }

    static func focused() -> MaktabahSystemMenuContext? {
        responderWindow().flatMap { context(in: $0) }
    }

    static func responderWindow() -> UIWindow? {
        let probe = MaktabahSystemMenuFocusProbe()
        guard UIApplication.shared.sendAction(#selector(UIWindow.maktabahResolveSystemMenuWindow(_:)),
                                              to: nil, from: probe, for: nil) else { return nil }
        return probe.window
    }
}

@MainActor
final class MaktabahSystemMenuFocusProbe: NSObject {
    weak var window: UIWindow?
}

extension UIWindow {
    /// Only a window handles this probe as UIKit walks the active responder chain.
    @objc func maktabahResolveSystemMenuWindow(_ probe: MaktabahSystemMenuFocusProbe) {
        probe.window = self
    }
}

@MainActor
final class MaktabahSystemMenuSource {
    private weak var context: MaktabahSystemMenuContext?
    private weak var originalManager: iOSNavigationManager?
    private weak var originalSession: MaktabahNativeSceneSession?
    private weak var originalWindow: UIWindow?
    private let lifetime: UUID
    private let observation: MaktabahNativeWindowObservation
    let backend: BackendID
    let generation: UInt64

    init(context: MaktabahSystemMenuContext, manager: iOSNavigationManager,
         session: MaktabahNativeSceneSession, window: UIWindow,
         observation: MaktabahNativeWindowObservation) {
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
              MaktabahSystemMenuRegistry.context(in: window) === context,
              session.mounted, session.foreground,
              window.windowScene?.activationState == .foregroundActive, !window.isHidden,
              (try? observation.validate()) === window,
              coordinator.activeBackendID == backend, coordinator.generation == generation,
              !coordinator.isTransitioning,
              !requireFocus || MaktabahSystemMenuRegistry.focused() === context else { return nil }
        return manager
    }

    func isAvailable(destination: String) -> Bool {
        guard owner() != nil, let session = originalSession,
              let id = UIDestinationID(rawValue: destination) else { return false }
        return (destination == "native.settings" || session.isRootAvailable(id))
            && session.isPresentationReady(for: id)
    }

    func perform(readerOpen: Bool = false,
                 _ operation: @escaping @MainActor (MaktabahSystemMenuSource) async -> Void) {
        guard !readerOpen || !Task.isCancelled, owner(requireFocus: true) != nil, let context else { return }
        context.perform(readerOpen: readerOpen) { [self] in
            guard self.owner(requireFocus: true) != nil else { return }
            await operation(self)
        }
    }
}
#endif
