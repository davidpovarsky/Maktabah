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
        let bundled = version == MishnahEditionPolicy.edition && MishnahEditionPolicy.bundledSection(at: locator) != nil
        do {
            try await SefariaRuntimeManager.shared.ensureReady()
            let generation = await SefariaJSRPCBridge.shared.sessionEpoch
            let section: LibraryTextSection
            if let version, !bundled {
                section = try await engineSection(at: locator, versions: [version], generation: generation)
            } else {
                section = try await Self.defaultSection(at: locator, online: { target in
                    try await Self.onlineSection(at: target, generation: generation)
                }) { versions in
                    try await self.engineSection(at: locator, versions: versions, generation: generation)
                }
            }
            try Task.checkCancellation()
            return try Self.displayedSection(section, version: version)
        } catch let error as SefariaRPCError where (version == nil || bundled) && Self.canRetry(error) {
            try Task.checkCancellation()
            guard let local = MishnahEditionPolicy.bundledSection(at: locator) else { throw error }
            return local
        }
    }

    private static func canRetry(_ error: SefariaRPCError) -> Bool {
        // Pinned api._request rejects silent network/text failures with "Return to Nav"
        // or the HTTP status text. Other EXECUTION_ERRORs can be corrupt package data.
        if error.code == "TIMEOUT" { return true }
        guard error.code == "EXECUTION_ERROR" else { return false }
        return ["Return to Nav", "", "Bad Request", "Not Found", "Request Timeout", "Internal Server Error",
                "Bad Gateway", "Service Unavailable", "Gateway Timeout"].contains(error.message)
    }

    static func defaults(at locator: TextLocator) -> [DefaultEditionPolicy.Entry] {
        DefaultEditionPolicy.choices(for: locator).filter {
            // Preserve the downloaded translation even if the engine lacks the bundled Hebrew.
            $0.selection != MishnahEditionPolicy.edition || MishnahEditionPolicy.bundledSection(at: locator) == nil
        }
    }

    static func defaultSection(
        at locator: TextLocator, online: ((TextLocator) async throws -> LibraryTextSection?)? = nil,
        read: ([LibraryTextVersionSelection]) async throws -> LibraryTextSection
    ) async throws -> LibraryTextSection {
        let choices = defaults(at: locator).map(\.selection)
        var requests = choices.isEmpty ? [] : [choices]
        var triedOnline = false
        while !requests.isEmpty {
            try Task.checkCancellation()
            let requested = requests.removeFirst()
            do {
                let page = try await read(requested)
                // A segment request can resolve to an excluded section. Retry whole roles only.
                let allowed = defaults(at: page.locator).filter { requested.contains($0.selection) }
                let matched = allowed.filter { $0.matches(page) }.map(\.selection)
                if matched == requested { return page }
                if page.origin == .offline, !triedOnline, matched.count < allowed.count, let online {
                    triedOnline = true
                    if let replacement = try await online(page.locator) { return replacement }
                }
                if !matched.isEmpty { requests = [matched] }
            } catch let error as SefariaRPCError where canRetry(error) {
                // Both titles were requested strictly. With no network, the package may still have one.
                if requested.count > 1 { requests = requested.map { [$0] } }
            }
        }
        try Task.checkCancellation()
        return try await read([])
    }

    // text.load goes online itself for an absent title, but accepts partial package files.
    private static func onlineSection(at locator: TextLocator, generation: UInt64) async throws -> LibraryTextSection? {
        let bridge = SefariaJSRPCBridge.shared
        try Task.checkCancellation()
        guard await bridge.sessionEpoch == generation else { throw LibraryBackendError.staleRequest }
        let target = TextLocator(backend: .sefaria, workKey: locator.workKey, position: locator.position)
        let page: LibraryTextSection
        do {
            page = try await SefariaBackend.shared.remote.section(at: target)
        } catch LibraryBackendError.unavailableOffline { return nil }
        catch LibraryBackendError.httpStatus { return nil }
        try Task.checkCancellation()
        guard await bridge.sessionEpoch == generation else { throw LibraryBackendError.staleRequest }
        guard page.origin != .offline else { return nil }
        guard page.locator == target else { throw LibraryBackendError.invalidLocator }
        return embeddedSection(page)
    }

    static func embeddedSection(_ page: LibraryTextSection) -> LibraryTextSection {
        func embedded(_ ref: TextLocator) -> TextLocator {
            .init(backend: .sefariaEmbedded, workKey: ref.workKey, position: ref.position)
        }
        return .init(locator: embedded(page.locator), displayRef: page.displayRef, heRef: page.heRef,
                     segments: page.segments.map {
                         .init(locator: embedded($0.locator), heRef: $0.heRef,
                               primaryText: $0.primaryText, translation: $0.translation)
                     }, previous: page.previous.map(embedded), next: page.next.map(embedded),
                     versions: page.versions, links: page.links, origin: page.origin)
    }

    static func displayedSection(_ section: LibraryTextSection, version: LibraryTextVersionSelection?) throws -> LibraryTextSection {
        let keepSource = version?.language == "he" && version != MishnahEditionPolicy.preferred(for: section.locator.workKey)
        let result = keepSource ? section : MishnahEditionPolicy.applyingDefault(to: section)
        if DefaultEditionPolicy.contains(result.locator.workKey), !result.segments.contains(where: {
            !$0.primaryText.readerPlainText.isEmpty || $0.translation?.readerPlainText.isEmpty == false
        }) { throw LibraryBackendError.invalidResponse("No readable edition for this section") }
        if let version, !result.versions.contains(where: { $0.title == version.title && $0.language == version.language }) {
            throw LibraryBackendError.invalidResponse("The selected edition was not returned")
        }
        return result
    }

    static func textParameters(ref: String, versions: [LibraryTextVersionSelection]) throws -> String {
        var params: [String: Any] = [
            "ref": ref,
            "context": true,
            "fallbackOnDefaultVersions": true,
            // Sefaria's own alert would cover the reader's page and hold the request until a button is pressed.
            "failSilently": true,
        ]
        if !versions.isEmpty {
            var titles: [String: String] = [:]
            for version in versions {
                guard ["he", "en"].contains(version.language), !version.title.isEmpty, titles[version.language] == nil else {
                    throw LibraryBackendError.invalidLocator
                }
                titles[version.language] = version.title
            }
            params["versions"] = titles
            params["fallbackOnDefaultVersions"] = false
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: params), as: UTF8.self)
    }

    private func engineSection(
        at locator: TextLocator, versions: [LibraryTextVersionSelection], generation: UInt64
    ) async throws -> LibraryTextSection {
        let canonicalRef: String
        if case .canonicalRef(let ref) = locator.position { canonicalRef = ref } else { canonicalRef = locator.workKey }
        let paramsJson = try Self.textParameters(ref: canonicalRef, versions: versions)
        await SefariaEmbeddedReadQueue.shared.enter()
        let response: SefariaRPCResponse
        do {
            try Task.checkCancellation()
            response = try await SefariaJSRPCBridge.shared.call(
                method: "text.load",
                paramsJson: paramsJson,
                generation: generation,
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
        // Without edition pointers the index cannot identify the displayed text.
        let content = json["textContent"] as? [String: Any] ?? json
        let pointers = content["versions"] as? [[String: Any]]
        let index = offline && pointers?.isEmpty == false
            ? try await indexVersions(for: locator.workKey, generation: response.sessionGeneration) : []
        try Task.checkCancellation()
        return try Self.decodeSection(json, at: locator, versions: versions, index: index)
    }

    static func decodeSection(
        _ json: [String: Any], at locator: TextLocator, versions: [LibraryTextVersionSelection] = [],
        index: [TextVersionMetadata] = []
    ) throws -> LibraryTextSection {
        let textContent = (json["textContent"] as? [String: Any]) ?? json
        if !versions.isEmpty, let title = textContent["indexTitle"] as? String, !title.isEmpty,
           title != locator.workKey {
            throw LibraryBackendError.invalidResponse("The selected edition returned a different work")
        }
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

        if segments.isEmpty, versions.isEmpty, let local = MishnahEditionPolicy.bundledSection(at: locator) {
            return local
        }
        guard !segments.isEmpty || !versions.isEmpty else {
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
                                        versions: versions, index: index),
            links: links,
            origin: origin
        )
    }

    // text.load returns legacy fields online and a priority-ordered list of pointers offline.
    // In the latter case loadTextOffline picks the first per language unless a strict title was sent.
    private static func displayedVersions(
        _ content: [String: Any], segments: [LibraryTextSegment], offline: Bool,
        versions: [LibraryTextVersionSelection], index: [TextVersionMetadata]
    ) -> [TextVersionMetadata] {
        let pointers = offline ? content["versions"] as? [[String: Any]] : nil
        return ["he", "en"].compactMap { language -> TextVersionMetadata? in
            let source = language == "he"
            guard segments.contains(where: { source ? !$0.primaryText.isEmpty : $0.translation?.isEmpty == false }) else {
                return nil
            }
            if let pointers, !pointers.isEmpty {
                let selected = versions.first { $0.language == language }?.title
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
