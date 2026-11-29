import Foundation
import OtzariaUIRouting

/// Tracks the one ORIGINAL Library query setter and its existing debounced
/// search. It owns no filtering algorithm, catalog, task, or navigation grant.
@MainActor public final class NativeLibraryQueryPublication {
    @MainActor public final class Witness {
        fileprivate enum Phase { case retained, armedBase, settingBase, armed, setting, needsScopeFilter, waiting, filtering, finishing, settled, retired }
        fileprivate weak var owner: NativeLibraryQueryPublication?
        fileprivate let original: String
        fileprivate let requested: String
        fileprivate let base: [ObjectIdentifier]?
        fileprivate var phase = Phase.retained
        fileprivate var search: UUID?
        fileprivate var categories = 0
        fileprivate let changed: @MainActor () -> Void

        fileprivate init(owner: NativeLibraryQueryPublication, original: String, requested: String,
                         base: [ObjectIdentifier]?, changed: @escaping @MainActor () -> Void) {
            self.owner = owner; self.original = original; self.requested = requested; self.base = base; self.changed = changed
        }
        public var isSettled: Bool { owner?.active === self && phase == .settled }
        public func validate(actual: String) throws {
            guard owner?.active === self else { throw Self.stale() }
            let expected: String
            switch phase {
            case .retained: expected = original
            case .waiting, .finishing, .settled: expected = requested
            default: throw Self.stale()
            }
            guard actual.utf8.elementsEqual(expected.utf8) else { retire(); throw Self.stale() }
        }
        public func retire() {
            guard phase != .retired else { return }
            phase = .retired
            changed()
        }
        fileprivate static func stale() -> UIRouteError {
            UIRouteError(.staleState, "native_library_query_publication_changed")
        }
    }

    private weak var active: Witness?
    public private(set) var baseRevision: UInt64? = 0
    public private(set) var rootRevision: UInt64? = 0
    public init() {}

    public func retain(original: String, requested: String, base: [ObjectIdentifier]? = nil,
                       changed: @escaping @MainActor () -> Void) throws -> Witness {
        guard baseRevision != nil, rootRevision != nil, active == nil || active?.phase == .retired else {
            active?.retire()
            throw Witness.stale()
        }
        let value = Witness(owner: self, original: original, requested: requested, base: base, changed: changed)
        active = value
        return value
    }

    /// Consumed before calling the original setter. Nested assignment, an equal
    /// foreign setter, or a query changing away and back permanently retires it.
    public func assign(_ value: Witness, write: @MainActor () -> Void) throws {
        guard active === value, value.phase == .retained else {
            active?.retire(); value.retire(); throw Witness.stale()
        }
        value.phase = value.base == nil ? .armed : .armedBase
        write()
        guard active === value, value.phase == .waiting || value.phase == .settled else {
            value.retire(); throw Witness.stale()
        }
    }

    public func rootsWillSet() {
        Self.advance(&rootRevision)
        active?.retire()
    }
    public func baseWillSet(_ value: [ObjectIdentifier]) {
        Self.advance(&baseRevision)
        guard let source = active else { return }
        guard baseRevision != nil, source.phase == .armedBase, source.base == value else {
            source.retire(); return
        }
        source.phase = .settingBase
    }
    public func baseDidSet(_ value: [ObjectIdentifier]) {
        guard let source = active else { return }
        guard source.phase == .settingBase, source.base == value else { source.retire(); return }
        source.phase = .armed
    }
    /// A changed category base with equal query uses the original synchronous
    /// performSearch path, since its ordinary equal-query setter has no task.
    public func scopeWillApply() {
        guard let source = active else { return }
        guard source.phase == .needsScopeFilter, source.base != nil, source.search == nil else {
            source.retire(); return
        }
        source.phase = .filtering
    }
    public func scopeDidApply() {
        guard let source = active else { return }
        guard source.phase == .filtering, source.base != nil, source.search == nil, source.categories == 1 else {
            source.retire(); return
        }
        source.phase = .settled
    }
    private static func advance(_ value: inout UInt64?) {
        guard let current = value else { return }
        value = current == .max ? nil : current + 1
    }

    public func queryWillSet(_ value: String) {
        guard let source = active else { return }
        guard source.phase == .armed, value.utf8.elementsEqual(source.requested.utf8) else {
            source.retire(); return
        }
        source.phase = .setting
    }

    public func queryDidSet(_ actual: String) {
        guard let source = active else { return }
        guard source.phase == .setting, actual.utf8.elementsEqual(source.requested.utf8) else {
            source.retire(); return
        }
        let changes = source.original != source.requested
        guard changes == (source.search != nil) else { source.retire(); return }
        source.phase = changes ? .waiting : (source.base == nil ? .settled : .needsScopeFilter)
    }

    public func searchStarted(_ token: UUID) {
        guard let source = active else { return }
        guard source.phase == .setting, source.search == nil,
              source.original != source.requested else {
            source.retire(); return
        }
        source.search = token
    }

    /// These paired hooks surround only the pre-existing performSearch call.
    /// They never suppress or retry that call, even when the proof is retired.
    public func searchWillApply(_ token: UUID) {
        guard let source = active else { return }
        guard source.phase == .waiting, source.search == token else { source.retire(); return }
        source.phase = .filtering
    }
    public func categoriesWillPublish() {
        guard let source = active else { return }
        guard source.phase == .filtering, source.categories == 0 else { source.retire(); return }
        source.categories += 1
    }
    public func searchDidApply(_ token: UUID) {
        guard let source = active else { return }
        guard source.phase == .filtering, source.search == token, source.categories == 1 else {
            source.retire(); return
        }
        source.phase = .finishing
    }
    public func searchFinished(_ token: UUID) {
        guard let source = active else { return }
        guard source.phase == .finishing, source.search == token else { source.retire(); return }
        source.phase = .settled
        source.changed()
    }
    public func invalidate() { active?.retire() }
}
