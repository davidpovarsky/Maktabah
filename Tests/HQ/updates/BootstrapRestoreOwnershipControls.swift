import Foundation

private struct OwnershipFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else { throw OwnershipFailure(message) }
}
private func awaitSignal(_ stream: AsyncStream<Void>, name: String) async throws {
    let signalled = await withTaskGroup(of: Bool.self) { group in
        group.addTask {
            var iterator = stream.makeAsyncIterator()
            return await iterator.next() != nil
        }
        group.addTask { try? await Task.sleep(for: .seconds(4)); return false }
        let first = await group.next() ?? false
        group.cancelAll()
        return first
    }
    try require(signalled, "Timed out before " + name)
}

@main struct BootstrapRestoreOwnershipControls {
    @MainActor static func main() async {
        let name = CommandLine.arguments[1]
        let root = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let fixture = OwnershipFixture.shared
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            try await run(name, root: root)
            emit(["case": name, "status": "PASS", "events": fixture.events()])
        } catch {
            emit(["case": name, "status": "FAIL", "error": String(describing: error), "events": fixture.events()])
            exit(1)
        }
    }
    private static func emit(_ value: [String: Any]) {
        let bytes = try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        print(String(decoding: bytes, as: UTF8.self))
    }

    @MainActor private static func run(_ name: String, root: URL) async throws {
        let fixture = OwnershipFixture.shared
        let bridge = OtzariaMaktabahBridge.shared
        switch name {
        case "second_scene_cannot_enter_live_recovery":
            fixture.configure(root: root, holdRecovery: true)
            let first = Task { try await OtzariaBootstrapAdapter.restoreForAppLaunch() }
            try await awaitSignal(fixture.recoveryEntered.stream, name: "first original detached recovery")
            let second = try await OtzariaBootstrapAdapter.restoreForAppLaunch()
            let recoveriesBeforeRelease = fixture.count("corpus.recover")
            fixture.recoveryRelease.signal()
            let firstResult = try await first.value
            try require(!firstResult && !second, "Original disabled result changed")
            try require(recoveriesBeforeRelease == 1, "Second scene entered recovery before its owner finished")

        case "external_import_rejected_during_recovery":
            fixture.configure(root: root, holdRecovery: true)
            let first = Task { try await OtzariaBootstrapAdapter.restoreForAppLaunch() }
            try await awaitSignal(fixture.recoveryEntered.stream, name: "original recovery")
            var rejectedByOriginalGuard = false
            do { try OtzariaBootstrapAdapter.installDatabase(from: root.appendingPathComponent("external.db")) }
            catch OtzariaDatabaseBootstrapError.atomicInstallFailed { rejectedByOriginalGuard = true }
            let importsBeforeRelease = fixture.count("bridge.external-import")
            fixture.recoveryRelease.signal()
            _ = try await first.value
            try require(rejectedByOriginalGuard && importsBeforeRelease == 0,
                        "External source import entered while recovery owned the previous selection")

        case "managed_install_rejected_before_preparation_during_recovery":
            fixture.configure(root: root, holdRecovery: true)
            let first = Task { try await OtzariaBootstrapAdapter.restoreForAppLaunch() }
            try await awaitSignal(fixture.recoveryEntered.stream, name: "original recovery")
            var rejectedByOriginalGuard = false
            do { _ = try await OtzariaBootstrapAdapter.downloadAndInstallManagedDatabase { _ in } }
            catch OtzariaDatabaseBootstrapError.atomicInstallFailed { rejectedByOriginalGuard = true }
            catch OwnershipFixtureError.preparedBoundary { }
            let preparationsBeforeRelease = fixture.count("service.prepare")
            fixture.recoveryRelease.signal()
            _ = try await first.value
            try require(rejectedByOriginalGuard && preparationsBeforeRelease == 0,
                        "Managed download reached original preparation boundary while recovery was active")

        case "normal_disabled_restore_releases_owner":
            fixture.configure(root: root)
            let restored = try await OtzariaBootstrapAdapter.restoreForAppLaunch()
            try require(!restored && fixture.count("database.complete") == 0, "Disabled restore contract changed")
            try requireExternalAllowed(root)

        case "normal_enabled_restore_releases_owner":
            fixture.configure(root: root)
            bridge.restoreResult = true
            let restored = try await OtzariaBootstrapAdapter.restoreForAppLaunch()
            try require(restored && fixture.count("database.complete") == 1, "Enabled restore did not complete once")
            try requireExternalAllowed(root)

        case "recovery_error_releases_owner":
            fixture.configure(root: root, failRecovery: true)
            var originalError = false
            do { _ = try await OtzariaBootstrapAdapter.restoreForAppLaunch() }
            catch OwnershipFixtureError.recovery { originalError = true }
            try require(originalError && fixture.count("bridge.restore") == 0, "Recovery failure was swallowed or continued")
            try requireExternalAllowed(root)

        case "cancelled_restore_finishes_original_recovery_and_releases_owner":
            fixture.configure(root: root, holdRecovery: true)
            let first = Task { try await OtzariaBootstrapAdapter.restoreForAppLaunch() }
            try await awaitSignal(fixture.recoveryEntered.stream, name: "original recovery")
            first.cancel()
            fixture.recoveryRelease.signal()
            let restored = try await first.value
            try require(!restored && fixture.count("database.recover") == 1,
                        "Parent cancellation interrupted original detached recovery semantics")
            try requireExternalAllowed(root)

        case "interrupted_promotion_success_releases_owner":
            fixture.configure(root: root)
            try createPromotionMarkers(root)
            let restored = try await OtzariaBootstrapAdapter.restoreForAppLaunch()
            try require(restored && fixture.count("bridge.activate") == 1
                        && fixture.count("database.complete") == 1
                        && fixture.count("database.rollback") == 0, "Original activation/complete route changed")
            try requireExternalAllowed(root)

        case "failed_activation_retains_original_rollback_route_and_releases_owner":
            fixture.configure(root: root)
            try createPromotionMarkers(root)
            bridge.activationFails = true
            bridge.restoreResult = true
            let restored = try await OtzariaBootstrapAdapter.restoreForAppLaunch()
            try require(restored, "Original previous-source restore result changed")
            let events = fixture.events()
            try require(events == ["corpus.recover", "database.recover", "bridge.activate",
                                   "bridge.reset", "search.close", "database.rollback", "bridge.restore"],
                        "Original activation failure/close/rollback/restore order changed")
            try requireExternalAllowed(root)

        case "running_installation_still_excludes_scene_recovery":
            fixture.configure(root: root, holdPreparation: true)
            bridge.isEnabled = true
            let installation = Task {
                try await OtzariaBootstrapAdapter.downloadAndInstallManagedDatabase { _ in }
            }
            try await awaitSignal(fixture.preparationEntered.stream, name: "original preparation boundary")
            let recoveriesBefore = fixture.count("corpus.recover")
            let restored = try await OtzariaBootstrapAdapter.restoreForAppLaunch()
            let recoveriesAfter = fixture.count("corpus.recover")
            fixture.preparationRelease.continuation.yield(())
            var originalBoundary = false
            do { _ = try await installation.value }
            catch OwnershipFixtureError.preparedBoundary { originalBoundary = true }
            try require(originalBoundary && restored && recoveriesBefore == recoveriesAfter,
                        "Existing install owner no longer excludes a new scene")
            try requireExternalAllowed(root)

        default: throw OwnershipFailure("Unknown isolated control: " + name)
        }
    }
    @MainActor private static func requireExternalAllowed(_ root: URL) throws {
        let before = OwnershipFixture.shared.count("bridge.external-import")
        try OtzariaBootstrapAdapter.installDatabase(from: root.appendingPathComponent("external-after-phase.db"))
        try require(OwnershipFixture.shared.count("bridge.external-import") == before + 1,
                    "Completed restore retained adapter ownership")
    }
    private static func createPromotionMarkers(_ root: URL) throws {
        // Only exercise original adapter branch selection. These are controlled
        // marker bytes, not SQLite/install validation or rollback data proof.
        try Data("controlled pending identity".utf8).write(to: root.appendingPathComponent("seforim-installation.json.installing"))
        try Data("controlled final payload".utf8).write(to: root.appendingPathComponent("seforim.db"))
        try Data("controlled prior payload".utf8).write(to: root.appendingPathComponent("seforim.db.previous"))
    }
}
