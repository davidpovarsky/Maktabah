import Foundation

// SQLiteDatabase's unrelated compressed-corpus helper references Zstd. These
// tests compile the complete original SQLite owner but never read compressed
// corpus rows; entering that boundary is a test failure, not a fake decoder.
enum ZstdDecompressor {
    static func decompressData(from pointer: UnsafeRawBufferPointer?) -> String {
        preconditionFailure("Shared user-data tests must not enter corpus decompression")
    }
}
