import Foundation
import SQLite3

struct LiveConfigurationProvider: ConfigurationProviding {
  var current: StorageConfiguration {
    .init(
      databaseFilesPath: fixtureCorePath, archiveFilesPath: fixtureCorePath, bookFilesPath: nil,
      userDataFolderURL: nil, isUsingBundleMode: true, bookIndexURL: nil)
  }
}
struct Muallif { let nama, info, namaLengkap: String }
extension DatabaseManager {
  func bookExists(id: Int) -> Bool { false }
  func isAuthorUsed(authorId: Int) -> Bool { false }
}
struct BookCacheCoordinator {
  static let shared = Self()
  func closeArchiveConnections(archiveIds: Set<Int>) {}
}
struct ArchiveConnectionPool {
  static let shared = Self()
  func suspend(archiveIds: Set<Int>) {}
  func resume(archiveIds: Set<Int>) {}
}
enum ArchiveError: Error {
  case databasePathNotAvailable
  case fileNotReadable(path: String)
}
extension Logger { static let db = Log() }
extension Logger.Log { func error(_ m: Logger.Message) {} }
extension Logger.Message.StringInterpolation { mutating func appendInterpolation<T>(_ t: T) {} }
extension String {
  func cleaningLineBreaks() -> String { self }
  func stripSpanTags() -> String { self }
  func stemArabicLight10() -> String { self }
}
extension OpaquePointer {
  func columnTextOrDecompressedBlob(_ idx: Int32) -> String? { fatalError() }
}
extension UserDefaults {
  func array(forKey: String) -> [Any]? { nil }
  func set(_ v: [Int], forKey: String) { fatalError() }
}
extension AppConfig { static let currentFtsVersion = 1 }
extension FileManager {
  func isNonEmptyFile(atPath p: String) -> Bool { fileExists(atPath: p) }
  func removeDatabaseAndSidecars(at u: URL) { try? removeItem(at: u) }
  func removeDatabaseAndSidecars(atPath p: String) { try? removeItem(atPath: p) }
  func removeDatabaseSidecars(atPath p: String) {}
}
func autoreleasepool<T>(_ work: () throws -> T) rethrows -> T { try work() }
