#if os(iOS) && !MAKTABAH_EXTENSION
import UIKit

/// The opening: the four books of the app's icon land on the shelf, once per full launch.
///
/// It stands in a window of its own above the app, so no screen of the original changes for it.
/// The app prepares the library behind it at the same time. The movement is Core Animation, which
/// keeps running while that work holds the main thread.
///
/// It does not play when the app returns from the background, or when something else than the icon
/// opened the app (a link, a widget, a notification, a shortcut): then only the launch screen's
/// colour stays until the library is ready. Tests launch the app with arguments and see nothing of
/// it, unless `-MaayanotOpening` is one of them.
@MainActor
final class MaayanotOpening {
    static let shared = MaayanotOpening()

    enum Timing {
        /// From entering the foreground until the launch screen has given way to the first frame.
        static let lead: CFTimeInterval = 0.3
        /// The books and the name are at rest.
        static let books: CFTimeInterval = 1.0
        static let hold: CFTimeInterval = 0.25
        static let fade: CFTimeInterval = 0.3
        /// Only now is it said that the library is being prepared.
        static let message: CFTimeInterval = 1.6
        /// The app's own screen tells the rest, whatever is still going on.
        static let limit: CFTimeInterval = 6
        static let reducedMotion: CFTimeInterval = 0.5
    }

    private var window: UIWindow?
    private var opensDirectly = false
    private var used = false
    private var started = false
    private var shownLongEnough = false
    private var libraryIsChecking = true

    /// Called once, before the first scene connects.
    func install(arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard Self.isWanted(arguments: arguments) else { return }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(sceneWillConnect), name: UIScene.willConnectNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneWillEnterForeground), name: UIScene.willEnterForegroundNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneLeft), name: UIScene.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneLeft), name: UIScene.didDisconnectNotification, object: nil)
    }

    static func isWanted(arguments: [String]) -> Bool {
        arguments.count <= 1 || arguments.contains("-MaayanotOpening")
    }

    /// The person asked for one thing and should get it at once. A scene connects before it enters the foreground,
    /// where the opening begins.
    func sceneConnects(_ options: UIScene.ConnectionOptions) {
        if !options.urlContexts.isEmpty || !options.userActivities.isEmpty
            || options.notificationResponse != nil || options.shortcutItem != nil {
            opensDirectly = true
        }
    }

    /// The first screen's own state: the opening leaves once the library is checked.
    func libraryChecking(_ checking: Bool) {
        libraryIsChecking = checking
        leaveIfReady()
    }

    @objc private func sceneWillConnect(_ notification: Notification) {
        guard !used, let scene = notification.object as? UIWindowScene,
              scene.session.role == .windowApplication else { return }
        used = true
        let window = MaayanotOpeningWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        window.rootViewController = MaayanotOpeningController { [weak self] in self?.leave() }
        window.isHidden = false
        self.window = window
    }

    /// Not on activation: the app prepares the library before UIKit announces that, on this thread.
    @objc private func sceneWillEnterForeground(_ notification: Notification) {
        guard !started, let window, window.windowScene === notification.object as? UIWindowScene else { return }
        started = true
        window.layoutIfNeeded()
        let style: MaayanotOpeningView.Style = opensDirectly ? .colourOnly
            : UIAccessibility.isReduceMotionEnabled ? .still : .moving
        (window.rootViewController as? MaayanotOpeningController)?.books.play(style)
        // The movement reaches the render server before the library work takes this thread.
        CATransaction.flush()
        let shown = switch style {
        case .colourOnly: 0.0
        case .still: Timing.lead + Timing.reducedMotion + Timing.hold
        case .moving: Timing.lead + Timing.books + Timing.hold
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + shown) { [weak self] in
            self?.shownLongEnough = true
            self?.leaveIfReady()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Timing.limit) { [weak self] in self?.leave() }
    }

    @objc private func sceneLeft(_ notification: Notification) {
        guard let window, window.windowScene === notification.object as? UIWindowScene else { return }
        remove()
    }

    private func leaveIfReady() {
        if shownLongEnough, !libraryIsChecking { leave() }
    }

    private func leave() {
        guard let window else { return }
        window.isUserInteractionEnabled = false
        UIView.animate(withDuration: Timing.fade, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
            window.alpha = 0
        } completion: { [weak self] _ in
            self?.remove()
        }
    }

    private func remove() {
        window?.isHidden = true
        window?.windowScene = nil
        window = nil
    }
}

extension AppDelegate {
    /// UIKit asks this only about a new scene session. For one that it saved, what opened the app is known to the
    /// scene delegate alone.
    @objc(application:configurationForConnectingSceneSession:options:)
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        MaayanotOpening.shared.sceneConnects(options)
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        if session.role == .windowApplication { configuration.delegateClass = MaayanotOpeningSceneDelegate.self }
        return configuration
    }
}

/// Only tells the opening what opened the app.
final class MaayanotOpeningSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        MaayanotOpening.shared.sceneConnects(options)
    }
}

/// Never takes the keyboard or the key status from the app's own window.
private final class MaayanotOpeningWindow: UIWindow {
    override var canBecomeKey: Bool { false }
}

private final class MaayanotOpeningController: UIViewController {
    let books = MaayanotOpeningView()
    private let skip: () -> Void

    init(skip: @escaping () -> Void) {
        self.skip = skip
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() { view = books }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { skip() }
}

/// The icon's four books, drawn on its own 512-point square, with the app's name below them.
final class MaayanotOpeningView: UIView {
    enum Style { case moving, still, colourOnly }

    /// Also the launch screen's colour (`LaunchScreen.storyboard`), so the two meet without a flash.
    static let launchColor = UIColor(red: 0x96 / 255, green: 0x23 / 255, blue: 0x42 / 255, alpha: 1)

    private struct Book {
        let x, y, height: CGFloat
        var lean: CGFloat = 0
    }

    private static let bookWidth: CGFloat = 76
    private static let books = [
        Book(x: 61, y: 118, height: 318), Book(x: 152, y: 77, height: 359),
        Book(x: 243, y: 108, height: 328), Book(x: 384, y: 132, height: 298, lean: -12 * .pi / 180),
    ]

    private let paper = CAGradientLayer()
    private let shelf = CALayer()
    private let name = UILabel()
    private let message = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Self.launchColor
        accessibilityElementsHidden = true
        paper.colors = [UIColor(red: 0.76, green: 0.227, blue: 0.361, alpha: 1).cgColor,
                        UIColor(red: 0.42, green: 0.051, blue: 0.157, alpha: 1).cgColor]
        paper.startPoint = .zero
        paper.endPoint = CGPoint(x: 0.6, y: 1)
        layer.addSublayer(paper)
        shelf.bounds = CGRect(x: 0, y: 0, width: 512, height: 512)
        Self.books.forEach { shelf.addSublayer(Self.layer(for: $0)) }
        layer.addSublayer(shelf)
        // Nothing of the picture may show before its movement.
        paper.opacity = 0
        shelf.opacity = 0
        name.alpha = 0
        name.text = MaayanotName.appName.text
        message.text = String(localized: .Library.preparingLibrary)
        for label in [name, message] {
            label.textColor = .white
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            addSubview(label)
        }
        message.font = .preferredFont(forTextStyle: .callout)
        message.alpha = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The book stands on its foot, so that it can lean from there. Its place is the outer layer's.
    private static func layer(for book: Book) -> CALayer {
        let place = CALayer()
        place.frame = CGRect(x: book.x, y: book.y, width: bookWidth, height: book.height)
        let cover = CAGradientLayer()
        cover.bounds = place.bounds
        cover.anchorPoint = CGPoint(x: 0.5, y: 1)
        cover.position = CGPoint(x: bookWidth / 2, y: book.height)
        cover.cornerRadius = 13
        cover.colors = [UIColor(red: 0.969, green: 0.882, blue: 0.902, alpha: 1).cgColor,
                        UIColor(red: 0.812, green: 0.596, blue: 0.655, alpha: 1).cgColor]
        cover.shadowColor = UIColor.black.cgColor
        cover.shadowOpacity = 0.22
        cover.shadowRadius = 9
        cover.shadowOffset = CGSize(width: 0, height: 8)
        cover.shadowPath = CGPath(roundedRect: cover.bounds, cornerWidth: 13, cornerHeight: 13, transform: nil)
        for y in [38, 62, book.height - 70, book.height - 46] {
            let band = CALayer()
            band.frame = CGRect(x: 9, y: y, width: 58, height: 11)
            band.backgroundColor = UIColor(red: 0.49, green: 0.106, blue: 0.227, alpha: 0.53).cgColor
            cover.addSublayer(band)
        }
        cover.transform = CATransform3DMakeRotation(book.lean, 0, 0, 1)
        place.addSublayer(cover)
        return place
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        paper.frame = bounds
        let side = min(min(bounds.width, bounds.height) * 0.62, 340)
        let centre = CGPoint(x: bounds.midX, y: bounds.midY - side * 0.1)
        shelf.position = centre
        shelf.transform = CATransform3DMakeScale(side / 512, side / 512, 1)
        CATransaction.commit()
        name.font = .systemFont(ofSize: side * 0.16, weight: .bold)
        name.frame = CGRect(x: 20, y: centre.y + side * 0.42, width: bounds.width - 40, height: side * 0.24)
        message.frame = CGRect(x: 20, y: name.frame.maxY, width: bounds.width - 40, height: 32)
    }

    func play(_ style: Style) {
        typealias Timing = MaayanotOpening.Timing
        let start = CACurrentMediaTime() + Timing.lead
        appear(message.layer, at: start + Timing.message, over: 0.3)
        guard style != .colourOnly else { return }
        appear(paper, at: start - 0.1, over: 0.25)
        if style == .still {
            appear(shelf, at: start, over: 0.3)
            appear(name.layer, at: start, over: 0.3)
            return
        }
        appear(shelf, at: start, over: 0)
        appear(name.layer, at: start + 0.72, over: 0.28)
        // From above the top edge, in the shelf's own units.
        let scale = max(shelf.transform.m11, 0.01)
        let top = (shelf.position.y - 256 * scale) / scale
        for (index, place) in (shelf.sublayers ?? []).enumerated() {
            let book = Self.books[index]
            let fall = CASpringAnimation(perceptualDuration: 0.36, bounce: 0.22)
            fall.keyPath = "transform.translation.y"
            fall.fromValue = -(top + book.y + book.height + 40)
            fall.toValue = 0
            play(fall, on: place, at: start + Double(index) * 0.14)
            guard book.lean != 0, let cover = place.sublayers?.first else { continue }
            let lean = CASpringAnimation(perceptualDuration: 0.3, bounce: 0.3)
            lean.keyPath = "transform.rotation.z"
            lean.fromValue = 0
            lean.toValue = book.lean
            play(lean, on: cover, at: start + 0.6)
        }
    }

    private func play(_ spring: CASpringAnimation, on layer: CALayer, at time: CFTimeInterval) {
        spring.duration = spring.settlingDuration
        spring.beginTime = layer.convertTime(time, from: nil)
        spring.fillMode = .backwards
        layer.add(spring, forKey: spring.keyPath)
    }

    /// Hidden until then, and there to stay.
    private func appear(_ layer: CALayer, at time: CFTimeInterval, over duration: CFTimeInterval) {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 0
        animation.toValue = 1
        animation.duration = max(duration, 0.01)
        animation.beginTime = layer.convertTime(time, from: nil)
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: "appear")
    }
}
#endif
