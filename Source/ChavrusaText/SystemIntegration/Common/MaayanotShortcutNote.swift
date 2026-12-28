#if os(iOS) && !MAKTABAH_EXTENSION
import ChavrusaUIRoutingHost
import iTorahWindowActions
import OtzariaActionCore
import OtzariaUIRouting
import SwiftUI
import UIKit

/// Asks the iTorah shortcut to write a note in the app the learner chose for notes. The
/// choice is kept in the shortcut's own settings, so every app opens the same one.
/// On iPad the notes open beside the book; on iPhone they open in its place.
@MainActor
enum MaayanotShortcutNote {
    static func title(_ words: StudyWorkspaceText = .init(locale: .current)) -> String {
        words("Note in Notes App", "הערה באפליקציית ההערות")
    }

    /// The learner's words go whole or not at all.
    static func accepts(_ text: String) -> Bool {
        AppActionRequest.accepts(text: ReaderPassageText.withoutDirectionMarks(text))
    }

    /// `source` is the reader's citation; `locator` is where the link in the note leads.
    static func write(_ text: String = "", as action: AppActionRequest.Action = .note, source: String,
                      locator: TextLocator?, in scene: UIWindowScene?) {
        open(.init(action, from: .maayanot, placement: placement(in: scene),
                   reference: ReaderPassageText.sourceName(citation: ReaderPassageText.withoutDirectionMarks(source)),
                   link: link(to: locator), text: ReaderPassageText.withoutDirectionMarks(text)), in: scene)
    }

    /// What else the shortcut can do with selected words. Nil until a shortcut that knows these
    /// actions is released (`AppActionRequest.releasedShortcut`), so no button ends in an error.
    static func menu(_ words: StudyWorkspaceText, text: String, isAvailable: (AppActionRequest.Action) -> Bool = offers,
                     perform: @escaping @MainActor (AppActionRequest.Action) -> Void) -> UIMenu? {
        let rows: [(AppActionRequest.Action, String, MaayanotIcon)] = [
            (.ask, words("Ask in AI App", "שאלה באפליקציית ה-AI"), .askElsewhere),
            (.task, words("New Task", "משימה חדשה"), .taskElsewhere),
            (.menu, words("All \(AppActionRequest.shortcutName) Actions", "כל הפעולות של \(AppActionRequest.shortcutName)"), .shortcutActions),
        ].filter { isAvailable($0.0) }
        guard !rows.isEmpty else { return nil }
        return UIMenu(title: words("More Actions", "פעולות נוספות"), image: UIImage(icon: .shortcutActions),
                      identifier: .init("reader-shortcut-actions"), children: rows.map { row in
            UIAction(title: row.1, image: UIImage(icon: row.2), identifier: .init("reader-shortcut-\(row.0.rawValue)"),
                     attributes: accepts(text) ? [] : .disabled) { _ in perform(row.0) }
        })
    }

    nonisolated static func offers(_ action: AppActionRequest.Action) -> Bool {
        #if DEBUG || targetEnvironment(simulator)
        // To see the hidden buttons in a simulator: `-maayanot.shortcutActions.preview YES`.
        if UserDefaults.standard.bool(forKey: "maayanot.shortcutActions.preview") { return true }
        #endif
        return action.isAvailable
    }

    /// The settings of the shortcut hold more than the notes app once it knows the other actions.
    static func chooseTitle(_ words: StudyWorkspaceText = .init(locale: .current)) -> String {
        offers(.ask) ? words("Choose Apps for Notes, AI and Tasks", "בחירת אפליקציות להערות, ל-AI ולמשימות")
            : words("Choose Notes App", "בחירת אפליקציית ההערות")
    }

    /// The shortcut's settings, where the notes app is chosen.
    static func chooseNotesApp(in scene: UIWindowScene?) {
        open(.init(.settings, from: .maayanot, placement: placement(in: scene)), in: scene)
    }

    /// The first passage the selection touches, else the place the page is open at.
    static func locator(of range: NSRange?, in reader: ReaderViewModel) -> TextLocator? {
        let selected = range.flatMap { range in
            reader.backendRenderModel?.renderedSegments.first { NSIntersectionRange($0.range, range).length > 0 }
        }
        return selected?.locator ?? reader.currentLocator
    }

    /// Opens in a new tab, so a link followed from an old note never replaces today's page.
    static func link(to locator: TextLocator?) -> String {
        guard let locator else { return "" }
        #if DEBUG
        let scheme = "maayanot-debug"
        #else
        let scheme = "maayanot"
        #endif
        let resolved = ReaderDestinationResolver.resolve(locator: locator)
        func link(focus: TextLocator?) -> String? {
            guard let section = try? ActionAppIdentityBridge.actionRef(resolved.sectionLocator),
                  let url = try? NativePublicNavigationURLV2.encode(.init(
                      destination: UIDestinationID(rawValue: "native.reader")!,
                      backend: ActionAppIdentityBridge.actionBackend(locator.backend),
                      content: ActionReaderDestination(sectionLocator: section,
                          focusLocator: try focus.map(ActionAppIdentityBridge.actionRef), presentationMode: .newTab),
                      presentation: .newTab), scheme: scheme,
                      registry: MaayanotNativeRoutingComposition.shared.registry).absoluteString,
                  url.unicodeScalars.count <= AppActionRequest.maximumLink else { return nil }
            return url
        }
        // A link that is too long for the shortcut still leads to the right page without its line.
        return link(focus: resolved.focusLocator) ?? link(focus: nil) ?? ""
    }

    private static func placement(in scene: UIWindowScene?) -> AppWindowPlacement? {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return nil }
        return AppWindowPlacement(AppWindowMonitor.shared.read(windowID: scene?.session.persistentIdentifier))
    }

    private static func open(_ request: AppActionRequest, in scene: UIWindowScene?) {
        guard let url = request.url else { return showFailure(in: scene) }
        UIApplication.shared.open(url, options: [:]) { opened in
            if !opened { showFailure(in: scene) }
        }
    }

    private static func showFailure(in scene: UIWindowScene?) {
        let words = StudyWorkspaceText(locale: .current)
        let alert = UIAlertController(title: words("The Shortcut Didn’t Open", "הקיצור לא נפתח"),
            message: words("Check that the Shortcuts app and the \(AppActionRequest.shortcutName) shortcut are installed.",
                           "בדקו שאפליקציית הקיצורים והקיצור \(AppActionRequest.shortcutName) מותקנים."),
            preferredStyle: .alert)
        alert.addAction(.init(title: String(localized: "OK"), style: .default))
        var presenter = (scene?.keyWindow ?? scene?.windows.first)?.rootViewController
        while let next = presenter?.presentedViewController { presenter = next }
        presenter?.present(alert, animated: true)
    }
}

/// The window a SwiftUI button is in. Several windows can be active together, and each has a key
/// window of its own, so only a view inside the window tells which one was touched.
@MainActor
final class MaayanotShortcutNoteWindow {
    fileprivate weak var view: UIView?
    var scene: UIWindowScene? { view?.window?.windowScene }
}

struct MaayanotShortcutNoteAnchor: UIViewRepresentable {
    let window: MaayanotShortcutNoteWindow

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        window.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { window.view = view }
}
#endif
