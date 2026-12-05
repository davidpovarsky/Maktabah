#if !OTZARIA_SHARED_ZAYIT || (os(iOS) && OTZARIA_ORIGINAL_ZAYIT_AVAILABLE)
import Foundation

actor ZayitSearchRepository {
    private let engine = ZayitSearchEngineBridge()
    private(set) var configured = false

    func configure(paths: ZayitSearchDataPaths) throws {
        // A cancelled replacement must not close the currently usable engine.
        try Task.checkCancellation()
        // The bridge closes the previous native handle before opening its replacement.
        configured = false
        do {
            try engine.open(paths: paths)
            try Task.checkCancellation()
            configured = true
        } catch {
            reset()
            throw error
        }
    }

    /// Shared consumers enter only after Core acquired the original read lease.
    /// These synchronous actor methods cannot interleave open/query/close with
    /// another operation or retain native handles beyond the caller's lease.
    func validateReadOnly(paths: ZayitSearchDataPaths) throws {
        try Task.checkCancellation()
        defer { reset() }
        try configure(paths: paths)
        try Task.checkCancellation()
    }

    func searchReadOnly(paths: ZayitSearchDataPaths, query: String, near: UInt32,
                        offset: Int, limit: Int, filters: ZayitSearchFilters) throws -> ZayitSearchPage {
        try Task.checkCancellation()
        defer { reset() }
        try configure(paths: paths)
        try Task.checkCancellation()
        let page = try search(query: query, near: near, offset: offset, limit: limit, filters: filters)
        try Task.checkCancellation()
        return page
    }

    func reset() {
        engine.close()
        configured = false
    }

    func search(
        query: String,
        near: UInt32,
        offset: Int,
        limit: Int,
        filters: ZayitSearchFilters
    ) throws -> ZayitSearchPage {
        try Task.checkCancellation()
        let page = try engine.search(
            .init(query: query, near: near, limit: limit, offset: offset, filters: filters)
        )
        // The native call is synchronous; discard its result if cancellation arrived
        // while it was running, and avoid entering it for already-cancelled callers.
        try Task.checkCancellation()
        return page
    }
}

#endif
