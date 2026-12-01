import Foundation

struct RefreshReport: Codable {
    let variant: String
    let checks: [LifetimeCheck]
    let blockedReplacementCounts: [String: Int]
    let recoveryReplacementCounts: [String: Int]
}

@MainActor func exerciseRefresh(
    variant: String,
    make: (LibraryStudyTextContext, ReaderViewModel, SourceReadiness) -> LifetimeSubject
) -> RefreshReport {
    let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Genesis",
                              position: .canonicalRef("Genesis 1"))
    let text = "One unchanged source publication."
    let context = LibraryStudyTextContext(locator: locator, title: "Genesis 1",
        documentText: text, fragmentRange: NSRange(location: 0, length: text.utf16.count),
        readerRange: NSRange(location: 0, length: text.utf16.count))
    var checks: [LifetimeCheck] = []
    var blockedCounts: [String: Int] = [:]
    var recoveryCounts: [String: Int] = [:]
    func check(_ id: String, _ condition: Bool) { checks.append(.init(id: id, passed: condition)) }

    for kind in ["source_blocked", "pending", "failed", "backend_transition"] {
        BackendCoordinator.shared.activeBackendID = locator.backend
        BackendCoordinator.shared.isTransitioning = false
        let reader = ReaderViewModel(locator: locator, text: text)
        reader.publish()
        let ready = SourceReadiness()
        let subject = make(context, reader, ready)
        subject.refresh()
        let oldAction = subject.annotation()
        let originalIdentity = subject.objectIdentity()
        check(kind + "_initial_action_current", oldAction())

        switch kind {
        case "source_blocked": ready.value = false
        case "pending": _ = reader.request()
        case "failed":
            _ = reader.request()
            reader.contentLoadCoordinator.invalidate()
        default: BackendCoordinator.shared.isTransitioning = true
        }

        var previousIdentity = originalIdentity
        var blockedChanges = 0
        for _ in 0..<32 {
            subject.refresh() // The exact product body, repeated while blocked.
            let nextIdentity = subject.objectIdentity()
            if nextIdentity != previousIdentity { blockedChanges += 1 }
            previousIdentity = nextIdentity
        }
        blockedCounts[kind] = blockedChanges
        check(kind + "_blocked_refresh_keeps_object_identity",
              blockedChanges == 0 && subject.objectIdentity() == originalIdentity)
        check(kind + "_blocked_old_action_rejected", !oldAction())
        check(kind + "_blocked_new_action_rejected", !subject.annotation()())

        ready.value = true
        BackendCoordinator.shared.isTransitioning = false
        if kind == "pending" || kind == "failed" { reader.publish() }
        var recoveryChanges = 0
        for _ in 0..<32 {
            subject.refresh()
            let nextIdentity = subject.objectIdentity()
            if nextIdentity != previousIdentity { recoveryChanges += 1 }
            previousIdentity = nextIdentity
        }
        recoveryCounts[kind] = recoveryChanges
        check(kind + "_qualified_recovery_replaces_exactly_once", recoveryChanges == 1)
        check(kind + "_recovery_new_action_accepted", subject.annotation()())
        check(kind + "_recovery_old_action_stays_rejected", !oldAction())
    }

    do {
        BackendCoordinator.shared.isTransitioning = false
        let reader = ReaderViewModel(locator: locator, text: text) // No publication.
        let ready = SourceReadiness()
        ready.value = false
        let subject = make(context, reader, ready)
        let initialIdentity = subject.objectIdentity()
        var sourceIdentityStayedStable = true
        for _ in 0..<32 {
            subject.refresh()
            sourceIdentityStayedStable = sourceIdentityStayedStable && subject.objectIdentity() == initialIdentity
        }
        check("initial_source_blocked_keeps_object_identity", sourceIdentityStayedStable)
        ready.value = true
        var unpublishedIdentityStayedStable = true
        for _ in 0..<32 {
            subject.refresh()
            unpublishedIdentityStayedStable = unpublishedIdentityStayedStable && subject.objectIdentity() == initialIdentity
        }
        check("initial_unqualified_publication_keeps_object_identity", unpublishedIdentityStayedStable)
        check("initial_unqualified_publication_has_no_action", !subject.annotation()())
        reader.publish()
        subject.refresh()
        let qualifiedIdentity = subject.objectIdentity()
        check("initial_qualified_publication_replaces_owner", qualifiedIdentity != initialIdentity)
        for _ in 0..<32 { subject.refresh() }
        check("initial_qualified_owner_remains_stable", subject.objectIdentity() == qualifiedIdentity)
        check("initial_qualified_new_action_accepted", subject.annotation()())
    }

    return RefreshReport(variant: variant, checks: checks,
                         blockedReplacementCounts: blockedCounts,
                         recoveryReplacementCounts: recoveryCounts)
}

@main enum StudyLifetimeRefreshChecks {
    @MainActor static func main() throws {
        let reports = [
            exerciseRefresh(variant: "previous", make: PreviousEnvelope.make),
            exerciseRefresh(variant: "candidate", make: CandidateEnvelope.make)
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        print(String(data: try encoder.encode(reports), encoding: .utf8)!)
    }
}
