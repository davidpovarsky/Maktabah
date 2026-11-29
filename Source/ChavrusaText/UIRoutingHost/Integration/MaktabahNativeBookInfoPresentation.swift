#if os(iOS)
import Foundation
import UIKit
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// One existing Library book -> the ORIGINAL MainView .sheet(item:) setter.
/// Catalog metadata, setter ownership and actual UIKit appearance are separate
/// proofs. This owner creates no view, loads no metadata and issues no grant.
@MainActor final class MaktabahNativeBookInfoPresentation: MaktabahNativeOriginalBookInformationCoverageOwner {
    typealias Record = NativeLibrarySelectionIntentService.Record
    typealias OriginalBook = MaktabahNativeLibrarySelectionBinding.OriginalBookInformationSource
    typealias Setter = MaktabahNativeBookInfoSetterPublication.Retained
    static let destination = NativeBookInfoIntentService.destination

    @MainActor private final class Sheet {
        weak var marker: MaktabahNativeBookInfoSheetMarker?
        weak var window: UIWindow?
        let token: UUID
        let attachment: UUID
        let viewID: UUID
        let book: BooksData
        var registered = false
        init(marker: MaktabahNativeBookInfoSheetMarker, attachment: UUID, window: UIWindow) {
            self.marker = marker; self.attachment = attachment; self.window = window
            token = marker.token; viewID = marker.viewID; book = marker.book
        }
        func matches(_ marker: MaktabahNativeBookInfoSheetMarker, attachment: UUID) -> Bool {
            self.marker === marker && self.attachment == attachment
                && token == marker.token && viewID == marker.viewID && book === marker.book
        }
    }
    @MainActor private final class Source {
        let requestID: UUID
        let original: OriginalBook
        let setter: Setter
        let window: MaktabahNativeWindowObservation
        let validateForeign: @MainActor () throws -> Void
        let lifetime: UUID
        var child: Sheet?
        var applied = false
        var valid = true
        init(original: OriginalBook, setter: Setter, window: MaktabahNativeWindowObservation,
             lifetime: UUID, validateForeign: @escaping @MainActor () throws -> Void) {
            requestID = original.requestID; self.original = original; self.setter = setter
            self.window = window; self.lifetime = lifetime; self.validateForeign = validateForeign
        }
        func invalidate() {
            guard valid else { return }
            valid = false
            setter.retire(); original.retire()
        }
    }
    @MainActor private final class Pending {
        enum Phase { case ready, applying, applied, reporting }
        let source: Source
        let validate: @MainActor () throws -> Void
        var phase = Phase.ready
        init(source: Source, validate: @escaping @MainActor () throws -> Void) {
            self.source = source; self.validate = validate
        }
    }

    private let sceneID: UIStableID
    private weak var manager: iOSNavigationManager?
    private weak var library: MaktabahNativeLibrarySelectionBinding?
    private let retainWindow: @MainActor () throws -> MaktabahNativeWindowObservation
    private let retainForeign: @MainActor (Setter, MaktabahNativeWindowObservation) throws -> (@MainActor () throws -> Void)
    private let windowReady: @MainActor () -> Bool
    private var retained: Source?
    private var completed: Source?
    private var pending: Pending?
    private var sheet: Sheet?
    private var capturing: UUID?
    private var capturingSetter: Setter?
    private var capturingWindow: MaktabahNativeWindowObservation?
    private var lifetime = UUID()
    private var mounted = true
    private var retiring = false
    private var attaching = false
    private var checkingSource = false
    private var checkingPending = false
    private var readingMetadata = false
    private var changed: @MainActor () -> Void = {}
    private var invalidated: @MainActor () -> Void = {}

    init(sceneID: UIStableID, manager: iOSNavigationManager,
         library: MaktabahNativeLibrarySelectionBinding,
         retainWindow: @escaping @MainActor () throws -> MaktabahNativeWindowObservation,
         retainForeign: @escaping @MainActor (Setter, MaktabahNativeWindowObservation) throws -> (@MainActor () throws -> Void),
         windowReady: @escaping @MainActor () -> Bool) {
        self.sceneID = sceneID; self.manager = manager; self.library = library
        self.retainWindow = retainWindow; self.retainForeign = retainForeign; self.windowReady = windowReady
    }
    func install(changed: @escaping @MainActor () -> Void, invalidated: @escaping @MainActor () -> Void) {
        self.changed = changed; self.invalidated = invalidated
    }
    var isAvailable: Bool {
        guard mounted, !retiring, !readingMetadata, sheet == nil, let manager, let library else { return false }
        readingMetadata = true; defer { readingMetadata = false }
        let revision = lifetime
        let available = library.isAvailable
        let book = manager.selectedBookForInfo
        return mounted && !retiring && lifetime == revision && self.manager === manager
            && self.library === library && sheet == nil && book == nil && available
    }
    var isRequestedOrMounted: Bool {
        // Unrelated routing must remain blocked by the real ordinary sheet as
        // well as by this command's pending presentation, including transitions.
        sheet != nil || manager?.selectedBookForInfo != nil
    }

    /// Resolve only the SAME already-cached Library entry, before the first
    /// foreground/Core await. The pre-row publication handoff rejects an Info
    /// nil -> book -> nil event inside the Library's original getter chain.
    func retain(record: Record, requestID: UUID) throws {
        guard mounted, !retiring, capturing == nil, retained == nil, pending == nil,
              let manager, let library, record.sceneID == sceneID,
              record.reference.kind == .book else { throw Self.stale() }
        capturing = requestID
        defer {
            if capturing == requestID { capturing = nil; capturingSetter = nil; capturingWindow = nil }
        }
        clearCompletedProof()
        let revision = lifetime
        let publication = manager.nativeBookInfoSetterPublication
        guard let publicationRevision = publication.revision, publicationRevision < .max else { throw Self.stale() }
        var original: OriginalBook?
        var setter: Setter?
        do {
            guard isAvailable else { throw Self.unavailable() }
            let book = try library.captureOriginalBookInformationSource(record: record, requestID: requestID)
            original = book
            try requireCapture(requestID, lifetime: revision, manager: manager, library: library)
            guard manager.nativeBookInfoSetterPublication === publication,
                  publication.revision == publicationRevision else { throw Self.stale() }
            let window = try retainWindow()
            let actualWindow = try window.validate()
            try requireCapture(requestID, lifetime: revision, manager: manager, library: library)
            guard book.originalController?.viewIfLoaded?.window === actualWindow,
                  manager.nativeBookInfoSetterPublication === publication,
                  publication.revision == publicationRevision else { throw Self.stale() }
            let actualSetter = try publication.retainEmpty(manager: manager, book: book.book, requestID: requestID)
            setter = actualSetter
            try requireCapture(requestID, lifetime: revision, manager: manager, library: library)
            guard manager.nativeBookInfoSetterPublication === publication,
                  publication.revision == publicationRevision else { throw Self.stale() }
            try actualSetter.validate()
            capturingSetter = actualSetter; capturingWindow = window
            let foreign = try retainForeign(actualSetter, window)
            try requireCapture(requestID, lifetime: revision, manager: manager, library: library)
            guard publication.revision == publicationRevision else { throw Self.stale() }
            try actualSetter.validate(); try book.validate(); _ = try window.validate()
            try requireCapture(requestID, lifetime: revision, manager: manager, library: library)
            let source = Source(original: book, setter: actualSetter, window: window,
                                lifetime: revision, validateForeign: foreign)
            retained = source
            try validate(source)
        } catch {
            setter?.retire(); original?.retire(); retire(); throw error
        }
    }
    func validateSource(requestID: UUID) throws {
        guard let source = source(for: requestID) else { throw Self.stale() }
        try validate(source)
    }
    /// Exact nonrecursive join for Session's typed foreign-source capture. It
    /// checks ownership of the proof objects, never their getters or effects.
    /// A replacement owner cannot borrow a retained proof from an old owner.
    func ownsOriginalSource(setter: Setter, window: MaktabahNativeWindowObservation) -> Bool {
        guard mounted, !retiring else { return false }
        if capturing == setter.requestID, capturingSetter === setter, capturingWindow === window,
           retained == nil, pending == nil { return true }
        guard let source = source(for: setter.requestID), source.valid,
              source.lifetime == lifetime else { return false }
        return source.setter === setter && source.window === window
    }
    func selectedItem(requestID: UUID) throws -> UIStableID {
        guard let source = source(for: requestID) else { throw Self.stale() }
        try validate(source); return source.original.record.itemID
    }
    func begin(requestID: UUID, validate: @escaping @MainActor () throws -> Void) throws {
        guard pending == nil, let source = retained, source.requestID == requestID else { throw Self.stale() }
        let value = Pending(source: source, validate: validate)
        pending = value
        do {
            try check(value, phase: .ready); try requireOriginalLibrary(source)
            try check(value, phase: .ready)
        } catch { retire(); throw error }
    }
    func apply(requestID: UUID) throws {
        guard let value = pending, retained === value.source, value.source.requestID == requestID,
              value.phase == .ready else { throw Self.stale() }
        value.phase = .applying // consume BEFORE original source/admission callbacks
        do {
            try check(value, phase: .applying); try requireOriginalLibrary(value.source)
            try check(value, phase: .applying)
            try value.source.original.armOwnSheetCoverage(owner: self)
            try check(value, phase: .applying)
            try value.source.setter.apply { [weak self, weak value] in
                guard let self, let value else { throw Self.stale() }
                try self.check(value, phase: .applying)
            }
            guard pending === value, retained === value.source, value.phase == .applying,
                  value.source.setter.isApplied else { throw Self.stale() }
            value.source.applied = true; value.phase = .applied
            try check(value, phase: .applied)
            changed()
            try check(value, phase: .applied)
        } catch { retire(); throw error }
    }

    /// Read-only continuation of this EXACT effect. A merely begun command is
    /// never enough. During the setter's final callback its fixed call has
    /// already returned and Retained.isApplied independently proves that fact.
    func isContinuingAppliedRequest(requestID: UUID) -> Bool {
        guard mounted, !retiring, let value = pending, retained === value.source,
              value.source.valid, value.source.lifetime == lifetime, value.source.requestID == requestID,
              value.phase == .applying || value.phase == .applied || value.phase == .reporting else { return false }
        return value.source.setter.isApplied
            && pending === value && retained === value.source && value.source.valid
    }
    func isShowingOriginalBook(_ book: BooksData) -> Bool {
        guard let source = pending?.source ?? completed, source.valid, source.applied,
              source.original.book === book, source.setter.isApplied else { return false }
        return (try? identity(source)) != nil
    }

    /// Called by the original Library controller AFTER consuming its own one
    /// coverage permit. It validates the same applied setter/source, not a
    /// counter-based exemption, a rediscovered book or a new effect grant.
    func validateOriginalLibraryCoverage(source original: OriginalBook) throws {
        guard let value = pending, value.source === retained, value.source.original === original,
              value.source.requestID == original.requestID,
              value.phase == .applying || value.phase == .applied || value.phase == .reporting,
              value.source.setter.isApplied else { throw Self.stale() }
        let phase = value.phase
        try check(value, phase: phase)
        guard value.source.original === original, value.source.setter.isApplied else { throw Self.stale() }
        try check(value, phase: phase)
    }

    /// The first actual child may attach during the fixed original setter.
    /// Retain its identity immediately, before any getter can detach it; it is
    /// only tentative until apply returns. No surface/report is exposed early.
    func attachOriginalSheet(marker: MaktabahNativeBookInfoSheetMarker, attachment: UUID) {
        guard mounted, !retiring, !attaching,
              marker.isCurrentAttachment(attachment, owner: self), let actualWindow = marker.window else { return }
        attaching = true; defer { attaching = false }
        if let sheet, sheet.matches(marker, attachment: attachment) {
            // UIKit may move a live view directly between windows. Even if it
            // returns before a later read, that intermediate attachment retires
            // the old source; equality at a subsequent poll cannot revive it.
            if sheet.window !== actualWindow { retire() }
            return
        }
        if sheet != nil { retire() }
        guard mounted, !retiring, marker.isCurrentAttachment(attachment, owner: self),
              marker.window === actualWindow, let manager else { return }
        let originalLifetime = lifetime
        let child = Sheet(marker: marker, attachment: attachment, window: actualWindow)
        let originalSource = pending?.source ?? completed
        if let source = originalSource {
            guard source.valid, source.lifetime == lifetime, source.child == nil,
                  source.original.book === marker.book,
                  pending?.source === source
                    && (pending?.phase == .applying || pending?.phase == .applied || pending?.phase == .reporting) else {
                retire(); return
            }
            source.child = child
        } else if capturing != nil || retained != nil { retire(); return }
        sheet = child
        do {
            let actualBook = manager.selectedBookForInfo
            guard mounted, !retiring, lifetime == originalLifetime, self.manager === manager,
                  sheet === child, actualBook === child.book,
                  child.matches(marker, attachment: attachment),
                  marker.isCurrentAttachment(attachment, owner: self), marker.window === actualWindow,
                  actualWindow.windowScene?.session.persistentIdentifier == sceneID.rawValue else { throw Self.stale() }
            if let source = originalSource {
                try identity(source)
                guard source.child === child, try source.window.validate() === actualWindow else { throw Self.stale() }
                // Mid-setter validation is deliberately unavailable; the SAME
                // retained setter is rechecked by apply immediately on return.
                if source.applied { try validate(source) }
            }
            guard mounted, lifetime == originalLifetime, sheet === child,
                  marker.isCurrentAttachment(attachment, owner: self), marker.window === actualWindow else { throw Self.stale() }
            child.registered = true
            changed()
            guard mounted, lifetime == originalLifetime, sheet === child,
                  marker.isCurrentAttachment(attachment, owner: self), marker.window === actualWindow else { throw Self.stale() }
            if let source = originalSource {
                try identity(source)
                guard source.child === child else { throw Self.stale() }
                if source.applied { try validate(source) }
            }
        } catch { child.registered = false; retire() }
    }
    func detachOriginalSheet(marker: MaktabahNativeBookInfoSheetMarker, attachment: UUID) {
        let matchesSheet = sheet?.matches(marker, attachment: attachment) == true
        let matchesSource = (pending?.source ?? completed)?.child?.matches(marker, attachment: attachment) == true
        guard matchesSheet || matchesSource else { return }
        if matchesSheet { sheet = nil }
        retire() // exact detach/ABA is terminal, including first-registration callbacks
        changed()
    }
    func originalSheetLayoutDidChange(marker: MaktabahNativeBookInfoSheetMarker, attachment: UUID) {
        guard mounted, !retiring, let sheet, sheet.registered, sheet.matches(marker, attachment: attachment),
              marker.isCurrentAttachment(attachment, owner: self) else { return }
        let revision = lifetime
        if let source = pending?.source ?? completed, source.applied {
            do { try validate(source) } catch { retire(); return }
        }
        guard self.sheet === sheet, lifetime == revision,
              marker.isCurrentAttachment(attachment, owner: self) else { return }
        changed() // only actual layout/transition publication; no polling effect
    }

    func hasVisibleSurface(requestID: UUID) -> Bool {
        guard let source = source(for: requestID), source.applied else { return false }
        return (try? requireVisible(source)) != nil
    }
    func observedItem(requestID: UUID) -> UIStableID? {
        guard let source = source(for: requestID), source.applied,
              (try? requireVisible(source)) != nil else { return nil }
        return source.original.record.itemID
    }
    func withValidatedSurface(requestID: UUID, operation: @MainActor () throws -> Void) throws {
        guard let value = pending, value.source.requestID == requestID, value.phase == .applied else { throw Self.stale() }
        value.phase = .reporting
        do {
            try check(value, phase: .reporting); try requireVisible(value.source)
            try check(value, phase: .reporting)
            try operation()
            try check(value, phase: .reporting); try requireVisible(value.source)
            try check(value, phase: .reporting)
            value.phase = .applied
        } catch { retire(); throw error }
    }
    func finish(requestID: UUID, completed success: Bool) {
        guard let value = pending, value.source.requestID == requestID else { return }
        if success, value.phase == .applied, (try? requireVisible(value.source)) != nil,
           pending === value, retained === value.source, value.source.valid {
            completed = value.source; pending = nil
        } else { retire() }
    }
    func validateCompletedSurface(requestID: UUID) throws {
        guard let source = completed, source.requestID == requestID else { throw Self.stale() }
        try requireVisible(source)
    }
    func releaseSource(requestID: UUID) {
        if capturing == requestID { capturing = nil; capturingSetter = nil; capturingWindow = nil }
        guard let source = retained, source.requestID == requestID else { return }
        if completed !== source || pending != nil { retire() }
        if retained === source { retained = nil }
    }
    /// Invoke only AFTER service completion, or at the next capture. The outer
    /// navigation defer must not erase the proof needed by ValidateCompletion.
    func clearCompletedProof() {
        let old = completed; completed = nil
        old?.invalidate()
    }
    func retire() {
        guard !retiring else { return }
        retiring = true; defer { retiring = false }
        let active = capturing != nil || retained != nil || pending != nil || completed != nil
        let old = retained, finished = completed
        capturing = nil; capturingSetter = nil; capturingWindow = nil
        retained = nil; pending = nil; completed = nil; lifetime = UUID()
        old?.invalidate(); finished?.invalidate()
        if active { invalidated() }
    }
    func originalSessionWillUnmount() {
        mounted = false; capturing = nil; capturingSetter = nil; capturingWindow = nil; lifetime = UUID()
        retained?.invalidate(); completed?.invalidate()
    }
    func unmount() {
        mounted = false; retire(); sheet = nil; changed = {}; invalidated = {}
    }

    private func requireCapture(_ requestID: UUID, lifetime revision: UUID,
                                manager: iOSNavigationManager, library: MaktabahNativeLibrarySelectionBinding) throws {
        guard mounted, !retiring, capturing == requestID, lifetime == revision,
              self.manager === manager, self.library === library, retained == nil, pending == nil,
              sheet == nil else { throw Self.stale() }
    }
    private func source(for requestID: UUID) -> Source? {
        if retained?.requestID == requestID { return retained }
        if completed?.requestID == requestID { return completed }
        return nil
    }
    private func identity(_ source: Source) throws {
        guard mounted, !retiring, source.valid, source.lifetime == lifetime,
              retained === source || completed === source else { throw Self.stale() }
    }
    private func validate(_ source: Source) throws {
        guard !checkingSource else { source.invalidate(); throw Self.stale() }
        checkingSource = true; defer { checkingSource = false }
        do {
            try identity(source); try source.setter.validate(); try identity(source)
            try source.original.validate(); try identity(source)
            _ = try source.window.validate(); try identity(source)
            try source.validateForeign(); try identity(source)
            if let child = source.child {
                guard sheet === child, let marker = child.marker, let window = child.window,
                      child.matches(marker, attachment: child.attachment),
                      marker.isCurrentAttachment(child.attachment, owner: self), marker.window === window,
                      window === (try source.window.validate()) else { throw Self.stale() }
            }
            try source.setter.validate(); try identity(source)
            try source.original.validate(); try identity(source)
            _ = try source.window.validate(); try source.validateForeign(); try identity(source)
        } catch { source.invalidate(); throw error }
    }
    private func check(_ value: Pending, phase: Pending.Phase) throws {
        guard !checkingPending, pending === value, retained === value.source, value.phase == phase else { throw Self.stale() }
        checkingPending = true; defer { checkingPending = false }
        try identity(value.source)
        try value.validate()
        guard pending === value, retained === value.source, value.phase == phase else { throw Self.stale() }
        try validate(value.source)
        guard pending === value, retained === value.source, value.phase == phase else { throw Self.stale() }
    }
    private func requireOriginalLibrary(_ source: Source) throws {
        try validate(source)
        let window = try source.window.validate()
        guard !source.applied, sheet == nil, windowReady(),
              let controller = source.original.originalController, let original = controller.viewIfLoaded,
              original.window === window, !controller.isBeingDismissed, !controller.isMovingFromParent,
              window.windowScene?.session.persistentIdentifier == sceneID.rawValue else { throw Self.unavailable() }
        let actual = MaktabahNativeSavedResultsGeometry.evidence(original)
        guard actual.foreground, !actual.hidden, !actual.transitioning, actual.alpha >= 0.95,
              actual.visible.width > 1, actual.visible.height > 1 else { throw Self.unavailable() }
        try validate(source)
    }
    private func requireVisible(_ source: Source) throws {
        guard source.applied else { throw Self.unavailable() }
        try validate(source)
        if let value = pending, value.source === source {
            guard value.phase == .applied || value.phase == .reporting else { throw Self.unavailable() }
            try check(value, phase: value.phase)
        }
        let window = try source.window.validate()
        guard source.setter.isApplied, let child = source.child, sheet === child,
              child.registered, let marker = child.marker, child.window === window,
              child.book === source.original.book,
              marker.isCurrentAttachment(child.attachment, owner: self),
              marker.isVisible(in: window, sceneID: sceneID) else { throw Self.unavailable() }
        try validate(source)
    }
    private static func unavailable() -> UIRouteError {
        .init(.unavailable, "native_original_book_information_unavailable")
    }
    private static func stale() -> UIRouteError {
        .init(.staleState, "native_original_book_information_source_changed")
    }
}
#endif
