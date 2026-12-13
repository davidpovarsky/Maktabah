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
            "pairedTargetRef": "Ramban on Genesis 1:1:1", "pairedAnchorRef": "Genesis 1:1",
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
            // Capture both original language fields of the same real segment.
            // The later UI oracle derives .both from these retained bytes; a
            // legacy-provider response cannot establish embedded provenance.
            let pairedText = try await capture("05-ramban-text", method: "text.load", parameters: [
                "ref": "Ramban on Genesis 1:1", "context": true,
                "fallbackOnDefaultVersions": true], epoch: epoch)
            _ = try await capture("06-ramban-versions", method: "text.versions", parameters: [
                "ref": "Ramban on Genesis"], epoch: epoch)
            let pairedLinks = try await capture("07-first-verse-links", method: "relationships.links", parameters: [
                "ref": "Genesis 1:1", "online": true], epoch: epoch)
            // Observe navigation and second-work content through the original
            // runtime as well; linked metadata alone does not hydrate its text.
            _ = try await capture("08-catalog", method: "catalog.toc", parameters: [:], epoch: epoch)
            _ = try await capture("09-source-toc", method: "navigation.textToc", parameters: [
                "title": "Genesis"], epoch: epoch)
            let secondTarget = try await capture("10-second-target", method: "text.load", parameters: [
                "ref": "Sforno on Genesis 1:11", "context": true,
                "fallbackOnDefaultVersions": true], epoch: epoch)
            // The chapter request resolves to the first verse's commentary section.
            // Capture the other two sections inside the same generation and resource fences.
            let denseTarget = try await capture("11-rashi-dense", method: "text.load", parameters: [
                "ref": "Rashi on Genesis 1:11", "context": true,
                "fallbackOnDefaultVersions": true], epoch: epoch)
            let laterTarget = try await capture("12-rashi-later", method: "text.load", parameters: [
                "ref": "Rashi on Genesis 1:16", "context": true,
                "fallbackOnDefaultVersions": true], epoch: epoch)
            try await fence("13-resource-after", epoch: epoch)
            let sourceCount = try Self.nonemptySegments(source)
            let targetCount = try Self.nonemptySegments(target, section: "Rashi on Genesis 1:1")
            let denseCount = try Self.nonemptySegments(denseTarget, section: "Rashi on Genesis 1:11")
            let laterCount = try Self.nonemptySegments(laterTarget, section: "Rashi on Genesis 1:16")
            try Self.require(denseCount > 3 && laterCount > 0, "original-rashi-targets-incomplete")
            try Self.require(sourceCount > 0 && targetCount > 0, "original-text-payload-empty")
            let secondTargetCount = try Self.nonemptySegments(secondTarget)
            try Self.require(secondTargetCount > 0, "original-second-work-text-payload-empty")
            let related = try JSONSerialization.jsonObject(with: links)
            let rows = (related as? [[String: Any]]) ?? ((related as? [String: Any])?["links"] as? [[String: Any]]) ?? []
            try Self.require(!rows.isEmpty, "original-relationships-empty")
            try Self.require(rows.contains { ($0["sourceWorkKey"] as? String) == "Rashi on Genesis" },
                             "original-rashi-relationship-unavailable")
            let anchoredSecondRows = rows.filter { row in
                let expanded = (row["anchorRefExpanded"] as? [String])
                    ?? (row["anchorRefExpanded"] as? String).map { [$0] } ?? []
                return (row["sourceWorkKey"] as? String) == "Sforno on Genesis"
                    && ((row["anchorRef"] as? String) == "Genesis 1:11" || expanded.contains("Genesis 1:11"))
            }
            try Self.require(!anchoredSecondRows.isEmpty, "original-second-work-dense-anchor-relationship-unavailable")
            let pairedSegment = try Self.pairedSegment(pairedText,
                expectedSectionRef: "Ramban on Genesis 1:1", expectedRef: "Ramban on Genesis 1:1:1")
            let pairedRelated = try JSONSerialization.jsonObject(with: pairedLinks)
            let pairedRows = (pairedRelated as? [[String: Any]])
                ?? ((pairedRelated as? [String: Any])?["links"] as? [[String: Any]]) ?? []
            let anchoredRambanRows = pairedRows.filter { row in
                let expanded = (row["anchorRefExpanded"] as? [String])
                    ?? (row["anchorRefExpanded"] as? String).map { [$0] } ?? []
                return (row["sourceWorkKey"] as? String) == "Ramban on Genesis"
                    && ((row["anchorRef"] as? String) == "Genesis 1:1" || expanded.contains("Genesis 1:1"))
            }
            try Self.require(!anchoredRambanRows.isEmpty, "original-ramban-first-verse-relationship-unavailable")
            observation["sourceNonemptySegments"] = sourceCount
            observation["targetNonemptySegments"] = targetCount
            observation["denseTargetNonemptySegments"] = denseCount
            observation["laterTargetNonemptySegments"] = laterCount
            observation["secondTargetNonemptySegments"] = secondTargetCount
            observation["secondWorkAnchoredOriginalTargets"] = anchoredSecondRows.compactMap {
                ($0["sourceRef"] as? String) ?? ($0["ref"] as? String)
            }
            observation["originalRelationshipCount"] = rows.count
            observation["pairedSegment"] = pairedSegment
            observation["pairedOriginalRelationshipCount"] = pairedRows.count
            observation["pairedAnchoredOriginalTargets"] = anchoredRambanRows.compactMap {
                ($0["sourceRef"] as? String) ?? ($0["ref"] as? String)
            }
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
    private static func nonemptySegments(_ raw: Data, section: String? = nil) throws -> Int {
        guard let envelope = try JSONSerialization.jsonObject(with: raw) as? [String: Any] else { return 0 }
        let text = (envelope["textContent"] as? [String: Any]) ?? envelope
        if let section {
            try require((text["sectionRef"] as? String) == section, "original-section-mismatch-" + section)
        }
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

    private static func pairedSegment(_ raw: Data, expectedSectionRef: String,
                                      expectedRef: String) throws -> [String: Any] {
        guard let envelope = try JSONSerialization.jsonObject(with: raw) as? [String: Any] else {
            throw OracleFailure.violation("original-paired-text-envelope-unavailable")
        }
        let text = (envelope["textContent"] as? [String: Any]) ?? envelope
        let sectionRef = text["sectionRef"] as? String
        if let sectionRef {
            // context:true may return a broader genuine section. An explicit
            // row ref proves segment identity; index-derived refs below still
            // require the exact returned parent section.
            try require(!sectionRef.isEmpty && (expectedRef == sectionRef
                || expectedRef.hasPrefix(sectionRef + ":")), "original-paired-returned-section-mismatch")
        }
        var values: [(String, String, String)] = []
        if let content = text["content"] as? [[String: Any]] {
            for (index, row) in content.enumerated() {
                let ref: String
                if let returnedRef = row["ref"] as? String, !returnedRef.isEmpty {
                    ref = returnedRef
                } else {
                    guard let sectionRef, sectionRef == expectedSectionRef else {
                        throw OracleFailure.violation("original-paired-returned-section-unavailable")
                    }
                    let number = (row["segmentNumber"] as? String) ?? "\(index + 1)"
                    ref = "\(sectionRef):\(number)"
                }
                values.append((ref,
                    (row["he"] as? String) ?? "", (row["text"] as? String) ?? ""))
            }
        } else {
            guard let sectionRef, sectionRef == expectedSectionRef else {
                throw OracleFailure.violation("original-paired-returned-section-unavailable")
            }
            let primary = (text["he"] as? [String]) ?? []
            let translated = (text["text"] as? [String]) ?? []
            for index in 0..<max(primary.count, translated.count) {
                values.append(("\(sectionRef):\(index + 1)", index < primary.count ? primary[index] : "",
                    index < translated.count ? translated[index] : ""))
            }
        }
        let matches = values.filter { $0.0 == expectedRef }
        try require(matches.count == 1, "original-paired-target-identity-unavailable")
        let value = matches[0]
        try require(!value.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !value.2.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            "original-paired-target-language-unavailable")
        return ["ref": value.0, "primaryRawSHA256": digest(Data(value.1.utf8)),
            "translationRawSHA256": digest(Data(value.2.utf8)),
            "primaryRawUTF16": value.1.utf16.count, "translationRawUTF16": value.2.utf16.count,
            "source": "SAME_ORIGINAL_EMBEDDED_TEXT_LOAD_SEGMENT",
            "canonicalPresentationOrNativeFragmentQualificationPerformed": false]
    }
}
