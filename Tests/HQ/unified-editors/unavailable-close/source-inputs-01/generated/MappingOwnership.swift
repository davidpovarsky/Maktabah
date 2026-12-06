import Foundation
import Observation

/// Source-owned change metadata only. These values never authorize navigation
/// and are deliberately absent from Codable persistence and public wire DTOs.
enum StudyWorkspaceMappingChangeReason: String, Hashable, Sendable {
    case availability, selection, profileMembership, groupMembership
    case tabMembership, targetIdentity, backend, ownerLifetime, epochExhausted, readerReservation
}

struct StudyWorkspaceMappingEpoch: Equatable, Sendable {
    let sourceID: UUID
    let revision: UInt64
}

struct StudyWorkspaceMappingEvent: Equatable, Sendable {
    enum Phase: Equatable, Sendable { case unavailable, changing, available }
    let phase: Phase
    let epoch: StudyWorkspaceMappingEpoch?
    let reasons: Set<StudyWorkspaceMappingChangeReason>
}

enum StudyWorkspaceMappingCoverage: Sendable { case workspaceStoreOnly, liveNativeSetters }

struct StudyWorkspaceMappingObservation {
    let source: StudyWorkspaceMappingSource
    let owner: ObjectIdentifier
    let scene: String
    let epoch: StudyWorkspaceMappingEpoch
    let coverage: StudyWorkspaceMappingCoverage
    let projection: StudyWorkspaceMappingProjection
}

@MainActor final class StudyWorkspaceMappingSubscription {
    private var source: StudyWorkspaceMappingSource?
    private let id: UUID
    fileprivate init(source: StudyWorkspaceMappingSource, id: UUID) { self.source = source; self.id = id }
    func cancel() { source?.removeListener(id); source = nil }
    isolated deinit { source?.removeListener(id) }
}

/// One fixed observable property per real owner/scene. During publication its
/// revision is nil: an invalidation callback cannot admit a new request against
/// the old mapping with a new, prematurely stable epoch.
@MainActor @Observable
final class StudyWorkspaceMappingSource {
    private(set) var event: StudyWorkspaceMappingEvent
    var mappingRevision: UInt64? { event.epoch?.revision }
    @ObservationIgnored private let sourceID = UUID()
    @ObservationIgnored private var revision: UInt64 = 0
    @ObservationIgnored private let maximumRevision: UInt64
    @ObservationIgnored private var retired = false
    private struct Listener {
        weak var owner: AnyObject?
        let callback: @MainActor (AnyObject, StudyWorkspaceMappingEvent) -> Void
    }
    @ObservationIgnored private var listeners: [UUID: Listener] = [:]

    init(available: Bool, maximumRevision: UInt64 = .max) {
        self.maximumRevision = maximumRevision
        event = .init(phase: .unavailable, epoch: nil, reasons: [])
        if available { event = .init(phase: .available, epoch: .init(sourceID: sourceID, revision: 0), reasons: []) }
    }

    /// One subscription per consumer/owner lifetime, never per request. The
    /// callback receives its weak owner as an argument instead of retaining it.
    func subscribe<Owner: AnyObject>(owner: Owner, _ listener: @escaping @MainActor (Owner, StudyWorkspaceMappingEvent) -> Void) -> StudyWorkspaceMappingSubscription {
        let id = UUID()
        listeners = listeners.filter { $0.value.owner != nil && $0.value.owner !== owner }
        guard !retired else { return .init(source: self, id: id) }
        listeners[id] = .init(owner: owner, callback: { owner, event in
            guard let owner = owner as? Owner else { return }
            listener(owner, event)
        })
        return .init(source: self, id: id)
    }

    /// Authority consumers invalidate only before publication/unavailability.
    /// A ready notification must not revoke a new admission made after publish.
    func subscribeInvalidation<Owner: AnyObject>(owner: Owner, _ listener: @escaping @MainActor (Owner, StudyWorkspaceMappingEvent) -> Void) -> StudyWorkspaceMappingSubscription {
        subscribe(owner: owner) { owner, event in
            guard event.phase != .available else { return }
            listener(owner, event)
        }
    }

    func removeListener(_ id: UUID) { listeners.removeValue(forKey: id) }

    func beginChange(_ reasons: Set<StudyWorkspaceMappingChangeReason>) {
        guard !retired, !reasons.isEmpty else { return }
        // Overflow fails closed rather than recycling an old epoch.
        guard revision < maximumRevision else { retire(reason: .epochExhausted); return }
        revision += 1
        publish(.init(phase: .changing, epoch: nil, reasons: reasons))
    }

    func finishChange(available: Bool) {
        guard !retired else { return }
        let phase: StudyWorkspaceMappingEvent.Phase = available ? .available : .unavailable
        let next = StudyWorkspaceMappingEvent(phase: phase,
            epoch: available ? .init(sourceID: sourceID, revision: revision) : nil, reasons: event.reasons)
        if next != event { publish(next) }
    }

    func retire(reason: StudyWorkspaceMappingChangeReason = .ownerLifetime) {
        guard !retired else { return }
        retired = true
        publish(.init(phase: .unavailable, epoch: nil, reasons: [reason]))
        listeners.removeAll()
    }

    private func publish(_ next: StudyWorkspaceMappingEvent) {
        event = next
        for id in Array(listeners.keys) {
            guard let listener = listeners[id] else { continue }
            guard let owner = listener.owner else { listeners.removeValue(forKey: id); continue }
            listener.callback(owner, next)
        }
    }
}

struct StudyWorkspaceMappingTarget: Equatable {
    let backend: BackendID
    let bookID: Int
    let workKey: String?
    // Used only by live owners; a replaced reader object is a different lifetime.
    let readerOwner: ObjectIdentifier?
}

struct StudyWorkspaceMappingProjection: Equatable {
    let profileID: UUID
    let groupID: UUID
    let profileIDs: Set<UUID>
    let groupIDs: Set<UUID>
    let activeTabID: UUID?
    let targets: [UUID: StudyWorkspaceMappingTarget]
}

