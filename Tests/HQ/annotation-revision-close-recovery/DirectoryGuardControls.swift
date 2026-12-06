struct DirectoryGuardFailure: Error, CustomStringConvertible { let description: String }
@MainActor
final class DirectoryGuards {
    let root: URL
    var rows: [[String: String]] = []
    var assertions = 0
    init(_ root: URL) { self.root = root }
    func require(_ value: @autoclosure () throws -> Bool, _ reason: String) throws {
        assertions += 1
        if try !value() { throw DirectoryGuardFailure(description: reason) }
    }
    func run(_ name: String, _ body: () async throws -> Void) async {
        do { try await body(); rows.append(["name": name, "status": "PASS"]) }
        catch { rows.append(["name": name, "status": "FAIL", "error": String(describing: error)]) }
    }
    func historyRoot(_ f: Fixture) -> URL {
        f.witnessURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    func preserveHistory(_ f: Fixture) throws -> URL {
        let original = historyRoot(f)
        let retained = f.root.appendingPathComponent("retained-original-history", isDirectory: true)
        try FileManager.default.moveItem(at: original, to: retained)
        return original
    }
    func execute() async {
        await run("existing_regular_file_is_rejected_without_replacement") {
            let f = try Fixture(root: root, name: "file")
            let original = try preserveHistory(f)
            let bytes = Data("an existing regular file must survive".utf8)
            try bytes.write(to: original)
            do {
                _ = try AnnotationOriginalEditorRevisionFile.persistWitness(f.witness,
                    capturedDatabaseURL: f.root.appendingPathComponent("owned.sqlite"))
                throw DirectoryGuardFailure(description: "regular file admitted as directory")
            } catch AnnotationOriginalEditorRevisionError.unsafeStorage { }
            try require(try Data(contentsOf: original) == bytes, "regular file bytes replaced")
            let attributes = try original.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            try require(attributes.isRegularFile == true && attributes.isSymbolicLink == false,
                        "regular file type changed")
            try require(f.probe.snapshot().calls == 0, "guard failure invoked linked completion")
        }
        await run("existing_symlink_is_rejected_before_target_mutation") {
            let f = try Fixture(root: root, name: "symlink")
            let original = try preserveHistory(f)
            let target = f.root.appendingPathComponent("owned-symlink-target", isDirectory: true)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
            let sentinel = target.appendingPathComponent("sentinel")
            let bytes = Data("target sentinel must survive".utf8)
            try bytes.write(to: sentinel)
            try FileManager.default.createSymbolicLink(at: original, withDestinationURL: target)
            do {
                _ = try AnnotationOriginalEditorRevisionFile.persistWitness(f.witness,
                    capturedDatabaseURL: f.root.appendingPathComponent("owned.sqlite"))
                throw DirectoryGuardFailure(description: "symlink admitted as directory")
            } catch AnnotationOriginalEditorRevisionError.unsafeStorage { }
            try require(try FileManager.default.destinationOfSymbolicLink(atPath: original.path) == target.path,
                        "symlink was replaced")
            try require(try FileManager.default.contentsOfDirectory(atPath: target.path) == ["sentinel"],
                        "guard followed symlink and wrote target")
            try require(try Data(contentsOf: sentinel) == bytes, "target bytes changed")
            try require(f.probe.snapshot().calls == 0, "symlink failure invoked completion")
        }
        await run("original_mkdir_permission_error_is_not_swallowed") {
            let f = try Fixture(root: root, name: "permission")
            let original = try preserveHistory(f)
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: f.root.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: f.root.path) }
            let direct: NSError
            do {
                try FileManager.default.createDirectory(at: original, withIntermediateDirectories: false,
                    attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
                throw DirectoryGuardFailure(description: "real permission denial was not induced")
            } catch let error as DirectoryGuardFailure { throw error }
            catch { direct = error as NSError }
            var propagated: NSError?
            do {
                _ = try AnnotationOriginalEditorRevisionFile.persistWitness(f.witness,
                    capturedDatabaseURL: f.root.appendingPathComponent("owned.sqlite"))
            } catch { propagated = error as NSError }
            try require(direct.domain == NSCocoaErrorDomain && direct.code == CocoaError.fileWriteNoPermission.rawValue,
                        "direct mkdir did not produce the original permission error")
            try require(propagated?.domain == direct.domain && propagated?.code == direct.code,
                        "permission error was swallowed or relabelled")
            try require(!FileManager.default.fileExists(atPath: original.path), "permission failure created history")
            try require(f.probe.snapshot().calls == 0, "permission failure invoked completion")
        }
        await run("concurrent_original_witness_creators_preserve_both_attempts") {
            let f = try Fixture(root: root, name: "concurrent")
            _ = try preserveHistory(f)
            var record = try JSONSerialization.jsonObject(with: JSONEncoder().encode(f.witness)) as! [String: Any]
            var source = record["source"] as! [String: Any]
            let secondID = UUID()
            source["attemptID"] = secondID.uuidString; record["source"] = source
            let second = try JSONDecoder().decode(AnnotationOriginalEditorRevisionFile.Witness.self,
                from: JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]))
            let first = f.witness, database = f.root.appendingPathComponent("owned.sqlite")
            let start = DispatchSemaphore(value: 0)
            let a = Task.detached {
                start.wait()
                return try AnnotationOriginalEditorRevisionFile.persistWitness(first, capturedDatabaseURL: database)
            }
            let b = Task.detached {
                start.wait()
                return try AnnotationOriginalEditorRevisionFile.persistWitness(second, capturedDatabaseURL: database)
            }
            start.signal(); start.signal()
            let one = try await a.value, two = try await b.value
            try require(one != two, "two original attempts shared one request path")
            try require(one.deletingLastPathComponent().lastPathComponent == first.source.attemptID.uuidString,
                        "first original attempt ID changed")
            try require(two.deletingLastPathComponent().lastPathComponent == secondID.uuidString,
                        "second original attempt ID changed")
            try AnnotationOriginalEditorRevisionFile.verifyWitness(first, at: one, capturedDatabaseURL: database)
            try AnnotationOriginalEditorRevisionFile.verifyWitness(second, at: two, capturedDatabaseURL: database)
            let rows = try FileManager.default.contentsOfDirectory(atPath: one.deletingLastPathComponent().deletingLastPathComponent().path)
            try require(Set(rows) == Set([first.source.attemptID.uuidString, secondID.uuidString]),
                        "concurrent mkdir lost an attempt or created another namespace")
            try require(f.probe.snapshot().calls == 0, "preparation forged a native completion")
        }
    }
}
@main
struct RunDirectoryGuards {
    @MainActor static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        guard root.path.hasPrefix("/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a/"),
              !FileManager.default.fileExists(atPath: root.path) else {
            throw DirectoryGuardFailure(description: "fresh owned root required")
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let checks = DirectoryGuards(root)
        await checks.execute()
        let failed = checks.rows.filter { $0["status"] == "FAIL" }.count
        let report: [String: Any] = ["cases": checks.rows, "case_count": checks.rows.count,
            "assertions": checks.assertions, "failed": failed, "passed": checks.rows.count - failed,
            "native_sdk_invoked": false, "sqlite_executed": false,
            "scope": "ORIGINAL_FILESYSTEM_DIRECTORY_REUSE_AND_TYPE_GUARDS"]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted,.sortedKeys])
        try bytes.write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
        print(String(decoding: bytes, as: UTF8.self))
        if failed > 0 { exit(1) }
    }
}
