import Foundation

@MainActor
enum OtzariaBootstrapAdapter {
    private static var installationInProgress = false
    private static var preparationTask: Task<OtzariaDatabaseBootstrapService.Preparation, Error>?
    private static var corpusPreparationTask: Task<OtzariaPreparedCorpusGeneration, Error>?
    static func restoreForAppLaunch() async throws -> Bool {
        // A second scene must not recover/finalize another scene's live commit.
        if installationInProgress { return OtzariaMaktabahBridge.shared.isEnabled }
        // Keep the original owner through detached recovery and activation.
        installationInProgress = true
        defer { installationInProgress = false }
        let storage = try OtzariaDatabaseStorage()
        let installer = OtzariaDatabaseInstaller()
        // Ambiguous interrupted promotion may require a full SQLite scan. Keep
        // that work off the main actor so iOS can finish creating the scene.
        try await Task.detached(priority: .utility) {
            try OtzariaCorpusGenerationInstaller.recover(storage: storage)
            try installer.recoverInterruptedInstallation(storage: storage)
        }.value
        let fileManager = FileManager.default
        let interruptedPromotion = fileManager.fileExists(
            atPath: storage.pendingInstallationManifestURL.path
        ) || fileManager.fileExists(atPath: storage.previousDatabaseURL.path)
        if interruptedPromotion,
           fileManager.fileExists(atPath: storage.finalDatabaseURL.path) {
            do {
                try OtzariaMaktabahBridge.shared.activateManagedDatabase(
                    at: storage.finalDatabaseURL
                )
                try installer.completePromotion(storage: storage)
                return true
            } catch {
                let commitError = error
                OtzariaMaktabahBridge.shared.resetConnection()
                OtzariaTantivySearchRepository.shared.closeAllEngines()
                try installer.rollbackPromotion(storage: storage)
                if try OtzariaMaktabahBridge.shared.restoreDatabaseIfPossible() { return true }
                throw commitError
            }
        }
        let restored = try OtzariaMaktabahBridge.shared.restoreDatabaseIfPossible()
        if restored {
            try installer.completePromotion(storage: storage)
        }
        return restored
    }

    static var shouldSetupTarjamahConnection: Bool {
        !OtzariaMaktabahBridge.shared.isEnabled
    }

    static var shouldCheckCoreDatabaseUpdate: Bool {
        !OtzariaMaktabahBridge.shared.isEnabled
    }

    static func installDatabase(from url: URL) throws {
        guard !installationInProgress else {
            throw OtzariaDatabaseBootstrapError.atomicInstallFailed(
                String(localized: "otzaria.update.error.running")
            )
        }
        try OtzariaMaktabahBridge.shared.installDatabase(from: url)
    }

    @discardableResult
    static func downloadAndInstallManagedDatabase(
        expectedRelease: OtzariaLibraryRelease? = nil,
        mode: OtzariaCorpusInstallationMode = .databaseOnly,
        beforePromotion: @MainActor () throws -> Void = {},
        progress: @escaping OtzariaDatabaseBootstrapService.ProgressHandler
    ) async throws -> OtzariaManagedDatabaseInstallResult {
        guard !installationInProgress else {
            throw OtzariaDatabaseBootstrapError.atomicInstallFailed(
                String(localized: "otzaria.update.error.running")
            )
        }
        installationInProgress = true
        defer { installationInProgress = false }
        let requestedSelection = OtzariaDatabaseAccessController.shared.selectionObservation()
        if case .databaseAndZayit = mode {
            let selectedStorage = try OtzariaDatabaseStorage()
            guard requestedSelection.source == .managedInternal,
                  requestedSelection.url?.standardizedFileURL == selectedStorage.finalDatabaseURL.standardizedFileURL,
                  selectedStorage.profileID == OtzariaDataProfileRegistry.productionID else {
                throw ITorahSharedContainerError.invalidDataset("Select the managed library before its paired update.")
            }
        }
        let service = OtzariaDatabaseBootstrapService.shared
        let task = Task {
            let storage = try OtzariaDatabaseStorage()
            try await Task.detached(priority: .utility) {
                try OtzariaCorpusGenerationInstaller.recover(storage: storage)
            }.value
            return try await service.prepareManagedDatabase(expectedRelease: expectedRelease, progress: progress)
        }
        preparationTask = task
        defer { preparationTask = nil }
        let preparation: OtzariaDatabaseBootstrapService.Preparation
        do {
            preparation = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
        } catch is CancellationError {
            throw OtzariaDatabaseBootstrapError.cancelled
        }
        preparationTask = nil
        let prepared = preparation.prepared
        let storage = preparation.storage
        if case .databaseAndZayit = mode {
            return try await installPreparedCorpus(
                preparation, selection: requestedSelection, beforePromotion: beforePromotion, progress: progress
            )
        }
        do {
            guard !task.isCancelled, !Task.isCancelled else {
                throw OtzariaDatabaseBootstrapError.cancelled
            }
            try beforePromotion()
        } catch {
            await service.discardPrepared(prepared, storage: storage)
            throw error
        }

        // No active SQLite handle may survive replacement of the managed DB.
        OtzariaMaktabahBridge.shared.resetConnection()
        OtzariaTantivySearchRepository.shared.closeAllEngines()

        let finalURL: URL
        do {
            finalURL = try await service.promote(prepared, storage: storage, progress: progress)
        } catch {
            // promote() already restored its own failed filesystem commit.
            // Do not invoke rollback a second time and delete that old file.
            _ = try OtzariaMaktabahBridge.shared.restoreDatabaseIfPossible()
            throw error
        }
        do {
            try OtzariaMaktabahBridge.shared.activateManagedDatabase(at: finalURL)
            try await service.finishSuccessfulInstall(storage: storage)
        } catch {
            let activationError = error
            let hadPrevious = FileManager.default.fileExists(
                atPath: storage.previousDatabaseURL.path
            )
            OtzariaMaktabahBridge.shared.resetConnection()
            OtzariaTantivySearchRepository.shared.closeAllEngines()
            do {
                try await service.rollbackFailedActivation(storage: storage)
            } catch {
                throw OtzariaDatabaseBootstrapError.atomicInstallFailed(
                    "activation failed (\(activationError.localizedDescription)); rollback failed (\(error.localizedDescription))"
                )
            }
            OtzariaMaktabahBridge.shared.resetConnection()
            if hadPrevious {
                do {
                    guard try OtzariaMaktabahBridge.shared.restoreDatabaseIfPossible() else {
                        throw OtzariaDatabaseBootstrapError.atomicInstallFailed(
                            "rollback restored the previous file but it could not be activated"
                        )
                    }
                } catch {
                    throw OtzariaDatabaseBootstrapError.atomicInstallFailed(
                        "activation failed (\(activationError.localizedDescription)); previous database restore failed (\(error.localizedDescription))"
                    )
                }
            }
            throw activationError
        }
        return result(preparation, finalURL: finalURL)
    }

    private static func result(
        _ preparation: OtzariaDatabaseBootstrapService.Preparation, finalURL: URL
    ) -> OtzariaManagedDatabaseInstallResult {
        let prepared = preparation.prepared
        return OtzariaManagedDatabaseInstallResult(
            release: prepared.release,
            finalURL: finalURL,
            resumeFromBytes: preparation.resumeFromBytes,
            downloadedBytes: prepared.release.compressedSize,
            actualSHA256: preparation.actualSHA256,
            downloadElapsedSeconds: preparation.downloadElapsedSeconds,
            verificationElapsedSeconds: preparation.verificationElapsedSeconds,
            extractionElapsedSeconds: prepared.extractionElapsedSeconds,
            validationElapsedSeconds: prepared.validationElapsedSeconds,
            databaseFileSize: prepared.databaseFileSize
        )
    }

    static func cancelManagedDatabaseDownload() {
        preparationTask?.cancel()
        corpusPreparationTask?.cancel()
    }

    private static func installPreparedCorpus(
        _ preparation: OtzariaDatabaseBootstrapService.Preparation,
        selection: OtzariaDatabaseAccessController.SelectionObservation,
        beforePromotion: @MainActor () throws -> Void,
        progress: @escaping OtzariaDatabaseBootstrapService.ProgressHandler
    ) async throws -> OtzariaManagedDatabaseInstallResult {
        let storage = preparation.storage
        let prepared = preparation.prepared
        let service = OtzariaDatabaseBootstrapService.shared
        guard OtzariaDatabaseAccessController.shared.selectionObservation() == selection,
              selection.source == .managedInternal,
              selection.url?.standardizedFileURL == storage.finalDatabaseURL.standardizedFileURL,
              let lexical = OtzariaMagicDictionaryManager.shared.validatedDatabaseURL,
              lexical.standardizedFileURL == OtzariaCorpusGenerationInstaller.lexicalURL.standardizedFileURL else {
            await service.discardPrepared(prepared, storage: storage)
            throw ITorahSharedContainerError.invalidDataset(
                "Paired update requires the selected managed library and its existing shared lexical resource."
            )
        }
        let task = Task.detached(priority: .utility) {
            let previous = try OtzariaCorpusGenerationInstaller.capturePrevious(storage: storage)
            let index = try await ZayitSearchArtifactService.shared.prepareForCorpus(
                database: prepared, lexicalDatabaseURL: lexical
            ) { update in
                let fraction: Double
                switch update {
                case let .downloading(completed, total), let .installing(completed, total):
                    fraction = total > 0 ? min(1, max(0, Double(completed) / Double(total))) : 0
                default: fraction = 0
                }
                progress(.init(stage: .installing, fraction: fraction,
                    detail: String(localized: "Preparing search for the updated library", table: "TorahCorpusUpdate")))
            }
            return OtzariaPreparedCorpusGeneration(previous: previous, index: index)
        }
        corpusPreparationTask = task
        defer { corpusPreparationTask = nil }
        let corpus: OtzariaPreparedCorpusGeneration
        do {
            corpus = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            try Task.checkCancellation()
            guard !task.isCancelled else { throw CancellationError() }
            try beforePromotion()
        } catch {
            // The original verified archive remains available for DB-only or
            // retry. Only this operation's unique extracted candidate is removed.
            await service.discardPrepared(prepared, storage: storage)
            if let value = try? await task.value {
                try? FileManager.default.removeItem(at: value.index.stagingURL)
            }
            throw error
        }
        corpusPreparationTask = nil
        OtzariaTantivySearchRepository.shared.closeAllEngines()
        // The original grouped publisher owns its exact rollback/retirement.
        // A missing or unreadable group record after an error is not evidence
        // of a safe outcome. The bridge scope closes on error; this caller must
        // neither reopen managed bytes nor discard uncertain staged members.
        let finalURL = try await Task.detached(priority: .utility) {
            try OtzariaCorpusGenerationInstaller.publish(
                database: prepared, storage: storage, index: corpus.index,
                previous: corpus.previous, selection: selection
            )
        }.value
        await service.finishSuccessfulCorpusInstall(storage: storage)
        progress(.init(stage: .ready, fraction: 1, detail: String(format: String(localized: "bootstrap.status.ready"), MaayanotName.otzaria.text)))
        return result(preparation, finalURL: finalURL)
    }
}
