import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Compiles with the complete production Coordinator file on macOS. No copy of
/// the retention implementation or Hanlin producer is substituted in this test.
@main
enum OtzariaMiniAppsAttachmentRetentionChecks {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw NSError(domain: "Pass an owned, unused fixture directory", code: 1)
        }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let fm = FileManager.default
        guard !fm.fileExists(atPath: root.path) else {
            throw NSError(domain: "Preserve prior fixture directories", code: 1)
        }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("source.bin")
        let destination = root.appendingPathComponent("retained.bin")
        var passed = 0
        func check(_ value: Bool, _ name: String) throws {
            guard value else { throw NSError(domain: name, code: 1) }
            passed += 1
            print("PASS " + name)
        }
        func noTemporaryFiles() throws -> Bool {
            try fm.contentsOfDirectory(atPath: root.path).allSatisfy { !$0.hasPrefix(".miniapps-") }
        }
        func rejects(_ input: URL, destination: URL) throws -> Bool {
            do {
                try OtzariaMiniAppsAttachmentRetention.copy(from: input, to: destination)
                return false
            } catch {
                return try noTemporaryFiles()
            }
        }

        // Exceeds the unrelated native-editor 8 MiB contract. Plain Hanlin
        // attachments retain their original unrestricted size semantics.
        let chunk = Data((0..<(64 * 1024)).map { UInt8(truncatingIfNeeded: $0) })
        guard fm.createFile(atPath: source.path, contents: nil) else {
            throw NSError(domain: "Create source fixture", code: 1)
        }
        let output = try FileHandle(forWritingTo: source)
        for _ in 0..<1024 { try output.write(contentsOf: chunk) }
        try output.write(contentsOf: chunk.prefix(37))
        try output.close()
        try OtzariaMiniAppsAttachmentRetention.copy(from: source, to: destination)
        let retained = try FileHandle(forReadingFrom: destination)
        var exact = true
        for _ in 0..<1024 {
            if try retained.read(upToCount: chunk.count) != chunk { exact = false; break }
        }
        let tail = try retained.read(upToCount: 37)
        let atEnd = (try retained.read(upToCount: 1) ?? Data()).isEmpty
        exact = exact && tail == chunk.prefix(37) && atEnd
        try retained.close()
        try check(exact && (try noTemporaryFiles()), "64_MiB_binary_and_tail_are_retained_byte_exactly")

        let empty = root.appendingPathComponent("empty.bin")
        try Data().write(to: empty)
        let emptyDestination = root.appendingPathComponent("empty-retained.bin")
        try OtzariaMiniAppsAttachmentRetention.copy(from: empty, to: emptyDestination)
        try check(try Data(contentsOf: emptyDestination).isEmpty, "empty_attachment_is_retained")

        let small = root.appendingPathComponent("small.bin")
        let expected = Data([0, 255, 128, 0, 10, 13, 42])
        try expected.write(to: small)
        try OtzariaMiniAppsAttachmentRetention.copy(from: small, to: destination)
        try check(try Data(contentsOf: destination) == expected && noTemporaryFiles(),
                  "replacement_publishes_complete_new_bytes")

        let link = root.appendingPathComponent("link.bin")
        try fm.createSymbolicLink(at: link, withDestinationURL: source)
        try check(try rejects(link, destination: destination)
            && Data(contentsOf: destination) == expected, "symbolic_link_input_preserves_prior_retention")

        try check(try rejects(root, destination: destination)
            && Data(contentsOf: destination) == expected, "directory_input_preserves_prior_retention")

        let fifo = root.appendingPathComponent("pipe")
        guard mkfifo(fifo.path, S_IRUSR | S_IWUSR) == 0 else { throw POSIXError(.EIO) }
        try check(try rejects(fifo, destination: destination)
            && Data(contentsOf: destination) == expected, "fifo_input_is_rejected_without_waiting_for_a_writer")

        let missing = root.appendingPathComponent("missing.bin")
        try check(try rejects(missing, destination: destination)
            && Data(contentsOf: destination) == expected, "missing_input_preserves_prior_retention")

        let directory = root.appendingPathComponent("destination-directory", isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        let marker = directory.appendingPathComponent("existing.bin")
        try expected.write(to: marker)
        try check(try rejects(small, destination: directory)
            && Data(contentsOf: marker) == expected, "failed_publication_removes_only_its_temporary_file")

        try check(try rejects(URL(string: "https://example.invalid/attachment")!, destination: destination)
            && Data(contentsOf: destination) == expected, "non_file_source_cannot_change_retention")

        print("RESULT \(passed) PASS / 0 FAIL")
    }
}
