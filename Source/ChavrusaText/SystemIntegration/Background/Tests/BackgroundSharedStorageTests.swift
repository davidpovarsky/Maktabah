import Foundation
import Testing
@testable import MaktabahBackgroundCore

@Suite struct BackgroundSharedStorageTests {
    private func temporaryRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MaktabahStorageTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    @Test func movesOriginalDirectoryWithoutLeavingSecondCorpus() throws {
        let root = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let legacy = root.appendingPathComponent("private"), shared = root.appendingPathComponent("shared")
        let receipt = root.appendingPathComponent("migration.json")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        let original = Data("original package content".utf8)
        try original.write(to: legacy.appendingPathComponent("book.sqlite"))
        _ = try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: shared, receipt: receipt, mayMigrate: true)
        #expect(!FileManager.default.fileExists(atPath: legacy.path))
        #expect(try Data(contentsOf: shared.appendingPathComponent("book.sqlite")) == original)
        #expect(try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: shared, receipt: receipt, mayMigrate: false) == shared)
    }

    @Test func conflictingCorporaRemainUntouchedAndExtensionCannotReadPartialState() throws {
        let root = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let legacy = root.appendingPathComponent("private"), shared = root.appendingPathComponent("shared")
        let receipt = root.appendingPathComponent("migration.json")
        for directory in [legacy, shared] { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        try Data("old".utf8).write(to: legacy.appendingPathComponent("book"))
        try Data("new".utf8).write(to: shared.appendingPathComponent("book"))
        #expect(throws: BackgroundSharedStorageError.conflictingDirectories) {
            try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: shared, receipt: receipt, mayMigrate: true)
        }
        #expect(try Data(contentsOf: legacy.appendingPathComponent("book")) == Data("old".utf8))
        #expect(try Data(contentsOf: shared.appendingPathComponent("book")) == Data("new".utf8))
        #expect(throws: BackgroundSharedStorageError.ownerPreparationRequired) {
            try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: shared, receipt: receipt, mayMigrate: false)
        }
    }

    @Test func interruptedReceiptPublicationRecoversExistingRenamedSource() throws {
        let root = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let legacy = root.appendingPathComponent("private"), shared = root.appendingPathComponent("shared")
        let receipt = root.appendingPathComponent("migration.json")
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        try Data("retained".utf8).write(to: shared.appendingPathComponent("book"))
        try Data("incomplete".utf8).write(to: receipt)
        _ = try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: shared, receipt: receipt, mayMigrate: true)
        #expect(try Data(contentsOf: shared.appendingPathComponent("book")) == Data("retained".utf8))
    }

    @Test func extensionFirstAccessDoesNotInventEmptySource() throws {
        let root = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: root) }
        #expect(throws: BackgroundSharedStorageError.ownerPreparationRequired) {
            try BackgroundSharedDirectoryMigration.prepare(legacy: root.appendingPathComponent("private"),
                shared: root.appendingPathComponent("shared"), receipt: root.appendingPathComponent("receipt"), mayMigrate: false)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    #if canImport(Darwin) || canImport(Glibc)
    @Test func operatingSystemAncestorAliasDoesNotBlockOriginalDirectoryMove() throws {
        let root = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let realParent = root.appendingPathComponent("actual")
        let aliasParent = root.appendingPathComponent("alias")
        try FileManager.default.createDirectory(at: realParent, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: aliasParent, withDestinationURL: realParent)
        let legacy = aliasParent.appendingPathComponent("private"), shared = aliasParent.appendingPathComponent("shared")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        try Data("source".utf8).write(to: legacy.appendingPathComponent("book"))
        _ = try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: shared,
            receipt: aliasParent.appendingPathComponent("receipt"), mayMigrate: true)
        #expect(try Data(contentsOf: realParent.appendingPathComponent("shared/book")) == Data("source".utf8))
        #expect(!FileManager.default.fileExists(atPath: legacy.path))
    }

    @Test func symbolicLinkSourceLeafIsRejectedWithoutMovingItsTarget() throws {
        let root = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("actual"), legacy = root.appendingPathComponent("private")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try Data("source".utf8).write(to: target.appendingPathComponent("book"))
        try FileManager.default.createSymbolicLink(at: legacy, withDestinationURL: target)
        #expect(throws: BackgroundSharedStorageError.unsafePath) {
            try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: root.appendingPathComponent("shared"),
                receipt: root.appendingPathComponent("receipt"), mayMigrate: true)
        }
        #expect(try Data(contentsOf: target.appendingPathComponent("book")) == Data("source".utf8))
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("shared").path))
    }
    #endif

    @Test func bookmarkTombstonePreventsLegacyResurrectionAndRevisionsChange() throws {
        let root = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let file = BackgroundSharedBookmarkFile(url: root.appendingPathComponent("selection.json"))
        let original = Data("opaque original bookmark".utf8)
        let imported = try file.read(legacyData: original, mayMigrate: true)
        #expect(imported.bookmark == original)
        let cleared = try file.write(nil)
        #expect(cleared.revision != imported.revision)
        #expect(try file.read(legacyData: original, mayMigrate: true).bookmark == nil)
        #expect(try file.read(mayMigrate: false) == cleared)
    }

    @Test func corruptBookmarkIsNeverReplacedByLegacyDefaults() throws {
        let root = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let file = BackgroundSharedBookmarkFile(url: root.appendingPathComponent("selection.json"))
        try Data("broken".utf8).write(to: file.url)
        #expect(throws: (any Error).self) { try file.read(legacyData: Data("old".utf8), mayMigrate: true) }
        #expect(try Data(contentsOf: file.url) == Data("broken".utf8))
    }
}
