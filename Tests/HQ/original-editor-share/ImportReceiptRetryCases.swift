// Explicit recovery cases use the retained original verified receipt. No case
// repeats native invocation or creates a replacement receipt/remote ACK.
extension ProbeFileIO {
    func recoverStorage() { condition.lock(); failure = false; condition.unlock() }
}
extension AnnotationOriginalEditorImportAttempt {
    func probeExplicitRetry() async throws -> URL? {
        // __EXPLICIT_RETRY_CALL__
    }
}
@main struct ImportReceiptRetryChecks {
    @MainActor static func main() async {
        var checks: [ProbeCheck] = []
        func record(_ name: String, _ pass: Bool, _ native: AnytypeOriginalAnnotationImportAttempt) {
            checks.append(.init(name: name, passed: pass, nativeCalls: native.calls))
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            _ = try! await attempt.invoke()
            let io = ProbeFileIO(failure: true)
            native.deliver(.init(source: native.source, io: io))
            var firstFailed = false
            do { _ = try await attempt.drainAdmittedOutcome() } catch ProbeError.persistence { firstFailed = true } catch {}
            io.recoverStorage()
            var receipt: URL?
            do { receipt = try await attempt.probeExplicitRetry() } catch {}
            record("explicit-retry-recovers-original-local-receipt-only",
                firstFailed && receipt != nil && io.writeCount == 2 && native.calls == 1, native)
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            _ = try! await attempt.invoke()
            let io = ProbeFileIO()
            native.deliver(.init(source: native.source, io: io))
            let before = try! await attempt.drainAdmittedOutcome()
            let after = try! await attempt.probeExplicitRetry()
            record("successful-receipt-retry-does-not-write-again",
                before != nil && before == after && io.writeCount == 1 && native.calls == 1, native)
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            _ = try! await attempt.invoke()
            native.deliver(nil)
            let first = try! await attempt.drainAdmittedOutcome()
            let retried = try! await attempt.probeExplicitRetry()
            record("retry-preserves-unverified-outcome-without-native-replay",
                first == nil && retried == nil && native.calls == 1, native)
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            _ = try! await attempt.invoke()
            let s = native.source, io = ProbeFileIO()
            let other = AnytypeOriginalAnnotationImportSource(namespace: s.namespace,
                annotationUUID: s.annotationUUID, preparedSessionID: s.preparedSessionID, attemptID: UUID(),
                savedRevision: s.savedRevision, sourceDigest: s.sourceDigest, payloadDigest: s.payloadDigest,
                bodyDigest: s.bodyDigest, accountID: s.accountID, spaceID: s.spaceID)
            native.deliver(.init(source: other, io: io))
            var firstRefused = false, retryRefused = false
            do { _ = try await attempt.drainAdmittedOutcome() } catch AnnotationOriginalEditorReceiptError.wrongAttempt { firstRefused = true } catch {}
            do { _ = try await attempt.probeExplicitRetry() } catch AnnotationOriginalEditorReceiptError.wrongAttempt { retryRefused = true } catch {}
            record("retry-cannot-adopt-wrong-attempt-receipt",
                firstRefused && retryRefused && io.writeCount == 0 && native.calls == 1, native)
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try! encoder.encode(checks), as: UTF8.self))
        exit(checks.allSatisfy(\.passed) ? 0 : 1)
    }
}
