import Foundation
import OSLog

#if !MAKTABAH_EXTENSION
enum MaktabahSystemStartup {
    /// Prepares the original downloaded corpus without launching its React host.
    /// A source-specific failure is reported by that source's normal readiness
    /// path; it must not prevent reading an unrelated, healthy library.
    static func prepareLibraryStorage() {
        do {
            try SefariaEmbeddedSharedStorage.prepareForRuntime()
        } catch {
            Logger.app.error("Shared library preparation remains pending: \(error.localizedDescription, privacy: .public)")
        }
    }
}
#endif
