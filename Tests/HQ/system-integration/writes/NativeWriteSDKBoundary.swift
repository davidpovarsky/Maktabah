import Foundation
import MaktabahBackgroundCore
import OSLog
import OtzariaActionCore
import SwiftUI
import UIKit

// COMPILE-ONLY boundary declarations for original app owners and generated
// resource accessors. These methods trap if executed. This gate proves SDK /
// Swift 6 signatures, not source-provider, preferences, resources or hosted UI
// behavior. The actual SQL/repository transaction has a separate runtime gate.
extension Logger {
    static let annotations = Logger(subsystem: "org.otzaria.native-write-sdk", category: "annotations")
}
enum ITorahSharedContainer {
    static let chavrusaTextAppGroupIdentifier = "group.com.davidpovarsky.chavrusatext"
}
enum BackendCoordinator { static let selectionDefaultsKey = "library.selectedBackend" }
@MainActor final class MaktabahBackgroundLibraryService {
    static let shared = MaktabahBackgroundLibraryService()
    func preparedExecutor(for backend: BackendID) async throws -> ActionExecutor { fatalError() }
    func work(for reference: ActionWorkRef) async throws -> LibraryWork { fatalError() }
    func textPreview(at locator: TextLocator, maximumSegments: Int = 32) async throws -> MaktabahBackgroundTextPreview { fatalError() }
    func sourceText(at locator: ActionTextRef, maximumSegments: Int = 32) async throws -> ActionSourceTextSection { fatalError() }
    func books(matching text: String, backend: BackendID, limit: Int = 25) async throws -> [LibraryWork] { fatalError() }
    func books(in backend: BackendID, offset: Int = 0, limit: Int = 25) async throws -> [LibraryWork] { fatalError() }
    func resolveReference(_ text: String, backend: BackendID) async throws -> [BackgroundResolvedLocation] { fatalError() }
}
struct MaktabahBackgroundTextPreview: Sendable {
    let section: LibraryTextSection
    let isTruncated: Bool
    let totalSegments: Int
}
final class AnnotationStore: Sendable {
    static let shared = AnnotationStore()
    func reloadAfterExternalChanges() { fatalError() }
}
struct LibraryDataManager: Sendable {
    struct Book { let book: String }
    static let shared = Self()
    func getBook(_ ids: [Int]) -> [Book] { fatalError() }
}
struct AnnotationManager: Sendable {}
struct AnnotationCoordinator {
    func makeAnnotation(text: String, range: NSRange, color: PlatformColor, bkId: Int, contentId: Int,
                        page: Int, part: Int, diacriticsText: String?, showHarakat: Bool,
                        mode: AnnotationMode = .highlight, backendLocator: TextLocator? = nil) throws -> Annotation { fatalError() }
}
enum AnnotationLocalEditorPersistence {
    static func requirePlainWrite(database: SQLiteDatabase, annotationID: Int64, originalRecordID: String?) throws { fatalError() }
}
enum AnnotationOriginalTagBodyProjection {
    static func refresh(database: SQLiteDatabase, annotationID: Int64, recordID: String?,
                        digest: any AnnotationExchangeDigesting) throws { fatalError() }
}
extension Array {
    func chunked(into count: Int) -> [[Element]] { fatalError() }
}
extension String {
    func convertToArabicDigits() -> String { fatalError() }
    // Unrelated search helpers called by StringExt, which supplies the original
    // paragraph direction helper used by the real editor. Never run here.
    var containsHebrewCharacters: Bool { fatalError() }
    func findHebrewMatchingRanges(keywords: [String]) -> [NSRange] { fatalError() }
    func findArabicMatchingRanges(keywords: [String]) -> [NSRange] { fatalError() }
}
extension UserDefaults {
    var recentHighlightColors: [UIColor] { fatalError() }
    var recentUnderlineColors: [UIColor] { fatalError() }
}
// Xcode derives these accessors from the unchanged original catalogs/assets.
extension LocalizedStringResource {
    enum Annotation {
        static var editAnnotation: LocalizedStringResource { "Edit Annotation" }
    }
}
extension UIColor {
    static var bgSepia: UIColor { fatalError() }
    static var bgSepiaDark: UIColor { fatalError() }
}
extension Color {
    static var iosTint: Color { fatalError() }
}
