import Foundation

// Explicit UI dispatch ports. These are not UIKit or MiniApps runtime tests.
@MainActor final class UIScene: NSObject {
    static let willDeactivateNotification = Notification.Name("UISceneWillDeactivateNotification")
    static let didDisconnectNotification = Notification.Name("UISceneDidDisconnectNotification")
}
@MainActor final class UIWindow: NSObject {
    static let didResignKeyNotification = Notification.Name("UIWindowDidResignKeyNotification")
    static let didBecomeHiddenNotification = Notification.Name("UIWindowDidBecomeHiddenNotification")
    var windowScene: UIScene?
    init(scene: UIScene?) { windowScene = scene }
}
@MainActor final class UITextView: NSObject {
    var window: UIWindow?
    var selectedRange = NSRange(location: 2, length: 3)
    init(window: UIWindow?) { self.window = window }
}
@MainActor final class UIImage {
    init(systemName: String) {}
}
@MainActor final class UIAction {
    struct Identifier { let rawValue: String; init(_ value: String) { rawValue = value } }
    let handler: @MainActor (UIAction) -> Void
    init(title: String, image: UIImage?, identifier: Identifier,
         handler: @escaping @MainActor (UIAction) -> Void) { self.handler = handler }
    func invoke() { handler(self) }
}
@MainActor final class ReaderViewModel {}
@MainActor struct ReaderParent { let viewModel: ReaderViewModel }
@MainActor final class ReaderAnnotationMenuSource {
    func retire() { preconditionFailure("Annotation source must remain absent in these focused controls") }
}
@MainActor final class OtzariaReaderStudyViewWitness {
    func retire() { preconditionFailure("Share source must remain absent in these focused controls") }
}
enum AnnotationLocalEditorError: Error { case retired }

@MainActor final class OtzariaMiniAppsCoordinator {
    struct Dispatch {
        let sourceText: String
        let range: NSRange
        let reader: ReaderViewModel
        let textView: UITextView
    }
    static let shared = OtzariaMiniAppsCoordinator()
    var dispatched: [Dispatch] = []
    func showReader(sourceText: String, range: NSRange, reader: ReaderViewModel, textView: UITextView) {
        // Records entry to the unchanged production presentation boundary only.
        dispatched.append(.init(sourceText: sourceText, range: range, reader: reader, textView: textView))
    }
}

@MainActor protocol MiniAppsMenuHarness: AnyObject {
    func action(textView: UITextView, sourceText: String, sourceRange: NSRange) -> UIAction
    func retire()
    var current: Bool { get }
    var observerCount: Int { get }
    var originalReader: ReaderViewModel { get }
}
