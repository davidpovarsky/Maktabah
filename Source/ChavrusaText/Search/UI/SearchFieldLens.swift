#if os(iOS)
import SwiftUI
import UIKit

/// The magnifier of a search field travels a small circle without turning
/// while a search runs, and glides back to its place when it ends
/// (owner-approved demo, 2026-12-22; the values are in SearchPlaceholderTiming).
/// Only the icon's layer moves: the text, the cursor and the field stay still.
/// Shared by the main search and the library's search on iPhone and iPad.
@MainActor
final class SearchFieldLens: NSObject {
    private(set) var isSearching = false
    private var reduceMotion = false
    private weak var icon: UIView?
    private var observesLifecycle = false
    private static let key = "maayanot.searching-lens"

    /// True when the state changed.
    @discardableResult
    func setSearching(_ searching: Bool, reduceMotion: Bool, icon: UIView?) -> Bool {
        guard searching != isSearching || reduceMotion != self.reduceMotion || (searching && icon !== self.icon) else { return false }
        if icon !== self.icon { stop(animated: false) }
        self.icon = icon
        isSearching = searching
        self.reduceMotion = reduceMotion
        if SearchPlaceholderTiming.lensMoves(isSearching: searching, reduceMotion: reduceMotion) {
            start()
        } else {
            stop(animated: !reduceMotion)
        }
        return true
    }

    /// Off screen or in the background the icon rests; it moves again when it
    /// comes back while the search is still running.
    func windowChanged(isAttached: Bool) {
        guard isAttached else { stop(animated: false); return }
        observeLifecycle()
        resume()
    }

    private func resume() {
        if SearchPlaceholderTiming.lensMoves(isSearching: isSearching, reduceMotion: reduceMotion) { start() }
    }

    private func start() {
        guard let icon, icon.window != nil else { return }
        observeLifecycle()
        let layer = icon.layer
        layer.removeAnimation(forKey: Self.key)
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
        layer.add(animation, forKey: Self.key)
    }

    /// From wherever it is on its circle back to its place, without a jump.
    private func stop(animated: Bool) {
        guard let layer = icon?.layer, layer.animation(forKey: Self.key) != nil else { return }
        let current = (layer.presentation()?.value(forKeyPath: "transform.translation") as? NSValue)?.cgSizeValue ?? .zero
        layer.removeAnimation(forKey: Self.key)
        guard animated, current != .zero else { return }
        let back = CABasicAnimation(keyPath: "transform.translation")
        back.fromValue = NSValue(cgSize: current)
        back.toValue = NSValue(cgSize: .zero)
        back.duration = SearchPlaceholderTiming.lensReturn
        back.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(back, forKey: Self.key + ".return")
    }

    private func observeLifecycle() {
        guard !observesLifecycle else { return }
        observesLifecycle = true
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(enteredBackground),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(willEnterForeground),
                           name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    @objc private func enteredBackground() { stop(animated: false) }
    @objc private func willEnterForeground() { resume() }
}

/// The magnifier of a field drawn in SwiftUI (the iPad library window).
struct SearchLensIcon: UIViewRepresentable {
    let isSearching: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Icon: UIImageView {
        let lens = SearchFieldLens()
        override func didMoveToWindow() {
            super.didMoveToWindow()
            lens.windowChanged(isAttached: window != nil)
        }
    }

    func makeUIView(context: Context) -> Icon {
        let icon = Icon(image: UIImage(systemName: "magnifyingglass",
                                       withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)))
        icon.contentMode = .center
        icon.isAccessibilityElement = false
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentHuggingPriority(.required, for: .vertical)
        return icon
    }

    func updateUIView(_ icon: Icon, context: Context) {
        icon.lens.setSearching(isSearching, reduceMotion: reduceMotion, icon: icon)
        // Nil is the tint around it, as the main search's magnifier has.
        icon.tintColor = isSearching ? nil : .secondaryLabel
    }
}

/// Moves the magnifier of the system search field above this view (the iPhone
/// library's `.searchable`), which SwiftUI gives no other access to.
struct SystemSearchFieldLens: UIViewControllerRepresentable {
    let isSearching: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.isSearching = isSearching
        controller.reduceMotion = reduceMotion
        controller.apply()
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.isSearching = false
        controller.apply()
    }

    final class Controller: UIViewController {
        var isSearching = false
        var reduceMotion = false
        private let lens = SearchFieldLens()
        private weak var icon: UIView?
        private var restingTint: UIColor?

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            lens.windowChanged(isAttached: true)
            apply()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            lens.windowChanged(isAttached: false)
        }

        func apply() {
            // Once found the icon is kept, so that it can come to rest after this view has left.
            let found = isSearching ? enclosingSearchController()?.searchBar.searchTextField.magnifier ?? icon : icon
            guard let found else { return }
            if icon !== found { icon = found; restingTint = found.tintColor }
            guard lens.setSearching(isSearching, reduceMotion: reduceMotion, icon: found) else { return }
            UIView.animate(withDuration: 0.2) {
                found.tintColor = self.isSearching ? self.view.tintColor : self.restingTint
            }
        }
    }
}

extension UISearchTextField {
    /// Its magnifier: the left view, or, where the system leaves that empty and
    /// draws the icon itself (seen on iOS 27.2), the first picture in the field
    /// that belongs to no button.
    var magnifier: UIView? {
        func picture(in view: UIView) -> UIView? {
            for child in view.subviews where !child.isHidden && !(child is UIControl) {
                if let image = child as? UIImageView, image.image != nil { return image }
                if let found = picture(in: child) { return found }
            }
            return nil
        }
        return leftView ?? picture(in: self)
    }
}

extension UIViewController {
    /// The one search controller of the screen this controller is on, from its
    /// public ancestors only; nil when there is none or more than one.
    func enclosingSearchController() -> UISearchController? {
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
}
#endif
