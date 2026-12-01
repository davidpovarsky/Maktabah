import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

private struct ControlFailure: Error, CustomStringConvertible {
    let description: String
}
private func require(_ value: Bool, _ message: String) throws {
    if !value { throw ControlFailure(description: message) }
}
private struct ObservedCancellation: Decodable {
    let control: String
    let identity: SefariaOriginalTextReadIdentity
}

/// Explicit transport boundary only. The actual production RPC actor, Codable
/// envelopes, admission authority, cancellation and generation lifecycle execute.
private actor RecordingTextTransport: SefariaJSTransport {
    private var messages: [String] = []
    func sendToJS(jsonString: String) async throws {
        try Task.checkCancellation()
        messages.append(jsonString)
    }
    func requests() -> [SefariaRPCEnvelope] {
        messages.compactMap { raw in
            guard let data = raw.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(SefariaRPCEnvelope.self, from: data)
        }
    }
    func cancellations() -> [ObservedCancellation] {
        messages.compactMap { raw in
            guard let data = raw.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(ObservedCancellation.self, from: data)
        }
    }
}

private actor CallStartLatch {
    private var released = false
    private var waiter: CheckedContinuation<Void, Never>?
    func wait() async {
        if released { return }
        await withCheckedContinuation { waiter = $0 }
    }
    func release() {
        released = true
        waiter?.resume()
        waiter = nil
    }
}

private func identityJSON(_ request: SefariaRPCEnvelope) throws -> String {
    let identity = SefariaOriginalTextReadIdentity(requestID: request.requestID, generation: request.sessionGeneration)
    return String(decoding: try JSONEncoder().encode(identity), as: UTF8.self)
}
private func waitRequests(_ transport: RecordingTextTransport, count: Int) async throws -> [SefariaRPCEnvelope] {
    let deadline = Date().addingTimeInterval(3)
    while Date() < deadline {
        let values = await transport.requests()
        if values.count >= count { return values }
        try await Task.sleep(nanoseconds: 2_000_000)
    }
    throw ControlFailure(description: "Original RPC did not reach the explicit transport boundary")
}
private func waitCancellations(_ transport: RecordingTextTransport, count: Int) async throws -> [ObservedCancellation] {
    let deadline = Date().addingTimeInterval(3)
    while Date() < deadline {
        let values = await transport.cancellations()
        if values.count >= count { return values }
        try await Task.sleep(nanoseconds: 2_000_000)
    }
    throw ControlFailure(description: "Original cancellation control was not dispatched")
}
private func reply(_ request: SefariaRPCEnvelope, to bridge: SefariaJSRPCBridge) async throws {
    let response = SefariaRPCResponse(requestID: request.requestID, status: "success",
                                     resultJson: "{}", sessionGeneration: request.sessionGeneration,
                                     backendID: request.backendID)
    let json = String(decoding: try JSONEncoder().encode(response), as: UTF8.self)
    await bridge.handleIncomingResponse(jsonString: json)
}
private func expectCancellation(_ task: Task<SefariaRPCResponse, any Error>) async throws {
    do {
        _ = try await task.value
        throw ControlFailure(description: "Cancelled original caller returned a value")
    } catch is CancellationError {
        return
    } catch let error as SefariaRPCError where error.code == "CANCELLED" {
        return
    }
}

private struct Result: Codable {
    let name: String
    let passed: Bool
    let error: String?
}
private struct Report: Codable {
    let status: String
    let tests: [Result]
    let originalRPCActorExecuted = true
    let transportBoundary = "Recorded sendToJS messages only; no substitute provider or text result"
    let nativeHostExecuted = false
    let providerContentAcceptance = false
}

@main
private enum OriginalTextReadControlTests {
    @MainActor static func main() async {
        var results: [Result] = []
        func run(_ name: String, _ body: () async throws -> Void) async {
            do { try await body(); results.append(.init(name: name, passed: true, error: nil)) }
            catch { results.append(.init(name: name, passed: false, error: String(describing: error))) }
        }

        await run("Cancellation before call admission emits no provider request") {
            let bridge = SefariaJSRPCBridge.shared
            let transport = RecordingTextTransport()
            await bridge.setTransport(transport)
            let latch = CallStartLatch()
            let task = Task {
                await latch.wait()
                return try await bridge.call(method: "text.load")
            }
            task.cancel()
            await latch.release()
            try await expectCancellation(task)
            try require(await transport.requests().isEmpty, "Already cancelled call reached the transport")
            try require(await transport.cancellations().isEmpty, "Never-admitted call emitted a cancellation")
        }

        await run("Exact cancellation revokes queued admission and preserves the concurrent caller") {
            let bridge = SefariaJSRPCBridge.shared
            let transport = RecordingTextTransport()
            await bridge.setTransport(transport)
            let first = Task { try await bridge.call(method: "text.load", paramsJson: "{\"case\":\"first\"}") }
            let second = Task { try await bridge.call(method: "text.load", paramsJson: "{\"case\":\"second\"}") }
            let requests = try await waitRequests(transport, count: 2)
            let firstRequest = try requests.first { $0.paramsJson == "{\"case\":\"first\"}" }.unwrap()
            let secondRequest = try requests.first { $0.paramsJson == "{\"case\":\"second\"}" }.unwrap()
            let firstJSON = try identityJSON(firstRequest)
            let secondJSON = try identityJSON(secondRequest)
            try require(bridge.isOriginalTextRequestActive(firstJSON), "First admission missing")
            try require(bridge.isOriginalTextRequestActive(secondJSON), "Second admission missing")
            first.cancel()
            try require(!bridge.isOriginalTextRequestActive(firstJSON), "Cancellation handler did not revoke admission synchronously")
            try await expectCancellation(first)
            try require(!bridge.isOriginalTextRequestActive(firstJSON), "Cancelled admission remained live")
            try require(bridge.isOriginalTextRequestActive(secondJSON), "Unrelated admission was revoked")
            let controls = try await waitCancellations(transport, count: 1)
            try require(controls.count == 1 && controls[0].control == "maktabah.cancel-original-text-read.v1",
                        "Wrong cancellation control")
            try require(controls[0].identity.requestID == firstRequest.requestID &&
                        controls[0].identity.sessionGeneration == firstRequest.sessionGeneration,
                        "Cancellation lost original request/generation identity")
            try await reply(firstRequest, to: bridge)
            try require(bridge.isOriginalTextRequestActive(secondJSON), "Late first reply changed another caller")
            try await reply(secondRequest, to: bridge)
            let response = try await second.value
            try require(response.requestID == secondRequest.requestID, "Wrong concurrent response")
            try require(!bridge.isOriginalTextRequestActive(secondJSON), "Completed admission was retained")
        }

        await run("Original timeout revokes admission and dispatches exact cancellation") {
            let bridge = SefariaJSRPCBridge.shared
            let transport = RecordingTextTransport()
            await bridge.setTransport(transport)
            let task = Task { try await bridge.call(method: "text.load", timeoutMs: 200) }
            let request = try await waitRequests(transport, count: 1)[0]
            do {
                _ = try await task.value
                throw ControlFailure(description: "Timed-out call returned a value")
            } catch let error as SefariaRPCError {
                try require(error.code == "TIMEOUT", "Unexpected timeout error")
            }
            try require(!bridge.isOriginalTextRequestActive(identityJSON(request)), "Timeout admission remained live")
            let controls = try await waitCancellations(transport, count: 1)
            try require(controls[0].identity.requestID == request.requestID, "Timeout cancelled a different request")
            try await reply(request, to: bridge)
            try require(!bridge.isOriginalTextRequestActive(identityJSON(request)), "Late reply revived timed-out work")
        }

        await run("Epoch change revokes original admission and keeps cancellation on the original transport") {
            let bridge = SefariaJSRPCBridge.shared
            let original = RecordingTextTransport()
            await bridge.setTransport(original)
            let task = Task { try await bridge.call(method: "text.load") }
            let request = try await waitRequests(original, count: 1)[0]
            let replacement = RecordingTextTransport()
            await bridge.setTransport(replacement)
            try await expectCancellation(task)
            try require(!bridge.isOriginalTextRequestActive(identityJSON(request)), "Old epoch remained admitted")
            let controls = try await waitCancellations(original, count: 1)
            try require(controls[0].identity.sessionGeneration == request.sessionGeneration,
                        "Original cancellation was rebound to a new epoch")
            try require(await replacement.cancellations().isEmpty, "New transport received another runtime's cancellation")
        }

        await run("Admission rejects malformed identities and mismatched backend or epoch") {
            let bridge = SefariaJSRPCBridge.shared
            let transport = RecordingTextTransport()
            await bridge.setTransport(transport)
            let task = Task { try await bridge.call(method: "text.load") }
            let request = try await waitRequests(transport, count: 1)[0]
            let json = try identityJSON(request)
            try require(!bridge.isOriginalTextRequestActive(json.replacingOccurrences(of: "sefariaEmbedded", with: "sefariaLegacy")),
                        "Foreign backend was admitted")
            try require(!bridge.isOriginalTextRequestActive(json.replacingOccurrences(of: "original-text-read.v1", with: "foreign")),
                        "Foreign contract was admitted")
            let wrong = SefariaOriginalTextReadIdentity(requestID: request.requestID,
                                                       generation: request.sessionGeneration + 1)
            let wrongJSON = String(decoding: try JSONEncoder().encode(wrong), as: UTF8.self)
            try require(!bridge.isOriginalTextRequestActive(wrongJSON), "Foreign epoch was admitted")
            try require(!bridge.isOriginalTextRequestActive(String(repeating: "x", count: 1_025)),
                        "Oversized identity was admitted")
            try require(!bridge.isOriginalTextRequestActive("{}"), "Incomplete identity was admitted")
            task.cancel()
            try await expectCancellation(task)
        }

        await run("Non-text RPC cancellation retains its original wire contract") {
            let bridge = SefariaJSRPCBridge.shared
            let transport = RecordingTextTransport()
            await bridge.setTransport(transport)
            let task = Task { try await bridge.call(method: "diagnostic.echo") }
            let request = try await waitRequests(transport, count: 1)[0]
            try require(!bridge.isOriginalTextRequestActive(identityJSON(request)), "Non-text RPC acquired text authority")
            task.cancel()
            try await expectCancellation(task)
            try require(await transport.cancellations().isEmpty, "Non-text RPC emitted a text cancellation")
        }

        await run("Late prior-generation revocation cannot remove a newer identity") {
            let authority = SefariaOriginalTextReadAuthority()
            let cancelledBeforeRegistration = SefariaOriginalTextReadLease(
                identity: .init(requestID: "already-cancelled", generation: 1))
            cancelledBeforeRegistration.revoke()
            try require(!authority.register(cancelledBeforeRegistration), "Revoked lease was later admitted")
            let old = SefariaOriginalTextReadLease(identity: .init(requestID: "retained-id", generation: 1))
            let newer = SefariaOriginalTextReadLease(identity: .init(requestID: "retained-id", generation: 2))
            try require(authority.register(old), "First admission failed")
            try require(!authority.register(old), "Duplicate active identity was admitted")
            authority.revoke(old)
            try require(authority.register(newer), "New generation admission failed")
            authority.revoke(old)
            try require(authority.contains(newer.identity), "Late old-generation revocation removed new work")
            authority.revoke(newer)
            try require(!authority.contains(newer.identity), "Finished identity remained active")
        }

        let passed = results.allSatisfy(\.passed)
        let report = Report(status: passed ? "PASS_RPC_CONTROL_TESTS_NOT_HOSTED_ACCEPTANCE" : "FAIL", tests: results)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
        } catch {
            FileHandle.standardError.write(Data("Unable to encode test evidence\n".utf8))
            exit(2)
        }
        exit(passed ? 0 : 1)
    }
}

private extension Optional {
    func unwrap() throws -> Wrapped {
        guard let value = self else { throw ControlFailure(description: "Required observed request is absent") }
        return value
    }
}
