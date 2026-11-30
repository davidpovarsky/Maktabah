import Foundation

enum SpotlightLibraryStorage {
    /// Both targets resolve the same established app-specific App Group. A
    /// missing entitlement must never create a private, divergent fallback.
    static func databaseURL() throws -> URL {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: ITorahSharedContainer.chavrusaTextAppGroupIdentifier
        ) else { throw SpotlightLibraryError.cacheUnavailable }
        return container.appendingPathComponent("LibrarySpotlight", isDirectory: true)
            .appendingPathComponent("projection-v1.sqlite")
    }
}
