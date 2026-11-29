import XCTest
import Foundation
import CryptoKit
@testable import Maktabah

/// An independent native oracle: the real Expo/Hermes host and original RPC
/// responses only. No StudyGraph, study repository, fixture injection, provider
/// stub or synthesized text/anchor is used. The release lane alone executes it.
final class StudyLayoutEmbeddedOracleTests: XCTestCase {
    @MainActor
    func testOriginalEmbeddedTextAndRelationshipsOracle() async throws {
        executionTimeAllowance = 180
        let directory = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)
            .appendingPathComponent("StudyLayoutEmbeddedOracle", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var artifacts: [[String: Any]] = []
        var observation: [String: Any] = ["backend": "sefariaEmbedded", "sourceRef": "Genesis 1",
            "targetRef": "Rashi on Genesis 1", "originalNativeRuntime": true,
            "studyGraphUsed": false, "directory": directory.path]

        @MainActor
        func capture(_ label: String, method: String, parameters: [String: Any], epoch: UInt64,
                     timeout: Int = 15_000) async throws -> Data {
            let request = try JSONSerialization.data(withJSONObject: parameters, options: [.sortedKeys])
            let bridge = SefariaJSRPCBridge.shared
            let response = try await bridge.call(method: method, paramsJson: String(decoding: request, as: UTF8.self),
                generation: epoch, timeoutMs: timeout)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            let envelope = try encoder.encode(response)
            try request.write(to: directory.appendingPathComponent(label + "-request.json"), options: .atomic)
            try envelope.write(to: directory.appendingPathComponent(label + "-response.json"), options: .atomic)
            var item: [String: Any] = ["label": label, "method": method, "responseSHA256": Self.digest(envelope),
                "responseBytes": envelope.count, "sessionGeneration": response.sessionGeneration,
                "status": response.status, "requestSHA256": Self.digest(request)]
            if let raw = response.resultJson {
                let result = Data(raw.utf8)
                try Self.require(result.count <= 16_777_216, "oversize-original-response")
                try result.write(to: directory.appendingPathComponent(label + "-result.json"), options: .atomic)
                item["resultSHA256"] = Self.digest(result); item["resultBytes"] = result.count
                let attachment = XCTAttachment(data: result, uniformTypeIdentifier: "public.json")
                attachment.name = "embedded-oracle-" + label; attachment.lifetime = .keepAlways
                add(attachment)
            }
            artifacts.append(item)
            try Self.require(response.isSuccess && response.backendID == "sefariaEmbedded"
                && response.sessionGeneration == epoch, "original-rpc-identity-or-error-" + label)
            guard let raw = response.resultJson else { throw OracleFailure.violation("missing-result-" + label) }
            return Data(raw.utf8)
        }

        @MainActor
        func fence(_ label: String, epoch: UInt64) async throws {
            let nonce = UUID().uuidString
            let raw = try await capture(label, method: "runtime.actionContract", parameters: ["nonce": nonce],
                                        epoch: epoch, timeout: 2_000)
            let proof = try JSONDecoder().decode(ResourceProof.self, from: raw)
            try Self.require(proof.contract == "chavrusa.actions.search-fidelity.v1"
                && proof.searchFidelitySchema == 1 && proof.nonce == nonce && proof.resourcesStable,
                "original-resource-contract-" + label)
            let currentEpoch = await SefariaJSRPCBridge.shared.sessionEpoch
            let stable = await SefariaJSRPCBridge.shared.resourcesAreStable
            try Self.require(currentEpoch == epoch && stable, "runtime-resource-transition-" + label)
        }

        @MainActor
        func finish(status: String, failure: String? = nil) throws {
            observation["status"] = status; observation["artifacts"] = artifacts
            if let failure { observation["failure"] = failure }
            let data = try JSONSerialization.data(withJSONObject: observation, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: directory.appendingPathComponent("RESULT.json"), options: .atomic)
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = "embedded-original-oracle-result"; attachment.lifetime = .keepAlways
            add(attachment)
        }

        do {
            SefariaExpoLifecycleAdapter.shared.ensureHostStarted()
            try await SefariaJSRPCBridge.shared.waitForReady(timeoutSeconds: 60)
            try await SefariaRuntimeManager.shared.ensureReady()
            // Cold target catalog and scene participants are prepared by the
            // original async switch owner; a synchronous commit cannot do it.
            try await BackendCoordinator.shared.commitCheckedAsync(.sefariaEmbedded)
            try await SefariaRuntimeManager.shared.ensureReady()
            try Self.require(BackendCoordinator.shared.activeBackendID == .sefariaEmbedded
                && !BackendCoordinator.shared.isTransitioning, "original-backend-selection-unavailable")
            let epoch = await SefariaJSRPCBridge.shared.sessionEpoch
            observation["sessionEpoch"] = epoch
            try await fence("01-resource-before", epoch: epoch)
            let source = try await capture("02-source", method: "text.load", parameters: [
                "ref": "Genesis 1", "context": true, "fallbackOnDefaultVersions": true], epoch: epoch)
            let target = try await capture("03-target", method: "text.load", parameters: [
                "ref": "Rashi on Genesis 1", "context": true, "fallbackOnDefaultVersions": true], epoch: epoch)
            let links = try await capture("04-links", method: "relationships.links", parameters: [
                "ref": "Genesis 1", "online": true], epoch: epoch)
            try await fence("05-resource-after", epoch: epoch)
            let sourceCount = try Self.nonemptySegments(source)
            let targetCount = try Self.nonemptySegments(target)
            try Self.require(sourceCount > 0 && targetCount > 0, "original-text-payload-empty")
            let related = try JSONSerialization.jsonObject(with: links)
            let rows = (related as? [[String: Any]]) ?? ((related as? [String: Any])?["links"] as? [[String: Any]]) ?? []
            try Self.require(!rows.isEmpty, "original-relationships-empty")
            try Self.require(rows.contains { ($0["sourceWorkKey"] as? String) == "Rashi on Genesis" },
                             "original-rashi-relationship-unavailable")
            observation["sourceNonemptySegments"] = sourceCount
            observation["targetNonemptySegments"] = targetCount
            observation["originalRelationshipCount"] = rows.count
            try finish(status: "PASS")
        } catch {
            try? finish(status: "FAIL", failure: String(describing: error))
            throw error
        }
    }

    private struct ResourceProof: Decodable {
        let contract: String
        let searchFidelitySchema: Int
        let nonce: String
        let resourcesStable: Bool
    }

    private enum OracleFailure: Error { case violation(String) }
    private static func require(_ condition: Bool, _ reason: String) throws {
        if !condition { throw OracleFailure.violation(reason) }
    }
    private static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
    private static func nonemptySegments(_ raw: Data) throws -> Int {
        guard let envelope = try JSONSerialization.jsonObject(with: raw) as? [String: Any] else { return 0 }
        let text = (envelope["textContent"] as? [String: Any]) ?? envelope
        if let content = text["content"] as? [[String: Any]] {
            return content.filter { row in
                [row["he"] as? String, row["text"] as? String].contains { value in
                    value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                }
            }.count
        }
        let source = (text["he"] as? [String]) ?? []
        let translated = (text["text"] as? [String]) ?? []
        return (source + translated).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }
}
