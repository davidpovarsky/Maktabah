// New affected caller controls only. The synthetic receiver is not an
// alternative product implementation and provides no native acceptance claim.
import Foundation
import Glibc
import OtzariaActionCore
import OtzariaUIRouting

@MainActor func expectRejection(_ body: @MainActor () async throws -> Void) async throws {
    var rejected = false
    do { try await body() } catch { rejected = true }
    try require(rejected, "Expected actual caller to reject the injected condition")
}
@MainActor func pureCallback() throws {
    try require(CallerFixture.callbackCalls == 1, "Original callback was not invoked exactly once")
    try require(CallerFixture.callbackSnapshotDeltas == [0], "Callback refreshed the composition snapshot")
    try require(CallerFixture.callbackResourceDeltas == [0], "Callback refreshed source resources")
}
@MainActor func exactMenuInvocation(manager: iOSNavigationManager) throws {
    guard let original = CallerFixture.expectedInvocation, let received = CallerFixture.receivedInvocation else {
        throw ReadingControlError.assertion("Missing retained original invocation")
    }
    try require(original.requestId == received.requestId && original.snapshot == received.snapshot
        && original.deadlineUptimeNanoseconds == received.deadlineUptimeNanoseconds,
        "Menu replaced original invocation fields")
    try require(CallerFixture.receivedManager === manager && CallerFixture.receivedOrigin == .inApp,
                "Menu changed manager/origin")
}
@MainActor func prepareRouter(category: Bool = false) throws -> (MaktabahSpotlightRouter, SpotlightLibraryIdentity, UUID, UInt64) {
    let work = try ReadingSourceFixture.work(31)
    let identity: SpotlightLibraryIdentity
    if category {
        identity = .category(backend: .otzaria, path: ["fixture-category"])
        let child = LibraryCatalogNode(id: work.locator.workKey, kind: .work, title: work.title,
            heTitle: work.heTitle, work: work, children: [])
        CallerFixture.catalogOverride = [LibraryCatalogNode(id: "fixture-category", kind: .category,
            title: "Fixture category", heTitle: nil, work: nil, children: [child])]
    } else {
        identity = .work(work.locator)
        QualifiedLocatorStore.shared.values = [.init(locator: TextLocator(backend: .otzaria,
            workKey: work.locator.workKey, position: .legacyLine(7)))]
    }
    CallerFixture.projectionIdentifiers = [identity.searchableIdentifier]
    let id = UUID(), end = SystemActionClock().now() + 30_000_000_000
    CallerFixture.expectedRouterRequest = id; CallerFixture.expectedRouterDeadline = end
    return (MaktabahSpotlightRouter(), identity, id, end)
}
@MainActor func runRouter(_ prepared: (MaktabahSpotlightRouter, SpotlightLibraryIdentity, UUID, UInt64),
                          manager: iOSNavigationManager) async throws {
    try await prepared.0.callerControlNavigate(prepared.1, request: prepared.2, manager: manager, until: prepared.3)
}

@main struct CallerControls {
    typealias Body = @MainActor @Sendable () async throws -> Void
    @MainActor static func main() async {
        guard CommandLine.arguments.count >= 2 else { exit(2) }
        let database = CommandLine.arguments[1]
        let only = Set(CommandLine.arguments.dropFirst(2))
        var controls: [(String, Body)] = []
        controls.append(("menu.retained-invocation-pure-callback-self-retiring-publication", {
            let (manager, source) = try CallerFixture.reset(databasePath: database)
            CallerFixture.afterEffect = { CallerFixture.publicationCurrent = false }
            try await MaktabahSystemMenuActions.callerControlNavigate(CallerFixture.readerIntent(), source: source,
                isCurrent: { CallerFixture.publicationCurrent })
            try exactMenuInvocation(manager: manager); try pureCallback()
            try require(!CallerFixture.publicationCurrent && CallerFixture.nativeEffects == 1,
                        "Successful synthetic new-tab/history publication was not retired")
            try require(CallerFixture.validatedReceipts == 1 && CallerFixture.snapshotReads == CallerFixture.snapshotAtReceiverReturn,
                        "Menu refreshed source after its validated success")
        }))
        controls.append(("menu.stale-publication-inside-receiver-blocks-effect", {
            let (_, source) = try CallerFixture.reset(databasePath: database)
            CallerFixture.beforeCallback = { CallerFixture.publicationCurrent = false }
            try await expectRejection {
                try await MaktabahSystemMenuActions.callerControlNavigate(CallerFixture.readerIntent(), source: source,
                    isCurrent: { CallerFixture.publicationCurrent })
            }
            try pureCallback(); try require(CallerFixture.nativeEffects == 0, "Stale publication reached synthetic mutation")
        }))
        controls.append(("menu.lost-focus-inside-receiver-blocks-effect", {
            let (_, source) = try CallerFixture.reset(databasePath: database)
            CallerFixture.beforeCallback = { source.isFocused = false }
            try await expectRejection {
                try await MaktabahSystemMenuActions.callerControlNavigate(CallerFixture.readerIntent(), source: source, isCurrent: { true })
            }
            try pureCallback(); try require(CallerFixture.nativeEffects == 0, "Lost focus reached synthetic mutation")
        }))
        controls.append(("menu.replacement-owner-inside-receiver-blocks-effect", {
            let (_, source) = try CallerFixture.reset(databasePath: database)
            CallerFixture.beforeCallback = { source.replacementManager = iOSNavigationManager() }
            try await expectRejection {
                try await MaktabahSystemMenuActions.callerControlNavigate(CallerFixture.readerIntent(), source: source, isCurrent: { true })
            }
            try pureCallback(); try require(CallerFixture.nativeEffects == 0, "Foreign owner reached synthetic mutation")
        }))
        for fault in [CallerFixture.Fault.request, .missingCore, .coreFocus, .queued] {
            controls.append(("menu.returned-receipt-" + fault.rawValue, {
                let (_, source) = try CallerFixture.reset(databasePath: database)
                CallerFixture.fault = fault
                try await expectRejection {
                    try await MaktabahSystemMenuActions.callerControlNavigate(CallerFixture.readerIntent(), source: source, isCurrent: { true })
                }
                try pureCallback()
                try require(CallerFixture.nativeEffects == 1 && CallerFixture.validatedReceipts == 1,
                            "Control did not reach a genuinely validated synthetic receipt before fault injection")
                try require(fault == .queued || CallerFixture.corruptedReceiptRejections == 1,
                            "Actual UIRouting validator did not reject the deliberately corrupted receipt")
            }))
        }
        controls.append(("menu.cancellation-inside-receiver-blocks-effect", {
            let (_, source) = try CallerFixture.reset(databasePath: database)
            CallerFixture.beforeCallback = { withUnsafeCurrentTask { $0?.cancel() } }
            try await expectRejection {
                try await MaktabahSystemMenuActions.callerControlNavigate(CallerFixture.readerIntent(), source: source, isCurrent: { true })
            }
            try pureCallback(); try require(CallerFixture.nativeEffects == 0, "Cancelled caller reached synthetic mutation")
        }))
        controls.append(("spotlight.work-retained-invocation-pure-callback-no-post-refresh", {
            let (manager, _) = try CallerFixture.reset(databasePath: database)
            let prepared = try prepareRouter()
            let source = try MaktabahNativeRoutingComposition.shared.systemNavigationSnapshot()
            CallerFixture.afterEffect = { CallerFixture.publicationCurrent = false }
            try await runRouter(prepared, manager: manager)
            try pureCallback()
            guard let invocation = CallerFixture.receivedInvocation else { throw ReadingControlError.assertion("Missing routed invocation") }
            try require(invocation.requestId == prepared.2 && invocation.deadlineUptimeNanoseconds == prepared.3
                && invocation.snapshot == source && CallerFixture.receivedManager === manager && CallerFixture.receivedOrigin == .deepLink,
                "Spotlight replaced retained invocation/manager")
            try require(CallerFixture.nativeEffects == 1 && CallerFixture.validatedReceipts == 1,
                        "Spotlight work route did not validate real receipt types")
            try require(CallerFixture.snapshotReads == CallerFixture.snapshotAtReceiverReturn,
                        "Spotlight refreshed source after its successful work mutation")
        }))
        controls.append(("spotlight.source-generation-loss-inside-receiver-blocks-effect", {
            let (manager, _) = try CallerFixture.reset(databasePath: database)
            let prepared = try prepareRouter()
            CallerFixture.beforeCallback = { CatalogProviderFixture.generation += 1 }
            try await expectRejection { try await runRouter(prepared, manager: manager) }
            try pureCallback(); try require(CallerFixture.nativeEffects == 0, "Changed source reached synthetic mutation")
        }))
        controls.append(("spotlight.original-window-loss-inside-receiver-blocks-effect", {
            let (manager, _) = try CallerFixture.reset(databasePath: database)
            let prepared = try prepareRouter()
            CallerFixture.beforeCallback = { CallerFixture.session.window = UIWindow() }
            try await expectRejection { try await runRouter(prepared, manager: manager) }
            try pureCallback(); try require(CallerFixture.nativeEffects == 0, "Replaced original window reached synthetic mutation")
        }))
        controls.append(("spotlight.newer-request-inside-receiver-blocks-effect", {
            let (manager, _) = try CallerFixture.reset(databasePath: database)
            let prepared = try prepareRouter()
            CallerFixture.beforeCallback = { prepared.0.cancel() }
            try await expectRejection { try await runRouter(prepared, manager: manager) }
            try pureCallback(); try require(CallerFixture.nativeEffects == 0, "Retired request reached synthetic mutation")
        }))
        for fault in [CallerFixture.Fault.scene, .missingCore] {
            controls.append(("spotlight.returned-receipt-" + fault.rawValue, {
                let (manager, _) = try CallerFixture.reset(databasePath: database)
                let prepared = try prepareRouter(); CallerFixture.fault = fault
                try await expectRejection { try await runRouter(prepared, manager: manager) }
                try pureCallback()
                try require(CallerFixture.nativeEffects == 1 && CallerFixture.validatedReceipts == 1
                    && CallerFixture.corruptedReceiptRejections == 1, "Receipt fault did not exercise actual validator and caller")
            }))
        }
        controls.append(("spotlight.window-loss-after-receipt-rejected", {
            let (manager, _) = try CallerFixture.reset(databasePath: database)
            let prepared = try prepareRouter()
            CallerFixture.afterGoodReceipt = { CallerFixture.session.originalWindowCurrent = false }
            try await expectRejection { try await runRouter(prepared, manager: manager) }
            try pureCallback(); try require(CallerFixture.nativeEffects == 1 && CallerFixture.validatedReceipts == 1,
                                          "Post-result window control failed before actual validated receipt")
        }))
        controls.append(("spotlight.category-root-success-still-fences-next-query", {
            let (manager, _) = try CallerFixture.reset(databasePath: database)
            let prepared = try prepareRouter(category: true)
            CallerFixture.afterGoodReceipt = { CatalogProviderFixture.generation += 1 }
            try await expectRejection { try await runRouter(prepared, manager: manager) }
            try pureCallback()
            try require(CallerFixture.nativeEffects == 1 && CallerFixture.validatedReceipts == 1,
                        "Category intermediate source control did not follow a validated root success")
            try require(CallerFixture.categoryPreparations == 0 && CallerFixture.queryCalls == 0,
                        "Stale category source reached the subsequent query mutation")
        }))
        controls.append(("spotlight.final-query-keeps-own-request-and-original-completion", {
            let (manager, _) = try CallerFixture.reset(databasePath: database)
            let prepared = try prepareRouter(category: true)
            CallerFixture.queryRetiresPublication = true
            try await runRouter(prepared, manager: manager)
            try pureCallback()
            guard let own = CallerFixture.queryRequestID else { throw ReadingControlError.assertion("Missing original query request") }
            try require(own != prepared.2 && CallerFixture.receivedInvocation?.requestId == prepared.2,
                        "Original query request was replaced with root navigation request")
            try require(CallerFixture.categoryPreparations == 1 && CallerFixture.queryCalls == 1
                && CallerFixture.queryCompletionCount == 1 && CallerFixture.validatedReceipts == 2,
                "Actual query service did not execute one original completion proof with a genuine typed receipt")
            try require(!CallerFixture.publicationCurrent && CallerFixture.snapshotAtQueryCompletion >= 0
                && CallerFixture.snapshotReads == CallerFixture.snapshotAtQueryCompletion,
                "Caller refreshed or revalidated a publication retired by original query completion")
        }))
        let names = Set(controls.map { $0.0 })
        guard only.isSubset(of: names) else {
            print("Unknown requested controls: \(only.subtracting(names))"); exit(2)
        }
        var records: [[String: Any]] = []
        for (name, body) in controls where only.isEmpty || only.contains(name) {
            do {
                // Separate task permits the cancellation control without
                // cancelling this runner or any subsequent control.
                try await Task { @MainActor in try await body() }.value
                records.append(["name": name, "status": "PASS", "callback_calls": CallerFixture.callbackCalls,
                    "synthetic_effects": CallerFixture.nativeEffects, "actual_validated_receipts": CallerFixture.validatedReceipts,
                    "callback_snapshot_deltas": CallerFixture.callbackSnapshotDeltas,
                    "callback_resource_deltas": CallerFixture.callbackResourceDeltas])
            } catch {
                records.append(["name": name, "status": "FAIL", "error": String(describing: error),
                    "callback_calls": CallerFixture.callbackCalls, "synthetic_effects": CallerFixture.nativeEffects,
                    "actual_validated_receipts": CallerFixture.validatedReceipts])
            }
        }
        CatalogProviderFixture.cleanup()
        let failed = records.filter { ($0["status"] as? String) == "FAIL" }.count
        let result: [String: Any] = ["scope": "Prospective caller methods; synthetic native/UI boundary",
            "controls": records, "passed": records.count - failed, "failed": failed,
            "actual_receiver_executed": false, "native_acceptance": false]
        let data = try! JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print("\n" + String(decoding: data, as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}
