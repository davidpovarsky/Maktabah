import Foundation
import SQLite3
import OtzariaActionCore

/// Complete data on the ORIGINAL Annotation CloudKit record. Neither a record
/// name nor data in this envelope is an account, profile or native-write grant.

struct AnnotationCloudEnvelope: Sendable, Equatable {
    static let assetField = "otzariaEnvelope"
    static let metadataField = "otzariaEnvelopeMetadata"
    static let maximumMetadataBytes = 4_096

    struct Metadata: Sendable, Equatable {
        let namespace: String
        let annotationUUID: UUID
        let mutationID: UUID
        let revision: Int64
        let payloadSHA256: String
        let annotationSHA256: String

        var bytes: Data {
            get throws {
                try AnnotationExchangeValidation.canonical(.object([
                    "schemaVersion": .integer(1), "namespace": .string(namespace),
                    "annotationUUID": .string(annotationUUID.uuidString),
                    "mutationID": .string(mutationID.uuidString), "revision": .integer(revision),
                    "payloadSHA256": .string(payloadSHA256), "annotationSHA256": .string(annotationSHA256),
                ]))
            }
        }

        init(namespace: String, annotationUUID: UUID, mutationID: UUID, revision: Int64,
             payloadSHA256: String, annotationSHA256: String) throws {
            guard namespace == AnnotationLocalEditorPersistence.namespace, revision > 0,
                  AnnotationExchangeValidation.digest(payloadSHA256),
                  AnnotationExchangeValidation.digest(annotationSHA256) else {
                throw AnnotationCloudEnvelopeError.invalidMetadata
            }
            self.namespace = namespace; self.annotationUUID = annotationUUID
            self.mutationID = mutationID; self.revision = revision
            self.payloadSHA256 = payloadSHA256; self.annotationSHA256 = annotationSHA256
        }

        init(bytes: Data) throws {
            guard !bytes.isEmpty, bytes.count <= AnnotationCloudEnvelope.maximumMetadataBytes else {
                throw AnnotationCloudEnvelopeError.invalidMetadata
            }
            let fields = try AnnotationEnvelopeJSONCodec.decodeObject(bytes)
            guard Set(fields.keys) == ["schemaVersion", "namespace", "annotationUUID", "mutationID",
                                      "revision", "payloadSHA256", "annotationSHA256"],
                  fields["schemaVersion"]?.integer == 1,
                  let namespace = fields["namespace"]?.string,
                  let rawAnnotation = fields["annotationUUID"]?.string,
                  let annotation = UUID(uuidString: rawAnnotation), annotation.uuidString == rawAnnotation,
                  let rawMutation = fields["mutationID"]?.string,
                  let mutation = UUID(uuidString: rawMutation), mutation.uuidString == rawMutation,
                  let revision = fields["revision"]?.integer,
                  let payload = fields["payloadSHA256"]?.string,
                  let plain = fields["annotationSHA256"]?.string else {
                throw AnnotationCloudEnvelopeError.invalidMetadata
            }
            try self.init(namespace: namespace, annotationUUID: annotation, mutationID: mutation,
                          revision: revision, payloadSHA256: payload, annotationSHA256: plain)
        }
    }

    let metadata: Metadata
    let payload: Data
    /// Exact server metadata is retained, including a different valid JSON
    /// ordering. It is never substituted for canonical typed validation.
    let originalMetadata: Data
    let annotationMatches: Bool

    init(annotation: Annotation, version: AnnotationExchangeVersion,
         source: AnnotationExchangeSourceWitness, digest: any AnnotationExchangeDigesting) throws {
        guard version.namespace == AnnotationLocalEditorPersistence.namespace,
              version.annotationUUID == source.annotationUUID,
              version.sourceDigest == source.digest, version.destinationsJSON == "[]",
              try digest.sha256(version.payload) == version.payloadDigest,
              case .supported(let decoded, _) = try TorahAnnotationEnvelopeCodec.decode(version.payload),
              decoded.source == source.metadata, decoded.deletionState == .active,
              decoded.annotationUUID == source.annotationUUID, decoded.richBody != nil else {
            throw AnnotationCloudEnvelopeError.staleSource
        }
        metadata = try .init(namespace: version.namespace, annotationUUID: version.annotationUUID,
            mutationID: version.mutationID, revision: version.revision, payloadSHA256: version.payloadDigest,
            annotationSHA256: digest.sha256(AnnotationCloudPlainRecord.bytes(annotation)))
        payload = version.payload; originalMetadata = try metadata.bytes; annotationMatches = true
    }

    init(annotation: Annotation, metadata bytes: Data, payload: Data,
         digest: any AnnotationExchangeDigesting) throws {
        let metadata = try Metadata(bytes: bytes)
        guard !payload.isEmpty, payload.count <= TorahAnnotationEnvelopeCodec.maximumBytes,
              try digest.sha256(payload) == metadata.payloadSHA256,
              let record = annotation.ckRecordId,
              try AnnotationExchangeIdentity.expectedIdentity(originalRecordID: record) == metadata.annotationUUID else {
            throw AnnotationCloudEnvelopeError.mismatchedPayload
        }
        switch try TorahAnnotationEnvelopeCodec.decode(payload) {
        case .supported(let value, _):
            guard value.namespace == metadata.namespace, value.annotationUUID == metadata.annotationUUID else {
                throw AnnotationCloudEnvelopeError.mismatchedPayload
            }
        case .unsupported:
            break // Exact unknown bytes remain data for the durable inbox.
        }
        self.metadata = metadata; self.payload = payload; originalMetadata = bytes
        annotationMatches = try digest.sha256(AnnotationCloudPlainRecord.bytes(annotation)) == metadata.annotationSHA256
    }
}

/// This is the immutable transport value, not the original UI model. A rich
/// version can never fall back to uploading only its note preview.
struct AnnotationCloudUploadValue: Sendable, Equatable {
    let annotation: Annotation
    let envelope: AnnotationCloudEnvelope?

    static func committed(_ saved: AnnotationLocalEditorCommitted,
                          digest: any AnnotationExchangeDigesting) throws -> Self {
        guard let version = saved.snapshot.version,
              saved.receipt.mutationID == version.mutationID,
              saved.receipt.payloadDigest == version.payloadDigest,
              saved.receipt.revision == version.revision else {
            throw AnnotationCloudEnvelopeError.staleSource
        }
        return .init(annotation: saved.snapshot.annotation,
            envelope: try .init(annotation: saved.snapshot.annotation, version: version,
                                source: saved.snapshot.source, digest: digest))
    }
}

struct AnnotationCloudIncoming: Sendable {
    let annotation: Annotation
    let envelope: AnnotationCloudEnvelope
    let changeTag: String?
}

/// Only fields actually written by the original Annotation CKRecord mapper.
/// Device-local row/tag IDs and derived display strings are excluded. Exact
/// UTF-8 bytes remain significant, including whitespace and canonical variants.
enum AnnotationCloudPlainRecord {
    /// Decode only the exact portable original-record witness retained by this
    /// adapter. Device-local row IDs are supplied exclusively by the current
    /// repository after the displayed review has passed its compare-and-swap.
    static func annotation(bytes: Data) throws -> Annotation {
        let fields = try AnnotationEnvelopeJSONCodec.decodeObject(bytes)
        guard Set(fields.keys) == ["recordName", "bkId", "contentId", "rangeLocation", "rangeLength",
            "rangeDiacLocation", "rangeDiacLength", "colorHex", "type", "note", "createdAt", "context",
            "page", "part", "lastModified", "tags", "backendLocator"] else { throw AnnotationCloudEnvelopeError.corruptReceipt }
        func string(_ value: ActionJSON?) throws -> String? {
            if value == .null { return nil }
            guard let object = value?.object, Set(object.keys) == ["utf8Base64"],
                  let encoded = object["utf8Base64"]?.string, let raw = Data(base64Encoded: encoded),
                  raw.base64EncodedString() == encoded, let text = String(data: raw, encoding: .utf8) else {
                throw AnnotationCloudEnvelopeError.corruptReceipt
            }
            return text
        }
        func integer(_ key: String) throws -> Int {
            guard let raw = fields[key]?.integer, let value = Int(exactly: raw) else { throw AnnotationCloudEnvelopeError.corruptReceipt }
            return value
        }
        guard let record = try string(fields["recordName"]), let color = try string(fields["colorHex"]),
              let context = try string(fields["context"]), let created = fields["createdAt"]?.integer,
              let tags = fields["tags"]?.array else { throw AnnotationCloudEnvelopeError.corruptReceipt }
        let mode = AnnotationMode.from(int: try integer("type"))
        guard mode.rawValue == (try integer("type")) else { throw AnnotationCloudEnvelopeError.corruptReceipt }
        let modified: Int64?
        if fields["lastModified"] == .null { modified = nil }
        else {
            guard let value = fields["lastModified"]?.integer else { throw AnnotationCloudEnvelopeError.corruptReceipt }
            modified = value
        }
        let locator: TextLocator?
        if fields["backendLocator"] == .null { locator = nil }
        else {
            guard let raw = fields["backendLocator"]?.string, let data = Data(base64Encoded: raw),
                  data.base64EncodedString() == raw else { throw AnnotationCloudEnvelopeError.corruptReceipt }
            locator = try JSONDecoder().decode(TextLocator.self, from: data)
        }
        let result = Annotation(id: nil, bkId: try integer("bkId"), contentId: try integer("contentId"),
            range: NSRange(location: try integer("rangeLocation"), length: try integer("rangeLength")),
            rangeDiacritics: NSRange(location: try integer("rangeDiacLocation"), length: try integer("rangeDiacLength")),
            colorHex: color, type: mode, note: try string(fields["note"]), createdAt: created,
            context: context, page: try integer("page"), part: try integer("part"),
            tags: try tags.map { guard let value = try string($0) else { throw AnnotationCloudEnvelopeError.corruptReceipt }; return value },
            ckRecordId: record, lastModified: modified, backendLocator: locator)
        guard try Self.bytes(result) == bytes else { throw AnnotationCloudEnvelopeError.corruptReceipt }
        return result
    }

    static func bytes(_ value: Annotation) throws -> Data {
        func string(_ value: String?) -> ActionJSON {
            value.map { .object(["utf8Base64": .string(Data($0.utf8).base64EncodedString())]) } ?? .null
        }
        let locator: ActionJSON
        if let value = value.backendLocator {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            locator = .string(try encoder.encode(value).base64EncodedString())
        } else { locator = .null }
        return try AnnotationExchangeValidation.canonical(.object([
            "recordName": string(value.ckRecordId), "bkId": .integer(Int64(value.bkId)),
            "contentId": .integer(Int64(value.contentId)), "rangeLocation": .integer(Int64(value.range.location)),
            "rangeLength": .integer(Int64(value.range.length)),
            "rangeDiacLocation": .integer(Int64(value.rangeDiacritics.location)),
            "rangeDiacLength": .integer(Int64(value.rangeDiacritics.length)),
            "colorHex": string(value.colorHex), "type": .integer(Int64(value.type.rawValue)),
            "note": string(value.note), "createdAt": .integer(value.createdAt), "context": string(value.context),
            "page": .integer(Int64(value.page)), "part": .integer(Int64(value.part)),
            "lastModified": value.lastModified.map(ActionJSON.integer) ?? .null,
            "tags": .array(value.tags.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }.map { string($0) }),
            "backendLocator": locator,
        ]))
    }
}
