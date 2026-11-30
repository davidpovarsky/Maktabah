import Foundation

/// Uses the executor's exact original state/resolver/clock. Generic execute(),
/// public action discovery and the future-disabled wire actions stay unchanged.
enum ActionUserDataMutationRunner {
    static func validate(_ request: ActionUserDataMutationRequest, context: ActionExecutionContext,
                         registry: ActionRegistry, state: any ActionBackendStatePort) throws {
        guard context.origin == .appIntent || context.origin == .inApp,
              context.scopes.contains(.userDataWrite),
              let descriptor = registry.descriptor(for: "reader.getSection"),
              state is any ActionSynchronousBackendStatePort else {
            throw ActionPortError.notSupported
        }
        try ActionPolicy.authorize(descriptor, context: context, backend: request.locator.backend)
        try ActionValidation.text(request.locator, backend: request.locator.backend)
        try ActionPolicy.work(request.locator.workKey, backend: request.locator.backend, context: context)
        switch request.operation {
        case .createNote:
            guard let note = request.note, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  note.utf8.count <= 65_536, request.favorite == nil,
                  request.selectedText.map({ !$0.isEmpty && $0.utf8.count <= 32_768 }) ?? true else {
                throw ActionContractError.invalid("note")
            }
        case .setFavorite:
            guard request.favorite != nil, request.note == nil, request.selectedText == nil else {
                throw ActionContractError.invalid("favorite")
            }
        }
    }

    private struct Prepared: Sendable {
        let owner: any ActionUserDataPreparedCommit
        let snapshot: ActionBackendSnapshot
    }

    static func perform(_ request: ActionUserDataMutationRequest, context: ActionExecutionContext,
                        state: any ActionBackendStatePort, resolver: any ActionResolverPort,
                        clock: any ActionClock, port: any ActionUserDataMutationPort,
                        onPreparationFinished: @escaping @Sendable () async -> Void) async throws -> ActionUserDataMutationReceipt {
        guard let synchronous = state as? any ActionSynchronousBackendStatePort else {
            await onPreparationFinished()
            throw ActionPortError.notSupported
        }
        let (deadline, overflow) = clock.now().addingReportingOverflow(20_000_000_000)
        if overflow { await onPreparationFinished(); throw ActionPortError.unavailable }
        // Race only effect-free preparation against cancellation/deadline.
        // Persistence happens AFTER this race has resolved, so a timer cannot
        // relabel an already committed original-store write as a failure.
        let prepared = try await ActionDeadline.run(until: deadline, clock: clock, operation: {
            try Task.checkCancellation()
            let snapshot = try await state.snapshot()
            guard snapshot.backend == request.locator.backend else { throw ActionPortError.staleState }
            guard snapshot.backend != .sefariaEmbedded || snapshot.rpcEpoch != nil else { throw ActionPortError.unavailable }
            let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: snapshot,
                deadlineUptimeNanoseconds: deadline)
            if request.operation == .setFavorite {
                // A book favorite does not read an entire work as one section.
                // The original native port verifies a non-root position when
                // the favorite represents a passage rather than a work root.
                let work = ActionWorkRef(backend: request.locator.backend, workKey: request.locator.workKey,
                    catalogRevision: request.locator.catalogRevision)
                guard try await resolver.resolveWork(.init(backend: work.backend, workRef: work), invocation: invocation) == .unique(work) else {
                    throw ActionPortError.invalidResponse
                }
            } else {
                let destination = ActionReaderDestination(sectionLocator: request.locator)
                guard try await resolver.validateDestination(destination, invocation: invocation) == destination else {
                    throw ActionPortError.invalidResponse
                }
            }
            try Task.checkCancellation()
            guard try await state.snapshot() == snapshot, clock.now() < deadline else { throw ActionPortError.staleState }
            let owner = try await port.prepare(request, invocation: invocation)
            guard owner.request == request else { throw ActionPortError.invalidResponse }
            return Prepared(owner: owner, snapshot: snapshot)
        }, onWorkerFinished: onPreparationFinished)
        try Task.checkCancellation()
        // No asynchronous work follows the final guard before the original
        // transaction's effect. A completed commit remains completed if the
        // caller cancels or the source changes after persistence.
        let receipt = try await prepared.owner.commit {
            try Task.checkCancellation()
            guard clock.now() < deadline,
                  try synchronous.currentBackendSnapshot() == prepared.snapshot else {
                throw ActionPortError.staleState
            }
        }
        guard receipt.requestID == request.requestID, receipt.operation == request.operation,
              receipt.locator == request.locator, !receipt.persistentIdentifier.isEmpty else {
            throw ActionPortError.invalidResponse
        }
        return receipt
    }
}
