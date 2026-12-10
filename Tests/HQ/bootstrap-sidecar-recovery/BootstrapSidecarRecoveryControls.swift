import Foundation

// Only the original installation-manifest DTO's otherwise unused profile
// initializer needs this compile-time boundary. No manifest is installed.
enum OtzariaDataProfileRegistry {
    struct Identity: Sendable { let id: String; let version: Int }
    static let productionID = "production"
    static let activeIdentity = Identity(id: productionID, version: 1)
}

// Complete original helpers and DTOs are inserted verbatim by the runner.
// URLSession, HTTP, extraction, database activation and UI are not executed.
actor OtzariaDatabaseDownloader {
/*__ORIGINAL_CONSTANTS__*/
/*__ORIGINAL_CANCELLATION_FIELD__*/
/*__ORIGINAL_EXISTING_PARTIAL_SIZE__*/
/*__ORIGINAL_RESUMABLE_RELEASE__*/
}
/*__ORIGINAL_HELPER_EXTENSION__*/
private extension OtzariaDatabaseDownloader {
/*__ORIGINAL_MULTIPART_PATH__*/
}

@MainActor
final class CaseObservation {
    let name: String
    var assertions = 0
    var failures: [String] = []
    var observedErrors: [String] = []

    init(_ name: String) { self.name = name }

    func check(_ value: Bool, _ message: String) {
        assertions += 1
        if !value { failures.append(message) }
    }

    func observe(_ error: Error) {
        observedErrors.append(String(reflecting: type(of: error)) + ": " + String(describing: error))
    }

    var record: [String: Any] {
        ["case": name, "assertions": assertions, "status": failures.isEmpty ? "PASS" : "FAIL",
         "failures": failures, "observed_errors": observedErrors]
    }
}

@main
struct BootstrapSidecarRecoveryControls {
    @MainActor static func main() async throws {
        guard CommandLine.arguments.count == 2 else { throw CocoaError(.fileReadInvalidFileName) }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        guard !FileManager.default.fileExists(atPath: root.path) else { throw CocoaError(.fileWriteFileExists) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let manager = FileManager.default
        let tag = "owned-resume-fixture"
        let digest = "sha256:" + String(repeating: "ab", count: 32)
        let release = OtzariaLibraryRelease(id: 101, tag: tag, asset: .init(
            id: 201, name: "seforim.db.zst",
            downloadURL: URL(string: "https://github.com/Otzaria/SeforimLibrary/releases/download/" + tag + "/seforim.db.zst")!,
            compressedSize: 128, digest: digest, updatedAt: nil))
        let partBytes = Data("partial Hebrew: בראשית".utf8)
        var original = OtzariaDownloadResumeMetadata(release: release, downloadedBytes: Int64(partBytes.count))
        original.etag = "\"owned-fixture\""
        original.updatedAt = Date(timeIntervalSince1970: 1_735_689_600)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let originalBytes = try encoder.encode(original)
        let originalObject = try JSONSerialization.jsonObject(with: originalBytes) as! [String: Any]
        var cases: [[String: Any]] = []

        func urls(_ name: String) throws -> (URL, URL, URL) {
            let directory = root.appendingPathComponent(name, isDirectory: true)
            try manager.createDirectory(at: directory, withIntermediateDirectories: false)
            return (directory, directory.appendingPathComponent(OtzariaDatabaseDownloader.partFileName),
                    directory.appendingPathComponent(OtzariaDatabaseDownloader.sidecarFileName))
        }

        func run(_ name: String, _ body: @MainActor (CaseObservation) async throws -> Void) async {
            let observation = CaseObservation(name)
            do { try await body(observation) }
            catch {
                observation.observe(error)
                observation.check(false, "Unexpected fixture or production error")
            }
            cases.append(observation.record)
        }

        func prepare(_ owner: OtzariaDatabaseDownloader, _ part: URL, _ sidecar: URL,
                     _ observation: CaseObservation) async -> Bool {
            do {
                try await owner.prepareDownloadState(release: release, partURL: part, sidecarURL: sidecar)
                return true
            } catch {
                observation.observe(error)
                return false
            }
        }

        await run("fresh_request_creates_identity") { observation in
            let (_, part, sidecar) = try urls(observation.name)
            let succeeded = await prepare(OtzariaDatabaseDownloader(), part, sidecar, observation)
            observation.check(succeeded, "A valid fresh request must prepare")
            let result = try? OtzariaDatabaseDownloader.loadMetadata(from: sidecar)
            observation.check(result?.matches(release) == true, "Original official request identity must be recorded")
            observation.check(result?.downloadedBytes == 0, "Fresh state starts at zero bytes")
            observation.check(!manager.fileExists(atPath: part.path), "Preparation must not manufacture an archive")
        }

        await run("matching_partial_preserved") { observation in
            let (_, part, sidecar) = try urls(observation.name)
            try partBytes.write(to: part)
            try originalBytes.write(to: sidecar)
            let succeeded = await prepare(OtzariaDatabaseDownloader(), part, sidecar, observation)
            observation.check(succeeded, "A matching resume identity must prepare")
            observation.check((try? Data(contentsOf: part)) == partBytes, "Valid partial bytes must be unchanged")
            observation.check((try? Data(contentsOf: sidecar)) == originalBytes, "Valid resume metadata must be unchanged")
            let result = try? OtzariaDatabaseDownloader.loadMetadata(from: sidecar)
            observation.check(result?.resumeValidator == original.resumeValidator, "Original range validator must survive")
        }

        await run("missing_identity_discards_unverifiable_partial") { observation in
            let (_, part, sidecar) = try urls(observation.name)
            try partBytes.write(to: part)
            let succeeded = await prepare(OtzariaDatabaseDownloader(), part, sidecar, observation)
            observation.check(succeeded, "Original missing-identity policy must remain usable")
            observation.check(!manager.fileExists(atPath: part.path), "Unverifiable partial must be invalidated by the original policy")
            observation.check((try? OtzariaDatabaseDownloader.loadMetadata(from: sidecar))?.matches(release) == true,
                              "New identity must bind the actual selected release")
        }

        await run("missing_partial_clears_recorded_progress") { observation in
            let (_, part, sidecar) = try urls(observation.name)
            try originalBytes.write(to: sidecar)
            let succeeded = await prepare(OtzariaDatabaseDownloader(), part, sidecar, observation)
            observation.check(succeeded, "Stale recorded progress without bytes must be reset")
            let result = try? OtzariaDatabaseDownloader.loadMetadata(from: sidecar)
            observation.check(result?.matches(release) == true && result?.downloadedBytes == 0,
                              "Original policy must record zero progress for the same release")
            observation.check(result?.resumeValidator == nil, "Missing bytes must not retain the old range validator")
        }

        await run("different_release_uses_original_invalidation") { observation in
            let (_, part, sidecar) = try urls(observation.name)
            try partBytes.write(to: part)
            var changed = originalObject
            changed["releaseID"] = 999
            try JSONSerialization.data(withJSONObject: changed, options: [.sortedKeys]).write(to: sidecar)
            let succeeded = await prepare(OtzariaDatabaseDownloader(), part, sidecar, observation)
            observation.check(succeeded, "A selected release change must use the existing reset route")
            observation.check(!manager.fileExists(atPath: part.path), "A foreign release partial must not be reused")
            observation.check((try? OtzariaDatabaseDownloader.loadMetadata(from: sidecar))?.matches(release) == true,
                              "Reset metadata must bind the selected release")
        }

        var wrongType = originalObject
        wrongType["assetID"] = "not-an-integer"
        var invalidDate = originalObject
        invalidDate["updatedAt"] = "not-a-date"
        let damaged: [(String, Data)] = [
            ("empty_json", Data()),
            ("truncated_json", originalBytes.prefix(originalBytes.count / 2)),
            ("missing_required_keys", Data("{}".utf8)),
            ("wrong_field_type", try JSONSerialization.data(withJSONObject: wrongType, options: [.sortedKeys])),
            ("invalid_date", try JSONSerialization.data(withJSONObject: invalidDate, options: [.sortedKeys])),
            ("invalid_utf8", Data([0xC3, 0x28]))
        ]
        for (name, bytes) in damaged {
            await run(name + "_partial_can_restart") { observation in
                let (_, part, sidecar) = try urls(observation.name)
                try partBytes.write(to: part)
                try bytes.write(to: sidecar)
                let succeeded = await prepare(OtzariaDatabaseDownloader(), part, sidecar, observation)
                observation.check(succeeded, "A valid selected release must recover unusable resume JSON")
                observation.check(!manager.fileExists(atPath: part.path), "Original invalidation must discard unidentifiable partial bytes")
                let result = try? OtzariaDatabaseDownloader.loadMetadata(from: sidecar)
                observation.check(result?.matches(release) == true, "Recovered sidecar must match the selected original release")
                observation.check(result?.downloadedBytes == 0 && result?.resumeValidator == nil,
                                  "Recovery must not claim retained bytes or a trusted old range")
                observation.check(result?.digest == release.asset.digest, "The selected checksum requirement must remain exact")
            }
        }

        await run("corrupt_sidecar_without_partial_can_restart") { observation in
            let (_, part, sidecar) = try urls(observation.name)
            try Data("{".utf8).write(to: sidecar)
            let succeeded = await prepare(OtzariaDatabaseDownloader(), part, sidecar, observation)
            observation.check(succeeded, "Corrupt metadata alone must not trap a fresh request")
            observation.check((try? OtzariaDatabaseDownloader.loadMetadata(from: sidecar))?.matches(release) == true,
                              "Fresh valid identity must be written")
            observation.check(!manager.fileExists(atPath: part.path), "No archive is manufactured")
        }

        await run("repeated_retry_becomes_idempotent") { observation in
            let (_, part, sidecar) = try urls(observation.name)
            try partBytes.write(to: part)
            try Data("{".utf8).write(to: sidecar)
            let owner = OtzariaDatabaseDownloader()
            let first = await prepare(owner, part, sidecar, observation)
            let afterFirst = try Data(contentsOf: sidecar)
            let second = await prepare(owner, part, sidecar, observation)
            observation.check(first && second, "Both the recovering retry and subsequent preparation must succeed")
            observation.check((try? Data(contentsOf: sidecar)) == afterFirst, "Second preparation must not rewrite a valid identity")
            observation.check((try? OtzariaDatabaseDownloader.loadMetadata(from: sidecar))?.matches(release) == true,
                              "Retry must not remain trapped on the same bad JSON")
            observation.check(!manager.fileExists(atPath: part.path), "The original unidentifiable partial stays retired")
        }

        await run("valid_offline_resume_identity_preserved") { observation in
            let (directory, part, sidecar) = try urls(observation.name)
            try partBytes.write(to: part)
            try originalBytes.write(to: sidecar)
            let result = try OtzariaDatabaseDownloader.resumableProductionRelease(workspaceURL: directory)
            observation.check(result == release, "A valid original cached official snapshot remains resumable")
            observation.check((try? Data(contentsOf: part)) == partBytes && (try? Data(contentsOf: sidecar)) == originalBytes,
                              "Read-only offline inspection must preserve both files")
            observation.check(result?.expectedSHA256 == release.expectedSHA256, "Offline selection retains its exact checksum")
        }

        await run("corrupt_offline_resume_never_supplies_identity") { observation in
            let (directory, part, sidecar) = try urls(observation.name)
            let bytes = Data("{".utf8)
            try partBytes.write(to: part)
            try bytes.write(to: sidecar)
            var result: OtzariaLibraryRelease?
            var errorObserved = false
            do { result = try OtzariaDatabaseDownloader.resumableProductionRelease(workspaceURL: directory) }
            catch { errorObserved = true; observation.observe(error) }
            observation.check(!errorObserved && result == nil, "Invalid JSON must provide no cached release identity")
            observation.check((try? Data(contentsOf: part)) == partBytes && (try? Data(contentsOf: sidecar)) == bytes,
                              "Read-only lookup must not delete or rewrite partial state")
        }

        await run("directory_read_error_is_not_masked") { observation in
            let (_, part, sidecar) = try urls(observation.name)
            try partBytes.write(to: part)
            try manager.createDirectory(at: sidecar, withIntermediateDirectories: false)
            let child = sidecar.appendingPathComponent("owned-marker.txt")
            try Data("preserve".utf8).write(to: child)
            var actualError: Error?
            do { try await OtzariaDatabaseDownloader().prepareDownloadState(release: release, partURL: part, sidecarURL: sidecar) }
            catch { actualError = error; observation.observe(error) }
            observation.check(actualError != nil && !(actualError is DecodingError), "Real filesystem read errors must propagate")
            observation.check((try? Data(contentsOf: part)) == partBytes, "Read failure must not invalidate partial bytes")
            observation.check((try? Data(contentsOf: child)) == Data("preserve".utf8), "Read failure must not remove the observed directory")
        }

        await run("non_directory_parent_write_error_is_not_masked") { observation in
            let (directory, part, _) = try urls(observation.name)
            let obstruction = directory.appendingPathComponent("not-a-directory")
            let marker = Data("retained obstruction".utf8)
            try marker.write(to: obstruction)
            let sidecar = obstruction.appendingPathComponent("metadata.json")
            var actualError: Error?
            do { try await OtzariaDatabaseDownloader().prepareDownloadState(release: release, partURL: part, sidecarURL: sidecar) }
            catch { actualError = error; observation.observe(error) }
            observation.check(actualError != nil && !(actualError is DecodingError), "Real filesystem write errors must propagate")
            observation.check((try? Data(contentsOf: obstruction)) == marker, "Write failure must not change another owned file")
            observation.check(!manager.fileExists(atPath: part.path), "Write failure must not claim downloaded data")
        }

        await run("valid_multipart_cache_keeps_original_validation") { observation in
            let (directory, _, sidecar) = try urls(observation.name)
            let archiveName = "seforim.db.zst"
            func asset(_ id: Int64, _ name: String, _ count: Int64) -> OtzariaLibraryRelease.Asset {
                .init(id: id, name: name,
                      downloadURL: URL(string: "https://github.com/Otzaria/SeforimLibrary/releases/download/" + tag + "/" + name)!,
                      compressedSize: count, digest: digest, updatedAt: nil)
            }
            let manifest = asset(301, archiveName + ".manifest.json", 256)
            let parts = [asset(302, archiveName + ".part-000", 64), asset(303, archiveName + ".part-001", 64)]
            let multi = OtzariaLibraryRelease(id: 101, tag: tag, asset: manifest,
                multipart: .init(manifest: manifest, archiveName: archiveName, compressedSize: 128, digest: digest, parts: parts))
            let top = OtzariaDownloadResumeMetadata(release: multi)
            try OtzariaDatabaseDownloader.writeMetadata(top, to: sidecar)
            let partRoot = directory.appendingPathComponent(OtzariaDatabaseDownloader.multipartDirectoryName)
                .appendingPathComponent("part-000")
            try manager.createDirectory(at: partRoot, withIntermediateDirectories: true)
            let firstRelease = OtzariaLibraryRelease(id: multi.id, tag: multi.tag, asset: parts[0])
            var firstMetadata = OtzariaDownloadResumeMetadata(release: firstRelease, downloadedBytes: Int64(partBytes.count))
            firstMetadata.etag = "\"owned-part\""
            try partBytes.write(to: partRoot.appendingPathComponent(OtzariaDatabaseDownloader.partFileName))
            try OtzariaDatabaseDownloader.writeMetadata(firstMetadata,
                to: partRoot.appendingPathComponent(OtzariaDatabaseDownloader.sidecarFileName))
            let before = try Data(contentsOf: sidecar)
            let result = try OtzariaDatabaseDownloader.resumableProductionRelease(workspaceURL: directory)
            observation.check(result == multi, "Original validated multipart identity must remain resumable")
            observation.check(OtzariaDatabaseDownloader.existingPartialSize(workspaceURL: directory, release: multi) == Int64(partBytes.count),
                              "Original part metadata and retained-byte accounting must remain exact")
            observation.check((try? Data(contentsOf: sidecar)) == before, "Multipart inspection must remain read-only")
        }

        let passed = cases.filter { $0["status"] as? String == "PASS" }.count
        let result: [String: Any] = [
            "status": passed == cases.count ? "PASS" : "FAIL", "total": cases.count,
            "passed": passed, "failed": cases.count - passed,
            "assertions": cases.reduce(0) { $0 + ($1["assertions"] as? Int ?? 0) }, "cases": cases,
            "scope": "ORIGINAL_METADATA_HELPERS_AND_REAL_FOUNDATION_DISPOSABLE_FILES",
            "http_requests": 0, "database_installs": 0, "rendered_ui": false,
            "profile_port": "UNUSED_INSTALLATION_MANIFEST_INITIALIZER_ONLY"
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
        if passed != cases.count { exit(1) }
    }
}
