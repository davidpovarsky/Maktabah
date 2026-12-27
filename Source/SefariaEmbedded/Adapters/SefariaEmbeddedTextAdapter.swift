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

final class SefariaEmbeddedTextAdapter: LibraryTextProviding, LibraryMetadataProviding, Sendable {
    static let shared = SefariaEmbeddedTextAdapter()

    private init() {}

    // MARK: - LibraryTextProviding

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        try await SefariaRuntimeManager.shared.ensureReady()

        let canonicalRef: String
        switch locator.position {
        case .canonicalRef(let ref):
            canonicalRef = ref
        default:
            canonicalRef = locator.workKey
        }

        let params: [String: Any] = [
            "ref": canonicalRef,
            "context": true,
            "fallbackOnDefaultVersions": true,
            // Sefaria's own alert would cover the reader's page and hold the request until a button is pressed.
            "failSilently": true,
        ]

        let paramsData = try JSONSerialization.data(withJSONObject: params)
        let paramsJson = String(data: paramsData, encoding: .utf8)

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

        let textContent = (json["textContent"] as? [String: Any]) ?? json
        let sectionRef = (textContent["sectionRef"] as? String) ?? canonicalRef
        let heSectionRef = textContent["heSectionRef"] as? String

        // Segments from textContent.content: [{ segmentNumber, he, text }]
        let rawContent = (textContent["content"] as? [[String: Any]]) ?? []
        var segments: [LibraryTextSegment] = []

        for (idx, segDict) in rawContent.enumerated() {
            let segNum = (segDict["segmentNumber"] as? String) ?? "\(idx + 1)"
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
            let heArray = (textContent["he"] as? [String]) ?? []
            let enArray = (textContent["text"] as? [String]) ?? []
            let count = max(heArray.count, enArray.count)

            for i in 0..<count {
                let he = i < heArray.count ? heArray[i] : ""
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
            versions: [],
            links: links,
            origin: origin
        )
    }

    // MARK: - LibraryMetadataProviding

    func versions(for workKey: String) async throws -> [TextVersionMetadata] {
        try await SefariaRuntimeManager.shared.ensureReady()
        let params = ["ref": workKey]
        let paramsData = try JSONSerialization.data(withJSONObject: params)
        let paramsJson = String(data: paramsData, encoding: .utf8)

        let response = try await SefariaJSRPCBridge.shared.call(
            method: "text.versions",
            paramsJson: paramsJson
        )

        guard response.isSuccess,
              let resultJson = response.resultJson,
              let data = resultJson.data(using: .utf8),
              let versionsArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        return versionsArray.compactMap { (dict: [String: Any]) -> TextVersionMetadata? in
            guard let title = dict["versionTitle"] as? String else { return nil }
            let lang = (dict["language"] as? String) ?? "he"
            return TextVersionMetadata(
                title: title,
                language: lang,
                actualLanguage: dict["actualLanguage"] as? String,
                sourceURL: (dict["versionSource"] as? String).flatMap { URL(string: $0) },
                license: dict["license"] as? String,
                notes: dict["versionNotes"] as? String,
                isPrimary: (dict["isPrimary"] as? Bool) ?? false
            )
        }
    }

    func related(to locator: TextLocator) async throws -> [TextLocator] {
        let links = try await SefariaEmbeddedRelationshipsAdapter.shared.links(for: locator)
        return links.map(\.locator)
    }
}
