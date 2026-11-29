import Foundation
import CloudKit

// Uses actual Apple CKRecord/CKAsset objects, original Annotation mapping and
// the complete downstream adapter. No CKContainer/account/service is opened.
@main
struct CloudKitObjectAcceptance {
    struct Row: Codable { let name: String; let status: String; let error: String? }

    @MainActor static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fixture = try LocalFixture(root: root, name: "actual-cloudkit-object-fixture")
        let session = try fixture.session(), saved = try await fixture.initialSave(session)
        let value = try AnnotationCloudUploadValue.committed(saved, digest: AnnotationExchangePlatformDigest())
        let zone = CKRecordZone.ID(zoneName: "fixture-owned-zone", ownerName: CKCurrentUserDefaultName)
        var cases: [Row] = []
        func run(_ name: String, _ work: @MainActor () throws -> Void) {
            do { try work(); cases.append(.init(name: name, status: "PASS", error: nil)) }
            catch { cases.append(.init(name: name, status: "FAIL", error: String(describing: error))) }
        }
        func refuses(_ work: () throws -> Void) throws {
            do { try work() } catch { return }
            throw LocalCheckFailure("invalid CKRecord/asset was accepted")
        }

        run("actual_ckrecord_ckasset_roundtrip_preserves_full_envelope_and_original_fields") {
            let prepared = try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone)
            let parsed = try AnnotationCloudEnvelopeCloudKit.incoming(prepared.records, zone: zone)
            let received = parsed[value.annotation.ckRecordId!]!
            try check(received.envelope.payload == value.envelope!.payload
                && received.envelope.originalMetadata == value.envelope!.originalMetadata
                && received.envelope.metadata == value.envelope!.metadata
                && received.envelope.annotationMatches, "actual Apple object projection changed complete bytes")
            try check(try AnnotationCloudPlainRecord.bytes(received.annotation)
                == AnnotationCloudPlainRecord.bytes(value.annotation), "original mapping changed plain fields")
        }
        run("legacy_plain_record_retains_original_mapping_without_rich_fields") {
            let prepared = try AnnotationCloudEnvelopeCloudKit.prepare([.init(annotation: value.annotation, envelope: nil)], zone: zone)
            try check(prepared.records[0][AnnotationCloudEnvelope.assetField] == nil
                && prepared.records[0][AnnotationCloudEnvelope.metadataField] == nil,
                "plain record acquired invented envelope metadata")
            try check(try AnnotationCloudEnvelopeCloudKit.incoming(prepared.records, zone: zone).isEmpty,
                "legacy plain record entered rich import")
        }
        run("operation_owned_private_asset_survives_preparation_and_is_released_with_owner") {
            var prepared: AnnotationCloudEnvelopeCloudKit.Prepared? = try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone)
            let asset = prepared!.records[0][AnnotationCloudEnvelope.assetField] as! CKAsset
            let file = asset.fileURL!, directory = file.deletingLastPathComponent()
            try check(FileManager.default.fileExists(atPath: file.path), "asset disappeared before completion owner")
            let fileAttributes = try FileManager.default.attributesOfItem(atPath: file.path)
            let directoryAttributes = try FileManager.default.attributesOfItem(atPath: directory.path)
            try check((fileAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600
                && (directoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700,
                "operation asset permissions differ")
            withExtendedLifetime(prepared) {}
            prepared = nil
            try check(!FileManager.default.fileExists(atPath: directory.path), "released operation left private asset")
        }
        run("missing_asset_or_metadata_half_is_rejected") {
            for field in [AnnotationCloudEnvelope.assetField, AnnotationCloudEnvelope.metadataField] {
                let prepared = try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone)
                prepared.records[0][field] = nil
                try refuses { _ = try AnnotationCloudEnvelopeCloudKit.incoming(prepared.records, zone: zone) }
            }
        }
        run("foreign_zone_cannot_enter_the_captured_original_zone") {
            let prepared = try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone)
            let foreign = CKRecordZone.ID(zoneName: "other-zone", ownerName: CKCurrentUserDefaultName)
            try refuses { _ = try AnnotationCloudEnvelopeCloudKit.incoming(prepared.records, zone: foreign) }
        }
        run("changed_actual_asset_bytes_are_rejected_by_the_envelope_digest") {
            let prepared = try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone)
            let file = (prepared.records[0][AnnotationCloudEnvelope.assetField] as! CKAsset).fileURL!
            try Data("changed asset bytes".utf8).write(to: file)
            try refuses { _ = try AnnotationCloudEnvelopeCloudKit.incoming(prepared.records, zone: zone) }
        }
        run("symlink_asset_is_rejected_before_import") {
            let prepared = try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone)
            let file = (prepared.records[0][AnnotationCloudEnvelope.assetField] as! CKAsset).fileURL!
            let link = root.appendingPathComponent("fixture-asset-link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
            defer { try? FileManager.default.removeItem(at: link) }
            prepared.records[0][AnnotationCloudEnvelope.assetField] = CKAsset(fileURL: link)
            try refuses { _ = try AnnotationCloudEnvelopeCloudKit.incoming(prepared.records, zone: zone) }
        }
        run("oversized_asset_is_rejected_before_reading_full_bytes") {
            let prepared = try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone)
            let file = (prepared.records[0][AnnotationCloudEnvelope.assetField] as! CKAsset).fileURL!
            let handle = try FileHandle(forWritingTo: file)
            try handle.truncate(atOffset: UInt64(TorahAnnotationEnvelopeCodec.maximumBytes + 1))
            try handle.close()
            try refuses { _ = try AnnotationCloudEnvelopeCloudKit.incoming(prepared.records, zone: zone) }
        }
        run("duplicate_original_record_in_one_asset_batch_is_rejected") {
            let prepared = try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone)
            try refuses { _ = try AnnotationCloudEnvelopeCloudKit.incoming(prepared.records + prepared.records, zone: zone) }
        }
        run("outgoing_envelope_cannot_be_paired_with_a_different_plain_note") {
            var annotation = value.annotation; annotation.note = "changed after envelope capture"
            try refuses { _ = try AnnotationCloudEnvelopeCloudKit.prepare([.init(annotation: annotation, envelope: value.envelope)], zone: zone) }
            try check(try AnnotationCloudEnvelopeCloudKit.prepare([value], zone: zone).records.count == 1,
                "valid captured value stopped preparing")
        }

        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(cases).write(to: root.appendingPathComponent("CASES.json"))
        print(String(decoding: try encoder.encode(cases), as: UTF8.self))
        guard cases.count == 10, cases.allSatisfy({ $0.status == "PASS" }) else {
            throw LocalCheckFailure("Actual CloudKit object controls failed; no CloudKit service executed")
        }
    }
}
