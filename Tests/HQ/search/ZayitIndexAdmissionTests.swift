import Foundation

@main
struct ZayitIndexAdmissionTests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let index = root.appendingPathComponent("zayit-search-index")
        try fm.createDirectory(at: index, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        for name in ["seforim.db", "lexical.db"] {
            try Data().write(to: root.appendingPathComponent(name))
        }
        let metadata = index.appendingPathComponent("zayit-index-metadata.json")
        func rejection(_ contents: String?) throws -> ZayitSearchDataValidator.Error {
            if let contents { try Data(contents.utf8).write(to: metadata) }
            do {
                _ = try ZayitSearchDataValidator.paths(in: root)
                fatalError("invalid index accepted")
            } catch let error as ZayitSearchDataValidator.Error {
                return error
            }
        }
        guard case .missing = try rejection(nil),
              case .incompatibleIndex = try rejection(#"{"schema_version":2}"#) else {
            fatalError("missing or old index misclassified")
        }
        for input in ["", "{", "{}", #"{"schema_version":"3"}"#,
                      #"{"schema_version":-1}"#, #"{"schema_version":4294967296}"#] {
            guard case .damagedIndex = try rejection(input) else {
                print("FAIL damaged metadata reported as an old schema")
                exit(1)
            }
        }
        try Data(#"{"schema_version":3}"#.utf8).write(to: metadata)
        _ = try ZayitSearchDataValidator.paths(in: root)
        print("PASS missing, incompatible, damaged and current index metadata")
    }
}
