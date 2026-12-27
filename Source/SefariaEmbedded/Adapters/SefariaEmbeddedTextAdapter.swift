//
//  SefariaEmbeddedTextAdapter.swift
//  Maktabah
//
//  Downstream-owned adapter providing full reading units, structured segments,
//  and version metadata directly from Sefaria-Mobile's offlineOnline.loadText().
//

import Foundation

/// The embedded reader refuses more than 16 reads at once, and restoring many
/// open tabs asks for more. The rest wait here for their turn.
private actor SefariaEmbeddedReadQueue {
    static let shared = SefariaEmbeddedReadQueue()
    private var free = 8
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func enter() async {
        if free > 0 { free -= 1; return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func leave() {
        if waiting.isEmpty { free += 1 } else { waiting.removeFirst().resume() }
    }
}

final class SefariaEmbeddedTextAdapter: LibraryVersionedTextProviding, LibraryMetadataProviding, Sendable {
    static let shared = SefariaEmbeddedTextAdapter()

    private init() {}

    // MARK: - LibraryTextProviding

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        try await load(at: locator, version: nil)
    }

    func section(at locator: TextLocator, version: LibraryTextVersionSelection) async throws -> LibraryTextSection {
        try await load(at: locator, version: version)
    }

    private func load(at locator: TextLocator, version: LibraryTextVersionSelection?) async throws -> LibraryTextSection {
        let preferred = MishnahEditionPolicy.preferred(for: locator.workKey)
        // Keep the engine's downloaded translation even when its package lacks the bundled source.
        let requested = version == preferred ? nil : version
        do {
            let section = try await engineSection(at: locator, version: requested)
            return try Self.displayedSection(section, version: version)
        } catch let error as SefariaRPCError where requested == nil && ["EXECUTION_ERROR", "TIMEOUT"].contains(error.code) {
            try Task.checkCancellation()
            guard let bundled = MishnahEditionPolicy.bundledSection(at: locator) else { throw error }
            return bundled
        }
    }

    static func displayedSection(_ section: LibraryTextSection, version: LibraryTextVersionSelection?) throws -> LibraryTextSection {
        let keepSource = version?.language == "he" && version != MishnahEditionPolicy.preferred(for: section.locator.workKey)
        let result = keepSource ? section : MishnahEditionPolicy.applyingDefault(to: section)
        if let version, !result.versions.contains(where: { $0.title == version.title && $0.language == version.language }) {
            throw LibraryBackendError.invalidResponse("The selected edition was not returned")
        }
        return result
    }

    static func textParameters(ref: String, version: LibraryTextVersionSelection?) throws -> String {
        var params: [String: Any] = [
            "ref": ref,
            "context": true,
            "fallbackOnDefaultVersions": true,
            // Sefaria's own alert would cover the reader's page and hold the request until a button is pressed.
            "failSilently": true,
        ]
        if let version {
            guard ["he", "en"].contains(version.language), !version.title.isEmpty else {
                throw LibraryBackendError.invalidLocator
            }
            params["versions"] = [version.language: version.title]
            params["fallbackOnDefaultVersions"] = false
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: params), as: UTF8.self)
    }

    private func engineSection(at locator: TextLocator, version: LibraryTextVersionSelection?) async throws -> LibraryTextSection {
        try await SefariaRuntimeManager.shared.ensureReady()
        let canonicalRef: String
        if case .canonicalRef(let ref) = locator.position { canonicalRef = ref } else { canonicalRef = locator.workKey }
        let paramsJson = try Self.textParameters(ref: canonicalRef, version: version)
        await SefariaEmbeddedReadQueue.shared.enter()
        let response: SefariaRPCResponse
        do {
            try Task.checkCancellation()
            response = try await SefariaJSRPCBridge.shared.call(
                method: "text.load",
                paramsJson: paramsJson,
                timeoutMs: 15000
            )
        } catch {
            await SefariaEmbeddedReadQueue.shared.leave()
            throw error
        }
        await SefariaEmbeddedReadQueue.shared.leave()

        guard response.isSuccess,
              let resultJson = response.resultJson,
              let data = resultJson.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw response.error ?? LibraryBackendError.invalidResponse("Sefaria loadText returned invalid payload")
        }

        let offline = json["origin"] as? String == "offline" || json["isOffline"] as? Bool == true
        let index = offline ? try await indexVersions(for: locator.workKey, generation: response.sessionGeneration) : []
        try Task.checkCancellation()
        return try Self.decodeSection(json, at: locator, version: version, index: index)
    }

    static func decodeSection(
        _ json: [String: Any], at locator: TextLocator, version: LibraryTextVersionSelection?,
        index: [TextVersionMetadata] = []
    ) throws -> LibraryTextSection {
        let textContent = (json["textContent"] as? [String: Any]) ?? json
        let canonicalRef = locator.position.description
        let sectionRef = (textContent["sectionRef"] as? String) ?? canonicalRef
        let heSectionRef = textContent["heSectionRef"] as? String

        // Segments from textContent.content: [{ segmentNumber, he, text }]
        let rawContent = (textContent["content"] as? [[String: Any]]) ?? []
        var segments: [LibraryTextSegment] = []

        for (idx, segDict) in rawContent.enumerated() {
            let segNum = (segDict["segmentNumber"] as? String)
                ?? (segDict["segmentNumber"] as? Int).map(String.init) ?? "\(idx + 1)"
            let heText = (segDict["he"] as? String) ?? ""
            let enText = (segDict["text"] as? String)
            let segRef = (segDict["ref"] as? String) ?? SefariaRef.childRef(of: sectionRef, address: segNum)
            let heRef = (segDict["heRef"] as? String) ?? heSectionRef.map { section in Int(segNum).map { SefariaRef.hebrewSegmentRef(section: section, number: $0) } ?? "\(section):\(segNum)" }

            let segLocator = TextLocator(
                backend: .sefariaEmbedded,
                workKey: locator.workKey,
                position: .canonicalRef(segRef)
            )

            segments.append(LibraryTextSegment(
                locator: segLocator,
                heRef: heRef,
                primaryText: heText,
                translation: enText
            ))
        }

        // If content array was missing, check legacy he/text string arrays
        if segments.isEmpty {
            let heArray = (textContent["he"] as? [Any])?.map { $0 as? String } ?? []
            let enArray = (textContent["text"] as? [Any])?.map { $0 as? String } ?? []
            let count = max(heArray.count, enArray.count)

            for i in 0..<count {
                let he = i < heArray.count ? (heArray[i] ?? "") : ""
                let en = i < enArray.count ? enArray[i] : nil
                let segLocator = TextLocator(
                    backend: .sefariaEmbedded,
                    workKey: locator.workKey,
                    position: .canonicalRef(SefariaRef.segmentRef(sectionRef: sectionRef, offset: i + 1))
                )
                segments.append(LibraryTextSegment(
                    locator: segLocator,
                    heRef: nil,
                    primaryText: he,
                    translation: en
                ))
            }
        }

        let prevRef = textContent["prev"] as? String
        let nextRef = textContent["next"] as? String

        let previousLocator = prevRef.map {
            TextLocator(backend: .sefariaEmbedded, workKey: locator.workKey, position: .canonicalRef($0))
        }
        let nextLocator = nextRef.map {
            TextLocator(backend: .sefariaEmbedded, workKey: locator.workKey, position: .canonicalRef($0))
        }

        let rawLinks = (json["links"] as? [[String: Any]]) ?? []
        let links: [LibraryTextLink] = rawLinks.compactMap { (linkDict: [String: Any]) -> LibraryTextLink? in
            guard let sourceRef = (linkDict["sourceRef"] as? String) ?? (linkDict["ref"] as? String) else { return nil }
            return LibraryTextLink(
                ref: sourceRef,
                heRef: linkDict["heRef"] as? String,
                category: linkDict["category"] as? String,
                type: linkDict["type"] as? String,
                anchorRef: linkDict["anchorRef"] as? String,
                sourceRef: sourceRef
            )
        }

        let rawOrigin = (json["origin"] as? String) ?? (textContent["origin"] as? String)
        let isOffline = (json["isOffline"] as? Bool) ?? (textContent["isOffline"] as? Bool) ?? false
        let origin: LibraryTextSection.Origin
        if let rawOrigin = rawOrigin, let parsed = LibraryTextSection.Origin(rawValue: rawOrigin) {
            origin = parsed
        } else {
            origin = isOffline ? .offline : .remote
        }

        if segments.isEmpty, version == nil, let local = MishnahEditionPolicy.bundledSection(at: locator) {
            return local
        }
        guard !segments.isEmpty else {
            throw LibraryBackendError.invalidResponse("No readable text segments found for ref '\(canonicalRef)'")
        }

        let sectionLocator = TextLocator(
            backend: .sefariaEmbedded,
            workKey: locator.workKey,
            position: .canonicalRef(sectionRef)
        )

        return LibraryTextSection(
            locator: sectionLocator,
            displayRef: sectionRef,
            heRef: heSectionRef,
            segments: segments,
            previous: previousLocator,
            next: nextLocator,
            versions: displayedVersions(textContent, segments: segments, offline: origin == .offline,
                                        version: version, index: index),
            links: links,
            origin: origin
        )
    }

    // text.load returns legacy fields online and a priority-ordered list of pointers offline.
    // In the latter case loadTextOffline picks the first per language unless a strict title was sent.
    private static func displayedVersions(
        _ content: [String: Any], segments: [LibraryTextSegment], offline: Bool,
        version: LibraryTextVersionSelection?, index: [TextVersionMetadata]
    ) -> [TextVersionMetadata] {
        let pointers = offline ? content["versions"] as? [[String: Any]] : nil
        return ["he", "en"].compactMap { language -> TextVersionMetadata? in
            let source = language == "he"
            guard segments.contains(where: { source ? !$0.primaryText.isEmpty : $0.translation?.isEmpty == false }) else {
                return nil
            }
            if let pointers, !pointers.isEmpty {
                let selected = version?.language == language ? version?.title : nil
                guard let pointer = pointers.first(where: {
                    ($0["language"] as? String) == language && (selected == nil || ($0["versionTitle"] as? String) == selected)
                }), let title = pointer["versionTitle"] as? String, !title.isEmpty else { return nil }
                let matches = index.filter { $0.title == title && $0.language == language }
                if matches.count == 1, var exact = matches.first {
                    exact.isSource = source
                    return exact
                }
                return TextVersionMetadata(title: title, language: language, actualLanguage: nil,
                    sourceURL: nil, license: nil, notes: nil, isPrimary: source, isSource: source)
            }
            // api._toMobileFormat represents a mixture as "Merged from …". It cannot identify a line.
            guard let title = content[source ? "heVersionTitle" : "versionTitle"] as? String,
                  !title.isEmpty, !title.hasPrefix("Merged from ") else { return nil }
            let url = content[source ? "heVersionSource" : "versionSource"] as? String
            return TextVersionMetadata(title: title, language: language, actualLanguage: nil,
                sourceURL: url.flatMap(URL.init(string:)), license: content[source ? "heLicense" : "license"] as? String,
                notes: content[source ? "heVersionNotes" : "versionNotes"] as? String, isPrimary: source,
                heTitle: content[source ? "heVersionTitleInHebrew" : "versionTitleInHebrew"] as? String,
                isSource: source)
        }
    }

    // MARK: - LibraryMetadataProviding

    private func indexVersions(for workKey: String, generation: UInt64) async throws -> [TextVersionMetadata] {
        let params = String(decoding: try JSONEncoder().encode(["title": workKey]), as: UTF8.self)
        let response: SefariaRPCResponse
        do {
            response = try await SefariaJSRPCBridge.shared.call(
                method: "navigation.textToc", paramsJson: params, generation: generation, timeoutMs: 2_000)
        } catch let error as SefariaRPCError where error.code == "TIMEOUT" {
            // An unavailable index leaves the licence unknown. Keep the section and its own title.
            return []
        }
        guard response.isSuccess, let index = try? response.decodeResult(SefariaOfflineIndexDTO.self),
              index.title == workKey else { return [] }
        return index.versions.map(\.metadata)
    }

    func versions(for workKey: String) async throws -> [TextVersionMetadata] {
        try await SefariaRuntimeManager.shared.ensureReady()
        let bridge = SefariaJSRPCBridge.shared
        let generation = await bridge.sessionEpoch
        if await SefariaEmbeddedDownloadAdapter.shared.installedWorkKeys().contains(workKey) {
            let index = try await indexVersions(for: workKey, generation: generation)
            if !index.isEmpty { return index }
        }
        let params = String(decoding: try JSONEncoder().encode(["ref": workKey]), as: UTF8.self)
        let response = try await bridge.call(method: "text.versions", paramsJson: params, generation: generation)
        guard response.isSuccess else { return [] }
        return try response.decodeResult([SefariaVersion].self).map(\.metadata)
    }

    func related(to locator: TextLocator) async throws -> [TextLocator] {
        let links = try await SefariaEmbeddedRelationshipsAdapter.shared.links(for: locator)
        return links.map(\.locator)
    }
}
