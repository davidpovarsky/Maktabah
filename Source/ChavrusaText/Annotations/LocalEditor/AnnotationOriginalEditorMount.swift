import Foundation
import SQLite3

/// Owns one complete, original prepared save while the same host remains alive.
/// Retrying never prepares a second intent, recaptures a native editor, changes
/// a mutation ID or treats a thrown call as a durable acknowledgement.
@MainActor
final class AnnotationOriginalEditorSaveAttempt<Intent: Sendable, Outcome: Sendable> {
    private(set) var retainedIntent: Intent?
    private(set) var completedOutcome: Outcome?
    private(set) var hasStarted = false
    private(set) var isBusy = false
    private var retired = false
    private var retryableFailure = false

    var canRetry: Bool {
        !retired && !isBusy && retryableFailure && retainedIntent != nil && completedOutcome == nil
    }

    func perform(
        preparing: () async throws -> Intent,
        committing: (Intent) async throws -> Outcome
    ) async throws -> Outcome {
        guard !retired, !hasStarted else { throw AnnotationOriginalEditorSaveAttemptError.unavailable }
        hasStarted = true
        isBusy = true
        defer { isBusy = false }
        do {
            try Task.checkCancellation()
            let intent = try await preparing()
            // Retain exact opaque body and source/revision/operation identity
            // before any canonical storage attempt can suspend or throw.
            retainedIntent = intent
            try Task.checkCancellation()
            guard !retired else { throw AnnotationOriginalEditorSaveAttemptError.unavailable }
            let outcome = try await committing(intent)
            // A real receipt remains a commit even after cancellation/retirement.
            // There must be no throwing currentness check after this await.
            completedOutcome = outcome
            retryableFailure = false
            return outcome
        } catch {
            recordFailure(error)
            throw error
        }
    }

    func retry(
        validatingOwner: () throws -> Void,
        committing: (Intent) async throws -> Outcome
    ) async throws -> Outcome {
        guard canRetry, let intent = retainedIntent else {
            throw AnnotationOriginalEditorSaveAttemptError.unavailable
        }
        isBusy = true
        retryableFailure = false
        defer { isBusy = false }
        do {
            try Task.checkCancellation()
            try validatingOwner()
            try Task.checkCancellation()
            guard !retired else { throw AnnotationOriginalEditorSaveAttemptError.unavailable }
            let outcome = try await committing(intent)
            completedOutcome = outcome
            return outcome
        } catch {
            recordFailure(error)
            throw error
        }
    }

    /// Retirement fences future attempts without clearing captured bytes or
    /// suppressing a receipt from an already admitted commit.
    func retire() { retired = true }

    private func recordFailure(_ error: any Error) {
        retryableFailure = retainedIntent != nil && !retired && !Task.isCancelled
            && AnnotationOriginalEditorSaveFailure.isRetryable(error)
    }
}

enum AnnotationOriginalEditorSaveAttemptError: Error, Sendable, Equatable {
    case unavailable
}

enum AnnotationOriginalEditorSaveFailure {
    /// The original driver exposes SQLite error messages, not result codes.
    /// Admit only exact canonical SQLite transient/storage-failure messages.
    /// Ownership, CAS, schema, binding, corruption and unknown failures stay
    /// terminal; an arbitrary localized error cannot enable a repeated write.
    static func isRetryable(_ error: any Error) -> Bool {
        guard let error = error as? SQLiteError else { return false }
        let message: String
        switch error {
        case .prepareFailed(let value), .executionFailed(let value): message = value
        case .connectionFailed, .notFound, .bindFailed: return false
        }
        return [SQLITE_BUSY, SQLITE_LOCKED, SQLITE_IOERR, SQLITE_FULL].contains { code in
            guard let description = sqlite3_errstr(code) else { return false }
            return message.utf8.elementsEqual(String(cString: description).utf8)
        }
    }
}

#if os(iOS) && canImport(AnytypeOriginalEditor)
import Foundation
import UIKit
import HanlinMiniAppsBridge
#if DEBUG && targetEnvironment(simulator)
@_spi(OriginalEditorQualification) import AnytypeOriginalEditor
#else
import AnytypeOriginalEditor
#endif

/// A thin consumer of the original SDK and original annotation persistence.
/// The SDK owns native editing/export. AnnotationLocalEditorSession owns the
/// saved UUID, complete-envelope limit, transaction, revision CAS and sync queue.
@MainActor
final class AnnotationOriginalEditorMount {
    let snapshot: AnnotationLocalEditorSnapshot
    let viewController: UIViewController
    let binding: AnytypeOriginalEditorBinding
    private let local: AnnotationLocalEditorSession
    private let source: AnnotationOriginalEditorSourceObservation
    private let nativeOwner: NativeOwner
    private var saveAttempted = false
    private let saveAttempt = AnnotationOriginalEditorSaveAttempt<AnnotationLocalEditorIntent, AnnotationLocalEditorOutcome>()
    private(set) var retainedCapture: AnytypeOriginalEditorSnapshotCapture?
    private(set) var retainedFailureDirectory: URL?
    private(set) var committedOutcome: AnnotationLocalEditorOutcome?

    var hasUnconfirmedSave: Bool { saveAttempted && committedOutcome == nil }
    var canRetrySave: Bool {
        committedOutcome == nil && saveAttempt.canRetry && source.isCurrent && local.isCurrent
    }

    static var supportedFormats: Set<AnnotationLocalEditorBodyFormat> {
        get throws {
            [try AnnotationLocalEditorBodyFormat(identifier: AnytypeOriginalEditorSnapshot.format,
                                                version: AnytypeOriginalEditorSnapshot.formatVersion)]
        }
    }

    private init(local: AnnotationLocalEditorSession, snapshot: AnnotationLocalEditorSnapshot,
                 source: AnnotationOriginalEditorSourceObservation,
                 nativeOwner: NativeOwner, controller: UIViewController) {
        self.local = local
        self.snapshot = snapshot
        self.source = source
        self.nativeOwner = nativeOwner
        binding = nativeOwner.binding
        viewController = controller
    }

    static func open(local: AnnotationLocalEditorSession, snapshot: AnnotationLocalEditorSnapshot,
                     source: AnnotationOriginalEditorSourceObservation,
                     binding: AnytypeOriginalEditorBinding) async throws -> AnnotationOriginalEditorMount {
        var openedHost: AnytypeOriginalEditorHost?
        do {
            try source.bindLocal(local)
            try source.requireCurrent()
            guard local.isCurrent,
                  binding.annotationUUID == snapshot.annotationUUID,
                  binding.annotationUUID == source.annotationUUID,
                  binding.hostProfileID.utf8.elementsEqual(source.profileID.uuidString.utf8),
                  binding.expectedRevision == snapshot.revision,
                  binding.sourceWitnessSHA256 == snapshot.source.digest else {
                throw AnnotationLocalEditorError.wrongOwner
            }
            try assertUnchanged(snapshot, try await local.read())
            try source.requireCurrent()
            let lifetime = AnytypeOriginalEditorSourceLifetime(binding: binding)
            try source.bind(lifetime)
            let host = try await AnytypeOriginalEditorModule.openExistingEditor(
                binding: binding, sourceLifetime: lifetime
            ) { [source, local] candidate in
                candidate == binding && source.isCurrent && local.isCurrent
            }
            openedHost = host
            // Target resolution and ObjectOpen can both suspend. Read the same
            // original saved row again before this controller becomes visible.
            try assertUnchanged(snapshot, try await local.read())
            try source.requireCurrent()
            let controller = try host.makeViewController()
            return .init(local: local, snapshot: snapshot, source: source, nativeOwner: .existing(host), controller: controller)
        } catch {
            openedHost?.retire()
            source.retire()
            local.retire()
            throw error
        }
    }

    /// Ordinary annotation editing owns a private local-only native draft.
    /// Canonical body bytes are always read from the original saved SQLite row.
    static func openLocalAnnotation(
        local: AnnotationLocalEditorSession,
        snapshot: AnnotationLocalEditorSnapshot,
        source: AnnotationOriginalEditorSourceObservation,
        appGroup: String
    ) async throws -> AnnotationOriginalEditorMount {
        var opened: AnytypeOriginalEditorLocalAnnotationSession?
        var nativeLifetime: AnytypeOriginalEditorLocalAnnotationSourceLifetime?
        do {
            try await AnnotationOriginalEditorReplayCoordinator.shared.prepareForOriginalEditor()
            try source.bindLocal(local)
            try source.requireCurrent()
            guard local.isCurrent,
                  snapshot.annotationUUID == source.annotationUUID,
                  snapshot.annotation.id == source.annotationID else {
                throw AnnotationLocalEditorError.wrongOwner
            }
            try assertUnchanged(snapshot, try await local.read())
            try source.requireCurrent()
            let descriptor = try AnytypeOriginalEditorLocalAnnotationSource(
                hostProfileID: source.profileID.uuidString,
                annotationUUID: snapshot.annotationUUID,
                expectedRevision: snapshot.revision,
                sourceWitnessSHA256: snapshot.source.digest,
                payloadSHA256: snapshot.version?.payloadDigest
            )
            let body: AnytypeOriginalEditorLocalAnnotationBody
            if let original = try nativeBody(in: snapshot) {
                body = .nativeSnapshot(original)
            } else {
                body = .plainText(snapshot.annotation.note ?? "")
            }
            let lifetime = AnytypeOriginalEditorLocalAnnotationSourceLifetime(source: descriptor)
            nativeLifetime = lifetime
            try source.bindLocalAnnotation(lifetime, local: local, snapshot: snapshot)
            let session = try await AnytypeOriginalEditorModule.openLocalAnnotation(
                appGroup: appGroup, sourceLifetime: lifetime, body: body
            ) { [source, local] candidate in
                candidate == descriptor && source.isCurrent && local.isCurrent
            }
            opened = session
            // The original private runtime can suspend during auth/create/import.
            // Never present its controller over a changed canonical saved row.
            try assertUnchanged(snapshot, try await local.read())
            try source.requireCurrent()
            let binding = session.binding
            guard binding.annotationUUID == snapshot.annotationUUID,
                  binding.hostProfileID.utf8.elementsEqual(source.profileID.uuidString.utf8),
                  binding.expectedRevision == snapshot.revision,
                  binding.sourceWitnessSHA256 == snapshot.source.digest else {
                throw AnnotationLocalEditorError.wrongOwner
            }
            return .init(local: local, snapshot: snapshot, source: source,
                         nativeOwner: .local(session), controller: try session.makeViewController())
        } catch {
            opened?.retire()
            nativeLifetime?.retire()
            source.retire()
            local.retire()
            throw error
        }
    }

    /// Capture once, then keep the exact prepared save across eligible storage
    /// failures. Native export is terminal; Retry never mounts or recaptures it.
    func save(textPreview: String? = nil) async throws -> AnnotationLocalEditorOutcome {
        guard !saveAttempted else { throw AnnotationLocalEditorError.busy }
        saveAttempted = true
        do {
            let outcome = try await saveAttempt.perform(preparing: {
                try source.requireCurrent()
                guard local.isCurrent else { throw AnnotationLocalEditorError.retired }
                viewController.view.isUserInteractionEnabled = false
                viewController.view.endEditing(true)
                // Only the SDK's registered-write/RPC barrier proves a flush.
                let (capture, originalPreview) = try await nativeOwner.capture(
                    maximumBodyBytes: TorahAnnotationPayloadLimits.maximumBodyBytes,
                    qualificationPreview: textPreview
                )
                retainedCapture = capture
                guard capture.snapshot.provenance.matchesCaptureBinding(binding) else {
                    throw AnnotationLocalEditorError.wrongOwner
                }
                try source.requireCurrent()
                try Self.assertUnchanged(snapshot, try await local.read())
                try source.requireCurrent()
                let body = TorahAnnotationEnvelope.RichBody(
                    format: AnytypeOriginalEditorSnapshot.format,
                    formatVersion: AnytypeOriginalEditorSnapshot.formatVersion,
                    bytes: capture.snapshot.bodyBytes
                )
                return try local.prepareSave(
                    snapshot: snapshot, mutationID: UUID(), body: body,
                    textPreview: originalPreview, editorRevision: capture.snapshot.nativeArchiveSHA256
                )
            }, committing: { intent in
                // Preserve the original qualification host's retirement. The
                // local SDK's captured source remains alive through host CAS.
                if case .existing(let host) = nativeOwner { host.retire() }
                return try await local.save(intent)
            })
            finishSave(outcome)
            return outcome
        } catch {
            retainFailedSave(error)
            throw error
        }
    }

    /// Uses the original transaction owner and prepared mutation ID. Its own
    /// ledger distinguishes exact durable replay from stale source/revision;
    /// reading a new snapshot here would incorrectly replace that authority.
    func retrySave() async throws -> AnnotationLocalEditorOutcome {
        guard canRetrySave else { throw AnnotationLocalEditorError.retired }
        do {
            let outcome = try await saveAttempt.retry(validatingOwner: {
                try source.requireCurrent()
                guard local.isCurrent else { throw AnnotationLocalEditorError.retired }
            }, committing: { intent in
                try await local.save(intent)
            })
            finishSave(outcome)
            return outcome
        } catch {
            retainFailedSave(error)
            throw error
        }
    }

    private func finishSave(_ outcome: AnnotationLocalEditorOutcome) {
        // Both outcome cases acknowledge a real durable commit. No late
        // cancellation/currentness check may convert this receipt to failure.
        committedOutcome = outcome
        retire()
    }

    private func retainFailedSave(_ error: any Error) {
        if let failure = error as? AnytypeOriginalEditorSnapshotCaptureFailure {
            retainedFailureDirectory = failure.retainedDirectoryURL
        }
        // A capture/validation failure has no prepared write to retry.
        // Keep source authority only for an eligible storage error after a
        // complete capture, under this SAME still-live original host owner.
        if Task.isCancelled || !saveAttempt.canRetry || !source.isCurrent || !local.isCurrent {
            retire()
        }
    }


    func setMiniAppsAction(
        _ handler: @escaping @MainActor (Result<AnytypeOriginalEditorMiniAppsContext, Error>) -> Void
    ) throws {
        try source.requireCurrent()
        guard !saveAttempted, case .local(let session) = nativeOwner else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        try session.setMiniAppsAction(title: String(localized: "Mini Apps"), handler: handler)
    }

    func miniAppsContext() async throws -> AnytypeOriginalEditorMiniAppsContext {
        _ = try await readCurrentSnapshot()
        guard !saveAttempted, case .local(let session) = nativeOwner else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        let context = try await session.captureMiniAppsContext()
        _ = try await readCurrentSnapshot()
        return context
    }

    /// Export original native file blocks only after the launch baseline has
    /// been saved and reopened. A stale row or retired owner cannot export data.
    func miniAppsFiles(context: AnytypeOriginalEditorMiniAppsContext) async throws
        -> [AnytypeOriginalEditorMiniAppsFile] {
        _ = try await readCurrentSnapshot()
        guard !saveAttempted, case .local(let session) = nativeOwner else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        let files = try await session.exportMiniAppsFiles(context: context, maximumBytes: OtzariaMiniAppsNativeFileBudget.maximumBytes)
        _ = try await readCurrentSnapshot()
        return files
    }

    /// Save the full original native draft before another process may suspend
    /// or terminate us. Context alone cannot preserve unsaved rich formatting.
    func prepareMiniAppsLaunch(context: AnytypeOriginalEditorMiniAppsContext) async throws
        -> (context: AnytypeOriginalEditorMiniAppsContext, outcome: AnnotationLocalEditorOutcome) {
        guard !saveAttempted, case .local(let session) = nativeOwner else {
            throw AnnotationLocalEditorError.busy
        }
        saveAttempted = true
        do {
            _ = try await readCurrentSnapshot()
            viewController.view.isUserInteractionEnabled = false
            viewController.view.endEditing(true)
            let launch = try await session.captureMiniAppsLaunch(context: context,
                maximumBodyBytes: TorahAnnotationPayloadLimits.maximumBodyBytes)
            let outcome = try await commitMiniAppsCapture(launch.capture, mutationID: UUID(), resultJSON: nil)
            return (launch.context, outcome)
        } catch {
            retainCaptureFailure(error)
            if !(await resumeMiniAppsEditingAfterConflict()) { retire() }
            throw error
        }
    }

    /// A context conflict before dispatch does not retire the native draft.
    /// Revalidate the same canonical row before making that draft editable again;
    /// an uncertain native write or completed terminal capture cannot be resumed.
    func resumeMiniAppsEditingAfterConflict() async -> Bool {
        guard retainedCapture == nil, committedOutcome == nil,
              case .local(let session) = nativeOwner, session.canContinueEditing else { return false }
        do {
            _ = try await readCurrentSnapshot()
            guard session.canContinueEditing else { return false }
            saveAttempted = false
            viewController.view.isUserInteractionEnabled = true
            return true
        } catch { return false }
    }

    func restoreMiniAppsContext(_ context: AnytypeOriginalEditorMiniAppsContext) async throws
        -> AnytypeOriginalEditorMiniAppsContext {
        _ = try await readCurrentSnapshot()
        guard !saveAttempted, case .local(let session) = nativeOwner else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        let restored = try await session.restoreMiniAppsContext(context)
        _ = try await readCurrentSnapshot()
        return restored
    }

    func applyMiniApps(_ result: MiniAppResult, context: AnytypeOriginalEditorMiniAppsContext,
                      text: String, attachments: [AnytypeOriginalEditorMiniAppsAttachment]) async throws
        -> AnnotationLocalEditorOutcome {
        guard !saveAttempted, result.status == .success,
              case .local(let session) = nativeOwner else { throw AnnotationLocalEditorError.busy }
        let action: AnytypeOriginalEditorMiniAppsAction
        switch result.operation {
        case .insert: action = .insert
        case .replaceSelection: action = .replaceSelection
        case .replaceDocument: action = .replaceDocument
        default: throw MiniAppBridgeError.conflictingResult
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let identity = String(decoding: try encoder.encode(result), as: UTF8.self)
        saveAttempted = true
        do {
            _ = try await readCurrentSnapshot()
            viewController.view.isUserInteractionEnabled = false
            viewController.view.endEditing(true)
            let captured = try await session.applyMiniAppsResult(requestID: result.requestID,
                context: context, action: action, text: text, attachments: attachments,
                maximumBodyBytes: TorahAnnotationPayloadLimits.maximumBodyBytes)
            return try await commitMiniAppsCapture(captured, mutationID: result.requestID, resultJSON: identity)
        } catch {
            retainCaptureFailure(error)
            if !(await resumeMiniAppsEditingAfterConflict()) { retire() }
            throw error
        }
    }

    private func commitMiniAppsCapture(_ captured: AnytypeOriginalEditorLocalAnnotationCapture,
                                      mutationID: UUID, resultJSON: String?) async throws -> AnnotationLocalEditorOutcome {
        let capture = captured.nativeCapture
        retainedCapture = capture
        guard capture.snapshot.provenance.matchesCaptureBinding(binding) else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        _ = try await readCurrentSnapshot()
        let body = TorahAnnotationEnvelope.RichBody(format: AnytypeOriginalEditorSnapshot.format,
            formatVersion: AnytypeOriginalEditorSnapshot.formatVersion, bytes: capture.snapshot.bodyBytes)
        let intent = try local.prepareSave(snapshot: snapshot, mutationID: mutationID, body: body,
            textPreview: captured.textPreview, editorRevision: capture.snapshot.nativeArchiveSHA256)
        let outcome: AnnotationLocalEditorOutcome
        if let resultJSON { outcome = try await local.saveMiniApps(intent, resultJSON: resultJSON) }
        else { outcome = try await local.save(intent) }
        // This is a durable original-host receipt, even if presentation ownership
        // retired during the worker. There is no post-commit throwing check.
        committedOutcome = outcome
        nativeOwner.retire()
        source.retire()
        local.retire()
        return outcome
    }

    private func retainCaptureFailure(_ error: Error) {
        if let failure = error as? AnytypeOriginalEditorSnapshotCaptureFailure {
            retainedFailureDirectory = failure.retainedDirectoryURL
        }
    }

    func readCurrentSnapshot() async throws -> AnnotationLocalEditorSnapshot {
        try source.requireCurrent()
        guard local.isCurrent else { throw AnnotationLocalEditorError.retired }
        let actual = try await local.read()
        try source.requireCurrent()
        try Self.assertUnchanged(snapshot, actual)
        return actual
    }


    #if DEBUG && targetEnvironment(simulator)
    func prepareProcessResume(
        session: AnytypeOriginalEditorQualificationSession,
        snapshot native: AnytypeOriginalEditorSnapshot,
        currentSource: AnytypeOriginalEditorQualificationSource,
        context: AnytypeOriginalEditorProcessResumeContext
    ) async throws -> AnytypeOriginalEditorProcessResumeReceipt {
        try source.requireCurrent()
        guard local.isCurrent else { throw AnnotationLocalEditorError.retired }
        guard case .existing(let host) = nativeOwner else { throw AnnotationLocalEditorError.wrongOwner }
        return try await session.prepareProcessResume(
            host: host, snapshot: native, currentSource: currentSource, context: context
        ) { [source, local] candidate in
            candidate == currentSource && source.isCurrent && local.isCurrent
        }
    }
    #endif


    func retire() {
        saveAttempt.retire()
        nativeOwner.retire()
        source.retire()
        local.retire()
    }

    static func assertUnchanged(_ expected: AnnotationLocalEditorSnapshot,
                                _ actual: AnnotationLocalEditorSnapshot) throws {
        guard actual.sessionID == expected.sessionID,
              actual.annotationUUID == expected.annotationUUID,
              actual.annotation.id == expected.annotation.id,
              actual.databaseURL.absoluteString.utf8.elementsEqual(expected.databaseURL.absoluteString.utf8) else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        guard actual.source == expected.source else { throw AnnotationExchangeError.staleSource }
        guard actual.revision == expected.revision, actual.version == expected.version else {
            throw AnnotationExchangeError.staleRevision
        }
    }

    static func nativeBody(in snapshot: AnnotationLocalEditorSnapshot) throws -> AnytypeOriginalEditorSnapshot? {
        guard let document = snapshot.document else { return nil }
        guard case .supported(let envelope, _) = document,
              envelope.annotationUUID == snapshot.annotationUUID,
              envelope.deletionState == .active,
              envelope.source == snapshot.source.metadata,
              snapshot.version?.sourceDigest == snapshot.source.digest,
              snapshot.version?.destinationsJSON == "[]" else {
            throw AnnotationLocalEditorError.unsupportedEnvelope
        }
        guard let body = envelope.richBody else { return nil }
        guard body.format == AnytypeOriginalEditorSnapshot.format,
              body.formatVersion == AnytypeOriginalEditorSnapshot.formatVersion else {
            throw AnnotationLocalEditorError.unsupportedBody
        }
        return try AnytypeOriginalEditorSnapshot(bodyBytes: body.bytes,
            maximumBodyBytes: TorahAnnotationPayloadLimits.maximumBodyBytes)
    }

    @MainActor
    private enum NativeOwner {
        case existing(AnytypeOriginalEditorHost)
        case local(AnytypeOriginalEditorLocalAnnotationSession)

        var binding: AnytypeOriginalEditorBinding {
            switch self {
            case .existing(let host): host.binding
            case .local(let session): session.binding
            }
        }

        func capture(maximumBodyBytes: Int, qualificationPreview: String?) async throws
            -> (AnytypeOriginalEditorSnapshotCapture, String) {
            switch self {
            case .existing(let host):
                guard let qualificationPreview else { throw AnnotationLocalEditorError.invalidPreview }
                return (try await host.captureNativeSnapshot(maximumBodyBytes: maximumBodyBytes),
                        qualificationPreview)
            case .local(let session):
                guard qualificationPreview == nil else { throw AnnotationLocalEditorError.invalidPreview }
                let captured = try await session.captureNativeSnapshot(maximumBodyBytes: maximumBodyBytes)
                return (captured.nativeCapture, captured.textPreview)
            }
        }

        func retire() {
            switch self {
            case .existing(let host): host.retire()
            case .local(let session): session.retire()
            }
        }
    }

    isolated deinit {
        nativeOwner.retire()
        source.retire()
        local.retire()
    }
}
#endif
