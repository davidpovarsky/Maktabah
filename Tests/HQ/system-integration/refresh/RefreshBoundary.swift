import Foundation

// The complete original AnnotationStore is compiled, including its unrelated
// rich CloudKit import and recent-color methods. This gate never invokes those
// paths. These declarations fail immediately if a test crosses that boundary;
// they are not a CloudKit client, replacement renderer or alternate store.
struct AnnotationCloudImportBatch: Sendable {
    func apply(repository: AnnotationRepository, annotations: [Annotation], deletions: [String]) throws
        -> (deleted: [Annotation], added: [Annotation], updated: [Annotation]) {
        fatalError("CloudKit network import is outside cross-process refresh acceptance")
    }
}

enum PlatformColor {
    static func effectiveAnnotationColor(hex: String, isUnderline: Bool) -> Int {
        fatalError("Recent-color presentation is outside cross-process refresh acceptance")
    }
}

@MainActor
final class TextViewState {
    static let shared = TextViewState()
    func pushRecentUnderlineColor(_ value: Int) { fatalError("Unexercised color UI") }
    func pushRecentHighlightColor(_ value: Int) { fatalError("Unexercised color UI") }
}
