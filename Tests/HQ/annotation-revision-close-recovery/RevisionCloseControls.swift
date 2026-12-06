@MainActor
final class Fixture {
    let root: URL
    let source: AnytypeOriginalAnnotationImportSource
    let witness: AnnotationOriginalEditorRevisionFile.Witness
    let witnessURL: URL
    let resultURL: URL
    let probe: CompletionProbe
    let history: AnnotationOriginalEditorRevisionHistory
    let attempt: RevisionAttemptBoundary
    let presentation = PresentationBoundary()
    let model: ReceiveModelBoundary
    let actual: AnytypeOriginalAnnotationRevisionHistory

    init(root: URL, name: String, failures: Int = 0, uncertain: Bool = false,
         kind: AnnotationOriginalEditorRevisionOutcome.Kind = .verified,
         invoked: Bool = true, witnessPresent: Bool = true) throws {
        self.root = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: self.root, withIntermediateDirectories: false)
        let database = self.root.appendingPathComponent("owned.sqlite")
        try Data("owned locator only; no SQLite simulation".utf8).write(to: database)
        source = .init(namespace: "otzaria.local.annotation", annotationUUID: UUID(),
            preparedSessionID: UUID(), attemptID: UUID(), savedRevision: 7,
            sourceDigest: String(repeating: "a", count: 64),
            payloadDigest: String(repeating: "b", count: 64),
            bodyDigest: String(repeating: "c", count: 64),
            accountID: "declared-fixture-account", spaceID: "declared-fixture-space")
        let retainedRoot = self.root.appendingPathComponent("owned.sqlite.native-receive-history")
            .appendingPathComponent(source.annotationUUID.uuidString)
        try FileManager.default.createDirectory(at: retainedRoot, withIntermediateDirectories: true)
        let retained = retainedRoot.appendingPathComponent(UUID().uuidString + ".json")
        let retainedBytes = Data("{\"declaredBoundary\":\"read-history\"}".utf8)
        try retainedBytes.write(to: retained)
        let request = Data("declared original-request-shaped boundary \u{05E9}\u{05DC}\u{05D5}\u{05DD}".utf8)
        let readBytes = Data("declared read-response boundary".utf8)
        let original = AnytypeOriginalAnnotationRevisionAttempt(source: source,
            objectID: "fixture-original-object", expectedNativeHeads: ["original-head"],
            expectedNativeRootSHA256: String(repeating: "d", count: 64),
            requestBytes: request, requestSHA256: fixtureSHA(request))
        let read = AnytypeOriginalAnnotationReadReceipt(
            revisionToken: .init(objectID: original.objectID, nativeHeads: original.expectedNativeHeads,
                                 nativeRootSHA256: original.expectedNativeRootSHA256),
            nativeResponseBytes: readBytes, nativeResponseSHA256: fixtureSHA(readBytes))
        witness = try .init(actual: original, read: read, retainedReadURL: retained,
                            retainedReadSHA256: fixtureSHA(retainedBytes))
        witnessURL = try AnnotationOriginalEditorRevisionFile.persistWitness(witness,
            capturedDatabaseURL: database)
        resultURL = witnessURL.deletingLastPathComponent().appendingPathComponent("result.json")
        probe = CompletionProbe(failures: failures, uncertain: uncertain)
        let captured = probe
        history = .init(.init(observation: .init(state: .prepared),
                             snapshot: .init(databaseURL: database)),
                        linkedCompletion: { actual in try captured.complete(actual) })
        if witnessPresent { history.recordWitness(witness, url: witnessURL) }
        history.recordDispatch(.init(state: .dispatchMayHaveOccurred))
        attempt = .init(history)
        if invoked { attempt.invokeBoundary() }
        model = .init(attempt, presentation: presentation)
        let response = Data("declared revision-response boundary \u{05D0}\u{05D1}\u{05D2}".utf8)
        let verified = NativeReceiptBoundary(source: source, objectID: original.objectID,
            nativeResponseBytes: response, nativeResponseSHA256: fixtureSHA(response),
            nativeHeads: ["result-head"], nativeRootSHA256: String(repeating: "e", count: 64),
            nativeArchiveSHA256: String(repeating: "f", count: 64),
            objectMappings: [.init(sourceSpaceID: source.spaceID,
                                  sourceObjectID: original.objectID, objectID: original.objectID)])
        actual = .init(verifiedNativeReceipt: kind == .verified ? verified : nil,
            conflictObserved: kind == .conflict, nativeResponseBytes: response,
            nativeResponseCopyError: nil, cancellationResponseBytes: Data("declared cancellation".utf8),
            cancellationResponseCopyError: nil, cancellationWasScheduled: true,
            cancellationAwaitFailed: false, nativeApplyAttempted: true,
            nativeWriteObserved: kind == .unverified ? true : nil)
    }
    func denyResultWrite() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o500],
            ofItemAtPath: resultURL.deletingLastPathComponent().path)
    }
    func allowResultWrite() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o700],
            ofItemAtPath: resultURL.deletingLastPathComponent().path)
    }
    func publish() { history.recordNative(actual) }
    func firstClose() async { model.close(); await model.finishClose() }
    func retryClose() async { model.close(retrying: true); await model.finishClose() }
    func bytes() throws -> Data { try Data(contentsOf: resultURL) }
    func inode() throws -> UInt64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: resultURL.path)
        guard let value = attributes[.systemFileNumber] as? NSNumber else { throw FixtureError.deadline }
        return value.uint64Value
    }
    func json() throws -> [String: Any] {
        guard let value = try JSONSerialization.jsonObject(with: bytes()) as? [String: Any] else {
            throw FixtureError.deadline
        }
        return value
    }
}
struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}
@MainActor
final class Checks {
    let root: URL
    var assertions = 0
    var rows: [[String: String]] = []
    init(root: URL) { self.root = root }
    func require(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
        assertions += 1
        if try !value() { throw CheckFailure(description: message) }
    }
    func run(_ name: String, _ body: () async throws -> Void) async {
        do {
            try await body()
            rows.append(["name": name, "status": "PASS"])
        } catch {
            rows.append(["name": name, "status": "FAIL", "error": String(describing: error)])
        }
    }
    func requireClosed(_ f: Fixture, kind: AnnotationOriginalEditorRevisionOutcome.Kind = .verified) throws {
        try require(f.model.stage == .closed, "explicit close retry did not release after exact durable result")
        try require(f.model.account == nil && f.model.presentation == nil, "account owner not released")
        try require(f.model.revisionOutcome?.kind == kind, "retained outcome classification changed")
        try require(f.attempt.invocations == 1, "native boundary was invoked more than once")
        try require(f.presentation.retries == 1, "original SDK retry-close boundary not joined once")
        try require(f.presentation.closes == 0, "SDK owner released before history completion")
        let json = try f.json()
        try require(json["remoteDeviceAcknowledgement"] as? Bool == false, "local result became remote ACK")
        let source = json["source"] as? [String: Any]
        try require(source?["attemptID"] as? String == f.source.attemptID.uuidString,
                    "result acquired another native attempt")
    }
    func execute() async {
        await run("filesystem_failure_explicit_close_retry_recovers_same_result") {
            let f = try Fixture(root: root, name: "filesystem")
            try f.denyResultWrite(); defer { try? f.allowResultWrite() }
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closeFailed, "real owned filesystem denial was not observed")
            try require(f.probe.snapshot().calls == 0, "linked completion ran before durable result")
            try require(!FileManager.default.fileExists(atPath: f.resultURL.path), "denied write fabricated a result")
            try f.allowResultWrite(); await f.retryClose()
            try requireClosed(f)
            try require(f.probe.snapshot().calls == 1, "wrong linked completion count")
        }
        await run("linked_completion_failure_reuses_immutable_result") {
            let f = try Fixture(root: root, name: "linked", failures: 1)
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closeFailed, "linked failure did not retain owner")
            let bytes = try f.bytes(), inode = try f.inode()
            await f.retryClose()
            try requireClosed(f)
            try require(try f.bytes() == bytes, "retry replaced original history bytes")
            try require(try f.inode() == inode, "identical existing history was rewritten")
            try require(f.probe.snapshot().calls == 2, "explicit retry did not reach captured completion")
            try require(Set(f.probe.snapshot().digests).count == 1, "completion received different source bytes")
        }
        await run("uncertain_linked_completion_joins_same_identity") {
            let f = try Fixture(root: root, name: "uncertain", failures: 1, uncertain: true)
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closeFailed, "uncertain completion became success")
            try require(f.probe.snapshot().effects == 1, "declared uncertainty boundary was not reached")
            let bytes = try f.bytes()
            await f.retryClose()
            try requireClosed(f)
            try require(f.probe.snapshot().calls == 2 && f.probe.snapshot().effects == 1,
                        "same-history retry multiplied the declared completion effect")
            try require(try f.bytes() == bytes, "uncertainty replaced immutable history")
        }
        await run("ordinary_close_never_retries_failed_history") {
            let f = try Fixture(root: root, name: "ordinary", failures: 1)
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closeFailed, "missing retained close failure")
            for _ in 0..<3 {
                do { _ = try await f.history.durableOutcome(); throw CheckFailure(description: "ordinary drain hid failure") }
                catch is CheckFailure { throw CheckFailure(description: "ordinary drain hid failure") }
                catch { }
                f.model.close()
                await f.model.finishClose()
            }
            try require(f.probe.snapshot().calls == 1, "ordinary await automatically retried")
            try require(f.model.account != nil && f.presentation.retries == 0, "ordinary close released retained owner")
            try require(f.attempt.invocations == 1, "ordinary close redispatched")
        }
        await run("successful_result_retry_never_rewrites") {
            let f = try Fixture(root: root, name: "successful")
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closed, "original successful close failed")
            let bytes = try f.bytes(), inode = try f.inode()
            _ = try await explicitHistoryRetry(f.history)
            _ = try await explicitHistoryRetry(f.history)
            f.model.close(retrying: true); await f.model.finishClose()
            try require(f.probe.snapshot().calls == 1, "completed history was rewritten")
            try require(try f.bytes() == bytes && f.inode() == inode, "completed immutable result changed")
            try require(f.presentation.closes == 1 && f.presentation.retries == 0, "closed SDK owner was invoked again")
        }
        await run("late_native_callback_failure_remains_joined_until_retry") {
            let f = try Fixture(root: root, name: "late", failures: 1)
            f.model.close()
            for _ in 0..<32 { await Task.yield() }
            try require(f.model.stage == .closing && f.model.account != nil, "close invented a missing drain")
            try require(f.presentation.closes == 0 && f.probe.snapshot().calls == 0, "close ran before actual callback")
            f.publish(); await f.model.finishClose()
            try require(f.model.stage == .closeFailed, "late durable failure lost")
            await f.retryClose()
            try requireClosed(f)
            try require(f.attempt.cancellations >= 1 && f.attempt.retirements >= 1, "original retirement/cancellation boundary skipped")
        }
        await run("uninvoked_revision_sdk_close_retry_never_waits_for_callback") {
            let f = try Fixture(root: root, name: "uninvoked", invoked: false)
            f.presentation.failFirst = true
            await f.firstClose()
            try require(f.model.stage == .closeFailed, "original SDK stop failure not retained")
            await f.retryClose()
            try require(f.model.stage == .closed && f.model.account == nil, "uninvoked preparation waited for impossible callback")
            try require(f.probe.snapshot().calls == 0 && f.attempt.invocations == 0, "close manufactured a native invocation")
            try require(!FileManager.default.fileExists(atPath: f.resultURL.path), "uninvoked preparation fabricated result")
            try require(f.presentation.closes == 1 && f.presentation.retries == 1, "original SDK close/retry order changed")
        }
        await run("duplicate_callback_cannot_replace_retained_history") {
            let f = try Fixture(root: root, name: "duplicate", failures: 1)
            f.publish(); await f.firstClose()
            let bytes = try f.bytes()
            let other = AnytypeOriginalAnnotationRevisionHistory(verifiedNativeReceipt: nil,
                conflictObserved: true, nativeResponseBytes: Data("unrelated late callback".utf8),
                nativeResponseCopyError: nil, cancellationResponseBytes: nil,
                cancellationResponseCopyError: nil, cancellationWasScheduled: false,
                cancellationAwaitFailed: false, nativeApplyAttempted: false, nativeWriteObserved: false)
            f.history.recordNative(other)
            await f.retryClose()
            try requireClosed(f)
            try require(try f.bytes() == bytes, "duplicate callback replaced first result")
            try require(Set(f.probe.snapshot().digests) == Set([fixtureSHA(f.actual.nativeResponseBytes!)]),
                        "retry adopted duplicate callback bytes")
        }
        await run("unverified_native_result_retry_remains_unverified") {
            let f = try Fixture(root: root, name: "unverified", kind: .unverified)
            try f.denyResultWrite(); defer { try? f.allowResultWrite() }
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closeFailed, "unverified local failure lost")
            try f.allowResultWrite(); await f.retryClose()
            try requireClosed(f, kind: .unverified)
            let json = try f.json()
            try require(json["nativeWriteObserved"] as? Bool == true, "unknown native write observation was dropped")
            try require(json["kind"] as? String == AnnotationOriginalEditorRevisionOutcome.Kind.unverified.rawValue,
                        "unverified callback became native success")
        }
        await run("native_conflict_retry_retains_original_conflict") {
            let f = try Fixture(root: root, name: "conflict", kind: .conflict)
            try f.denyResultWrite(); defer { try? f.allowResultWrite() }
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closeFailed, "conflict history failure lost")
            try f.allowResultWrite(); await f.retryClose()
            try requireClosed(f, kind: .conflict)
            try require(try f.json()["kind"] as? String == AnnotationOriginalEditorRevisionOutcome.Kind.conflict.rawValue,
                        "native conflict relabelled")
        }
        await run("conflicting_history_is_preserved_and_never_closed") {
            let f = try Fixture(root: root, name: "conflicting")
            let foreign = Data("{\"preexisting\":\"must survive byte exactly\"}".utf8)
            try foreign.write(to: f.resultURL)
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closeFailed, "conflicting history not rejected")
            await f.retryClose()
            try require(f.model.stage == .closeFailed && f.model.account != nil, "conflicting history released owner")
            try require(try f.bytes() == foreign, "conflicting history was overwritten")
            try require(f.probe.snapshot().calls == 0 && f.presentation.retries == 0, "permanent history guard bypassed")
            try require(f.attempt.invocations == 1, "conflicting history caused native retry")
        }
        await run("captured_completion_lifetime_rejection_is_preserved") {
            let f = try Fixture(root: root, name: "retired", failures: 1)
            f.publish(); await f.firstClose()
            let bytes = try f.bytes()
            f.probe.setRetired()
            await f.retryClose()
            try require(f.model.stage == .closeFailed && f.model.account != nil, "retired original completion acquired new owner")
            try require(try f.bytes() == bytes, "retired completion replaced retained evidence")
            try require(f.probe.snapshot().effects == 0 && f.presentation.retries == 0, "retired completion acquired success")
            try require(f.attempt.invocations == 1, "retirement redispatched native mutation")
        }
        await run("concurrent_explicit_retries_share_one_successor") {
            let f = try Fixture(root: root, name: "parallel", failures: 1)
            f.publish(); await f.firstClose()
            let bytes = try f.bytes()
            f.probe.blockNext()
            let a = Task { @MainActor in
                let value: AnnotationOriginalEditorRevisionOutcome?
                do { value = try await explicitHistoryRetry(f.history) } catch { value = nil }
                await f.probe.progressed.fire()
                return value
            }
            let b = Task { @MainActor in
                let value: AnnotationOriginalEditorRevisionOutcome?
                do { value = try await explicitHistoryRetry(f.history) } catch { value = nil }
                await f.probe.progressed.fire()
                return value
            }
            await f.probe.progressed.wait()
            let observed = f.probe.snapshot()
            f.probe.unblock()
            let first = await a.value, second = await b.value
            try require(observed.calls == 2, "explicit retry did not dispatch one successor writer")
            try require(first?.url == f.resultURL && second?.url == f.resultURL, "concurrent callers did not join same result")
            try require(f.probe.snapshot().calls == 2, "concurrent retries dispatched duplicate writers")
            try require(try f.bytes() == bytes && f.attempt.invocations == 1, "concurrent retry changed identity/native invocation")
            await f.retryClose()
            try requireClosed(f)
            try require(f.probe.snapshot().calls == 2, "close replayed already completed successor")
        }
        await run("missing_witness_cannot_invent_result_on_retry") {
            let f = try Fixture(root: root, name: "no-witness", witnessPresent: false)
            f.publish(); await f.firstClose()
            try require(f.model.stage == .closeFailed, "missing witness was admitted")
            await f.retryClose()
            try require(f.model.stage == .closeFailed && f.model.account != nil, "retry invented missing witness")
            try require(f.probe.snapshot().calls == 0 && f.presentation.retries == 0, "missing witness gained local completion")
            try require(!FileManager.default.fileExists(atPath: f.resultURL.path), "missing witness fabricated result")
        }
    }
}
@main
struct Run {
    @MainActor
    static func main() async throws {
        guard CommandLine.arguments.count == 3 else { throw CheckFailure(description: "fixture root and result path required") }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        guard root.path.hasPrefix("/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a/"),
              !FileManager.default.fileExists(atPath: root.path) else {
            throw CheckFailure(description: "fresh owned fixture path required")
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let checks = Checks(root: root)
        await checks.execute()
        let failed = checks.rows.filter { $0["status"] == "FAIL" }.count
        let report: [String: Any] = ["cases": checks.rows, "case_count": checks.rows.count,
            "assertions": checks.assertions, "passed": checks.rows.count - failed, "failed": failed,
            "native_sdk_invoked": false, "sqlite_executed": false, "swiftui_executed": false,
            "scope": "EXACT_HOST_HISTORY_FILE_CLOSE_COMPONENT_WITH_DECLARED_SDK_COMPLETION_BOUNDARIES"]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        try bytes.write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
        print(String(decoding: bytes, as: UTF8.self))
        if failed > 0 { exit(1) }
    }
}
