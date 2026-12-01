import Foundation
import SQLite3

@main
@MainActor
enum FullV40StorageCompatibility {
    static func emit(_ value: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([0x0A]))
    }

    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw NSError(domain: "FullV40StorageCompatibility", code: 1)
        }
        let database = URL(fileURLWithPath: CommandLine.arguments[1])
        let manifest = database.deletingLastPathComponent()
            .appendingPathComponent("seforim-installation.json")
        let fileManager = FileManager.default
        let size = (try fileManager.attributesOfItem(atPath: database.path)[.size] as? NSNumber)?.int64Value
        guard size == 4_355_063_808,
              !fileManager.fileExists(atPath: manifest.path) else {
            throw NSError(domain: "FullV40StorageCompatibility", code: 2)
        }

        var passed = 0
        var failed = 0
        func check(_ name: String, _ body: () -> Bool) throws {
            let started = Date()
            let valid = body()
            if valid { passed += 1 } else { failed += 1 }
            try emit([
                "case": name,
                "status": valid ? "PASS" : "FAIL",
                "elapsed_seconds": Date().timeIntervalSince(started),
                "scope": "actual-original-full-v40-legacy-source-manifest-absent"
            ])
        }

        try check("full_v40_original_source_startup_validation") {
            ITorahSharedContainer.validateTrustedInstalledDatabaseForStartup(
                at: database, profileID: OtzariaDataProfileRegistry.productionID
            )
        }
        try check("full_v40_original_source_full_validation") {
            ITorahSharedContainer.isDatabaseValid(
                at: database, profileID: OtzariaDataProfileRegistry.productionID
            )
        }
        try emit([
            "passed": passed, "failed": failed, "skipped": 0,
            "database_bytes": size!,
            "sqlite_version": String(cString: sqlite3_libversion()),
            "original_installation_manifest_present": false,
            "app_installation": false, "native_ui": false,
            "index_engine_acceptance": false,
            "scope": "actual-original-full-v40-storage-source-compatibility"
        ])
        exit(failed == 0 ? 0 : 1)
    }
}
