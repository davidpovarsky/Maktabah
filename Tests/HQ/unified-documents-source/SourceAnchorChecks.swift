import Foundation
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

private func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    if try condition() == false { throw CheckFailure(description: message) }
}

private func requireIssue(_ expected: OtzariaSourceAnchorIssue, _ body: () throws -> Void) throws {
    do { try body() }
    catch let issue as OtzariaSourceAnchorIssue {
        try require(issue == expected, "Expected \(expected), got \(issue)")
        return
    }
    throw CheckFailure(description: "Expected issue \(expected)")
}

/// Fixtures use the existing ledger's storage-class format and the actual
/// production models/codecs. They do not simulate a database, grant or live host.
private enum Fixture {
    static let uuid = UUID(uuidString: "CB8D2B59-58E7-4865-B476-831D7419FC2C")!
    static let digest = String(repeating: "a", count: 64)
    static let text = "אָב 📖 דבר אמת / דבר אחר"
    static let quote = "דבר אמת"
    static let locator = TextLocator(backend: .otzaria, workKey: "book:17", position: .legacyLine(43))

    static func integer(_ value: Int64) -> ActionJSON {
        .object(["type": .string("integer"), "value": .string(String(value))])
    }
    static func textBytes(_ data: Data) -> ActionJSON {
        .object(["type": .string("textBytesBase64"), "value": .string(data.base64EncodedString())])
    }
    static func textValue(_ value: String) -> ActionJSON { textBytes(Data(value.utf8)) }

    static func metadata(locator: TextLocator = Fixture.locator, quote: String = Fixture.quote,
                         range: NSRange? = nil) throws -> ActionObject {
        let selected = range ?? (text as NSString).range(of: quote)
        let fields: ActionObject = [
            "id": integer(81), "bkId": integer(17), "contentId": integer(43),
            "startIndex": integer(Int64(selected.location)), "length": integer(Int64(selected.length)),
            "startIndexDiac": integer(Int64(selected.location)), "lengthDiac": integer(Int64(selected.length)),
            "context": textValue(quote), "page": integer(9), "part": integer(2),
            "backendLocator": textBytes(try JSONEncoder().encode(locator)),
            "createdAt": integer(1_796_089_600), "ckRecordId": textValue(uuid.uuidString),
            // Unknown source data must survive the new projection unmodified.
            "futureBinary": .object(["type": .string("blobBase64"), "value": .string("AP8A")]),
            "futureFloat": .object(["type": .string("float64bits"), "value": .string("8000000000000000")])
        ]
        return ["state": .string("present"), "snapshotSHA256": .string(digest), "fields": .object(fields),
                "tags": .array([.array([integer(81), integer(7), integer(7), textValue("מקורות"), textValue("מקורות")])]),
                "futureSource": .object(["chapter": .string("א"), "paragraph": .integer(3),
                    "semanticID": .string("provider:chapter:1:paragraph:3"), "contextBefore": .string("אָב 📖 ")])]
    }

    static func changed(_ metadata: ActionObject, key: String, value: ActionJSON?) -> ActionObject {
        var result = metadata
        var fields = result["fields"]!.object!
        fields[key] = value
        result["fields"] = .object(fields)
        return result
    }

    static func envelope(_ metadata: ActionObject, tombstone: Bool = false) throws -> Data {
        try TorahAnnotationEnvelopeCodec.encode(.init(namespace: "otzaria.annotations", annotationUUID: uuid,
            originatingApp: "otzaria", source: metadata, richBody: nil,
            textPreview: tombstone ? "" : "הערה", editorRevision: "fixture-1", title: "מקור",
            deletionState: tombstone ? .tombstone : .active))
    }

    static func source(_ locator: TextLocator = Fixture.locator, text: String = Fixture.text) throws -> ActionSourceTextSegment {
        let identity = try ActionAppIdentityBridge.actionRef(locator)
        return .init(locator: .init(backend: identity.backend, workKey: identity.workKey, position: identity.position,
            catalogRevision: "catalog-current", dataRevision: "segment-current"), sourceText: text)
    }

    static func registry() throws -> UIDestinationRegistry {
        // Static codec registration only; this is explicitly not host eligibility.
        try .init(descriptors: [.init(id: .init(rawValue: "native.reader")!, title: "Reader",
            implementation: .implemented, supportedBackends: ActionBackendID.allCases,
            presentations: [.currentTab, .newTab], requiredCoreActions: ["reader.open"], requiresContent: true,
            publicNavigationV2: .init(rules: [.init(presentation: .currentTab), .init(presentation: .newTab)]))])
    }
}

@main
private enum SourceAnchorChecks {
    static func main() throws {
        var passed = 0
        var failures: [String] = []
        var cases: [(name: String, run: () throws -> Void)] = []
        func check(_ name: String, _ body: @escaping () throws -> Void) throws {
            cases.append((name, body))
        }

        try check("original-witness-export-retains-all-metadata-and-no-new-schema") {
            let metadata = try Fixture.metadata()
            let witness = AnnotationExchangeSourceWitness(annotationUUID: Fixture.uuid, exists: true,
                canonicalBytes: Data("fixture-only-local-snapshot".utf8), digest: Fixture.digest, metadata: metadata)
            let result = try OtzariaSourceAnchorBridge.exportSource(from: witness)
            try require(result.annotationUUID == Fixture.uuid && result.originalMetadata == metadata, "Source changed")
            guard case .candidate(let selection) = result.location else { throw CheckFailure(description: "No candidate") }
            try require(selection.locator == Fixture.locator, "Lost native locator")
            try require(selection.page == 9 && selection.part == 2, "Lost original page/part")
            try require(selection.legacyBookID == 17 && selection.legacyContentID == 43, "Lost legacy provenance")
            try require(selection.quoteUTF8 == Data(Fixture.quote.utf8), "Lost exact quote")
            try require(result.originalMetadata["fields"]?.object?["note"] == nil, "Unexpected note material")
        }

        try check("inconsistent-local-witness-is-rejected") {
            let witness = AnnotationExchangeSourceWitness(annotationUUID: Fixture.uuid, exists: true,
                canonicalBytes: Data(), digest: String(repeating: "b", count: 64), metadata: try Fixture.metadata())
            do { _ = try OtzariaSourceAnchorBridge.exportSource(from: witness) }
            catch AnnotationExchangeError.corruptRecord { return }
            throw CheckFailure(description: "Inconsistent witness accepted")
        }

        try check("import-retains-exact-envelope-bytes-and-unknown-provenance") {
            let metadata = try Fixture.metadata()
            var object = try AnnotationEnvelopeJSONCodec.decodeObject(Fixture.envelope(metadata))
            object["futureEnvelope"] = .object(["revision": .unsigned(UInt64.max), "opaque": .string("unchanged")])
            let bytes = Data([0x20]) + (try AnnotationExchangeValidation.canonical(.object(object))) + Data([0x0A])
            let imported = try OtzariaSourceAnchorBridge.importEnvelope(bytes)
            try require(imported.originalBytes == bytes, "Envelope bytes changed")
            try require(imported.anchor?.originalMetadata == metadata, "Source extensions changed")
        }

        try check("future-envelope-version-is-retained-without-projection") {
            var object = try AnnotationEnvelopeJSONCodec.decodeObject(Fixture.envelope(Fixture.metadata()))
            object["schemaVersion"] = .integer(2)
            let bytes = try AnnotationExchangeValidation.canonical(.object(object))
            let imported = try OtzariaSourceAnchorBridge.importEnvelope(bytes)
            try require(imported.anchor == nil && imported.originalBytes == bytes, "Future version lost or interpreted")
        }

        try check("legacy-missing-locator-remains-unresolved-and-lossless") {
            let metadata = Fixture.changed(try Fixture.metadata(), key: "backendLocator", value: .object(["type": .string("null")]))
            let imported = try OtzariaSourceAnchorBridge.importEnvelope(Fixture.envelope(metadata))
            try require(imported.anchor?.originalMetadata == metadata, "Legacy metadata lost")
            try require(imported.anchor?.location == .unavailable(.legacyLocatorMissing), "Guessed legacy identity")
        }

        try check("future-locator-and-invalid-utf8-remain-lossless-unavailable") {
            for data in [Data("{\"backend\":\"futureLibrary\",\"workKey\":\"stable:1\",\"position\":{\"kind\":\"verse\",\"integer\":8}}".utf8), Data([0xFF, 0x00])] {
                let metadata = Fixture.changed(try Fixture.metadata(), key: "backendLocator", value: Fixture.textBytes(data))
                let imported = try OtzariaSourceAnchorBridge.importEnvelope(Fixture.envelope(metadata))
                try require(imported.anchor?.originalMetadata == metadata, "Unknown locator bytes lost")
                guard let anchor = imported.anchor, case .unavailable = anchor.location else {
                    throw CheckFailure(description: "Unknown locator interpreted")
                }
            }
            let metadata = Fixture.changed(try Fixture.metadata(), key: "context", value: Fixture.textBytes(Data([0xFF])))
            let projected = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: metadata)
            try require(projected.originalMetadata == metadata, "Invalid original TEXT lost")
            try require(projected.location == .unavailable(.invalidOriginalField("context")), "Replacement quote invented")
        }

        try check("locator-parser-rejects-duplicates-and-fractional-line-tokens") {
            for (name, json) in [
                ("duplicate backend", #"{"backend":"otzaria","backend":"sefaria","workKey":"book:17","position":{"kind":"legacyLine","integer":43}}"#),
                ("decimal integer token", #"{"backend":"otzaria","workKey":"book:17","position":{"kind":"legacyLine","integer":43.0}}"#),
                ("exponent integer token", #"{"backend":"otzaria","workKey":"book:17","position":{"kind":"legacyLine","integer":4.3e1}}"#),
                ("inexact fractional token", #"{"backend":"otzaria","workKey":"book:17","position":{"kind":"legacyLine","integer":43.00000000000000001}}"#),
                ("escaped duplicate field", #"{"backend":"otzaria","workKey":"book:17","position":{"kind":"legacyLine","integer":43,"\u0069nteger":44}}"#)
            ] {
                let metadata = Fixture.changed(try Fixture.metadata(), key: "backendLocator", value: Fixture.textValue(json))
                let projected = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: metadata)
                guard case .unavailable = projected.location else { throw CheckFailure(description: "Lossy JSON normalization accepted: \(name)") }
                try require(projected.originalMetadata == metadata, "Rejected locator was discarded")
            }
            // Inspect only the typed native field, including escaped JSON keys;
            // arbitrary unknown numeric spellings and nested values stay opaque.
            let json = #"{"future":{"integer":43.0,"position":{"integer":1e-2},"values":[true,null,{"quoted":"\"}"}]},"backend":"otzaria","workKey":"book:17","position":{"kind":"legacyLine","\u0069nteger":43}}"#
            let metadata = Fixture.changed(try Fixture.metadata(), key: "backendLocator", value: Fixture.textValue(json))
            let projected = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: metadata)
            guard case .candidate(let selection) = projected.location else { throw CheckFailure(description: "Opaque future fields changed native locator admission") }
            try require(selection.locator == Fixture.locator && projected.originalMetadata == metadata, "Unknown locator bytes changed")
        }

        try check("overflow-and-zero-ranges-never-become-navigation-candidates") {
            let base = try Fixture.metadata()
            for metadata in [
                Fixture.changed(base, key: "startIndex", value: Fixture.integer(Int64.max)),
                Fixture.changed(Fixture.changed(base, key: "startIndex", value: Fixture.integer(Int64.max - 1)), key: "length", value: Fixture.integer(3)),
                Fixture.changed(base, key: "length", value: Fixture.integer(0)),
                Fixture.changed(base, key: "startIndex", value: Fixture.integer(-1))
            ] {
                let projected = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: metadata)
                guard case .unavailable = projected.location else { throw CheckFailure(description: "Unsafe range accepted") }
                try require(projected.originalMetadata == metadata, "Unsafe original range discarded")
            }
        }

        try check("hebrew-emoji-selection-uses-native-utf16-and-provider-revisions") {
            let anchor = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: try Fixture.metadata())
            let source = try Fixture.source()
            let matched = try OtzariaSourceAnchorBridge.match(anchor, against: source, variant: .withoutDiacritics)
            try require(matched.reference == source.locator, "Provider revisions lost")
            try require(matched.range == (Fixture.text as NSString).range(of: Fixture.quote), "UTF-16 offset changed")
            try require(matched.annotationUUID == Fixture.uuid && matched.quote == Fixture.quote, "Selection identity changed")
        }

        try check("diacritized-and-plain-ranges-remain-distinct") {
            let plain = "אב 📖 דבר אמת"
            var metadata = try Fixture.metadata()
            metadata = Fixture.changed(metadata, key: "startIndex", value: Fixture.integer(Int64((plain as NSString).range(of: Fixture.quote).location)))
            let anchor = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: metadata)
            let plainMatch = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(text: plain), variant: .withoutDiacritics)
            let diacMatch = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(), variant: .withDiacritics)
            try require(plainMatch.range.location != diacMatch.range.location, "Text variants collapsed")
            try requireIssue(.quoteMismatch) {
                _ = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(), variant: .withoutDiacritics)
            }
        }

        try check("no-quote-search-rebinding-and-no-cross-work-or-backend-match") {
            let anchor = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: try Fixture.metadata())
            // A two-unit insertion places the old start inside the emoji. The
            // boundary guard must reject it before quotation comparison.
            try requireIssue(.invalidUTF16Boundary) {
                _ = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(text: "xx" + Fixture.text), variant: .withoutDiacritics)
            }
            // This insertion leaves both old boundaries valid, so the distinct
            // byte-exact quotation check must reject it without searching.
            try requireIssue(.quoteMismatch) {
                _ = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(text: "prefix " + Fixture.text), variant: .withoutDiacritics)
            }
            for locator in [TextLocator(backend: .otzaria, workKey: "book:18", position: .legacyLine(43)),
                            TextLocator(backend: .sefaria, workKey: "book:17", position: .legacyLine(43)),
                            TextLocator(backend: .otzaria, workKey: "book:17", position: .legacyLine(44))] {
                try requireIssue(.sourceIdentityMismatch) {
                    _ = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(locator), variant: .withoutDiacritics)
                }
            }
        }

        try check("surrogate-splits-and-canonical-equivalence-are-not-exact-quotations") {
            let split = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid,
                metadata: try Fixture.metadata(quote: "\u{FFFD}", range: NSRange(location: 1, length: 1)))
            try requireIssue(.invalidUTF16Boundary) {
                _ = try OtzariaSourceAnchorBridge.match(split, against: Fixture.source(text: "📖"), variant: .withoutDiacritics)
            }
            let canonical = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid,
                metadata: try Fixture.metadata(quote: "\u{212B}", range: NSRange(location: 0, length: 1)))
            try require("\u{212B}" == "\u{00C5}", "Fixture must be canonically equivalent")
            try requireIssue(.quoteMismatch) {
                _ = try OtzariaSourceAnchorBridge.match(canonical, against: Fixture.source(text: "\u{00C5}"), variant: .withoutDiacritics)
            }
        }

        try check("semantic-canonical-reference-and-source-extensions-survive") {
            let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Genesis", position: .canonicalRef("Genesis 1:3"))
            let metadata = try Fixture.metadata(locator: locator)
            let imported = try OtzariaSourceAnchorBridge.importEnvelope(Fixture.envelope(metadata))
            let match = try OtzariaSourceAnchorBridge.match(imported.anchor!, against: Fixture.source(locator), variant: .withoutDiacritics)
            try require(match.reference.position == .canonicalRef("Genesis 1:3"), "Semantic identity changed")
            try require(imported.anchor?.originalMetadata["futureSource"] == metadata["futureSource"], "Chapter/paragraph/context extension lost")
        }

        try check("tombstone-is-preserved-without-source-navigation") {
            let metadata: ActionObject = ["state": .string("absent"), "snapshotSHA256": .string(Fixture.digest)]
            let bytes = try Fixture.envelope(metadata, tombstone: true)
            let imported = try OtzariaSourceAnchorBridge.importEnvelope(bytes)
            try require(imported.originalBytes == bytes && imported.anchor?.location == .unavailable(.sourceAbsent), "Tombstone changed")
        }

        try check("public-v2-navigation-retains-provider-section-and-native-selection") {
            let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Genesis", position: .canonicalRef("Genesis 1:3"))
            let anchor = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: try Fixture.metadata(locator: locator))
            let match = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(locator), variant: .withoutDiacritics)
            // Section and segment revisions are independently owned by providers.
            let section = ActionTextRef(backend: .sefariaEmbedded, workKey: "Genesis", position: .canonicalRef("Genesis 1"),
                catalogRevision: "catalog-current", dataRevision: "section-current")
            let destination = ActionReaderDestination(sectionLocator: section, focusLocator: match.reference, presentationMode: .newTab)
            let navigation = try OtzariaSourceAnchorNavigation(selection: match, destination: destination)
            let registry = try Fixture.registry()
            let url = try navigation.publicURL(registry: registry)
            let decoded = try NativePublicNavigationURLV2.decode(url, registry: registry)
            try require(decoded.content == navigation.intent.content, "Public identity destination changed")
            try require(decoded.content?.sectionLocator.catalogRevision == nil && decoded.content?.sectionLocator.dataRevision == nil &&
                decoded.content?.focusLocator?.catalogRevision == nil && decoded.content?.focusLocator?.dataRevision == nil,
                "Provider revisions entered the public route")
            try require(navigation.nativeDestination == destination && navigation.selection.reference == match.reference,
                "Native provider destination/revisions lost")
            try require(OtzariaSourceAnchorBridge.sameSourceIdentity(decoded.content!.sectionLocator, destination.sectionLocator) &&
                OtzariaSourceAnchorBridge.sameSourceIdentity(decoded.content!.focusLocator!, match.reference),
                "Public route changed stable source identity")
            try require(navigation.selection.range == match.range && navigation.intent.presentation == .newTab, "Native selection or presentation lost")
            try require(url.scheme == "maktabah" && url.path == "/v2/native.reader", "Invented route namespace")
        }

        try check("navigation-rejects-unmatched-focus-and-changed-provider-revision") {
            let anchor = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: try Fixture.metadata())
            let match = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(), variant: .withoutDiacritics)
            for reference in [ActionTextRef(backend: .otzaria, workKey: "book:18", position: .legacyLine(43)),
                ActionTextRef(backend: match.reference.backend, workKey: match.reference.workKey, position: match.reference.position,
                    catalogRevision: match.reference.catalogRevision, dataRevision: "changed-after-match")] {
                try requireIssue(.destinationMismatch) {
                    _ = try OtzariaSourceAnchorNavigation(selection: match, destination: .init(sectionLocator: reference))
                }
            }
        }

        try check("source-identifiers-use-exact-utf8-without-alias-folding") {
            let original = "\u{212B}", alternate = "\u{00C5}"
            try require(original == alternate && !original.utf8.elementsEqual(alternate.utf8), "Fixture must be canonically equivalent but byte-distinct")
            let work = TextLocator(backend: .sefariaEmbedded, workKey: "work:" + original, position: .canonicalRef("Chapter 1:1"))
            let ref = TextLocator(backend: .sefariaEmbedded, workKey: "work:stable", position: .canonicalRef("Chapter " + original))
            for (stored, changed) in [
                (work, TextLocator(backend: .sefariaEmbedded, workKey: "work:" + alternate, position: work.position)),
                (ref, TextLocator(backend: .sefariaEmbedded, workKey: ref.workKey, position: .canonicalRef("Chapter " + alternate)))
            ] {
                let anchor = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: try Fixture.metadata(locator: stored))
                _ = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(stored), variant: .withoutDiacritics)
                try requireIssue(.sourceIdentityMismatch) {
                    _ = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(changed), variant: .withoutDiacritics)
                }
            }
            let anchor = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: try Fixture.metadata(locator: work))
            let match = try OtzariaSourceAnchorBridge.match(anchor, against: Fixture.source(work), variant: .withoutDiacritics)
            let wrongSection = ActionTextRef(backend: .sefariaEmbedded, workKey: "work:" + alternate, position: .canonicalRef("Chapter 1"))
            try requireIssue(.destinationMismatch) {
                _ = try OtzariaSourceAnchorNavigation(selection: match,
                    destination: .init(sectionLocator: wrongSection, focusLocator: match.reference))
            }
        }

        try check("navigation-rejects-canonical-equivalent-provider-revisions") {
            let original = "revision:\u{212B}", alternate = "revision:\u{00C5}"
            try require(original == alternate && !original.utf8.elementsEqual(alternate.utf8), "Fixture must be canonically equivalent but byte-distinct")
            let anchor = OtzariaSourceAnchorBridge.project(annotationUUID: Fixture.uuid, metadata: try Fixture.metadata())
            let base = try Fixture.source().locator
            let exact = ActionTextRef(backend: base.backend, workKey: base.workKey, position: base.position,
                                      catalogRevision: original, dataRevision: original)
            let match = try OtzariaSourceAnchorBridge.match(anchor,
                against: .init(locator: exact, sourceText: Fixture.text), variant: .withoutDiacritics)
            let admitted = try OtzariaSourceAnchorNavigation(selection: match, destination: .init(sectionLocator: exact))
            try require(admitted.nativeDestination.sectionLocator.catalogRevision!.utf8.elementsEqual(original.utf8),
                        "Exact provider token was not retained")
            for changed in [
                ActionTextRef(backend: exact.backend, workKey: exact.workKey, position: exact.position,
                              catalogRevision: alternate, dataRevision: original),
                ActionTextRef(backend: exact.backend, workKey: exact.workKey, position: exact.position,
                              catalogRevision: original, dataRevision: alternate)
            ] {
                try requireIssue(.destinationMismatch) {
                    _ = try OtzariaSourceAnchorNavigation(selection: match, destination: .init(sectionLocator: changed))
                }
            }
            let absent = ActionTextRef(backend: exact.backend, workKey: exact.workKey, position: exact.position)
            let empty = ActionTextRef(backend: exact.backend, workKey: exact.workKey, position: exact.position, catalogRevision: "")
            try require(!OtzariaSourceAnchorBridge.sameNativeReference(absent, empty), "Absent and empty revisions collapsed")
        }

        // Register all cases before executing any. A typo or explicitly empty
        // selection must fail, never produce a zero-case or partial false pass.
        let arguments = Array(CommandLine.arguments.dropFirst())
        let names = Set(cases.map(\.name))
        guard names.count == cases.count else { throw CheckFailure(description: "Duplicate case declarations") }
        var requested: [String] = [], index = 0
        while index < arguments.count {
            guard arguments[index] == "--case", index + 1 < arguments.count,
                  !arguments[index + 1].isEmpty else { throw CheckFailure(description: "Invalid or empty case selection") }
            requested.append(arguments[index + 1])
            index += 2
        }
        guard Set(requested).count == requested.count, requested.allSatisfy(names.contains) else {
            throw CheckFailure(description: "Unknown or duplicate case selection")
        }
        let selected = requested.isEmpty ? cases : cases.filter { requested.contains($0.name) }
        guard !selected.isEmpty else { throw CheckFailure(description: "Empty case selection") }
        for item in selected {
            FileHandle.standardError.write(Data("START \(item.name)\n".utf8))
            do {
                try item.run()
                passed += 1
                FileHandle.standardError.write(Data("PASS \(item.name)\n".utf8))
            } catch {
                let failure = "\(item.name): \(error)"
                failures.append(failure)
                FileHandle.standardError.write(Data("FAIL \(failure)\n".utf8))
            }
        }

        let receipt: [String: Any] = ["suite": "PRO-03 Otzaria source-anchor focused checks", "passed": passed,
            "failed": failures.count, "failures": failures,
            "selectedCases": selected.map(\.name), "availableCaseCount": cases.count,
            "scope": "native source projection and codec composition; no live UI, database migration or SDK acceptance"]
        let receiptBytes = try JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys])
        FileHandle.standardOutput.write(receiptBytes + Data([0x0A]))
        guard failures.isEmpty else { throw CheckFailure(description: "\(failures.count) focused case(s) failed") }
    }
}
