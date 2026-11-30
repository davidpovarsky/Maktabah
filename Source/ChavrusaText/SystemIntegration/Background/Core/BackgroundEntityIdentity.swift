import Foundation
import OtzariaActionCore

/// A versioned transport identity, never a display title or an inferred ref.
/// Decoding establishes shape only; the original resolver must prove existence.
public enum BackgroundEntityIdentity {
    public static func work(_ reference: ActionWorkRef) throws -> String {
        try validate(reference)
        return try encode(reference, prefix: "maktabah-work-v1.")
    }

    public static func location(_ reference: ActionTextRef) throws -> String {
        try validate(reference)
        return try encode(reference, prefix: "maktabah-location-v1.")
    }

    public static func decodeWork(_ identifier: String) throws -> ActionWorkRef {
        let reference: ActionWorkRef = try decode(identifier, prefix: "maktabah-work-v1.")
        try validate(reference)
        return reference
    }

    public static func decodeLocation(_ identifier: String) throws -> ActionTextRef {
        let reference: ActionTextRef = try decode(identifier, prefix: "maktabah-location-v1.")
        try validate(reference)
        return reference
    }

    private static func encode<T: Encodable>(_ reference: T, prefix: String) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return prefix + (try encoder.encode(reference)).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func decode<T: Decodable>(_ identifier: String, prefix: String) throws -> T {
        guard identifier.utf8.count <= 16_384, identifier.hasPrefix(prefix) else {
            throw BackgroundActionFailure.invalidIdentity
        }
        let payload = String(identifier.dropFirst(prefix.count))
        guard !payload.isEmpty, payload.utf8.allSatisfy({
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }) else { throw BackgroundActionFailure.invalidIdentity }
        var base64 = payload.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64) else { throw BackgroundActionFailure.invalidIdentity }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw BackgroundActionFailure.invalidIdentity }
    }

    private static func validate(_ reference: ActionWorkRef) throws {
        guard valid(reference.workKey, maximum: 512),
              reference.catalogRevision.map({ valid($0, maximum: 512) }) ?? true else {
            throw BackgroundActionFailure.invalidIdentity
        }
    }

    private static func validate(_ reference: ActionTextRef) throws {
        try validate(ActionWorkRef(backend: reference.backend, workKey: reference.workKey,
                                   catalogRevision: reference.catalogRevision))
        guard reference.dataRevision.map({ valid($0, maximum: 512) }) ?? true else {
            throw BackgroundActionFailure.invalidIdentity
        }
        switch reference.position {
        case .legacyLine(let line):
            guard reference.backend == .otzaria, line >= 0 else { throw BackgroundActionFailure.invalidIdentity }
        case .canonicalRef(let value):
            guard reference.backend != .otzaria, valid(value, maximum: 1_000) else {
                throw BackgroundActionFailure.invalidIdentity
            }
        }
    }

    private static func valid(_ value: String, maximum: Int) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        value.count <= maximum && value.utf8.count <= maximum * 4 &&
        !value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }
}
