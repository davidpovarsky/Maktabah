#if os(iOS)
import Foundation
import Observation
import AI_Hanlin
import HanlinHostContracts
import HanlinMiniAppsUI

/// A presentation lease around the original library and its original provider.
/// The chat lends its already installed services; this owner never installs,
/// replaces or shuts down the process runtime used by other windows.
@MainActor @Observable
final class OtzariaMiniAppsCatalogSession: Identifiable {
    nonisolated let id: UUID
    let identity: HanlinHostSession
    private(set) var services: HanlinMiniAppsServices?
    private(set) var isRetired = false

    @ObservationIgnored private let assistantServices: HanlinAssistantServices
    @ObservationIgnored private let validateParent: @MainActor () throws -> Void
    @ObservationIgnored private let requireParent: @MainActor () async throws -> Void
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var preparationID: UUID?

    init(id: UUID, identity: HanlinHostSession, assistantServices: HanlinAssistantServices,
         validateParent: @escaping @MainActor () throws -> Void,
         requireParent: @escaping @MainActor () async throws -> Void) {
        self.id = id; self.identity = identity; self.assistantServices = assistantServices
        self.validateParent = validateParent; self.requireParent = requireParent
    }

    /// Await the borrowed service's original shared preparation. Cancelling this
    /// presentation never cancels another window's process preparation task.
    func prepare() async {
        guard !isRetired, services == nil, preparationID == nil else { return }
        let attempt = UUID()
        let expectedGeneration = generation
        preparationID = attempt
        defer { if preparationID == attempt { preparationID = nil } }
        do {
            try await requireCurrent(expectedGeneration)
            await assistantServices.prepare()
            try await requireCurrent(expectedGeneration)
            let original = HanlinMiniAppsServices.connectedToHanlin(host: .maayanot)
            try validateCurrent(expectedGeneration)
            services = scoped(original, generation: expectedGeneration)
        } catch {
            // A cancelled or stale presentation cannot be revived by the
            // shared preparation completing later. Reopen creates a new lease.
            if generation == expectedGeneration { retire() }
        }
    }

    func retire() {
        guard !isRetired else { return }
        isRetired = true
        generation = UUID()
        preparationID = nil
        services = nil
    }

    private func validateCurrent(_ expectedGeneration: UUID) throws {
        do {
            try Task.checkCancellation()
            guard !isRetired, generation == expectedGeneration else { throw HanlinHostError.staleContext }
            try validateParent()
            guard !isRetired, generation == expectedGeneration else { throw HanlinHostError.staleContext }
        } catch {
            if generation == expectedGeneration { retire() }
            throw error
        }
    }

    private func requireCurrent(_ expectedGeneration: UUID) async throws {
        try validateCurrent(expectedGeneration)
        do {
            try await requireParent()
            try validateCurrent(expectedGeneration)
        } catch {
            if generation == expectedGeneration { retire() }
            throw error
        }
    }

    /// Only the public composition callbacks are wrapped. The original provider
    /// still owns catalog identity, launch admission, engines, grants and data.
    private func scoped(_ original: HanlinMiniAppsServices, generation: UUID) -> HanlinMiniAppsServices {
        HanlinMiniAppsServices(
            catalog: { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                try await self.requireCurrent(generation)
                let items = try await original.catalog()
                try await self.requireCurrent(generation)
                return items
            },
            launch: { [weak self] item in
                guard let self else { throw HanlinHostError.staleContext }
                try await self.requireCurrent(generation)
                let view = try await original.launch(item)
                try await self.requireCurrent(generation)
                return view
            },
            packageManagement: { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                try self.validateCurrent(generation)
                let view = try original.packageManagement()
                try self.validateCurrent(generation)
                return view
            })
    }
}
#endif
