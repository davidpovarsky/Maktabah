//
//  SefariaRuntimeManager.swift
//  Maktabah
//
//  Downstream-owned single-flight lifecycle controller managing the embedded Sefaria-Mobile
//  React Native / Expo Hermes runtime.
//

import Foundation

enum SefariaRuntimeState: Sendable, Equatable {
    case notStarted
    case starting
    case bootstrapping
    case ready
    case failed(message: String, retryable: Bool)
    case suspended

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}

struct SefariaCapabilityReadiness: Sendable, Equatable {
    var hostReady: Bool = false
    var catalogReady: Bool = false
    var searchReady: Bool = false
    var packagesReady: Bool = false

    var isFullyReady: Bool {
        hostReady && catalogReady && searchReady && packagesReady
    }

    init(
        hostReady: Bool = false,
        catalogReady: Bool = false,
        searchReady: Bool = false,
        packagesReady: Bool = false
    ) {
        self.hostReady = hostReady
        self.catalogReady = catalogReady
        self.searchReady = searchReady
        self.packagesReady = packagesReady
    }
}

actor SefariaRuntimeManager {
    static let shared = SefariaRuntimeManager()

    private(set) var state: SefariaRuntimeState = .notStarted
    private(set) var readiness = SefariaCapabilityReadiness()

    private var startupTask: Task<Void, any Error>?
    private var searchInitTask: Task<Void, any Error>?
    private var packagesInitTask: Task<Void, any Error>?
    private var lifecycle: UInt64 = 0
    private var readinessEpoch: UInt64?

    private init() {}

    /// A cached flag from a prior Hermes instance is never live evidence.
    func observedReadiness(for epoch: UInt64) async -> SefariaCapabilityReadiness {
        guard state.isReady, readinessEpoch == epoch,
              await SefariaJSRPCBridge.shared.sessionEpoch == epoch,
              await SefariaJSRPCBridge.shared.resourcesAreStable else { return .init() }
        return readiness
    }

    private func check(lifecycle expected: UInt64, epoch: UInt64) async throws {
        try Task.checkCancellation()
        guard lifecycle == expected, await SefariaJSRPCBridge.shared.sessionEpoch == epoch else {
            throw SefariaRPCError(code: "STALE_GENERATION", message: "Runtime changed during initialization", retryable: true)
        }
    }

    /// Ensures the Sefaria runtime and catalog are bootstrapped and ready.
    /// Thread-safe single-flight: concurrent callers await the same in-flight startup.
    func ensureReady(timeoutSeconds: Double = 25.0) async throws {
        try await ensureCatalogReady(timeoutSeconds: timeoutSeconds)
    }

    /// Ensures host and catalog (TOC / index) are ready.
    func ensureCatalogReady(timeoutSeconds: Double = 25.0) async throws {
        let epoch = await SefariaJSRPCBridge.shared.sessionEpoch
        if let readinessEpoch, readinessEpoch != epoch {
            resetState()
        }
        if readiness.catalogReady && state == .ready {
            return
        }

        if let task = startupTask {
            try await task.value
            return
        }

        let operation = lifecycle
        let task = Task<Void, any Error> {
            try await self.performBootstrap(timeoutSeconds: timeoutSeconds, lifecycle: operation)
        }
        self.startupTask = task

        do {
            try await task.value
            if lifecycle == operation { self.startupTask = nil }
        } catch {
            if lifecycle == operation { self.startupTask = nil }
            throw error
        }
    }

    /// Ensures search index and engine are ready via postInitSearch.
    func ensureSearchReady(timeoutSeconds: Double = 30.0) async throws {
        try await ensureCatalogReady(timeoutSeconds: timeoutSeconds)

        if readiness.searchReady {
            return
        }

        if let task = searchInitTask {
            try await task.value
            return
        }

        let operation = lifecycle
        let task = Task<Void, any Error> {
            try await self.performSearchInit(lifecycle: operation)
        }
        self.searchInitTask = task

        do {
            try await task.value
            if lifecycle == operation { self.searchInitTask = nil }
        } catch {
            if lifecycle == operation { self.searchInitTask = nil }
            throw error
        }
    }

    /// Ensures package state and download engine are ready via postInit / packageSetupProtocol.
    func ensurePackagesReady(timeoutSeconds: Double = 30.0) async throws {
        try await ensureCatalogReady(timeoutSeconds: timeoutSeconds)

        if readiness.packagesReady {
            return
        }

        if let task = packagesInitTask {
            try await task.value
            return
        }

        let operation = lifecycle
        let task = Task<Void, any Error> {
            try await self.performPackagesInit(lifecycle: operation)
        }
        self.packagesInitTask = task

        do {
            try await task.value
            if lifecycle == operation { self.packagesInitTask = nil }
        } catch {
            if lifecycle == operation { self.packagesInitTask = nil }
            throw error
        }
    }

    /// Ensures all capabilities (catalog, search, and packages) are ready.
    func ensureFullyReady(timeoutSeconds: Double = 35.0) async throws {
        try await ensureCatalogReady(timeoutSeconds: timeoutSeconds)
        try await ensureSearchReady(timeoutSeconds: timeoutSeconds)
        try await ensurePackagesReady(timeoutSeconds: timeoutSeconds)
    }

    private func performBootstrap(timeoutSeconds: Double, lifecycle expected: UInt64) async throws {
        state = .starting

        // 1. Ensure the React Native host factory has mounted the root view on MainActor
        await MainActor.run {
            SefariaExpoLifecycleAdapter.shared.ensureHostStarted()
        }

        try Task.checkCancellation()
        guard lifecycle == expected else { throw CancellationError() }
        state = .bootstrapping
        let bridge = SefariaJSRPCBridge.shared
        var epoch = await bridge.sessionEpoch

        // 2. Await verified JS bridge listener ready handshake. The host may
        // attach or replace its session after the epoch was read; follow the
        // newest session within the same time limit.
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            do {
                try await bridge.waitForReady(timeoutSeconds: max(1, deadline.timeIntervalSinceNow),
                                              expectedGeneration: epoch)
                break
            } catch let error as SefariaRPCError where error.code == "SESSION_REPLACED" && Date() < deadline {
                try Task.checkCancellation()
                guard lifecycle == expected else { throw CancellationError() }
                epoch = await bridge.sessionEpoch
                SefariaRuntimeStartupCount.increment(SefariaRuntimeStartupCount.followedKey)
            }
        }
        SefariaRuntimeStartupCount.increment(SefariaRuntimeStartupCount.readyKey)
        try await check(lifecycle: expected, epoch: epoch)

        // 3. Send runtime.initialize to JS (verifies live bidirectional Swift <-> Hermes communication)
        let initResponse = try await bridge.call(
            method: "runtime.initialize",
            paramsJson: nil,
            generation: epoch,
            timeoutMs: Int(timeoutSeconds * 1000)
        )

        try await check(lifecycle: expected, epoch: epoch)
        guard initResponse.isSuccess else {
            let errorMsg = initResponse.error?.message ?? "Sefaria.init() failed in JavaScript"
            state = .failed(message: errorMsg, retryable: true)
            throw SefariaRPCError(code: "BOOTSTRAP_FAILED", message: errorMsg, retryable: true)
        }

        // 4. Verify original catalog TOC contains Genesis / Bereshit before marking catalogReady
        let tocResponse = try await bridge.call(
            method: "catalog.toc",
            paramsJson: nil,
            generation: epoch,
            timeoutMs: 15000
        )

        try await check(lifecycle: expected, epoch: epoch)
        guard tocResponse.isSuccess,
              let resultJson = tocResponse.resultJson,
              resultJson.contains("Genesis") || resultJson.contains("Bereshit") else {
            let errorMsg = "TOC validation failed: Genesis not found in original Sefaria catalog"
            state = .failed(message: errorMsg, retryable: true)
            throw SefariaRPCError(code: "CATALOG_VALIDATION_FAILED", message: errorMsg, retryable: true)
        }

        // Host and catalog verified ready only after successful live JS handshake response and real Genesis TOC
        readiness.hostReady = true
        readiness.catalogReady = true
        readinessEpoch = epoch
        state = .ready

        // 3. Eagerly trigger search and packages setup tasks in background
        if searchInitTask == nil {
            Task {
                guard self.lifecycle == expected else { return }
                try? await self.ensureSearchReady()
            }
        }
        if packagesInitTask == nil {
            Task {
                guard self.lifecycle == expected else { return }
                try? await self.ensurePackagesReady()
            }
        }
    }

    private func performSearchInit(lifecycle expected: UInt64) async throws {
        let bridge = SefariaJSRPCBridge.shared
        guard let epoch = readinessEpoch else { throw CancellationError() }
        try await check(lifecycle: expected, epoch: epoch)
        let response = try await bridge.call(method: "runtime.postInitSearch", paramsJson: nil, generation: epoch, timeoutMs: 15000)
        try await check(lifecycle: expected, epoch: epoch)
        guard response.isSuccess,
              let proof = try? response.decodeResult(SearchInitProof.self), proof.searchReady else {
            let errorMsg = response.error?.message ?? "runtime.postInitSearch failed"
            throw SefariaRPCError(code: "SEARCH_INIT_FAILED", message: errorMsg, retryable: true)
        }
        readiness.searchReady = true
    }

    private struct SearchInitProof: Decodable { let searchReady: Bool }
    private struct PackagesInitProof: Decodable { let packagesReady: Bool }

    private func performPackagesInit(lifecycle expected: UInt64) async throws {
        let bridge = SefariaJSRPCBridge.shared
        guard let epoch = readinessEpoch else { throw CancellationError() }
        try await check(lifecycle: expected, epoch: epoch)
        let response = try await bridge.call(method: "runtime.postInit", paramsJson: nil, generation: epoch, timeoutMs: 30000)
        try await check(lifecycle: expected, epoch: epoch)
        guard response.isSuccess,
              let proof = try? response.decodeResult(PackagesInitProof.self), proof.packagesReady else {
            let errorMsg = response.error?.message ?? "runtime.postInit failed"
            throw SefariaRPCError(code: "PACKAGES_INIT_FAILED", message: errorMsg, retryable: true)
        }
        readiness.packagesReady = true
    }

    /// Resets the runtime state after failure or during diagnostics.
    func reset() async {
        let transition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        defer { transition.finish() }
        resetState()
        _ = await SefariaJSRPCBridge.shared.bumpSessionEpoch()
    }

    private func resetState() {
        lifecycle &+= 1
        startupTask?.cancel()
        searchInitTask?.cancel()
        packagesInitTask?.cancel()
        startupTask = nil
        searchInitTask = nil
        packagesInitTask = nil
        readiness = SefariaCapabilityReadiness()
        readinessEpoch = nil
        state = .notStarted
    }

    /// Sets capability readiness only with explicitly verified states.
    func setCapabilitiesReady(
        hostReady: Bool = false,
        catalogReady: Bool = false,
        searchReady: Bool = false,
        packagesReady: Bool = false
    ) {
        readiness = SefariaCapabilityReadiness(
            hostReady: hostReady,
            catalogReady: catalogReady,
            searchReady: searchReady,
            packagesReady: packagesReady
        )
        if readiness.isFullyReady {
            state = .ready
        }
    }

    /// Marks runtime as failed with an authoritative message.
    func markFailed(message: String, retryable: Bool = true) {
        state = .failed(message: message, retryable: retryable)
    }
}

/// How often the runtime became ready, and how often it had to follow a replaced
/// session first. Two numbers only; they tell whether the recovery path runs.
enum SefariaRuntimeStartupCount {
    static let readyKey = "sefaria.runtime.readyCount"
    static let followedKey = "sefaria.runtime.followedSessionCount"

    static func increment(_ key: String) {
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: key) + 1, forKey: key)
    }
}
