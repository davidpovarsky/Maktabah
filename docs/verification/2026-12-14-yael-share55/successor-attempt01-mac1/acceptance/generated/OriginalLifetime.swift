import Foundation
import Synchronization

enum AnnotationLocalEditorError: Error, Sendable, Equatable {
    case noConnection, retired, busy, wrongOwner, wrongProfile, missingAnnotation
    case unsupportedBody, unsupportedEnvelope, staleBody, pendingDeletion
    case invalidPreview, invalidIntent, corruptRecord
}

/// A synchronous, one-way lifetime. Retirement performs no I/O or client
/// callbacks. The optional closed SDK link invalidates its exact native token
/// before this lock is released; that SDK entry schedules observer delivery
/// separately. It never reenters a Host lifetime, repository or SQLite lock.
/// Reopening the same file cannot revive a retired editor.
final class AnnotationLocalEditorLifetime: Sendable {
    private struct State: Sendable {
        var retired = false
        #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        struct NativeImportLink: Sendable {
            weak var source: AnytypeOriginalAnnotationImportSourceLifetime?
        }
        var nativeImports: [NativeImportLink] = []
        struct LocalAnnotationLink: Sendable {
            weak var source: AnytypeOriginalEditorLocalAnnotationSourceLifetime?
        }
        var localAnnotations: [LocalAnnotationLink] = []
        struct NativeBackfillLink: Sendable {
            weak var source: AnytypeOriginalEditorLocalAnnotationBatchSourceLifetime?
        }
        var nativeBackfills: [NativeBackfillLink] = []
        #endif
    }
    private let state = Mutex(State())

    func retire() {
        #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        let retained = state.withLock { value -> (
            [AnytypeOriginalAnnotationImportSourceLifetime],
            [AnytypeOriginalEditorLocalAnnotationSourceLifetime],
            [AnytypeOriginalEditorLocalAnnotationBatchSourceLifetime]
        ) in
            guard !value.retired else { return ([], [], []) }
            value.retired = true
            let imports = value.nativeImports.compactMap { $0.source }
            let annotations = value.localAnnotations.compactMap { $0.source }
            let backfills = value.nativeBackfills.compactMap { $0.source }
            value.nativeImports.removeAll()
            value.localAnnotations.removeAll()
            value.nativeBackfills.removeAll()
            for source in imports { source.retire() }
            for source in annotations { source.retire() }
            for source in backfills { source.retire() }
            return (imports, annotations, backfills)
        }
        // A last strong release/deinit must occur outside this Host lock too.
        withExtendedLifetime(retained) {}
        #else
        state.withLock { $0.retired = true }
        #endif
    }

    var isCurrent: Bool { state.withLock { !$0.retired } }
    func requireCurrent() throws {
        guard isCurrent else { throw AnnotationLocalEditorError.retired }
    }

    /// Internal DB completion boundary. Callers must already own their original
    /// SQLite lock and must not reenter this lifetime from body.
    func withCurrent<Value>(_ body: () throws -> Value) throws -> Value {
        try state.withLock { value in
            guard !value.retired else { throw AnnotationLocalEditorError.retired }
            return try body()
        }
    }

    #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
    /// Called only for a newly prepared exact saved-row owner, outside every
    /// Host transaction/repository lock. There is no arbitrary observer closure.
    /// An already retired parent also retires the incoming SDK token before
    /// returning; separate parent registrations therefore have no admission gap.
    func bindNativeImportRetirement(_ source: AnytypeOriginalAnnotationImportSourceLifetime) throws {
        let retained = try state.withLock { value in
            guard !value.retired, source.isCurrent else {
                source.retire()
                throw AnnotationLocalEditorError.retired
            }
            let sources = value.nativeImports.compactMap { $0.source }
            value.nativeImports = sources.map { .init(source: $0) }
            if !sources.contains(where: { $0 === source }) {
                value.nativeImports.append(.init(source: source))
            }
            return sources
        }
        withExtendedLifetime(retained) {}
    }

    /// The local-only native editor has the same synchronous retirement fence
    /// as an explicit import. Its SDK token cannot outlive this original owner.
    func bindLocalAnnotationRetirement(_ source: AnytypeOriginalEditorLocalAnnotationSourceLifetime) throws {
        let retained = try state.withLock { value in
            guard !value.retired, source.isCurrent else {
                source.retire()
                throw AnnotationLocalEditorError.retired
            }
            let sources = value.localAnnotations.compactMap { $0.source }
            value.localAnnotations = sources.map { .init(source: $0) }
            if !sources.contains(where: { $0 === source }) {
                value.localAnnotations.append(.init(source: source))
            }
            return sources
        }
        withExtendedLifetime(retained) {}
    }

    /// The bounded Backfill run must retire with BOTH its run owner and the
    /// captured original DB connection before native GCD admission can occur.
    /// The SDK token marks itself unavailable synchronously and defers observers.
    func bindNativeBackfillRetirement(_ source: AnytypeOriginalEditorLocalAnnotationBatchSourceLifetime) throws {
        let retained = try state.withLock { value in
            guard !value.retired, source.isCurrent else {
                source.retire()
                throw AnnotationLocalEditorError.retired
            }
            let sources = value.nativeBackfills.compactMap { $0.source }
            value.nativeBackfills = sources.map { .init(source: $0) }
            if !sources.contains(where: { $0 === source }) {
                value.nativeBackfills.append(.init(source: source))
            }
            return sources
        }
        withExtendedLifetime(retained) {}
    }
    #endif
}
