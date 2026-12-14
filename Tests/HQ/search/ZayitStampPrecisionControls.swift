import Foundation

@main
struct ZayitStampPrecisionControls {
    struct Check: Codable {
        let name: String
        let actual: String
        let expected: String
        let passed: Bool
    }
    struct CaseResult: Codable {
        let name: String
        let status: String
        let checks: [Check]
        let beforeDateBits: String
        let afterDateBits: String
        let beforeDisplay: String
        let afterDisplay: String
        let beforeBytes: UInt64
        let afterBytes: UInt64
    }
    struct Report: Codable {
        let PASS: Int
        let FAIL: Int
        let SKIP: Int
        let NOT_RUN: Int
        let assertions: Int
        let fixtureErrors: [String]
        let cases: [CaseResult]
    }
    static func check(_ name: String, _ actual: String, _ expected: String) -> Check {
        .init(name: name, actual: actual, expected: expected, passed: actual == expected)
    }
    static func attributes(_ url: URL) throws -> (Date, UInt64) {
        let value = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let date = value[.modificationDate] as? Date,
              let bytes = value[.size] as? NSNumber else { throw CocoaError(.fileReadUnknown) }
        return (date, bytes.uint64Value)
    }
    @MainActor
    static func main() async throws {
        guard CommandLine.arguments.count == 2 else { throw CocoaError(.fileReadInvalidFileName) }
        let owned = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: owned, withIntermediateDirectories: false)
        let fractional = [
            "selected database", "selected lexical", "configured database",
            "configured lexical", "configured Tantivy metadata", "configured Zayit metadata",
            "installed manifest", "managed Tantivy metadata", "managed Zayit metadata"
        ]
        let names = fractional + ["unchanged files reuse readiness", "size change preserves timestamp", "missing file appears"]
        let early = Date(timeIntervalSince1970: 1_797_249_600.125)
        let late = Date(timeIntervalSince1970: 1_797_249_600.875)
        var cases: [CaseResult] = []
        var errors: [String] = []
        for (index, name) in names.enumerated() {
            do {
                let root = owned.appendingPathComponent(String(index), isDirectory: true)
                StampFixtureWorld.root = root
                let paths = [
                    root.appendingPathComponent("selected/database.db"),
                    root.appendingPathComponent("selected/lexical.db"),
                    root.appendingPathComponent("configured/database.db"),
                    root.appendingPathComponent("configured/lexical.db"),
                    root.appendingPathComponent("configured/index/meta.json"),
                    root.appendingPathComponent("configured/index/zayit-index-metadata.json"),
                    root.appendingPathComponent("managed/manifest.json"),
                    root.appendingPathComponent("managed/index/meta.json"),
                    root.appendingPathComponent("managed/index/zayit-index-metadata.json")
                ]
                for url in paths {
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Data("original".utf8).write(to: url)
                    try FileManager.default.setAttributes([.modificationDate: early], ofItemAtPath: url.path)
                }
                OtzariaMagicDictionaryManager.shared.validatedDatabaseURL = paths[1]
                OtzariaDatabaseAccessController.shared.url = paths[0]
                let configured = ZayitSearchDataPaths(seforimDb: paths[2].path,
                                                      lexicalDb: paths[3].path,
                                                      indexDir: paths[4].deletingLastPathComponent().path)
                let controller = OriginalZayitStampController(paths: configured)
                let target = paths[index < fractional.count ? index : 8]
                if name == "missing file appears" { try FileManager.default.removeItem(at: target) }
                await controller.restoreIfNeeded(existingSeforimDB: paths[0])
                guard controller.restoreCalls == 1 && controller.state == .ready else {
                    throw CocoaError(.coderInvalidValue)
                }
                let beforeStamp = controller.observe(existingSeforimDB: paths[0])
                let before = name == "missing file appears" ? (early, UInt64(0)) : try attributes(target)
                if index < fractional.count {
                    try Data("replaced".utf8).write(to: target)
                    try FileManager.default.setAttributes([.modificationDate: late], ofItemAtPath: target.path)
                } else if name == "size change preserves timestamp" {
                    try Data("different-sized".utf8).write(to: target)
                    try FileManager.default.setAttributes([.modificationDate: before.0], ofItemAtPath: target.path)
                } else if name == "missing file appears" {
                    try Data("appeared".utf8).write(to: target)
                    try FileManager.default.setAttributes([.modificationDate: early], ofItemAtPath: target.path)
                }
                let after = try attributes(target)
                if index < fractional.count {
                    guard before.1 == after.1,
                          before.0 != after.0,
                          floor(before.0.timeIntervalSince1970) == floor(after.0.timeIntervalSince1970) else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                }
                let afterStamp = controller.observe(existingSeforimDB: paths[0])
                await controller.restoreIfNeeded(existingSeforimDB: paths[0])
                let unchanged = name == "unchanged files reuse readiness"
                let checks = [
                    check("source stamp changes", String(beforeStamp != afterStamp), String(!unchanged)),
                    check("original consumer restore count", String(controller.restoreCalls), unchanged ? "1" : "2")
                ]
                cases.append(.init(name: name, status: checks.allSatisfy(\.passed) ? "PASS" : "FAIL", checks: checks,
                                   beforeDateBits: String(before.0.timeIntervalSinceReferenceDate.bitPattern),
                                   afterDateBits: String(after.0.timeIntervalSinceReferenceDate.bitPattern),
                                   beforeDisplay: String(describing: before.0), afterDisplay: String(describing: after.0),
                                   beforeBytes: before.1, afterBytes: after.1))
            } catch {
                errors.append(name + ": " + String(describing: error))
            }
        }
        let passed = cases.filter { $0.status == "PASS" }.count
        let report = Report(PASS: passed, FAIL: cases.count - passed, SKIP: 0,
                            NOT_RUN: names.count - cases.count, assertions: cases.reduce(0) { $0 + $1.checks.count },
                            fixtureErrors: errors, cases: cases)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        FileHandle.standardOutput.write(try encoder.encode(report))
        FileHandle.standardOutput.write(Data("\n".utf8))
        exit(errors.isEmpty ? 0 : 2)
    }
}
