import Foundation

@main struct DeltaChecks {
    @MainActor static func main() async throws {
        let fm = FileManager.default, root = ITorahSharedContainer.sandbox
        let full = root.appendingPathComponent("full"), source = root.appendingPathComponent("update")
        let store = root.appendingPathComponent("SefariaMobile/EditionGenerations")
        let marker = store.appendingPathComponent("active.json")
        let old = EditionDelta.digest(Data("old".utf8)) + ".zip", new = EditionDelta.digest(Data("new".utf8)) + ".zip"
        let payload = Data("book".utf8), digest = EditionDelta.digest(payload)
        let graph = Data("graph".utf8), manifest = Data("new map".utf8)
        func catalog(_ book: String) -> Data {
            Data("{\"books\":{\"\(book)\":{\"size\":4,\"sha256\":\"\(digest)\"}}}".utf8)
        }
        func admission(_ book: String, index: Data) -> PrivateEditionAdmission {
            let pin = EditionDelta.digest(catalog(book))
            return .init(books: .init(ed25519PublicKey: Data(), catalogSHA256: pin, reviewSHA256: digest, scope: "test"),
                bookPayload: payload, bookSignature: payload,
                semantic: .init(ed25519PublicKey: Data(), scope: "test", catalogSHA256: pin),
                semanticPayload: index, semanticSignature: payload)
        }
        func write(_ file: URL, _ data: Data) throws {
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        }
        func expectFailure(_ operation: () throws -> Void) {
            do { try operation(); fatalError("Accepted invalid update") } catch {}
        }
        func ids() throws -> [UUID] { try JSONDecoder().decode([UUID].self, from: Data(contentsOf: marker)) }
        try fm.createDirectory(at: store, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try write(full.appendingPathComponent("catalog.json"), catalog(old))
        try write(full.appendingPathComponent("Library/" + old), payload)
        for name in PrivateSemanticInstall.baseFiles {
            try write(full.appendingPathComponent("semantic/" + name), payload)
        }
        for name in PrivateSemanticInstall.baseFiles.prefix(3) {
            try write(full.appendingPathComponent("semantic/addons/overlay14/" + name), payload)
        }
        try write(full.appendingPathComponent("semantic/addons/manifest.json"), payload)
        let base = admission(old, index: payload)
        let active = try PrivateEditionMount.stage(full, store: store, admission: base)
        try write(marker, JSONEncoder().encode([active.id]))
        var target = admission(new, index: manifest)
        target.graph = .init(authority: .init(ed25519PublicKey: payload, catalogSHA256: target.books.catalogSHA256,
            graphSHA256: EditionDelta.digest(graph), sourceSHA256: digest), signature: payload)
        let files = ["catalog.json": catalog(new), "Library/" + new: payload, "relationships.sqlite": graph,
                     "semantic/addons/manifest.json": manifest]
        for (name, bytes) in files { try write(source.appendingPathComponent(name), bytes) }
        let changes = files.keys.sorted().map { key in
            EditionDelta.File(path: key, size: UInt64(files[key]!.count), sha256: EditionDelta.digest(files[key]!))
        }
        let from = try base.generation(), to = try target.generation()
        func package(_ schema: String = "maayanot.edition-delta.v1", _ before: String? = nil,
                     _ after: String? = nil, extra: [EditionDelta.File] = []) throws -> PrivateEditionAdmission {
            var request = target
            let delta = EditionDelta(schema: schema, baseSHA256: before ?? from, targetSHA256: after ?? to, files: changes + extra)
            let bytes = try EditionDelta.canonical(delta)
            try write(source.appendingPathComponent("delta.json"), bytes)
            request.deltaSHA256 = EditionDelta.digest(bytes)
            return request
        }
        func stage(_ request: PrivateEditionAdmission) throws {
            _ = try PrivateEditionMount.stage(source, store: store, admission: request,
                                              baseID: active.id, baseAdmission: base)
        }
        expectFailure { try stage(package("unknown")) }
        expectFailure { try stage(package("maayanot.edition-delta.v1", digest)) }
        expectFailure { try stage(package("maayanot.edition-delta.v1", nil, digest)) }
        expectFailure { try stage(package(extra: [changes[0]])) }
        expectFailure { try stage(package(extra: [.init(path: "../escape", size: 4, sha256: digest)])) }
        let approved = try package()
        expectFailure { try stage(target) }
        let extra = source.appendingPathComponent("key.json")
        try write(extra, payload)
        expectFailure { try stage(approved) }
        try fm.removeItem(at: extra)
        let item = source.appendingPathComponent("Library/" + new)
        try fm.removeItem(at: item)
        expectFailure { try stage(approved) }
        try fm.createSymbolicLink(at: item, withDestinationURL: full.appendingPathComponent("Library/" + old))
        expectFailure { try stage(approved) }
        try fm.removeItem(at: item)
        try write(item, Data("tr".utf8))
        expectFailure { try stage(approved) }
        try write(item, Data("oops".utf8))
        // Exercise the actual on-demand bundle policy and restore, not a preset admission.
        func entry(_ a: PrivateEditionAdmission) -> EditionHostPolicy.Entry {
            .init(bookPublicKey: a.books.ed25519PublicKey, semanticPublicKey: a.semantic.ed25519PublicKey,
                  catalogSHA256: a.books.catalogSHA256, reviewSHA256: a.books.reviewSHA256, scope: a.books.scope,
                  bookPayload: a.bookPayload, bookSignature: a.bookSignature,
                  semanticPayload: a.semanticPayload, semanticSignature: a.semanticSignature,
                  graph: a.graph.map { .init(publicKey: $0.authority.ed25519PublicKey, signature: $0.signature,
                      graphSHA256: $0.authority.graphSHA256, sourceSHA256: $0.authority.sourceSHA256) },
                  workLinks: nil, deltaSHA256: a.deltaSHA256)
        }
        let policy = EditionHostPolicy(current: entry(approved), previous: [entry(base)])
        let resource = Bundle.main.bundleURL.appendingPathComponent("PrivateEditionAdmissions.json")
        try JSONEncoder().encode(policy).write(to: resource, options: .atomic)
        precondition(BackendComposition.canImportEditions && !BackendComposition.hasMountedEditions)
        do { try await BackendComposition.importEditions(from: source); fatalError("Corrupt bytes") } catch {}
        precondition(BackendComposition.hasMountedEditions)
        let before = try ids(), inventory = try fm.contentsOfDirectory(atPath: store.path)
        precondition(before == [active.id] && inventory.count == 2)
        try write(item, payload)
        let stopped = Task { @MainActor in try await BackendComposition.importEditions(from: source) }
        stopped.cancel()
        do { try await stopped.value; fatalError("Cancellation") } catch is CancellationError {}
        let afterCancel = try ids()
        precondition(afterCancel == before)
        let orphan = store.appendingPathComponent(UUID().uuidString + "/partial")
        try write(orphan, payload)
        try await BackendComposition.importEditions(from: source)
        let opened = try ids()
        precondition(opened.count == 2 && opened.last == active.id && opened.first != active.id)
        let next = try PrivateEditionMount.open(opened[0], store: store, admission: approved)
        let prior = try PrivateEditionMount.open(active.id, store: store, admission: base)
        precondition(!fm.fileExists(atPath: next.reader.root.appendingPathComponent("Library/" + old).path))
        precondition(fm.fileExists(atPath: prior.reader.root.appendingPathComponent("Library/" + old).path))
        precondition(fm.fileExists(atPath: orphan.path))
        expectFailure { try stage(approved) }
        var other = approved
        other.workLinks = .init(ed25519PublicKey: payload, scope: "test", catalogSHA256: target.books.catalogSHA256,
            sourceSHA256: digest, payloadSHA256: digest, signature: payload)
        let changed = try other.generation()
        precondition(changed != to)
        expectFailure { _ = try PrivateEditionMount.open(opened[0], store: store, admission: other) }
        print("PASS on-demand bundle policy, full, staged catalog/edition replacement, graph add, semantic replacement, reuse, removal, host import, previous reopen, interruption/retry, rejection cases")
    }
}
