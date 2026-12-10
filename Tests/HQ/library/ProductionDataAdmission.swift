import Foundation
import SQLite3

// Linux does not provide the app's UI localization API. This unused boundary
// fails if an error description is rendered; every policy declaration is original.
#if os(Linux)
extension String {
    init(localized value: String) {
        fatalError("UI localization is outside production data admission")
    }
}
#endif

private struct SchemaSnapshot: Codable, Sendable {
    let books: Int
    let schemaVersion: String
    let databaseVersion: String
    let queryOnly: Bool
    let sqliteReadOnly: Bool
    let splitContent: Bool
    let contentHash: Bool
    let versions: Bool
    let ranges: Bool
    let alternateTOC: Bool
    let diagnostics: [String]
}

private enum AdmissionFailure: Error {
    case failed(String)
}

@main
enum ProductionDataAdmission {
    static func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw AdmissionFailure.failed(message) }
    }

    static func main() async throws {
        let arguments = CommandLine.arguments
        try require(arguments.count == 4, "expected database, v40 plan, and v42 plan")
        let decoder = JSONDecoder()
        let old = try decoder.decode(OtzariaLibraryRelease.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
        let current = try decoder.decode(OtzariaLibraryRelease.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[3])))
        try require(current.id == 470805587 && current.tag == "v42-20261206004418", "current official release identity")
        try require(old.id == 455390662 && old.tag == "v40-20261123094345", "historical official release identity")
        try require(OtzariaDataProfileRegistry.activeIdentity.id == "production"
                    && OtzariaDataProfileRegistry.activeIdentity.version == 1
                    && OtzariaDataProfileRegistry.activeProfile == nil, "full production profile")

        let connection = try OtzariaSQLiteConnection.openReadOnly(url: URL(fileURLWithPath: arguments[1]))
        defer { connection.close() }
        let schema: SchemaSnapshot = try await connection.read { database in
            try OtzariaSchemaValidator.validate(database)
            let capabilities = try OtzariaDatabaseCapabilities(database: database)
            let count = try OtzariaSQLiteStatement(database: database, sql: "SELECT count(*) FROM book")
            try require(try count.step(), "book count row")
            let readMode = try OtzariaSQLiteStatement(database: database, sql: "PRAGMA query_only")
            try require(try readMode.step(), "read mode row")
            return SchemaSnapshot(
                books: count.columnInt(0),
                schemaVersion: capabilities.schemaMetadata["db_schema_version"] ?? "",
                databaseVersion: capabilities.schemaMetadata["db_version"] ?? "",
                queryOnly: readMode.columnInt(0) == 1,
                sqliteReadOnly: sqlite3_db_readonly(database, "main") == 1,
                splitContent: capabilities.hasSplitLineContent,
                contentHash: capabilities.hasColumn("contentHash", in: "book"),
                versions: capabilities.hasVersions, ranges: capabilities.hasLinkRanges,
                alternateTOC: capabilities.hasAlternateTOC, diagnostics: capabilities.diagnostics)
        }
        try require(schema.books == 8300 && schema.schemaVersion == "7" && schema.databaseVersion == "42", "actual current schema and catalogue")
        try require(schema.queryOnly && schema.sqliteReadOnly, "original connection remains read-only")
        try require(schema.splitContent && schema.contentHash && schema.versions
                    && schema.ranges && schema.alternateTOC && schema.diagnostics.isEmpty, "original v42 capabilities")

        try OtzariaLibraryUpdatePolicy.validateRelease(old)
        try OtzariaLibraryUpdatePolicy.validateRelease(current)
        let parts = try current.validatedMultipart()
        try require(parts?.parts.count == 2 && current.compressedSize == 2362063196, "current original multipart plan")
        try require(current.expectedSHA256 == "bb7d91b337237a7d52dc67ee14d83ddcf4ac16259df9a5bd21aa4591d0733115", "current compressed identity")
        let oldInstall = OtzariaDatabaseInstallationManifest(release: old, databaseFileSize: 4355063808)
        let currentInstall = OtzariaDatabaseInstallationManifest(release: current, databaseFileSize: 4623663104)
        try OtzariaLibraryUpdatePolicy.validateInstalled(oldInstall)
        try OtzariaLibraryUpdatePolicy.validateInstalled(currentInstall)
        try require(try OtzariaLibraryUpdatePolicy.isNewer(current, than: oldInstall), "original policy admits v40 to v42")
        try require(try !OtzariaLibraryUpdatePolicy.isNewer(old, than: currentInstall), "original policy rejects downgrade")
        try require(try !OtzariaLibraryUpdatePolicy.isNewer(current, than: currentInstall), "identical current plan is not an update")
        try require(current.downloadIdentity != old.downloadIdentity, "download identities remain distinct")
        var wrongProfile = currentInstall
        wrongProfile.profileID = "miniTest10"
        wrongProfile.profileVersion = 1
        var rejectedWrongProfile = false
        do {
            try OtzariaLibraryUpdatePolicy.validateInstalled(wrongProfile)
        } catch OtzariaLibraryUpdatePolicy.UpdateError.unverifiedInstallation {
            rejectedWrongProfile = true
        }
        try require(rejectedWrongProfile, "test profile cannot be accepted as production")
        let data = try JSONEncoder().encode(currentInstall)
        let restored = try JSONDecoder().decode(OtzariaDatabaseInstallationManifest.self, from: data)
        try require(restored == currentInstall && restored.hasValidProductionArchiveIdentity, "manifest roundtrip preserves exact current identity")
        let report: [String: Any] = [
            "status": "PASS", "scope": "ORIGINAL_SCHEMA_PROFILE_AND_UPDATE_MODEL_ADMISSION",
            "schema": try JSONSerialization.jsonObject(with: JSONEncoder().encode(schema)),
            "old_release": old.tag, "current_release": current.tag,
            "forward_update": true, "downgrade_not_admitted": true,
            "same_release_not_update": true, "wrong_profile_rejected": true,
            "manifest_roundtrip_exact": true, "database_installs": 0,
            "release_client_network_or_parser_executed": false,
            "full_quick_check_reexecuted": false, "user_data_opened": false,
            "input_boundary": "Official live metadata mapped to original DTO; in-memory installation manifests only",
            "localization_boundary": "FAIL_IF_CALLED_UNUSED_UI_INITIALIZER"
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted]), as: UTF8.self))
    }
}
