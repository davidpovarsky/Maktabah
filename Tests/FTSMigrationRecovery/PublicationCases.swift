import Foundation
import Darwin

private let publicationAttribute = "org.itorah.fts-publication-fixture"

private func writePublicationAttribute(_ path: String, value: Data) throws {
    let rc = value.withUnsafeBytes { buffer in
        Darwin.setxattr(path, publicationAttribute, buffer.baseAddress, buffer.count, 0, 0)
    }
    guard rc == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
}

private func readPublicationAttribute(_ path: String) throws -> Data {
    let count = Darwin.getxattr(path, publicationAttribute, nil, 0, 0, 0)
    guard count >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    var result = Data(count: count)
    let actual = result.withUnsafeMutableBytes { buffer in
        Darwin.getxattr(path, publicationAttribute, buffer.baseAddress, buffer.count, 0, 0)
    }
    guard actual == count else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    return result
}

@MainActor
func readonlyPublicationMetadataCase() async -> CaseResult {
    var checks = 0
    var failures: [String] = []
    func check(_ value: Bool, _ message: String) { checks += 1; if !value { failures.append(message) } }
    var before: IndexSnapshot?
    var after: IndexSnapshot?
    var observed: Error?
    var sourceUnchanged = false
    var indexUnchanged = false
    var closeCalls = 0
    let manager = FtsMigrationManager.shared
    let fm = FileManager.default
    do {
        let (source, index) = try prepare(10, malformedSource: false, readonlyIndex: false)
        let attributeValue = Data("retained-original-index-metadata".utf8)
        try writePublicationAttribute(index, value: attributeValue)
        try fm.setAttributes([.creationDate: Date(timeIntervalSince1970: 1_700_000_000), .posixPermissions: 0o444], ofItemAtPath: index)
        let attributesBefore = try fm.attributesOfItem(atPath: index)
        before = try snapshot(index)
        let sourceBytes = try Data(contentsOf: URL(fileURLWithPath: source))
        let indexBytes = try Data(contentsOf: URL(fileURLWithPath: index))
        let oldCloseCalls = LibraryDataManager.shared.closeCalls
        do { try await manager.migrateArchive(archiveId: 10) } catch { observed = error }
        closeCalls = LibraryDataManager.shared.closeCalls - oldCloseCalls
        after = try snapshot(index)
        let attributesAfter = try fm.attributesOfItem(atPath: index)
        sourceUnchanged = try Data(contentsOf: URL(fileURLWithPath: source)) == sourceBytes
        indexUnchanged = try Data(contentsOf: URL(fileURLWithPath: index)) == indexBytes
        check(observed == nil, "Readonly derived index did not publish successfully")
        check(sourceUnchanged, "Publication changed the original source archive")
        check(!indexUnchanged, "Publication did not install the rebuilt derived index")
        check(after?.newTokenRows == [[4294967297]] && after?.oldTokenRows.isEmpty == true, "Published index has wrong tokens")
        check(after?.indexRows == [[4294967297, 1, 2, 1, 3]], "Published index has wrong original source mapping")
        check(after?.version == Int64(AppConfig.currentFtsVersion), "Published index has wrong migration version")
        check((attributesAfter[.posixPermissions] as? NSNumber)?.intValue == 0o444, "Readonly permissions were not preserved")
        check(attributesAfter[.ownerAccountID] as? NSNumber == attributesBefore[.ownerAccountID] as? NSNumber, "Original owner changed")
        check(attributesAfter[.groupOwnerAccountID] as? NSNumber == attributesBefore[.groupOwnerAccountID] as? NSNumber, "Original group changed")
        check(attributesAfter[.creationDate] as? Date == attributesBefore[.creationDate] as? Date, "Original creation date changed")
        check(try readPublicationAttribute(index) == attributeValue, "Original extended attribute changed")
        check(attributesAfter[.systemFileNumber] as? NSNumber != attributesBefore[.systemFileNumber] as? NSNumber, "Publication did not replace the staged file")
        check(closeCalls == 1 && !manager.isMigrating, "Original connection owner or manager lifecycle did not finish")
        check(!fm.fileExists(atPath: index + ".tmp"), "Published temporary index was retained")
    } catch { failures.append("Publication metadata fixture failed: \(error)") }
    return CaseResult(name: "readonly_publication_preserves_original_metadata", status: failures.isEmpty ? "PASS" : "FAIL",
                      assertions: checks, failures: failures, observedError: observed.map { String(describing: $0) },
                      errorDomain: (observed as NSError?)?.domain, cancellationObserved: false, before: before, after: after,
                      sourceBytesUnchanged: sourceUnchanged, originalIndexBytesUnchanged: indexUnchanged,
                      originalManagerRemainsIdle: !manager.isMigrating, migrationStillRequired: manager.doesArchiveNeedAction(10),
                      originalCloseCalls: closeCalls)
}

@MainActor
func deniedDirectoryPublicationCase() async -> CaseResult {
    var checks = 0
    var failures: [String] = []
    func check(_ value: Bool, _ message: String) { checks += 1; if !value { failures.append(message) } }
    var before: IndexSnapshot?
    var after: IndexSnapshot?
    var observed: Error?
    var sourceUnchanged = false
    var indexUnchanged = false
    var closeCalls = 0
    let manager = FtsMigrationManager.shared
    let fm = FileManager.default
    do {
        guard geteuid() != 0 else { throw FixtureError.failure("Permission fixture must run as the ordinary user") }
        let (source, index) = try prepare(11, malformedSource: false, readonlyIndex: true)
        let folder = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
        guard folder.lastPathComponent == "owned-fixtures",
              URL(fileURLWithPath: index).deletingLastPathComponent().standardizedFileURL == folder else {
            throw FixtureError.failure("Permission fixture is outside the fresh owned fixture directory")
        }
        let permissions = try fm.attributesOfItem(atPath: folder.path)[.posixPermissions]
        guard let permissions else { throw FixtureError.failure("Fixture directory permissions unavailable") }
        before = try snapshot(index)
        let sourceBytes = try Data(contentsOf: URL(fileURLWithPath: source))
        let indexBytes = try Data(contentsOf: URL(fileURLWithPath: index))
        let oldCloseCalls = LibraryDataManager.shared.closeCalls
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: folder.path) }
        check(!fm.isWritableFile(atPath: folder.path), "The ordinary-user directory denial did not take effect")
        do { try await manager.migrateArchive(archiveId: 11) } catch { observed = error }
        closeCalls = LibraryDataManager.shared.closeCalls - oldCloseCalls
        after = try snapshot(index)
        sourceUnchanged = try Data(contentsOf: URL(fileURLWithPath: source)) == sourceBytes
        indexUnchanged = try Data(contentsOf: URL(fileURLWithPath: index)) == indexBytes
        check(observed != nil, "An unwritable directory accepted migration")
        check(sourceUnchanged && indexUnchanged, "Denied migration changed the original source or index")
        check(after == before, "Denied migration changed index rows, tokens or metadata")
        check((try fm.attributesOfItem(atPath: folder.path)[.posixPermissions] as? NSNumber)?.intValue == 0o555, "Migration changed the denied directory permissions")
        check((try fm.attributesOfItem(atPath: index)[.posixPermissions] as? NSNumber)?.intValue == 0o444, "Migration changed original file permissions")
        check(closeCalls == 1 && !manager.isMigrating, "Denied migration left the original caller active")
        check(manager.doesArchiveNeedAction(11), "Denied migration no longer offers recovery")
        check(!fm.fileExists(atPath: index + ".tmp"), "Denied migration left a temporary index")
    } catch { failures.append("Directory denial fixture failed: \(error)") }
    return CaseResult(name: "unwritable_directory_preserves_source_and_index", status: failures.isEmpty ? "PASS" : "FAIL",
                      assertions: checks, failures: failures, observedError: observed.map { String(describing: $0) },
                      errorDomain: (observed as NSError?)?.domain, cancellationObserved: false, before: before, after: after,
                      sourceBytesUnchanged: sourceUnchanged, originalIndexBytesUnchanged: indexUnchanged,
                      originalManagerRemainsIdle: !manager.isMigrating, migrationStillRequired: manager.doesArchiveNeedAction(11),
                      originalCloseCalls: closeCalls)
}
