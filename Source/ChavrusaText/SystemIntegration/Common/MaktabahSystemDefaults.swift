import Foundation

/// A read-only projection of the app's display preferences for system hosts.
/// The original app defaults remain authoritative; extensions never publish back.
@MainActor
enum MaktabahSystemDefaults {
    private static let presentationKey = "systemIntegration.presentation.v1"
    private static let presentationKeys = [
        "textViewFontSize", "textViewFontName", "textViewBackgroundColorLight",
        "textViewBackgroundColorDark", "textViewShowHarakat", "libraryReaderTextMode.v1",
        "lineHeight", "enableAnnotationClick", "textViewEnhancedUnderline", "useDefaultTheme",
        "recentHighlightColors", "recentUnderlineColors"
    ]
    private static var observation: NSObjectProtocol?

    static func startPublishing() {
        publish()
        guard observation == nil else { return }
        observation = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in publish() }
        }
    }

    static func publish() {
        guard let shared = UserDefaults(suiteName: ITorahSharedContainer.chavrusaTextAppGroupIdentifier) else { return }
        let original = UserDefaults.standard
        var snapshot: [String: Any] = [:]
        for key in presentationKeys {
            if let value = original.object(forKey: key) { snapshot[key] = value }
        }
        let previous = shared.dictionary(forKey: presentationKey) ?? [:]
        if !NSDictionary(dictionary: previous).isEqual(to: snapshot) ||
            shared.object(forKey: presentationKey) == nil {
            shared.set(snapshot, forKey: presentationKey)
        }
        let key = BackendCoordinator.selectionDefaultsKey
        let backend = original.string(forKey: key).flatMap(BackendID.init(rawValue:))
        if shared.string(forKey: key) != backend?.rawValue {
            if let backend { shared.set(backend.rawValue, forKey: key) }
            else { shared.removeObject(forKey: key) }
        }
    }

    /// Call before constructing the original renderer in an extension process.
    /// The limited projection deliberately excludes accounts, credentials and
    /// data locations; their original shared owners are responsible for them.
    @discardableResult
    static func applyPresentationToExtensionDefaults() -> Bool {
        guard let shared = UserDefaults(suiteName: ITorahSharedContainer.chavrusaTextAppGroupIdentifier),
              let snapshot = shared.dictionary(forKey: presentationKey) else { return false }
        for key in presentationKeys {
            if let value = snapshot[key] { UserDefaults.standard.set(value, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        return true
    }
}
