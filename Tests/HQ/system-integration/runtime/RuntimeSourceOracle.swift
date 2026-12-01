import CryptoKit
import Foundation

/// Compile with the unchanged original Foundation-only files listed in the
/// preparer. SQL decoding is independent; normalization/projection is ORIGINAL.
@main enum RuntimeSourceOracle {
    private struct Input: Decodable {
        let backend: String
        let rawSource: String
        let translation: String?
        let mode: String
    }
    private struct Output: Encodable {
        let text: String
        let sourceSHA256: String
        let projectedText: String
        let projectedSHA256: String
        let rawSourceSHA256: String
    }
    static func main() throws {
        let input = try JSONDecoder().decode(Input.self, from: FileHandle.standardInput.readDataToEndOfFile())
        guard let mode = LibraryReaderTextMode(rawValue: input.mode),
              BackendID(rawValue: input.backend) != nil, input.rawSource.utf8.count <= 256 * 1_024 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let primary = input.backend == "otzaria" ? input.rawSource.otsariaPlainText : input.rawSource
        let text = LibraryPresentationPolicy.text(source: primary, translation: input.translation, mode: mode)
        let projected = LibraryStudyTextRanges.DirectionalProjection(text).text
        guard !text.isEmpty, text.utf8.count <= 65_536 else { throw CocoaError(.fileReadTooLarge) }
        func digest(_ value: String) -> String {
            SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        let output = Output(text: text, sourceSHA256: digest(text), projectedText: projected,
                            projectedSHA256: digest(projected), rawSourceSHA256: digest(input.rawSource))
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        FileHandle.standardOutput.write(try encoder.encode(output))
    }
}
