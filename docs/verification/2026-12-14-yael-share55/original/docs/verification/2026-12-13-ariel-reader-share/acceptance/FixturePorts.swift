import Foundation
import CoreGraphics
import Observation

// Route error transport only. Real original observation/lifetime algorithms
// compile in full; no permission, currentness or invalidation logic is stubbed.
struct UIRouteError: Error {
    enum Code: Equatable { case staleState }
    let code: Code
    let reason: String
    init(_ code: Code, _ reason: String) { self.code = code; self.reason = reason }
}

struct FixtureChapter { let bab: String }
@MainActor @Observable final class FixtureTOC {
    var path = [FixtureChapter(bab: "Original chapter")]
    func deepestPath(forContentId: Int) -> [FixtureChapter]? { path }
}
enum LibraryPresentationPolicy {
    // Citation formatting is not the assertion under test. The full original
    // getShareReference/getCopyCitation functions read real observable fields.
    static func localizedNumber(_ value: Int) -> String { String(value) }
}

// Declared boundary: no workspace adapters are registered in the legacy case.
// The ORIGINAL manager willSet/didSet and publication algorithm run unchanged.
@MainActor enum StudyWorkspaceNavigationAdapter {
    static var events: [String] = []
    static var beforeTabs: (() -> Void)?
    static func nativeMappingTabsWillChange(_ manager: FixtureSelectionManager,
                                            to value: [FixtureSelectionManager.ReaderTab]) {
        events.append("tabsWillChange")
        beforeTabs?()
    }
    static func nativeMappingSelectionWillChange(_ manager: FixtureSelectionManager, to value: UUID?) {
        events.append("selectionWillChange")
    }
    static func nativeMappingDidChange(_ manager: FixtureSelectionManager) { events.append("didChange") }
}

// Explicit UIKit boundary ports for the EXACT original presentShareSheet
// method bodies only. No geometry/scene/native rendering result is claimed.
@MainActor final class UITextView: NSObject {}
struct UIPopoverArrowDirection: OptionSet {
    let rawValue: Int
    static let up = Self(rawValue: 1)
    static let down = Self(rawValue: 2)
}
@MainActor final class UIPopoverPresentationController {
    var sourceView: UITextView?
    var sourceRect = CGRect.zero
    var permittedArrowDirections: UIPopoverArrowDirection = []
}
@MainActor final class UIActivityViewController {
    let activityItems: [Any]
    let popoverPresentationController: UIPopoverPresentationController? = .init()
    init(activityItems: [Any], applicationActivities: [Any]?) { self.activityItems = activityItems }
}
@MainActor final class UIViewController {
    var presentations: [UIActivityViewController] = []
    var onPresent: (() -> Void)?
    func present(_ controller: UIActivityViewController, animated: Bool) {
        presentations.append(controller)
        onPresent?()
    }
}
@MainActor enum ReusableFunc {
    static var globalTop: UIViewController?
    static func getTopViewController() -> UIViewController? { globalTop }
}

@MainActor final class FixturePresentation {
    let originalWindow = NSObject()
    let notification = Notification.Name("Fixture.original-window-retirement")
    let menuLifetime = AnnotationLocalEditorLifetime()
    var onValidate: (() throws -> Void)?
    var valid = true
    var validations = 0

    func observeBeforeMapping(_ reader: ReaderViewModel) throws -> OtzariaReaderStudyViewWitness {
        let witness = try OtzariaReaderStudyViewWitness.observePublishedReader(reader)
        try witness.observeRetirement(on: notification, object: originalWindow)
        return witness
    }
    func bind(_ witness: OtzariaReaderStudyViewWitness, reader: ReaderViewModel,
              range: NSRange? = nil, mappedSource: String? = nil) throws {
        try witness.bindOriginalView(sourceText: mappedSource ?? reader.contentText,
            sourceRange: range ?? NSRange(location: 0, length: reader.contentText.utf16.count),
            menuLifetime: menuLifetime, retirements: []) { [self] in
                { [self] in
                    validations += 1
                    try onValidate?()
                    guard valid else { throw OtzariaReaderStudyViewWitness.WitnessError.stale }
                }
            }
    }
    func capture(_ reader: ReaderViewModel, range: NSRange? = nil) throws -> OtzariaReaderStudyViewWitness {
        let witness = try observeBeforeMapping(reader)
        try bind(witness, reader: reader, range: range)
        return witness
    }
    func retireWindow() {
        NotificationCenter.default.post(name: notification, object: originalWindow)
    }
}
