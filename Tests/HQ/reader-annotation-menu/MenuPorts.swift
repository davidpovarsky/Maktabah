import Foundation
import CoreGraphics
import Observation
import Combine
import OtzariaUIRouting

// Deliberate headless UIKit/Reader/catalog ports. These are NOT UIKit lifecycle,
// signed AppGroup, original renderer, SDK editor or full-app acceptance.
typealias UIColor = PlatformColor
extension PlatformColor {
    var accessibilityName: String { "fixture color" }
    static var label: Self { Self() }
}
extension UserDefaults {
    static var maxRecentColors: Int { 1 }
    var recentHighlightColors: [UIColor] { [.label] }
    var recentUnderlineColors: [UIColor] { [.label] }
}
extension LocalizedStringResource {
    static var annotation: Self { "Annotation" }
}
extension LocalizedStringResource.Annotation {
    static var editNote: LocalizedStringResource { "Edit Note" }
    static var deleteHighlight: LocalizedStringResource { "Delete Highlight" }
    static var deleteHighlightNote: LocalizedStringResource { "Delete Highlight and Note" }
    static var highlight: LocalizedStringResource { "Highlight" }
}
extension TextLocator {
    var persistenceKey: String { backend.rawValue + ":" + workKey }
}
@MainActor @Observable final class MenuAppearance {
    static let shared = MenuAppearance()
    var showHarakat = true
    var readerTextMode = "plain"
}
extension TextViewState {
    var showHarakat: Bool { MenuAppearance.shared.showHarakat }
    var readerTextMode: String { MenuAppearance.shared.readerTextMode }
}
typealias BackendID = TextLocator.Backend
@MainActor final class BackendCoordinator: ObservableObject {
    static let shared = BackendCoordinator()
    @Published var activeBackendID: BackendID = .otzaria
    @Published var generation: UInt64 = 1
    @Published var isTransitioning = false
}
@MainActor final class ReaderAnnotationRefreshCoordinator {
    static let shared = ReaderAnnotationRefreshCoordinator()
    var errors: [String] = []
    var mutations = 0
    func recordError(_ error: Error) { errors.append(String(describing: error)) }
    func notifyAnnotationMutated() { mutations += 1 }
    func reset() { errors = []; mutations = 0 }
}
// Preserve the original fixture's id/title equality while exposing the object
// identity required by the newly included ORIGINAL read witness.
final class MenuBook: Equatable {
    let id: Int
    let book: String
    let backendLocator: TextLocator? = nil
    init(id: Int, book: String) { self.id = id; self.book = book }
    static func == (lhs: MenuBook, rhs: MenuBook) -> Bool { lhs.id == rhs.id && lhs.book == rhs.book }
}
struct MenuRequestToken: Equatable, Sendable { let id: UUID }
final class MenuContentCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var currentToken = MenuRequestToken(id: UUID())
    private let initialOwnerID = UUID()
    private var initialRevision: UInt64 = 0
    var token: MenuRequestToken {
        get { lock.withLock { currentToken } }
        set {
            lock.withLock {
                precondition(initialRevision < UInt64.max)
                initialRevision += 1
                currentToken = newValue
            }
        }
    }
    func currentRequestToken() -> MenuRequestToken? { token }
    // This headless port has no pending initial-request operation. Its captured
    // observation still uses the ORIGINAL observation class and checks exact
    // owner/revision; a token replacement cannot revive an old observation.
    func initialContentSourceObservation() -> ReaderInitialContentSourceObservation? {
        lock.withLock { .init(coordinator: self, ownerID: initialOwnerID,
                             revision: initialRevision, pendingRequestID: nil) }
    }
    func isInitialContentSourceCurrent(_ value: ReaderInitialContentSourceObservation) -> Bool {
        lock.withLock { value.ownerID == initialOwnerID && value.revision == initialRevision && value.pendingRequestID == nil }
    }
}
@MainActor @Observable final class ReaderViewModel {
    var currentBook: MenuBook? = .init(id: 28, book: "בראשית")
    var currentContentId = 2
    var contentText: String
    var currentPage: Int? = 9
    var currentPart: Int? = 1
    var currentDestination: String? = "fixture-original-destination"
    var currentLocator: TextLocator? = .init(backend: .fixture, workKey: "fixture:28:2")
    var selectedTextVersion: String? = "original"
    var loadedBackendTextVersion: String? = nil
    var backendSection: String? = nil
    var backendRenderModel: String? = nil
    var currentAnnotations: [Annotation]
    var state = "ready"
    let annotationStore = AnnotationStore.shared
    let contentLoadCoordinator = MenuContentCoordinator()
    var existingForSelection: Annotation?
    init(text: String, existing: Annotation?) {
        contentText = text
        currentAnnotations = existing.map { [$0] } ?? []
        existingForSelection = existing
    }
    func findBestAnnotation(for range: NSRange) -> Annotation? { existingForSelection }
    func loadAnnotations() {
        guard let book = currentBook else { return }
        currentAnnotations = annotationStore.loadAnnotations(bkId: book.id, contentId: currentContentId)
    }
    // deleteAnnotation body is inserted byte-exact from Reader+Annotation.swift.
}
@MainActor class UIMenuElement {}
@MainActor final class UIAction: UIMenuElement {
    struct Identifier: Equatable { let rawValue: String; init(_ value: String) { rawValue = value } }
    struct Attributes: OptionSet, Sendable {
        let rawValue: Int
        static let destructive = Self(rawValue: 1)
    }
    let title: String
    let image: UIImage?
    let identifier: Identifier?
    let attributes: Attributes
    private let handler: (UIAction) -> Void
    init(title: String = "", image: UIImage? = nil, identifier: Identifier? = nil,
         attributes: Attributes = [], handler: @escaping (UIAction) -> Void) {
        self.title = title; self.image = image; self.identifier = identifier
        self.attributes = attributes; self.handler = handler
    }
    func invoke() { handler(self) }
}
@MainActor final class UIMenu: UIMenuElement {
    struct Options: OptionSet, Sendable {
        let rawValue: Int
        static let displayInline = Self(rawValue: 1)
    }
    let title: String
    let image: UIImage?
    let children: [UIMenuElement]
    init(title: String = "", image: UIImage? = nil, options: Options = [], children: [UIMenuElement]) {
        self.title = title; self.image = image; self.children = children
    }
}
struct UIImage {
    enum RenderingMode { case alwaysOriginal }
    struct SymbolConfiguration { let paletteColors: [UIColor] }
    let symbol: String
    init?(systemName: String) { symbol = systemName }
    func withTintColor(_ color: UIColor, renderingMode: RenderingMode) -> Self { self }
    func applyingSymbolConfiguration(_ configuration: SymbolConfiguration) -> Self { self }
}
@MainActor final class UIScene: NSObject {
    static let willDeactivateNotification = Notification.Name("fixture.scene.willDeactivate")
    static let didDisconnectNotification = Notification.Name("fixture.scene.didDisconnect")
    var foreground = true
    let session = MenuSceneSession()
    enum ActivationState { case foregroundActive, background }
    var activationState: ActivationState { foreground ? .foregroundActive : .background }
}
@MainActor final class UIWindow: NSObject {
    static let didResignKeyNotification = Notification.Name("fixture.window.didResignKey")
    static let didBecomeHiddenNotification = Notification.Name("fixture.window.didBecomeHidden")
    var windowScene: UIScene?
    var isKeyWindow = true
    var isHidden = false
    var rootViewController: UIViewController?
    init(scene: UIScene) { windowScene = scene }
}
@MainActor class UIView: NSObject {
    var window: UIWindow?
    func isDescendant(of view: UIView) -> Bool {
        preconditionFailure("Native Share geometry is outside the original MiniApps44 fixture")
    }
}
@MainActor class UITextView: UIView {
    var text: String?
    var textStorage: NSAttributedString { NSAttributedString(string: text ?? "") }
    var selectedRange = NSRange(location: 0, length: 0)
    var isDragging = false
    var isTracking = false
    var isDecelerating = false
    var hidden = false
    var transitioning = false
    var alpha = 1.0
    var visible = CGRect(x: 0, y: 0, width: 300, height: 100)
    func didMoveToWindow() {}
}
struct UITextItem {
    enum Content { case link(URL); case other }
    let content: Content
}
struct ArabicRenderResult {
    let sourceText: String
    let attributedString: NSAttributedString
    let map: (NSRange) -> NSRange?
    init(sourceText: String, map: @escaping (NSRange) -> NSRange? = { $0 }) {
        self.sourceText = sourceText; self.map = map
        self.attributedString = NSAttributedString(string: sourceText)
    }
    func remapSourceRange(_ displayed: NSRange) -> NSRange? { map(displayed) }
    func displayedRange(forSourceRange range: NSRange) -> NSRange? {
        preconditionFailure("Native Share renderer inverse mapping is outside the original MiniApps44 fixture")
    }
}
struct MenuGeometry {
    let foreground: Bool
    let hidden: Bool
    let transitioning: Bool
    let alpha: Double
    let visible: CGRect
}
@MainActor enum MaayanotNativeSavedResultsGeometry {
    static var onNextRead: (() -> Void)?
    static func evidence(_ view: UITextView) -> MenuGeometry {
        let hook = onNextRead; onNextRead = nil; hook?()
        return .init(foreground: view.window?.windowScene?.foreground == true,
                     hidden: view.hidden, transitioning: view.transitioning,
                     alpha: view.alpha, visible: view.visible)
    }
}
@MainActor final class OtzariaMiniAppsCoordinator {
    static let shared = OtzariaMiniAppsCoordinator()
    var calls = 0
    func showReader(sourceText: String, range: NSRange, reader: ReaderViewModel, textView: UITextView) {
        calls += 1
    }
}
@MainActor protocol MenuHarness: AnyObject {
    var reader: ReaderViewModel { get }
    var textView: UITextView { get }
    func menu() -> UIMenu?
    func link(id: Int64) -> UIAction?
    func normalLink() -> Bool
    func replace(reader: ReaderViewModel, add: ((NSRange, AnnotationMode, String, UIColor) -> Void)?,
                 tap: ((Int64) -> Void)?)
    func selectionChanged(_ range: NSRange)
    func changeRenderGeneration()
    func detachAndReattach()
}
@MainActor func flattened(_ element: UIMenuElement) -> [UIAction] {
    if let action = element as? UIAction { return [action] }
    return (element as? UIMenu)?.children.flatMap(flattened) ?? []
}
