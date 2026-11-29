#if os(iOS) && canImport(AnytypeOriginalEditor)
import Foundation
import Observation
import AnytypeOriginalEditor
import UIKit

/// The owner is process-lived, but its authority is exclusively the original
/// SDK's genuine onReady session. A fresh process starts with no such owner.
@MainActor @Observable
final class AnnotationOriginalEditorReplayCoordinator {
    static let shared = AnnotationOriginalEditorReplayCoordinator()
    private(set) var owner: AnnotationOriginalEditorReplayPresentation?
    private var networkEvents: Task<Void, Never>?

    private init() {
        networkEvents = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .otzariaAnnotationNetworkRestored) {
                guard !Task.isCancelled else { break }
                self?.owner?.resume()
            }
        }
    }

    func presentation(store: AnnotationStore, workspace: StudyWorkspaceNavigationAdapter) throws -> AnnotationOriginalEditorReplayPresentation {
        if let owner, owner.stage != .closed { return owner }
        let value = try AnnotationOriginalEditorReplayPresentation(store: store, workspace: workspace)
        owner = value
        return value
    }

    func refresh(foreground: Bool) {
        owner?.setForeground(foreground)
        if foreground { owner?.resume() }
    }

    /// Every incompatible original local/account entry joins the worker and
    /// SDK Stop before claiming the exclusive original runtime. Failed Stop
    /// retains the owner; only the visible explicit Retry invokes retryClose.
    func prepareForOriginalEditor() async throws {
        guard let owner else { return }
        try await owner.closeAndWait()
        if self.owner === owner { self.owner = nil }
    }
}

/// One authentic account selection drains eligible original pending rows across
/// closed notes. Every note still uses the existing original read, conditional
/// revision, durable onDrained history and linked completion implementation.
@MainActor @Observable
final class AnnotationOriginalEditorReplayPresentation: Identifiable {
    enum Stage { case opening, authenticating, running, waiting, closing, closeFailed, failed, closed }
    let id = UUID()
    let connection: AnnotationLocalEditorConnection
    private let store: AnnotationStore
    private let workspace: StudyWorkspaceNavigationAdapter
    private let mapping: StudyWorkspaceMappingObservation
    private let lifetime = AnnotationLocalEditorLifetime()
    private var mappingSubscription: StudyWorkspaceMappingSubscription?
    private var presentation: AnytypeOriginalEditorAccountSession.Presentation?
    private var account: AnytypeOriginalEditorAccountSession?
    private var startup: Task<Void, Never>?
    private var operation: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var wakeTask: Task<Void, Never>?
    private var foreground = true
    private var drainRequested = false
    private var closeRequested = false
    private var began = false
    private var local: AnnotationLocalEditorSession?
    private var observation: AnnotationOriginalEditorSourceObservation?
    private var source: AnytypeOriginalEditorSourceLifetime?
    private var attempt: AnnotationOriginalEditorRevisionAttempt?
    private(set) var stage = Stage.opening
    private(set) var verifiedCount = 0
    private(set) var reviewCount = 0
    private(set) var retainedCount = 0
    private(set) var localStopNeedsRetry = false
    var controller: UIViewController? { presentation?.viewController }
    var hasAccount: Bool { account != nil }

    init(store: AnnotationStore, workspace: StudyWorkspaceNavigationAdapter) throws {
        guard let mapping = workspace.mappingOwnershipObservation(),
              mapping.coverage == .liveNativeSetters, mapping.source.event.phase == .available,
              mapping.source.event.epoch == mapping.epoch else { throw AnnotationLocalEditorError.wrongOwner }
        self.mapping = mapping; self.workspace = workspace; self.store = store
        connection = try store.repository.captureLocalEditorConnection()
        mappingSubscription = mapping.source.subscribeInvalidation(owner: self) { owner, _ in owner.close() }
        try requireCurrent()
    }

    private func requireCurrent() throws {
        try Task.checkCancellation(); try lifetime.requireCurrent(); try connection.lifetime.requireCurrent()
        guard !closeRequested, let current = workspace.mappingOwnershipObservation(),
              current.coverage == .liveNativeSetters, current.source === mapping.source,
              current.owner == mapping.owner, current.scene.utf8.elementsEqual(mapping.scene.utf8),
              current.epoch == mapping.epoch, current.projection == mapping.projection,
              current.source.event.phase == .available, current.source.event.epoch == mapping.epoch else {
            throw AnnotationLocalEditorError.retired
        }
        // Outside every held DB/lifetime lock: this lookup only rejects a new
        // profile; it never replaces the retained connection used by the batch.
        let currentConnection = try store.repository.captureLocalEditorConnection()
        guard currentConnection.database === connection.database,
              currentConnection.lifetime === connection.lifetime,
              currentConnection.databaseURL == connection.databaseURL else { throw AnnotationLocalEditorError.wrongOwner }
    }

    func begin(retryingLocalStop: Bool = false) async {
        guard !closeRequested, startup == nil, (!began || retryingLocalStop && localStopNeedsRetry) else { return }
        began = true; stage = .opening
        let task = Task { [self] in
            do {
                try requireCurrent()
                localStopNeedsRetry = true
                if retryingLocalStop {
                    try await AnytypeOriginalEditorModule.retrySuspendLocalAnnotationRuntime(
                        appGroup: ITorahSharedContainer.chavrusaTextAppGroupIdentifier)
                } else {
                    try await AnytypeOriginalEditorModule.suspendLocalAnnotationRuntime(
                        appGroup: ITorahSharedContainer.chavrusaTextAppGroupIdentifier)
                }
                localStopNeedsRetry = false
                try requireCurrent()
                presentation = try AnytypeOriginalEditorAccountSession.makePresentation(
                    appGroup: ITorahSharedContainer.chavrusaTextAppGroupIdentifier,
                    onReady: { [weak self] session in self?.selected(session) },
                    onFailure: { [weak self] _ in
                        guard let self, !self.closeRequested else { return }
                        self.stage = .failed
                    })
                stage = .authenticating
            } catch { if !closeRequested { stage = .failed } }
        }
        startup = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        startup = nil
    }

    private func selected(_ session: AnytypeOriginalEditorAccountSession) {
        guard stage == .authenticating, !closeRequested, operation == nil else { return }
        do { try requireCurrent(); try session.validateCurrent() }
        catch { stage = .failed; return }
        account = session
        resume()
    }

    func setForeground(_ value: Bool) {
        foreground = value
        if !value { wakeTask?.cancel(); wakeTask = nil }
    }

    /// Coalesced triggers may arrive during a real read/dispatch. They request
    /// one subsequent fresh scan; they never overlap native operations.
    func resume() {
        guard let session = account, !closeRequested else { return }
        drainRequested = true
        guard foreground, operation == nil else { return }
        wakeTask?.cancel(); wakeTask = nil
        stage = .running
        operation = Task { [self] in
            do {
                let connection = self.connection
                repeat {
                    drainRequested = false
                    try requireCurrent(); try session.validateCurrent()
                    guard foreground, await NetworkMonitor.shared.isConnected else { break }
                    let rows = try await Task.detached {
                        try AnnotationOriginalEditorReplayInventory.rows(connection: connection,
                            digest: AnnotationExchangePlatformDigest())
                    }.value
                    try requireCurrent(); try session.validateCurrent()
                    reviewCount = 0; retainedCount = 0
                    for row in rows {
                        try requireCurrent(); try session.validateCurrent()
                        guard foreground, await NetworkMonitor.shared.isConnected else { break }
                        guard row.link.destination.account.utf8.elementsEqual(session.identity.accountID.utf8),
                              row.link.destination.space.utf8.elementsEqual(session.identity.spaceID.utf8) else {
                            retainedCount += 1; continue
                        }
                        guard !row.requiresReview else { reviewCount += 1; continue }
                        guard row.hasPending, Int64(Date().timeIntervalSince1970) >= row.notBefore else {
                            retainedCount += 1; continue
                        }
                        await replay(row, account: session)
                        // Every admitted onDrained write completes before the
                        // next note, rescan, idle state or original SDK Stop.
                        if let attempt { _ = try await attempt.drainAdmittedOutcome() }
                        retireNote()
                    }
                } while drainRequested && foreground
                try requireCurrent(); try session.validateCurrent()
                let rows = try await Task.detached {
                    try AnnotationOriginalEditorReplayInventory.rows(connection: connection,
                        digest: AnnotationExchangePlatformDigest())
                }.value
                try requireCurrent(); try session.validateCurrent()
                // An event during that final scan must not be lost.
                operation = nil
                stage = .waiting
                if drainRequested && foreground { resume() }
                else { scheduleBackoff(rows, account: session) }
            } catch {
                // The queue and any may-have-dispatched rows remain durable.
                // Close still joins the admitted callback before account Stop.
                retainedCount += 1
                operation = nil
                if !closeRequested { stage = .failed; close() }
            }
        }
    }

    private func scheduleBackoff(_ rows: [AnnotationExchangeReplayRow], account: AnytypeOriginalEditorAccountSession) {
        guard foreground, !closeRequested else { return }
        let now = Int64(Date().timeIntervalSince1970)
        guard let next = rows.filter({ $0.hasPending && !$0.requiresReview && $0.notBefore > now
            && $0.link.destination.account.utf8.elementsEqual(account.identity.accountID.utf8)
            && $0.link.destination.space.utf8.elementsEqual(account.identity.spaceID.utf8)
        }).map(\.notBefore).min() else { return }
        // Original queue backoff is capped at 60 seconds. Recheck wall-clock
        // eligibility after waking; clock movement cannot grant an early retry.
        let delay = max(Int64(1), min(Int64(60), next - now))
        wakeTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) }
            catch { return }
            guard let self, !self.closeRequested, self.foreground else { return }
            self.wakeTask = nil
            self.resume()
        }
    }

    func pickerDisappeared() {
        // The SDK explicitly keeps a selected session alive after dismissal.
        // An uncompleted sign-in has no authority to retain and is closed.
        if account == nil { close() }
    }

    func closeAndWait() async throws {
        if stage == .closed { return }
        guard stage != .closeFailed else { throw AnnotationLocalEditorError.busy }
        close()
        if let closeTask { await closeTask.value }
        guard stage == .closed else { throw AnnotationLocalEditorError.busy }
    }

    private func replay(_ row: AnnotationExchangeReplayRow,
                        account: AnytypeOriginalEditorAccountSession) async {
        var pending: AnnotationExchangeLinkedDelivery?
        var snapshot: AnnotationLocalEditorSnapshot?
        var retainedRead: URL?
        do {
            try requireCurrent(); try account.validateCurrent()
            let connection = self.connection
            let annotation = try await Task.detached {
                try AnnotationOriginalEditorReplayInventory.annotation(for: row, connection: connection,
                    digest: AnnotationExchangePlatformDigest())
            }.value
            try requireCurrent()
            let observed = try AnnotationOriginalEditorSourceObservation(annotation: annotation,
                store: store, workspace: workspace, presentationLifetime: lifetime)
            observation = observed
            let local = try store.makeLocalAnnotationEditor(annotation: annotation,
                supportedFormats: AnnotationOriginalEditorMount.supportedFormats)
            self.local = local
            try observed.bindLocal(local)
            let captured = try await local.read(); snapshot = captured
            try observed.requireCurrent(); try requireCurrent()
            guard captured.databaseURL == connection.databaseURL,
                  captured.annotationUUID == row.link.annotationUUID,
                  try AnnotationOriginalEditorMount.nativeBody(in: captured) != nil else {
                throw AnnotationLocalEditorError.wrongOwner
            }
            let links = try await local.linkedState(snapshot: captured)
            try observed.requireCurrent(); try requireCurrent(); try account.validateCurrent()
            guard let link = links.links.first(where: { $0.id == row.link.id }), link == row.link,
                  !links.unresolvedReconciliationLinks.contains(link.id),
                  !links.deliveries.contains(where: { $0.link.id == link.id
                      && ($0.state == .dispatchMayHaveOccurred || $0.state == .needsReview) }),
                  let delivery = links.deliveries.last(where: { $0.link.id == link.id
                      && $0.state == .pending && $0.delivery.revision == captured.revision
                      && !$0.delivery.acknowledged }),
                  Int64(Date().timeIntervalSince1970) >= delivery.notBefore else {
                retainedCount += 1; return
            }
            pending = delivery
            let consent = links.consent
            let binding = try AnytypeOriginalEditorBinding(accountID: account.identity.accountID,
                spaceID: account.identity.spaceID, objectID: link.objectID,
                hostProfileID: observed.profileID.uuidString, annotationUUID: captured.annotationUUID,
                expectedRevision: captured.revision, sourceWitnessSHA256: captured.source.digest)
            let source = AnytypeOriginalEditorSourceLifetime(binding: binding)
            self.source = source; try observed.bind(source)
            let actual = try await account.readOriginalAnnotation(binding: binding,
                sourceLifetime: source, maximumBodyBytes: TorahAnnotationPayloadLimits.maximumBodyBytes
            ) { [observed, local] candidate in candidate == binding && observed.isCurrent && local.isCurrent }
            let readID = UUID()
            retainedRead = try await Task.detached {
                try AnnotationOriginalEditorReceiveHistory.persist(actual, captured: captured, readID: readID)
            }.value
            try observed.requireCurrent(); try requireCurrent(); try account.validateCurrent()
            try AnnotationOriginalEditorMount.assertUnchanged(captured, try await local.read())
            let current = try await local.linkedState(snapshot: captured)
            try observed.requireCurrent(); try requireCurrent(); try account.validateCurrent()
            guard current.consent == consent,
                  current.deliveries.contains(delivery),
                  !current.unresolvedReconciliationLinks.contains(link.id) else {
                throw AnnotationExchangeError.staleRevision
            }
            guard actual.observedNativeRevisionSHA256 == link.nativeRootSHA256 else {
                try await local.requireLinkedReview(delivery, snapshot: captured)
                reviewCount += 1; return
            }
            guard let retainedRead else { throw AnnotationLocalEditorError.corruptRecord }
            switch try await AnnotationOriginalEditorRevisionAttempt.prepare(local: local, snapshot: captured,
                observation: observed, readSource: source, read: actual, retainedReadURL: retainedRead,
                account: account, linkedDelivery: delivery) {
            case .recordedWithoutOwnership: retainedCount += 1
            case .prepared(let prepared):
                attempt = prepared
                try requireCurrent()
                switch try await prepared.invoke() {
                case .recordedWithoutOwnership: retainedCount += 1
                case .nativeAwaitReturned:
                    let outcome = try await prepared.history.durableOutcome()
                    if outcome.kind == .verified { verifiedCount += 1 } else { reviewCount += 1 }
                }
            }
        } catch {
            if let attempt, let outcome = try? await attempt.history.recordedOutcomeIfDrained() {
                if outcome.kind == .verified { verifiedCount += 1 } else { reviewCount += 1 }
            } else {
                retainedCount += 1
                if attempt == nil, retainedRead == nil, let pending, let snapshot, let local {
                    try? await local.deferLinkedRead(pending, snapshot: snapshot)
                }
            }
        }
    }

    private func retireNote() {
        attempt?.retire(); observation?.retire(); source?.retire(); local?.retire()
        attempt = nil; observation = nil; source = nil; local = nil
    }

    func close(retrying: Bool = false) {
        guard closeTask == nil, (!closeRequested || retrying && stage == .closeFailed),
              stage != .closed else { return }
        closeRequested = true
        wakeTask?.cancel(); wakeTask = nil; drainRequested = false
        let startup = self.startup, operation = self.operation
        startup?.cancel(); operation?.cancel()
        lifetime.retire(); observation?.retire(); local?.retire(); source?.retire()
        attempt?.requestCancellation(); attempt?.retire()
        stage = .closing
        closeTask = Task { [self] in
            defer { closeTask = nil }
            do {
                if let startup { await startup.value }
                if let operation { await operation.value }
                if let attempt { _ = try await attempt.drainAdmittedOutcome() }
                if let presentation {
                    if retrying { try await presentation.retryClose() }
                    else { try await presentation.close() }
                }
                retireNote(); account = nil; presentation = nil
                stage = .closed
            } catch { stage = .closeFailed }
        }
    }

    isolated deinit {
        lifetime.retire(); attempt?.retire(); observation?.retire(); source?.retire(); local?.retire()
    }
}
#endif
