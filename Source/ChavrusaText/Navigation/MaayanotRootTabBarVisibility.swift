import Combine
import SwiftUI
import UIKit

extension UITabBarController {
    /// Finds the first root UITabBarController in `controller`'s hierarchy.
    static func maayanotFirst(in controller: UIViewController) -> UITabBarController? {
        if let tab = controller as? UITabBarController { return tab }
        for child in controller.children {
            if let found = maayanotFirst(in: child) { return found }
        }
        if let presented = controller.presentedViewController {
            return maayanotFirst(in: presented)
        }
        return nil
    }
}

/// Shared coordinator telling every tab when the Reader asks for the root tab bar
/// and root TabView sidebar to stay hidden (same pattern as Asufa/Yuedu on iOS 26/27).
@MainActor
final class MaayanotRootTabBarVisibility: ObservableObject {
    @Published private(set) var isTabBarHidden = false
    private var hidingRequests: Set<UUID> = []

    func setRequest(_ id: UUID, hidesTabBar: Bool) {
        if hidesTabBar {
            hidingRequests.insert(id)
        } else {
            hidingRequests.remove(id)
        }
        let hidden = !hidingRequests.isEmpty
        if hidden != isTabBarHidden { isTabBarHidden = hidden }
    }

    @Published private(set) var isSidebarKeptAway = false
    private var sidebarRequests: Set<UUID> = []

    func setSidebarRequest(_ id: UUID, keepsSidebarAway: Bool) {
        if keepsSidebarAway {
            sidebarRequests.insert(id)
        } else {
            sidebarRequests.remove(id)
        }
        let keptAway = !sidebarRequests.isEmpty
        if keptAway != isSidebarKeptAway { isSidebarKeptAway = keptAway }
    }
}

private struct MaayanotRootTabBarVisibilityKey: EnvironmentKey {
    static let defaultValue: MaayanotRootTabBarVisibility? = nil
}

extension EnvironmentValues {
    var maayanotRootTabBarVisibility: MaayanotRootTabBarVisibility? {
        get { self[MaayanotRootTabBarVisibilityKey.self] }
        set { self[MaayanotRootTabBarVisibilityKey.self] = newValue }
    }
}

/// Placed in `.background` behind every tab so background tab updates never
/// flash the root tab bar back over an active Reader.
struct MaayanotRootTabBarHider: View {
    @ObservedObject var visibility: MaayanotRootTabBarVisibility

    var body: some View {
        if visibility.isTabBarHidden {
            Color.clear
                .toolbar(.hidden, for: .tabBar)
        }
    }
}

private struct MaayanotRootTabBarHidingModifier: ViewModifier {
    let hidesTabBar: Bool
    @Environment(\.maayanotRootTabBarVisibility) private var rootTabBar
    @State private var requestID = UUID()
    @State private var isOnScreen = false

    func body(content: Content) -> some View {
        content
            .background {
                if hidesTabBar {
                    Color.clear
                        .toolbar(.hidden, for: .tabBar)
                }
            }
            .onAppear {
                isOnScreen = true
                rootTabBar?.setRequest(requestID, hidesTabBar: hidesTabBar)
            }
            .onDisappear {
                isOnScreen = false
                rootTabBar?.setRequest(requestID, hidesTabBar: false)
            }
            .onChange(of: hidesTabBar) { _, hides in
                guard isOnScreen else { return }
                rootTabBar?.setRequest(requestID, hidesTabBar: hides)
            }
    }
}

private struct MaayanotRootTabSidebarKeptAwayModifier: ViewModifier {
    let keepsAway: Bool
    @Environment(\.maayanotRootTabBarVisibility) private var rootTabBar
    @State private var requestID = UUID()
    @State private var isOnScreen = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                isOnScreen = true
                rootTabBar?.setSidebarRequest(requestID, keepsSidebarAway: keepsAway)
            }
            .onDisappear {
                isOnScreen = false
                rootTabBar?.setSidebarRequest(requestID, keepsSidebarAway: false)
            }
            .onChange(of: keepsAway) { _, away in
                guard isOnScreen else { return }
                rootTabBar?.setSidebarRequest(requestID, keepsSidebarAway: away)
            }
    }
}

extension View {
    func maayanotHidesRootTabBar(_ hides: Bool = true) -> some View {
        modifier(MaayanotRootTabBarHidingModifier(hidesTabBar: hides))
    }

    func maayanotKeepsRootTabSidebarAway(_ keepsAway: Bool = true) -> some View {
        modifier(MaayanotRootTabSidebarKeptAwayModifier(keepsAway: keepsAway))
    }
}

/// Prevents the root TabView's sidebar from sliding over an active Reader
/// on iPadOS 18-27, and restores it cleanly when leaving the Reader.
struct MaayanotRootTabSidebarGate: View {
    @ObservedObject var visibility: MaayanotRootTabBarVisibility

    var body: some View {
        if #available(iOS 18.0, *) {
            Representable(keepsSidebarAway: visibility.isSidebarKeptAway)
                .frame(width: 0, height: 0)
        }
    }

    @available(iOS 18.0, *)
    private struct Representable: UIViewRepresentable {
        let keepsSidebarAway: Bool

        func makeUIView(context: Context) -> GateView { GateView() }

        func updateUIView(_ view: GateView, context: Context) {
            view.keepsSidebarAway = keepsSidebarAway
        }
    }

    @available(iOS 18.0, *)
    final class GateView: UIView {
        var keepsSidebarAway = false {
            didSet { if keepsSidebarAway != oldValue { apply() } }
        }

        private var modeToRestore: UITabBarController.Mode?
        private var reopensSidebar = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            let desired = keepsSidebarAway
            DispatchQueue.main.async { [weak self] in
                guard let self, self.keepsSidebarAway == desired,
                      let root = self.window?.rootViewController,
                      let tabs = UITabBarController.maayanotFirst(in: root) else { return }
                self.applyNow(to: tabs, keepsSidebarAway: desired)
            }
        }

        private func applyNow(to tabs: UITabBarController, keepsSidebarAway: Bool) {
            if #available(iOS 27.0, *) {
                if keepsSidebarAway {
                    guard modeToRestore == nil, tabs.mode != .tabBar else { return }
                    modeToRestore = tabs.mode
                    tabs.mode = .tabBar
                } else if let mode = modeToRestore {
                    modeToRestore = nil
                    tabs.mode = mode
                }
            } else {
                guard tabs.viewIfLoaded?.window != nil else { return }
                if keepsSidebarAway {
                    guard !reopensSidebar, !tabs.sidebar.isHidden else { return }
                    reopensSidebar = true
                    tabs.sidebar.isHidden = true
                } else if reopensSidebar {
                    reopensSidebar = false
                    tabs.sidebar.isHidden = false
                }
            }
        }
    }
}

/// Tracks whether the native `.sidebarAdaptable` TabView sidebar is currently open,
/// scoping secondary `TabSection`s to the sidebar's lifetime so they never leak into
/// the closed top tab strip.
struct MaayanotSidebarPlacementReader: UIViewRepresentable {
    @Binding var presented: Bool

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.placement = $presented
    }

    final class Probe: UIView {
        var placement: Binding<Bool>?

        override func willMove(toWindow next: UIWindow?) {
            super.willMove(toWindow: next)
            guard let sceneWindow = next ?? window, let placement else { return }
            DispatchQueue.main.async { [weak sceneWindow] in
                guard let root = sceneWindow?.rootViewController,
                      let tabs = UITabBarController.maayanotFirst(in: root) else { return }
                let visible: Bool
                if #available(iOS 18.0, *) {
                    visible = !tabs.sidebar.isHidden
                } else {
                    visible = false
                }
                if placement.wrappedValue != visible {
                    placement.wrappedValue = visible
                }
            }
        }
    }
}
