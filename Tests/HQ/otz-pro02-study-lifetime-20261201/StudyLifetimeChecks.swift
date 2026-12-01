import Foundation

// Boundary-only facades. The original request coordinator/token, canonical
// models, ranges and source-extracted lifetime/guards compile without changes.
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var generation: UInt64 = 1
    var activeBackendID = BackendID.sefariaEmbedded
    var isTransitioning = false
}
struct LifetimeBook {
    var id: Int
    var backendLocator: TextLocator?
}
@MainActor final class ReaderViewModel {
    var currentBook: LifetimeBook?
    var currentContentId = 1
    var contentText: String
    let contentLoadCoordinator = ReaderContentLoadCoordinator()
    var loadedBackendContentToken: ReaderContentRequestToken?
    var hasCurrentBackendContent = false

    init(locator: TextLocator?, text: String) {
        currentBook = LifetimeBook(id: 17, backendLocator: locator)
        contentText = text
    }
    @discardableResult func request() -> ReaderContentRequestToken {
        let locator = currentBook!.backendLocator!
        hasCurrentBackendContent = false
        return contentLoadCoordinator.beginRequest(backend: locator.backend,
            workKey: locator.workKey, sectionLocator: locator)
    }
    @discardableResult func publish() -> ReaderContentRequestToken {
        let token = request()
        complete(token)
        return token
    }
    func complete(_ token: ReaderContentRequestToken) {
        loadedBackendContentToken = token
        hasCurrentBackendContent = true
    }
}
enum LibraryStudyAnnotationActions {
    static func stale(_ context: LibraryStudyTextContext) -> NSError {
        NSError(domain: "StudyLifetimeBoundary", code: 1)
    }
}
@MainActor final class SourceReadiness { var value = true }
@MainActor struct LifetimeSubject {
    let refresh: () -> Void
    let retire: () -> Void
    let current: () -> Bool
    let identity: () -> UUID
    let reactivateSameOwner: () -> Void
    let matchesOtherReader: (ReaderViewModel) -> Bool
    let annotation: () -> (() -> Bool)
    let selection: () -> (() -> Bool)
}
struct LifetimeCheck: Codable {
    let id: String
    let passed: Bool
}
struct LifetimeReport: Codable {
    let variant: String
    let checks: [LifetimeCheck]
    var passed: Int { checks.filter(\.passed).count }
    var failed: Int { checks.count - passed }
}

@MainActor func exercise(
    variant: String,
    make: (LibraryStudyTextContext, ReaderViewModel, SourceReadiness) -> LifetimeSubject
) -> LifetimeReport {
    let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Genesis",
                              position: .canonicalRef("Genesis 1"))
    // Identical bytes deliberately remove the old text-based revocation signal.
    let text = "בראשית ברא אלהים — same body in editions A and B"
    let context = LibraryStudyTextContext(locator: locator, title: "Genesis 1",
        documentText: text, fragmentRange: NSRange(location: 0, length: text.utf16.count),
        readerRange: NSRange(location: 0, length: text.utf16.count))
    var checks: [LifetimeCheck] = []
    func check(_ id: String, _ condition: Bool) { checks.append(.init(id: id, passed: condition)) }
    func new(legacy: Bool = false) -> (ReaderViewModel, SourceReadiness, LifetimeSubject) {
        BackendCoordinator.shared.activeBackendID = locator.backend
        BackendCoordinator.shared.isTransitioning = false
        let reader = ReaderViewModel(locator: legacy ? nil : locator, text: text)
        if !legacy { reader.publish() }
        let ready = SourceReadiness()
        let subject = make(context, reader, ready)
        subject.refresh()
        return (reader, ready, subject)
    }

    do {
        let (reader, _, owner) = new()
        let initialSelection = owner.selection()
        let id = owner.identity()
        check("initial_annotation_accepted", owner.annotation()())
        check("initial_selection_accepted", initialSelection())
        check("repeated_read_preserves_owner", owner.current() && owner.current() && owner.identity() == id)
        owner.refresh()
        check("harmless_refresh_preserves_owner", owner.identity() == id && initialSelection())
        // Capture after the separate refresh check so its baseline ID change
        // cannot mask the edition-revival bug being exercised below.
        let a = owner.annotation(), selected = owner.selection()

        reader.publish() // B, exact same canonical source and bytes.
        check("same_text_B_rejects_A_annotation", !a())
        check("same_text_B_rejects_A_selection", !selected())
        reader.publish() // A again, still equal bytes, a different real token.
        check("same_text_A_B_A_old_annotation_rejected", !a())
        check("same_text_A_B_A_old_selection_rejected", !selected())
        owner.refresh()
        check("fresh_A_annotation_accepted", owner.annotation()())
        check("fresh_A_selection_accepted", owner.selection()())
        check("old_annotation_after_fresh_activation_rejected", !a())
        check("old_selection_after_fresh_activation_rejected", !selected())
    }
    do {
        let (reader, _, owner) = new()
        let old = owner.annotation()
        reader.publish(); reader.publish() // No intermediate validation/onChange.
        check("coalesced_A_B_A_old_action_rejected", !old())
        owner.refresh()
        check("coalesced_A_B_A_fresh_action_accepted", owner.annotation()())
    }
    do {
        let (reader, _, owner) = new()
        let old = owner.annotation()
        _ = reader.request() // Keeps old loaded token/body, retires real request.
        check("inflight_old_annotation_rejected", !old())
        owner.refresh()
        check("inflight_new_action_not_authorized", !owner.annotation()())
        reader.hasCurrentBackendContent = false // Failed load, still old body.
        check("failed_load_old_annotation_rejected", !old())
        check("failed_load_new_action_not_authorized", !owner.annotation()())
        reader.publish(); owner.refresh()
        check("recovery_new_action_accepted", owner.annotation()())
        check("recovery_old_action_stays_rejected", !old())
    }
    do {
        let (reader, _, owner) = new()
        let old = owner.selection()
        let modeToken = reader.request() // Original mode publisher's token seam.
        check("source_mode_pending_rejects_old_selection", !old())
        reader.complete(modeToken) // Same body allowed; token ownership changed.
        check("source_mode_complete_rejects_old_selection", !old())
        owner.refresh()
        check("source_mode_fresh_selection_accepted", owner.selection()())
    }
    do {
        let (reader, _, owner) = new()
        let old = owner.annotation()
        reader.hasCurrentBackendContent = false
        check("readiness_false_rejects_action", !old())
        reader.hasCurrentBackendContent = true // Deliberate same-token recovery.
        check("observed_readiness_failure_cannot_revive_action", !old())
        owner.refresh()
        check("same_token_recovery_fresh_action_accepted", owner.annotation()())
    }
    do {
        let (_, ready, owner) = new()
        let old = owner.annotation()
        ready.value = false
        check("source_readiness_false_rejects_action", !old())
        ready.value = true
        check("source_readiness_observed_false_cannot_revive_action", !old())
        owner.refresh()
        check("source_readiness_recovery_fresh_action_accepted", owner.annotation()())
    }
    do {
        let (_, _, owner) = new()
        let old = owner.annotation()
        owner.retire()
        check("existing_retirement_rejects_action", !old())
        owner.reactivateSameOwner()
        check("retired_instance_cannot_be_reactivated", !old())
        owner.refresh()
        check("new_instance_after_retirement_accepted", owner.annotation()())
        check("old_annotation_after_retirement_stays_rejected", !old())
    }
    do {
        let (reader, _, owner) = new()
        let old = owner.annotation()
        reader.contentLoadCoordinator.invalidate()
        check("coordinator_invalidation_rejects_old_publication", !old())
        reader.publish(); owner.refresh()
        check("new_token_after_invalidation_accepted", owner.annotation()())
    }
    do {
        let (reader, _, owner) = new()
        let old = owner.annotation()
        reader.contentText = text + " changed"
        check("existing_text_guard_rejects_change", !old())
        reader.contentText = text
        check("observed_text_change_cannot_revive_action", !old())
    }
    do {
        let (_, _, owner) = new()
        let old = owner.annotation()
        BackendCoordinator.shared.isTransitioning = true
        check("existing_backend_transition_guard_rejects", !old())
        BackendCoordinator.shared.isTransitioning = false
        check("observed_backend_transition_cannot_revive", !old())
    }
    do {
        let (_, _, owner) = new()
        let old = owner.annotation()
        BackendCoordinator.shared.generation += 1
        check("existing_generation_guard_rejects_change", !old())
    }
    do {
        let (_, _, owner) = new()
        let other = ReaderViewModel(locator: locator, text: text)
        other.publish()
        check("another_reader_cannot_borrow_lifetime", !owner.matchesOtherReader(other))
    }
    do {
        let (_, _, owner) = new(legacy: true)
        let old = owner.annotation()
        check("legacy_publication_remains_supported", old())
        let id = owner.identity()
        owner.refresh()
        check("legacy_harmless_refresh_preserves_owner", owner.identity() == id && old())
    }
    return .init(variant: variant, checks: checks)
}

@main enum StudyLifetimeChecks {
    @MainActor static func main() throws {
        let reports = [
            exercise(variant: "baseline", make: OriginalEnvelope.make),
            exercise(variant: "candidate", make: CandidateEnvelope.make)
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        print(String(data: try encoder.encode(reports), encoding: .utf8)!)
    }
}
