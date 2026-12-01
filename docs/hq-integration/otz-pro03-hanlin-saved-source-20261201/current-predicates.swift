
struct OtzariaHanlinSourceLink: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let messageID: UUID
    let destination: URL
}
private final class ExtractedSavedSourceBoundary {
    var closed = false, storageFailed = false, isStreaming = false, isConnecting = false, isNavigating = false
    var operation: Task<Void, Never>?
    var sourceNavigation: Task<Void, Error>?
    var sources: [OtzariaHanlinSourceLink] = []
    var nativeRequests: [OtzariaHanlinSourceLink] = []
private struct LiveSource {
        let link: OtzariaHanlinSourceLink
        let event: HanlinHostResultEvent
        let origin: HanlinHostInteractionOrigin
    }
private struct RestoredCatalogSource {
        let link: OtzariaHanlinSourceLink
        let receipt: OtzariaHanlinRestoredCatalogSource
    }
    private var liveSources: [UUID: LiveSource] = [:]
    private var restoredCatalogSources: [UUID: RestoredCatalogSource] = [:]
    func installSaved(_ link: OtzariaHanlinSourceLink, receipt: OtzariaHanlinRestoredCatalogSource) {
        sources.append(link); restoredCatalogSources[link.id] = .init(link: link, receipt: receipt)
    }
    func installLive(_ link: OtzariaHanlinSourceLink, event: HanlinHostResultEvent) {
        sources.append(link)
        liveSources[link.id] = .init(link: link, event: event,
            origin: .init(session: event.call.session, runID: event.call.runID, messageID: link.messageID, partID: link.id))
    }
    func requestNavigation(_ source: OtzariaHanlinSourceLink) { nativeRequests.append(source) }
func canOpenSource(_ source: OtzariaHanlinSourceLink) -> Bool {
        !closed && !storageFailed && !isStreaming && !isConnecting && !isNavigating
            && operation == nil && sourceNavigation == nil
            && sources.contains(source)
            && (liveSources[source.id]?.link == source || restoredCatalogSources[source.id]?.link == source)
    }
func requestNavigation(_ url: URL, messageID: UUID) -> Bool {
        guard let source = sources.first(where: {
            $0.messageID == messageID && $0.destination.absoluteString == url.absoluteString
                && liveSources[$0.id]?.link == $0 && canOpenSource($0)
        }) else { return false }
        requestNavigation(source)
        return true
    }
}
