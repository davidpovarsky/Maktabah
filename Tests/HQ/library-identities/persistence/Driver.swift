import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// This file is appended after the byte-exact complete Registry product file.
// It exposes only the existing private scheduling boundary: no persistence,
// locking, ID allocation or generation algorithm is reimplemented here.
private extension LegacyIdentityRegistry {
    typealias FixtureSnapshot = ([String: Int], [Int: TextLocator], [String: String], UInt64)

    func fixtureCapturedSnapshot() -> FixtureSnapshot {
        lock.lock(); defer { lock.unlock() }
        return (map, reverse, titles, mutationGeneration)
    }

    func fixtureDeliverCapturedSnapshot(_ snapshot: FixtureSnapshot) {
        persist(snapshot)
    }

    func fixtureDrainScheduledCallback() {
        persistPendingChanges()
    }

    var fixtureGenerations: (mutated: UInt64, persisted: UInt64) {
        lock.lock(); defer { lock.unlock() }
        return (mutationGeneration, persistedGeneration)
    }
}

// All reads and writes still use real Foundation UserDefaults. This optional
// single callback admits a public mutation after the map write, before flush
// returns. It does not replace storage or return a fabricated persisted value.
private final class MutationHookDefaults: UserDefaults, @unchecked Sendable {
    var afterNextMapWrite: (() -> Void)?

    override func set(_ value: Any?, forKey key: String) {
        super.set(value, forKey: key)
        if key == "qualifiedLocatorSurrogates.v1", let callback = afterNextMapWrite {
            afterNextMapWrite = nil
            callback()
        }
    }
}

@MainActor
private enum RegistryChecks {
    struct CaseResult: Codable {
        let name: String
        let assertions: Int
        let failures: [String]
    }
    static var results: [CaseResult] = []
    static var currentAssertions = 0
    static var currentFailures: [String] = []

    static func check(_ value: Bool, _ message: String) {
        currentAssertions += 1
        if !value { currentFailures.append(message) }
    }

    static func locator(_ name: String) -> TextLocator {
        TextLocator(backend: .sefaria, workKey: name, position: .canonicalRef(name + " 1:1"))
    }

    static func run(_ name: String, _ body: (MutationHookDefaults) throws -> Void) {
        currentAssertions = 0
        currentFailures = []
        let suite = "org.otzaria.avner.registry-regression." + UUID().uuidString
        guard let defaults = MutationHookDefaults(suiteName: suite) else {
            results.append(.init(name: name, assertions: 0, failures: ["Unable to create unique UserDefaults suite"]))
            return
        }
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        do { try body(defaults) }
        catch { currentFailures.append("Unexpected error: " + String(describing: error)) }
        results.append(.init(name: name, assertions: currentAssertions, failures: currentFailures))
    }

    static func registry(_ defaults: UserDefaults) -> LegacyIdentityRegistry {
        // The product's delayed block must not race the controlled fixture.
        // Its actual callback is invoked synchronously by the boundary helper.
        LegacyIdentityRegistry(defaults: defaults, persistenceDelay: 60)
    }

    static func all() {
        run("public_flush_roundtrip_and_noop") { defaults in
            let subject = registry(defaults)
            let a = locator("Genesis")
            let aID = try subject.id(for: a, title: "Genesis original")
            subject.flush()
            let firstBatches = subject.persistenceBatchCount
            subject.flush()
            let reloaded = registry(defaults)
            check(aID < 0, "Legacy ID must remain negative")
            check(reloaded.locator(for: aID) == a, "Reverse locator must survive reload")
            check(try reloaded.id(for: a) == aID, "Reload must retain the original ID")
            check(reloaded.title(for: a) == "Genesis original", "Title must survive reload")
            check(subject.persistenceBatchCount == firstBatches, "Unchanged flush must not rewrite defaults")
            subject.register(title: "Genesis revised", for: a)
            subject.flush()
            check(registry(defaults).title(for: aID) == "Genesis revised", "Title-only update must persist")
        }

        run("older_queued_snapshot_after_newer_public_flush") { defaults in
            let subject = registry(defaults)
            let a = locator("Exodus")
            let b = locator("Leviticus")
            let aID = try subject.id(for: a, title: "Old title")
            let captured = subject.fixtureCapturedSnapshot()
            let bID = try subject.id(for: b, title: "Second work")
            subject.register(title: "Current title", for: a)
            subject.flush()
            let batches = subject.persistenceBatchCount
            // This is the legal snapshot / newer flush / delayed persist order
            // exposed by the product's two distinct lock acquisitions.
            subject.fixtureDeliverCapturedSnapshot(captured)
            let reloaded = registry(defaults)
            check(reloaded.locator(for: aID) == a, "Existing reverse locator must be retained")
            check(reloaded.locator(for: bID) == b, "A delayed snapshot must not remove the newer reverse locator")
            check(reloaded.title(for: aID) == "Current title", "A delayed snapshot must not restore an old title")
            check(try reloaded.id(for: b) == bID, "A delayed snapshot must not allocate a new identity after reload")
            check(subject.persistenceBatchCount == batches, "Rejected stale snapshot must not write")
        }

        run("generation_acknowledged_inside_persist_boundary") { defaults in
            let subject = registry(defaults)
            let a = locator("Numbers")
            let b = locator("Deuteronomy")
            _ = try subject.id(for: a, title: "A")
            let older = subject.fixtureCapturedSnapshot()
            let bID = try subject.id(for: b, title: "B")
            let newer = subject.fixtureCapturedSnapshot()
            // The older operation enters persist after the newer write but
            // before either caller's post-write bookkeeping. Actual product
            // persist is used twice; no test-side generation changes occur.
            subject.fixtureDeliverCapturedSnapshot(newer)
            subject.fixtureDeliverCapturedSnapshot(older)
            let reloaded = registry(defaults)
            check(reloaded.locator(for: bID) == b, "The newest reverse map must remain committed")
            check(reloaded.title(for: b) == "B", "The newest title must remain committed")
            check(subject.fixtureGenerations.persisted == newer.3, "The completed write must acknowledge its generation before unlocking")
            check(subject.persistenceBatchCount == 1, "Only the newest snapshot is admissible")
        }

        run("title_mutation_during_flush_keeps_pending_callback") { defaults in
            let subject = registry(defaults)
            let a = locator("Joshua")
            let aID = try subject.id(for: a, title: "Before flush")
            defaults.afterNextMapWrite = { subject.register(title: "During flush", for: a) }
            subject.flush()
            subject.fixtureDrainScheduledCallback()
            let reloaded = registry(defaults)
            check(reloaded.title(for: aID) == "During flush", "A mutation arriving during flush must not be silently unscheduled")
            check(reloaded.locator(for: aID) == a, "Late title update must retain the reverse locator")
            check(subject.fixtureGenerations.persisted == subject.fixtureGenerations.mutated, "The follow-up callback must persist the late mutation")
            check(subject.persistenceBatchCount == 2, "Both distinct generations must be committed")
        }

        run("identity_mutation_during_flush_keeps_pending_callback") { defaults in
            let subject = registry(defaults)
            let a = locator("Judges")
            let b = locator("Ruth")
            let aID = try subject.id(for: a, title: "A")
            defaults.afterNextMapWrite = {
                _ = try? subject.id(for: b, title: "Added while flushing")
            }
            subject.flush()
            let bID = try subject.id(for: b)
            subject.fixtureDrainScheduledCallback()
            let reloaded = registry(defaults)
            check(reloaded.locator(for: aID) == a, "First identity must survive")
            check(reloaded.locator(for: bID) == b, "Identity added while flushing must survive reload")
            check(reloaded.title(for: bID) == "Added while flushing", "Late identity title must survive reload")
            let cID = try reloaded.id(for: locator("Samuel"))
            check(cID < bID && cID != aID, "Reload must continue below all already allocated legacy IDs")
            check(subject.fixtureGenerations.persisted == subject.fixtureGenerations.mutated, "The late ID generation must be acknowledged")
        }

        run("duplicate_generation_does_not_rewrite") { defaults in
            let subject = registry(defaults)
            let a = locator("Kings")
            let aID = try subject.id(for: a, title: "Kings")
            let captured = subject.fixtureCapturedSnapshot()
            subject.flush()
            let count = subject.persistenceBatchCount
            subject.fixtureDeliverCapturedSnapshot(captured)
            check(subject.persistenceBatchCount == count, "Same generation must not write twice")
            check(registry(defaults).locator(for: aID) == a, "Duplicate rejection must retain persisted content")
        }

        run("ordinary_pending_callback_coalesces_latest_state") { defaults in
            let subject = registry(defaults)
            let a = locator("Isaiah")
            let b = locator("Jeremiah")
            let aID = try subject.id(for: a, title: "Old")
            let bID = try subject.id(for: b, title: "B")
            subject.register(title: "Latest", for: a)
            subject.fixtureDrainScheduledCallback()
            subject.fixtureDrainScheduledCallback()
            let reloaded = registry(defaults)
            check(reloaded.locator(for: aID) == a && reloaded.locator(for: bID) == b, "Both identities must survive a normal delayed flush")
            check(reloaded.title(for: a) == "Latest", "Latest title must be coalesced")
            check(subject.persistenceBatchCount == 1, "A normal callback must coalesce changes once")
        }
    }
}

@main
private struct RegistryRegressionMain {
    @MainActor static func main() throws {
        RegistryChecks.all()
        let failed = RegistryChecks.results.filter { !$0.failures.isEmpty }.count
        let output: [String: Any] = [
            "schemaVersion": 1,
            "suite": "LegacyIdentityRegistry original-source persistence ordering",
            "scope": "Foundation component; controlled private scheduling boundary; real UserDefaults; no Native UI or shared SQLite acceptance",
            "cases": RegistryChecks.results.count,
            "pass": RegistryChecks.results.count - failed,
            "fail": failed,
            "assertions": RegistryChecks.results.reduce(0) { $0 + $1.assertions },
            "assertionFailures": RegistryChecks.results.reduce(0) { $0 + $1.failures.count },
            "results": RegistryChecks.results.map { ["name": $0.name, "assertions": $0.assertions, "failures": $0.failures] as [String: Any] }
        ]
        let data = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}

