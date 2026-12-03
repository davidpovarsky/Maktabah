import Foundation
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// The public route currently carries section/segment identity. Its separate
/// native selection is retained for a future host attachment; this type does not
/// claim that the v2 URL itself restores a word range or grants access.
struct OtzariaSourceAnchorNavigation: Sendable, Equatable {
    let intent: PublicNavigationSpecV2
    let selection: OtzariaSourceAnchorMatch
    /// Provider revisions remain local and must be checked again at execution.
    /// The original public V2 schema deliberately excludes these revisions.
    let nativeDestination: ActionReaderDestination

    /// `destination` must come from the original source resolver/reader, not a
    /// guessed title, page number or a caller-invented chapter. Current provider
    /// revisions remain intact and the focus must be the segment just compared.
    init(selection: OtzariaSourceAnchorMatch, destination: ActionReaderDestination) throws {
        let focus = destination.focusLocator ?? destination.sectionLocator
        guard OtzariaSourceAnchorBridge.sameNativeReference(focus, selection.reference),
              destination.sectionLocator.backend == focus.backend,
              destination.sectionLocator.workKey.utf8.elementsEqual(focus.workKey.utf8) else {
            throw OtzariaSourceAnchorIssue.destinationMismatch
        }
        let presentation: PublicNavigationSpecV2.Presentation =
            destination.presentationMode == .newTab ? .newTab : .currentTab
        func publicReference(_ reference: ActionTextRef) -> ActionTextRef {
            .init(backend: reference.backend, workKey: reference.workKey, position: reference.position)
        }
        let publicDestination = ActionReaderDestination(sectionLocator: publicReference(destination.sectionLocator),
            focusLocator: destination.focusLocator.map(publicReference), presentationMode: destination.presentationMode)
        self.intent = .init(destination: UIDestinationID(rawValue: "native.reader")!,
                            backend: focus.backend, content: publicDestination, presentation: presentation)
        self.selection = selection
        self.nativeDestination = destination
    }

    /// Uses the original URL and registry codecs. Execution still goes through
    /// native public eligibility and canonical reader.open with fresh local state.
    func publicURL(registry: UIDestinationRegistry, scheme: String = "maktabah") throws -> URL {
        try NativePublicNavigationURLV2.encode(intent, scheme: scheme, registry: registry)
    }
}
