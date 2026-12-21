import Foundation
import Observation

// Declaration ports for the ORIGINAL current menu's transitive Share signature.
// The fixture supplies no native routing/navigation owner. That absence is
// checked by captureShareObservation's ORIGINAL guard, after the ORIGINAL
// observation/subscription code runs. No Share capture/presentation, native
// renderer, managed study capture, session/window authority or UI is qualified.
typealias BooksData = MenuBook
typealias ReaderContentRequestToken = MenuRequestToken
typealias ReaderContentLoadCoordinator = MenuContentCoordinator

// The original MiniApps fixture represents loaded content as "ready". Preserve
// that existing fixture value and map only the original witness's enum spelling.
extension String {
    static var loaded: String { "ready" }
}

// Declaration only: revalidatedStudySnapshot is not selected by this component.
// The ORIGINAL witness retains this optional field and clears it on retirement.
@MainActor final class OtzariaReaderStudyCapture {}

final class MenuSceneSession {
    let persistentIdentifier = "original-miniapps44-headless-scene"
}

@MainActor final class UIViewController {
    var presentedViewController: UIViewController?
    var viewIfLoaded: UIView?
    var isBeingPresented = false
    var isBeingDismissed = false
    var transitionCoordinator: AnyObject?
}

@MainActor @Observable final class MenuNavigationOwner {
    struct Tab { let id: UUID; let viewModel: ReaderViewModel; let book: BooksData }
    let readerSelectionReadPublication = NativeComponentSourcePublication()
    let nativeModePresentationPublication = NativeComponentSourcePublication()
    var openTabs: [Tab] = []
    var activeTabId: UUID?
    var selectedBook: BooksData?
    var currentMode = "unselected"
    var selectedContentId: Int?
    var showingTabsList = false
    var selectedBookForInfo: BooksData?
    var alertMessage: String?
    var nativeModePresentationRevision: UInt64?
    var selectedBookPresentationRevision: UInt64?
    var selectedBookPresentationMode = "unselected"
}

@MainActor final class MenuRoutingSession {
    struct SceneID { let rawValue: String }
    let sceneID = SceneID(rawValue: "unselected")
    func retainOriginalWindowObservation() throws -> MenuOriginalWindowObservation {
        preconditionFailure("Native Share owner must remain unavailable in original MiniApps44")
    }
}

@MainActor final class MenuOriginalWindowObservation {
    func validate() throws -> UIWindow {
        preconditionFailure("Native Share window authority is not supplied by original MiniApps44")
    }
}

@MainActor enum ReaderNativeTextVisibility {
    static func isVisible(textView: UITextView, sceneID: String,
                          expectedSource: String, renderedSource: String,
                          renderedText: String, sourceRange: NSRange,
                          displayedRange: (NSRange) -> NSRange?) -> Bool {
        preconditionFailure("Native Share text visibility is outside original MiniApps44")
    }
}
