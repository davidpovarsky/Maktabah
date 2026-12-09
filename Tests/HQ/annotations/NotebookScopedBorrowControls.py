#!/usr/bin/env python3
"""Original owner/lifetime + complete host adapter, with explicit boundary ports.

This is a Swift/macOS component check. The native workspace and UI lifetime are
the byte-identical published originals. Notebook projection/UI, native transport,
recovery journal and Annotation Exchange are explicit in-memory test ports.
It does not qualify an SDK artifact, native storage, mounted UI or three apps.
"""
from __future__ import annotations
import argparse
import datetime
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import time

ENGINE = r'''
import Foundation
public enum AnyEngineError: Error, Sendable {
    case invalidOperation(String), accountChanged, http(Int, String)
}
'''

HOST = r'''
import Foundation
import PinkhaAnyEngine
public enum AnyHostError: Error, Sendable { case sessionClosed, engineRestarted, wrongWorkspace }
public struct AnyManagedDocumentTransport {
    public struct Scope: Sendable {
        public let accountID: String
        public let spaceID: String
        public let generation: UUID
        public let engineStartedAt: String
        public init(accountID: String, spaceID: String) {
            self.accountID = accountID; self.spaceID = spaceID
            generation = UUID(); engineStartedAt = "fixture-original-run"
        }
    }
}
public final class ResourceTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Int] = [:]
    public init() {}
    public func change(_ key: String, _ delta: Int) { lock.withLock { values[key, default: 0] += delta } }
    public func count(_ key: String) -> Int { lock.withLock { values[key, default: 0] } }
}
public final class TrackedResource: @unchecked Sendable {
    let tracker: ResourceTracker; let key: String
    public init(_ key: String, _ tracker: ResourceTracker) {
        self.key = key; self.tracker = tracker; tracker.change(key, 1)
    }
    deinit { tracker.change(key, -1) }
}
public actor ReadProbe {
    public struct Value: Sendable {
        public var source = "מקור עִם נִקּוּד — e\u{301} / é / 📖"
        public var revision = "native:1"
        public var badDocumentID = false
        public var permitsEdit = false
    }
    public private(set) var reads = 0
    public private(set) var borrows = 0
    public private(set) var activeBorrows = 0
    public private(set) var cancelledReads = 0
    public var hold = false
    public var fail = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    public var value = Value()
    public init() {}
    public func configure(hold: Bool? = nil, fail: Bool? = nil,
                          revision: String? = nil, badDocumentID: Bool? = nil,
                          permitsEdit: Bool? = nil) {
        if let hold { self.hold = hold }; if let fail { self.fail = fail }
        if let revision { value.revision = revision }
        if let badDocumentID { value.badDocumentID = badDocumentID }
        if let permitsEdit { value.permitsEdit = permitsEdit }
    }
    public func enterBorrow() { borrows += 1; activeBorrows += 1 }
    public func leaveBorrow() { activeBorrows -= 1 }
    public func read() async throws -> Value {
        precondition(activeBorrows > 0, "read escaped original borrow")
        reads += 1
        if hold { await withCheckedContinuation { waiters.append($0) } }
        if Task.isCancelled { cancelledReads += 1 }
        if fail { throw AnyEngineError.invalidOperation("injected read failure") }
        return value
    }
    public func release() {
        hold = false
        let held = waiters; waiters.removeAll()
        for waiter in held { waiter.resume() }
    }
}
public final class AnyStructuralIntentJournal: Sendable {
    public let networkID = "fixture-network"
    public let tracker: ResourceTracker
    public init(tracker: ResourceTracker) { self.tracker = tracker }
}
public struct AnyWorkspace: Sendable {
    public let accountID: String; public let spaceID: String
    public init(accountID: String, spaceID: String) { self.accountID = accountID; self.spaceID = spaceID }
}
public final class AnyHTTPClient: Sendable { public init() {} }
public final class AnyApplicationSession: Sendable {
    public let generation: UUID; public let engineStartedAt: String
    public init(scope: AnyManagedDocumentTransport.Scope) {
        generation = scope.generation; engineStartedAt = scope.engineStartedAt
    }
}
public struct AnyManagedWorkspacePage: Sendable {}
public struct AnyManagedWorkspaceCreationReceipt: Sendable {}
public struct AnyManagedWorkspaceCreationRecovery: Sendable {}
public struct AnyManagedWorkspacePendingCreation: Sendable {}
public struct AnyManagedExperimentalStructuralOwner: Sendable {}
public enum AnyManagedStructuralWriterSelectionError: Error { case disabledSelection }
public final class AnyManagedWorkspaceService: Sendable {
    public let scope: AnyManagedDocumentTransport.Scope
    public let probe: ReadProbe
    public let tracker: ResourceTracker
    public init(scope: AnyManagedDocumentTransport.Scope, probe: ReadProbe, tracker: ResourceTracker) {
        self.scope = scope; self.probe = probe; self.tracker = tracker
    }
    public static func attach(client: AnyHTTPClient, session: AnyApplicationSession,
                              journal: AnyStructuralIntentJournal, objects: Int, blocks: Int,
                              expectedNetworkID: String) async throws -> AnyManagedWorkspaceService {
        fatalError("unselected native attach port")
    }
    public func validate() async throws {}
    public func request(method: String, path: [String], body: Data?) async throws -> Data { fatalError("unselected request") }
    public func list(after: String?) async throws -> AnyManagedWorkspacePage { fatalError("unselected list") }
    public func create(creationID: UUID, title: String, initialParagraph: String) async throws -> AnyManagedWorkspaceCreationReceipt { fatalError("write must not execute") }
    public func reconcile(creationID: UUID, title: String, initialParagraph: String) async throws -> AnyManagedWorkspaceCreationReceipt? { fatalError("write must not execute") }
    public func creationRecovery(creationID: UUID) async throws -> AnyManagedWorkspaceCreationRecovery { fatalError("unselected recovery") }
    public func resumeOriginalCreation(creationID: UUID, title: String, initialParagraph: String) async throws -> AnyManagedWorkspaceCreationReceipt { fatalError("write must not execute") }
    public func pendingCreations() async throws -> [AnyManagedWorkspacePendingCreation] { fatalError("unselected pending") }
}
'''

NATIVE_PORTS = r'''
import Foundation
import PinkhaAnyHost
import PinkhaAnyEngine
import PinkhaAnyUI
public final class AnyNativeWorkspaceOwner: Sendable {
    public let session: AnyApplicationSession
    public let workspace: AnyWorkspace
    public let client = AnyHTTPClient()
    public let journal: AnyStructuralIntentJournal
    public let objects = 0; public let blocks = 0
    public init(service: AnyManagedWorkspaceService, journal: AnyStructuralIntentJournal) {
        session = .init(scope: service.scope)
        workspace = .init(accountID: service.scope.accountID, spaceID: service.scope.spaceID)
        self.journal = journal
    }
}
public final class AnyNativeApplication: Sendable {
    public func bindManagedExperimentalStructuralOwner(expectedOwner: AnyNativeWorkspaceOwner,
        authorize: @escaping @Sendable () async throws -> Void) async throws -> AnyManagedExperimentalStructuralOwner {
        fatalError("unselected structural writer")
    }
}
public final class AnyNativeLibraryRecovery: Sendable {
    public let workspace: AnyWorkspace
    let journal: AnyStructuralIntentJournal; let probe: ReadProbe
    public init(workspace: AnyWorkspace, journal: AnyStructuralIntentJournal, probe: ReadProbe) {
        self.workspace = workspace; self.journal = journal; self.probe = probe
    }
    public func requireWorkspace(_ expected: AnyWorkspace) throws {
        guard expected.accountID == workspace.accountID, expected.spaceID == workspace.spaceID else {
            throw AnyHostError.wrongWorkspace
        }
    }
    public func withStructuralIntentJournal<Value: Sendable>(workspace: AnyWorkspace, networkID: String,
        _ operation: @escaping @Sendable (AnyStructuralIntentJournal) async throws -> Value) async throws -> Value {
        try requireWorkspace(workspace)
        await probe.enterBorrow()
        do { let value = try await operation(journal); await probe.leaveBorrow(); return value }
        catch { await probe.leaveBorrow(); throw error }
    }
}
@MainActor
public final class AnyNativePresentationSession {
    public let workspace: AnyNativeManagedWorkspace
    public var beforeReturn: (@MainActor () async -> Void)?
    public private(set) var requests: [(String, String)] = []
    public init(workspace: AnyNativeManagedWorkspace) { self.workspace = workspace }
    public func managedEditorWorkspace(expectedAccountID: String, expectedSpaceID: String) async throws -> AnyNativeManagedWorkspace {
        requests.append((expectedAccountID, expectedSpaceID))
        await beforeReturn?()
        return workspace
    }
}
@MainActor
public func fixtureWorkspace(service: AnyManagedWorkspaceService,
                             lifetime: AnyUIPresentationLifetime) throws -> AnyNativeManagedWorkspace {
    let journal = AnyStructuralIntentJournal(tracker: service.tracker)
    let recovery = AnyNativeLibraryRecovery(workspace: .init(accountID: service.scope.accountID,
        spaceID: service.scope.spaceID), journal: journal, probe: service.probe)
    return try AnyNativeManagedWorkspace(service: service, displayName: "fixture",
        lifetime: lifetime, recovery: recovery, expectedNetworkID: journal.networkID,
        closeWorkspace: {})
}
'''

UNIFIED = r'''
import Foundation
import PinkhaAnyHost
public struct UnifiedDocumentScope: Sendable, Equatable {
    public let accountID: String; public let workspaceID: String; public let spaceID: String
    public init(accountID: String, workspaceID: String, spaceID: String) {
        self.accountID = accountID; self.workspaceID = workspaceID; self.spaceID = spaceID
    }
}
public struct UnifiedDocumentReference: Sendable, Equatable {
    public let scope: UnifiedDocumentScope; public let logicalID: UUID; public let nativeObjectID: String
    public init(scope: UnifiedDocumentScope, logicalID: UUID, nativeObjectID: String) {
        self.scope = scope; self.logicalID = logicalID; self.nativeObjectID = nativeObjectID
    }
}
public struct ManagedDocumentsAdapter: Sendable {
    public let scope: UnifiedDocumentScope
    public let service: AnyManagedWorkspaceService
    private let token: TrackedResource
    public var tracker: ResourceTracker { service.tracker }
    public init(service: AnyManagedWorkspaceService, workspaceID: String) throws {
        self.service = service
        scope = .init(accountID: service.scope.accountID, workspaceID: workspaceID, spaceID: service.scope.spaceID)
        token = TrackedResource("adapter", service.tracker)
    }
    public func read(_ reference: UnifiedDocumentReference) async throws -> ReadProbe.Value {
        guard reference.scope == scope else { throw AnyHostError.wrongWorkspace }
        return try await service.probe.read()
    }
}
public actor ManagedDocumentsOfflineQueue {
    public let scope: UnifiedDocumentScope
    private let journal: AnyStructuralIntentJournal
    private let token: TrackedResource
    public init(scope: UnifiedDocumentScope, journal: AnyStructuralIntentJournal) throws {
        self.scope = scope; self.journal = journal
        token = TrackedResource("queue", journal.tracker)
    }
}
'''

NOTEBOOK = r'''
import Foundation
public enum NoteSyntax: Sendable, Equatable { case markdown, asciidoc }
public struct NotebookEditorConfiguration: Sendable {
    public let isReadOnly: Bool
    public let supportedCommands: Set<String>
    public let toolbarCommands: [String]
    public let showsWritingBar: Bool
    public init(isReadOnly: Bool = false, supportedCommands: Set<String> = [],
                toolbarCommands: [String] = [], showsWritingBar: Bool = true) {
        self.isReadOnly = isReadOnly; self.supportedCommands = supportedCommands
        self.toolbarCommands = toolbarCommands; self.showsWritingBar = showsWritingBar
    }
}
@MainActor
public final class NotebookEditorSession {
    public let fixtureStorage: any NotebookEditorStorage
    public let configuration: NotebookEditorConfiguration
    public private(set) var document: NotebookEditorDocument?
    public private(set) var isBusy = false
    public init(storage: any NotebookEditorStorage, configuration: NotebookEditorConfiguration = .init()) {
        fixtureStorage = storage; self.configuration = configuration
    }
    public func open(documentID: String) async throws {
        guard !isBusy else { throw NotebookEditorError.busy }
        isBusy = true; defer { isBusy = false }
        let value = try await fixtureStorage.load(documentID: documentID)
        try Task.checkCancellation()
        document = value
    }
}
'''

NOTEBOOK_UNIFIED = r'''
import Foundation
import NotebookKit
import UnifiedDocumentsSDK
import PinkhaAnyHost
public enum NotebookUnifiedProjectionSelection: Sendable { case readOnlyDocument }
public enum NotebookUnifiedQueueDrainPolicy: Sendable { case hostManaged }
@MainActor
public final class NotebookUnifiedEditorStorage: NotebookEditorStorage {
    private let store: ManagedDocumentsAdapter
    private let queue: ManagedDocumentsOfflineQueue
    private let resolve: @MainActor (UUID) async throws -> UnifiedDocumentReference
    private let register: @MainActor (UnifiedDocumentReference) async throws -> Void
    private let token: TrackedResource
    public init(store: ManagedDocumentsAdapter, queue: ManagedDocumentsOfflineQueue,
                queueDrainPolicy: NotebookUnifiedQueueDrainPolicy = .hostManaged,
                resolveReference: @escaping @MainActor (UUID) async throws -> UnifiedDocumentReference,
                registerReference: @escaping @MainActor (UnifiedDocumentReference) async throws -> Void,
                selection: NotebookUnifiedProjectionSelection = .readOnlyDocument) {
        self.store = store; self.queue = queue; resolve = resolveReference; register = registerReference
        token = TrackedResource("projection", store.tracker)
    }
    public static func documentID(for logicalID: UUID) -> String { logicalID.uuidString.lowercased() }
    public func load(documentID: String) async throws -> NotebookEditorDocument {
        guard let id = UUID(uuidString: documentID) else { throw NotebookEditorStorageError.notFound }
        let ref = try await resolve(id)
        let value = try await store.read(ref)
        return .init(documentID: value.badDocumentID ? "foreign-document" : documentID,
            projectionID: "original-native-document", revision: value.revision,
            title: "כותרת מקורית", source: value.source,
            opaqueState: Data([0, 1, 255]), capabilities: value.permitsEdit ? .editSource : .readOnly)
    }
    public func create(request: NotebookEditorCreateRequest) async throws -> NotebookEditorDocument { fatalError("projection write must not execute") }
    public func save(changes: NotebookEditorChanges, basedOn: NotebookEditorDocument) async throws -> NotebookEditorDocument { fatalError("projection write must not execute") }
}
'''

LEDGER = r'''
import Foundation
import UnifiedDocumentsSDK
enum AnnotationExchangeUnifiedDocumentsError: Error, Equatable, Sendable {
    case wrongScope, wrongOwner, staleObservation, sharedAuthorityUnavailable
}
struct AnnotationExchangeUnifiedScope: Sendable {
    let annotationUUID: UUID; let documents: UnifiedDocumentScope
}
struct AnnotationExchangeUnifiedIntent: Sendable { let operationID: UUID }
struct AnnotationExchangeUnifiedHead: Equatable, Sendable { var generation: Int }
struct AnnotationExchangeUnifiedRetainedIntent: Sendable {
    let intent: AnnotationExchangeUnifiedIntent
    var target: UnifiedDocumentReference?
    var preparationReceipt: Data?
    var head: AnnotationExchangeUnifiedHead
}
@MainActor
final class AnnotationExchangeUnifiedDocumentsLedger {
    let scope: AnnotationExchangeUnifiedScope
    var retained: AnnotationExchangeUnifiedRetainedIntent
    var valid = true
    init(scope: AnnotationExchangeUnifiedScope, retained: AnnotationExchangeUnifiedRetainedIntent) {
        self.scope = scope; self.retained = retained
    }
    func retainedOriginalIntent(operationID: UUID) throws -> AnnotationExchangeUnifiedRetainedIntent? {
        guard valid else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
        return operationID == retained.intent.operationID ? retained : nil
    }
    func recheckOriginalSourceAndConsent(_ intent: AnnotationExchangeUnifiedIntent) throws -> AnnotationExchangeUnifiedRetainedIntent {
        guard valid, intent.operationID == retained.intent.operationID else {
            throw AnnotationExchangeUnifiedDocumentsError.staleObservation
        }
        return retained
    }
}
'''

TESTS = r'''
import Foundation
import NotebookKit
import NotebookUnifiedDocuments
import PinkhaAnyHost
import PinkhaAnyUI
import PinkhaAnyNative
import UnifiedDocumentsSDK

@MainActor final class Flag { var value = false }
struct CheckFailure: Error, CustomStringConvertible { let description: String }
@MainActor enum Checks {
    static var assertions = 0
    static func require(_ value: Bool, _ message: String) throws {
        assertions += 1; if !value { throw CheckFailure(description: message) }
    }
    static func refuses(_ work: () async throws -> Void, _ message: String) async throws {
        do { try await work() } catch is CheckFailure { throw CheckFailure(description: message + ": test boundary failed") }
        catch { assertions += 1; return }
        throw CheckFailure(description: message + ": unexpectedly succeeded")
    }
    static func until(_ condition: () async -> Bool, _ message: String) async throws {
        for _ in 0..<2000 { if await condition() { assertions += 1; return }; await Task.yield() }
        throw CheckFailure(description: message + ": not observed")
    }
}
@MainActor final class Fixture {
    let probe = ReadProbe()
    let tracker = ResourceTracker()
    let lifetime = AnyUIPresentationLifetime()
    let workspace: AnyNativeManagedWorkspace
    let presentation: AnyNativePresentationSession
    let ledger: AnnotationExchangeUnifiedDocumentsLedger
    let owner = Flag()
    let operationID = UUID()
    let logicalID = UUID()
    var documentID: String { NotebookUnifiedEditorStorage.documentID(for: logicalID) }
    init(nativeAccount: String = "account", nativeSpace: String = "space") throws {
        let service = AnyManagedWorkspaceService(scope: .init(accountID: nativeAccount, spaceID: nativeSpace),
            probe: probe, tracker: tracker)
        workspace = try fixtureWorkspace(service: service, lifetime: lifetime)
        presentation = .init(workspace: workspace)
        let scope = UnifiedDocumentScope(accountID: "account", workspaceID: "explicit-workspace", spaceID: "space")
        let reference = UnifiedDocumentReference(scope: scope, logicalID: logicalID, nativeObjectID: "native-original")
        ledger = .init(scope: .init(annotationUUID: logicalID, documents: scope),
            retained: .init(intent: .init(operationID: operationID), target: reference,
                preparationReceipt: Data([4, 5, 6]), head: .init(generation: 7)))
        owner.value = true
    }
    func open() async throws -> OtzariaNotebookUnifiedDocuments.ReviewPresentation {
        try await OtzariaNotebookUnifiedDocuments.makeUnselectedReview(ledger: ledger,
            operationID: operationID, presentation: presentation, requireCurrentOriginalOwner: { [owner] in
                guard owner.value else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
            })
    }
    func released() async throws {
        try await Checks.until({ self.tracker.count("adapter") == 0 && self.tracker.count("queue") == 0
            && self.tracker.count("projection") == 0 }, "borrowed objects released")
        try Checks.require(await probe.activeBorrows == 0, "original journal borrow closed")
    }
}
@main struct Main {
    @MainActor static func main() async {
        var results: [[String: Any]] = []
        func run(_ name: String, _ work: @MainActor () async throws -> Void) async {
            let before = Checks.assertions
            do { try await work(); results.append(["name":name,"status":"PASS","assertions":Checks.assertions-before]) }
            catch { results.append(["name":name,"status":"FAIL","error":String(describing:error),"assertions":Checks.assertions-before]) }
        }
        await run("exact read-only original value and explicit scope") {
            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)
            try Checks.require(review.isCurrent, "current presentation")
            try Checks.require(session.document?.source.utf8.elementsEqual("מקור עִם נִקּוּד — e\u{301} / é / 📖".utf8) == true, "exact Unicode")
            try Checks.require(session.document?.documentID == f.documentID && session.document?.opaqueState == Data([0,1,255]), "original identity/opaque bytes")
            try Checks.require(session.document?.capabilities == .readOnly && session.configuration.isReadOnly, "read-only provider and UI")
            try Checks.require(session.configuration.toolbarCommands.isEmpty && !session.configuration.showsWritingBar, "original UI commands disabled")
            try Checks.require(f.presentation.requests.count == 1 && f.presentation.requests[0].0 == "account" && f.presentation.requests[0].1 == "space", "explicit native scope")
            try await f.released(); await review.retireAndWait()
        }
        await run("each reload re-enters original journal borrow") {
            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)
            try await f.released(); try await session.open(documentID: f.documentID); try await f.released()
            let borrows = await f.probe.borrows, reads = await f.probe.reads
            try Checks.require(borrows == 2 && reads == 2, "two distinct original borrows")
            await review.retireAndWait()
        }
        await run("writes and creation denied before original dispatch") {
            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)
            let baseline = try unwrap(session.document)
            try await Checks.refuses({ _ = try await session.fixtureStorage.create(request: .init(title:"no write")) }, "creation refusal")
            try await Checks.refuses({ _ = try await session.fixtureStorage.save(changes:.init(source:"no write"),basedOn:baseline) }, "save refusal")
            let reads = await f.probe.reads, borrows = await f.probe.borrows
            try Checks.require(reads == 1 && borrows == 1, "no native redispatch")
            await review.retireAndWait()
        }
        await run("exact document ID rejects alternate spelling") {
            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)
            try await Checks.refuses({ try await session.open(documentID:f.documentID.uppercased()) }, "uppercase alternate ID")
            try Checks.require(await f.probe.borrows == 1, "rejected before borrow")
            await review.retireAndWait()
        }
        await run("wrong native account refused") {
            let f = try Fixture(nativeAccount:"other")
            try await Checks.refuses({ _ = try await f.open() }, "foreign account")
            try Checks.require(await f.probe.borrows == 0, "no foreign native operation")
        }
        await run("wrong native Space refused") {
            let f = try Fixture(nativeSpace:"other")
            try await Checks.refuses({ _ = try await f.open() }, "foreign Space")
            try Checks.require(await f.probe.borrows == 0, "no foreign native operation")
        }
        await run("logical annotation identity checked before workspace") {
            let f = try Fixture(); f.ledger.retained.target = .init(scope:f.ledger.scope.documents,logicalID:UUID(),nativeObjectID:"native-original")
            try await Checks.refuses({ _ = try await f.open() }, "foreign logical identity")
            try Checks.require(f.presentation.requests.isEmpty, "no native workspace request")
        }
        await run("missing preparation is not an admission") {
            let f = try Fixture(); f.ledger.retained.preparationReceipt = nil
            try await Checks.refuses({ _ = try await f.open() }, "missing preparation")
            try Checks.require(f.presentation.requests.isEmpty, "no native workspace request")
        }
        await run("retained head changes during original workspace await") {
            let f = try Fixture(); f.presentation.beforeReturn = { f.ledger.retained.head.generation += 1 }
            try await Checks.refuses({ _ = try await f.open() }, "stale head")
            try Checks.require(await f.probe.borrows == 0, "no stale borrow")
        }
        await run("source owner changes during workspace await") {
            let f = try Fixture(); f.presentation.beforeReturn = { f.owner.value = false }
            try await Checks.refuses({ _ = try await f.open() }, "retired source")
            try Checks.require(await f.probe.borrows == 0, "no stale source borrow")
        }
        await run("retired review cannot use retained raw session") {
            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)
            review.retire(); review.retire()
            try Checks.require(review.session == nil && !review.isCurrent, "retirement clears publication")
            try Checks.require(f.workspace.isCurrent, "other workspace consumers preserved")
            try await Checks.refuses({ try await session.open(documentID:f.documentID) }, "late session load")
            try Checks.require(await f.probe.borrows == 1, "late read never admitted")
            await review.retireAndWait()
        }
        await run("native revoke clears session synchronously") {
            let f = try Fixture(); let review = try await f.open()
            f.lifetime.revoke()
            try Checks.require(review.session == nil && !review.isCurrent, "revoke-before-drain publication")
            await f.lifetime.drain(); try await f.released()
        }
        await run("caller cancellation waits original noncooperative read") {
            let f = try Fixture(); await f.probe.configure(hold:true)
            let opening = Task { try await f.open() }
            try await Checks.until({ await f.probe.reads == 1 }, "read admitted")
            opening.cancel(); await f.probe.release()
            try await Checks.refuses({ _ = try await opening.value }, "cancelled opening")
            try Checks.require(await f.probe.cancelledReads == 1, "native work received cancellation")
            try Checks.require(f.workspace.isCurrent, "caller cancellation preserves shared workspace")
            try await f.released()
        }
        await run("native drain joins held review without a callback cycle") {
            let f = try Fixture(); await f.probe.configure(hold:true)
            let opening = Task { try await f.open() }
            try await Checks.until({ await f.probe.reads == 1 }, "read admitted")
            f.lifetime.revoke(); let finished = Flag()
            let draining = Task { await f.lifetime.drain(); finished.value = true }
            for _ in 0..<20 { await Task.yield() }
            try Checks.require(!finished.value, "drain waits actual held work")
            await f.probe.release(); await draining.value
            try await Checks.refuses({ _ = try await opening.value }, "retired native opening")
            try Checks.require(finished.value && !f.workspace.isCurrent, "native drain completed")
            try await f.released()
        }
        await run("explicit close joins only its pending reload") {
            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)
            await f.probe.configure(hold:true,revision:"native:2")
            let reload = Task { try await session.open(documentID:f.documentID) }
            try await Checks.until({ await f.probe.reads == 2 }, "reload admitted")
            let finished = Flag(); let closing = Task { await review.retireAndWait(); finished.value = true }
            try await Checks.until({ review.session == nil }, "close revokes immediately")
            try Checks.require(!finished.value, "explicit close waits wrapper")
            await f.probe.release(); await closing.value
            try await Checks.refuses({ try await reload.value }, "retired reload")
            try Checks.require(session.document?.revision == "native:1" && f.workspace.isCurrent, "old value retained and parent survives")
            try await f.released()
        }
        await run("head race rejects late result") {
            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)
            await f.probe.configure(hold:true,revision:"native:2")
            let reload = Task { try await session.open(documentID:f.documentID) }
            try await Checks.until({ await f.probe.reads == 2 }, "reload admitted")
            f.ledger.retained.head.generation += 1; await f.probe.release()
            try await Checks.refuses({ try await reload.value }, "stale ledger head")
            try Checks.require(session.document?.revision == "native:1", "late value not published")
            await review.retireAndWait(); try await f.released()
        }
        await run("preparation receipt race rejects late result") {
            let f = try Fixture(); await f.probe.configure(hold:true)
            let opening = Task { try await f.open() }
            try await Checks.until({ await f.probe.reads == 1 }, "read admitted")
            f.ledger.retained.preparationReceipt = Data([9]); await f.probe.release()
            try await Checks.refuses({ _ = try await opening.value }, "changed receipt")
            try await f.released()
        }
        await run("source retirement rejects late result") {
            let f = try Fixture(); await f.probe.configure(hold:true)
            let opening = Task { try await f.open() }
            try await Checks.until({ await f.probe.reads == 1 }, "read admitted")
            f.owner.value = false; await f.probe.release()
            try await Checks.refuses({ _ = try await opening.value }, "retired annotation source")
            try await f.released()
        }
        await run("unexpected write capability never becomes a review") {
            let f = try Fixture(); await f.probe.configure(permitsEdit:true)
            try await Checks.refuses({ _ = try await f.open() }, "projection must stay read-only")
            try Checks.require(f.workspace.isCurrent, "parent preserved after rejected projection")
            try await f.released()
        }
        await run("foreign returned document never becomes a review") {
            let f = try Fixture(); await f.probe.configure(badDocumentID:true)
            try await Checks.refuses({ _ = try await f.open() }, "foreign returned document")
            try await f.released()
        }
        await run("failed read releases borrower and permits a fresh review") {
            let f = try Fixture(); await f.probe.configure(fail:true)
            try await Checks.refuses({ _ = try await f.open() }, "injected read failure")
            try await f.released(); await f.probe.configure(fail:false)
            let review = try await f.open(); try Checks.require(review.isCurrent, "fresh review works")
            await review.retireAndWait(); try await f.released()
        }
        await run("independent reviews do not retire each other") {
            let f = try Fixture(); let first = try await f.open(); let second = try await f.open()
            await first.retireAndWait()
            let session = try unwrap(second.session); try await session.open(documentID:f.documentID)
            try Checks.require(second.isCurrent && f.workspace.isCurrent, "other review remains usable")
            try Checks.require(await f.probe.borrows == 3, "three original reads")
            await second.retireAndWait(); try await f.released()
        }
        await run("invalid original owner refuses before native selection") {
            let f = try Fixture(); f.owner.value = false
            try await Checks.refuses({ _ = try await f.open() }, "invalid source before selection")
            try Checks.require(f.presentation.requests.isEmpty, "native owner not requested")
        }
        let failed = results.filter { ($0["status"] as? String) != "PASS" }.count
        let object: [String: Any] = ["scope":"original-owner-and-host-component-with-explicit-boundary-ports",
            "cases":results,"pass":results.count-failed,"fail":failed,"assertions":Checks.assertions,
            "native_app_acceptance":"NOT_RUN","sdk_artifact_acceptance":"NOT_RUN"]
        let data = try! JSONSerialization.data(withJSONObject:object,options:[.prettyPrinted,.sortedKeys])
        print(String(decoding:data,as:UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
    @MainActor static func unwrap<T>(_ value: T?) throws -> T {
        guard let value else { throw CheckFailure(description:"missing value") }; return value
    }
}
'''


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.output.resolve()
    if out.exists():
        raise RuntimeError("Keep each original attempt; output must not exist")
    if shutil.disk_usage(repo).free < 6 * 1024 ** 3:
        raise RuntimeError("Below the component's 6 GiB preflight floor")
    out.mkdir(parents=True)
    inputs = repo / "docs/hq-integration/20261209-notebook-scoped-borrow/inputs"
    manifest = json.loads((inputs / "SOURCE-INPUTS.json").read_text())
    for name, entry in manifest.items():
        if name == "origins":
            continue
        body = (inputs / name).read_bytes()
        assert len(body) == entry["bytes"] and hashlib.sha256(body).hexdigest() == entry["sha256"]
    src = out / "fixture-ports"
    src.mkdir()
    ports = {"Engine": ENGINE, "Host": HOST, "Native": NATIVE_PORTS, "Unified": UNIFIED,
             "Notebook": NOTEBOOK, "NotebookUnified": NOTEBOOK_UNIFIED, "Ledger": LEDGER, "Controls": TESTS}
    for name, body in ports.items():
        (src / (name + ".swift")).write_text(body)
    product = repo / "Source/ChavrusaText/Annotations/UnifiedDocuments/OtzariaNotebookUnifiedDocuments.swift"
    original_files = [inputs / x for x in ["AnyNativeManagedWorkspace.swift", "AnyUIPresentationLifetime.swift", "NotebookEditorStorage.swift"]]
    tracked = [product, Path(__file__).resolve(), inputs / "SOURCE-INPUTS.json", *original_files,
               *sorted(src.glob("*.swift"))]
    hashes = {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in tracked}
    (out / "INPUTS.json").write_text(json.dumps(hashes, indent=2, sort_keys=True) + "\n")
    commands = []
    modules = out / "modules"
    modules.mkdir()
    result = {"started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "status": "RUNNING", "scope": "COMPONENT_WITH_EXPLICIT_BOUNDARY_PORTS", "commands": commands}

    def run(name: str, argv: list[str], timeout: int = 120) -> subprocess.CompletedProcess[str]:
        started = time.monotonic()
        try:
            p = subprocess.run(argv, cwd=repo, capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired as error:
            def decoded(value):
                return value.decode(errors="replace") if isinstance(value, bytes) else (value or "")
            (out / f"{name}.stdout.log").write_text(decoded(error.stdout))
            (out / f"{name}.stderr.log").write_text(decoded(error.stderr))
            commands.append({"name": name, "argv": argv, "returncode": None, "timeout": timeout,
                             "duration_seconds": time.monotonic() - started})
            raise
        (out / f"{name}.stdout.log").write_text(p.stdout)
        (out / f"{name}.stderr.log").write_text(p.stderr)
        commands.append({"name": name, "argv": argv, "returncode": p.returncode,
                         "duration_seconds": time.monotonic() - started})
        if p.returncode:
            raise RuntimeError(f"{name} exited {p.returncode}")
        return p

    def module(name: str, sources: list[Path], dependencies: list[str]) -> None:
        argv = ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library", "-emit-library", "-emit-module",
                "-module-name", name, "-emit-module-path", str(modules / (name + ".swiftmodule")),
                "-I", str(modules), "-L", str(modules), "-Xlinker", "-rpath", "-Xlinker", str(modules),
                "-o", str(modules / ("lib" + name + ".dylib"))]
        run(name, argv + ["-l" + d for d in dependencies] + [str(p) for p in sources])

    try:
        run("toolchain", ["xcrun", "swiftc", "--version"])
        module("PinkhaAnyEngine", [src / "Engine.swift"], [])
        module("PinkhaAnyHost", [src / "Host.swift"], ["PinkhaAnyEngine"])
        module("PinkhaAnyUI", [inputs / "AnyUIPresentationLifetime.swift"], ["PinkhaAnyHost"])
        module("PinkhaAnyNative", [inputs / "AnyNativeManagedWorkspace.swift", src / "Native.swift"],
               ["PinkhaAnyEngine", "PinkhaAnyHost", "PinkhaAnyUI"])
        module("UnifiedDocumentsSDK", [src / "Unified.swift"], ["PinkhaAnyHost"])
        module("NotebookKit", [inputs / "NotebookEditorStorage.swift", src / "Notebook.swift"], [])
        module("NotebookUnifiedDocuments", [src / "NotebookUnified.swift"],
               ["NotebookKit", "UnifiedDocumentsSDK", "PinkhaAnyHost"])
        dependencies = ["PinkhaAnyEngine", "PinkhaAnyHost", "PinkhaAnyUI", "PinkhaAnyNative",
                        "UnifiedDocumentsSDK", "NotebookKit", "NotebookUnifiedDocuments"]
        exe = out / "controls"
        run("compile-controls", ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
            "-I", str(modules), "-L", str(modules), "-Xlinker", "-rpath", "-Xlinker", str(modules),
            *["-l" + d for d in dependencies], str(product), str(src / "Ledger.swift"),
            str(src / "Controls.swift"), "-o", str(exe)])
        observed = run("run-controls", [str(exe)], timeout=60)
        cases = json.loads(observed.stdout)
        assert cases["pass"] == 23 and cases["fail"] == 0 and cases["assertions"] >= 60
        result.update(status="PASS", observations=cases)
    except Exception as error:
        result.update(status="FAIL_RETAINED", error=str(error))
    finally:
        after = {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in tracked}
        result["inputs_unchanged"] = after == hashes
        if after != hashes:
            result["status"] = "FAIL_RETAINED"
        result["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (out / "RESULT.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"status": result["status"], "output": str(out), "error": result.get("error"),
                      "pass": result.get("observations", {}).get("pass"),
                      "fail": result.get("observations", {}).get("fail")}))
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
