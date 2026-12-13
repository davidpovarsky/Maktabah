//
//  BootstrapManager.swift
//  Maktabah-iOS
//
//  Created by Ghoys Mawahib on 03/05/26.
//

import OSLog
import SwiftUI

extension OtzariaSearchError: OtzariaStorageCapacityError {
    var storageCapacityFailure: OtzariaStorageCapacityFailure? {
        guard case let .insufficientStorage(required, available) = self else { return nil }
        return OtzariaStorageCapacityFailure(
            requiredBytes: Int64(clamping: required),
            availableBytes: Int64(clamping: available)
        )
    }
}

// MARK: - Bootstrap

/// Only the initial Otzaria library reload belongs to the process. Each window
/// keeps its own manager, presentation state, retries and download controls.
@MainActor private enum OtzariaWindowStartup {
    struct Library: Equatable {
        let backendGeneration: UInt64
        let databaseGeneration: UInt64
        let profile: String
        let selection: OtzariaDatabaseAccessController.SelectionObservation
        let inode: UInt64
        let size: UInt64
        let modified: Date
    }

    static var prepared: Library?
    private static var restoring: Task<Bool, Error>?

    static func restore() async throws -> Bool {
        // A concurrent restore otherwise sees the adapter's installation-in-progress
        // fallback. Let each window verify its own selection after recovery.
        while let previous = restoring { _ = await previous.result }
        let task = Task { @MainActor in
            defer { restoring = nil }
            return try await OtzariaBootstrapAdapter.restoreForAppLaunch()
        }
        restoring = task
        return try await task.value
    }

    static func current(_ coordinator: BackendCoordinator) -> Library? {
        let bridge = OtzariaMaktabahBridge.shared
        let access = OtzariaDatabaseAccessController.shared
        let selection = access.selectionObservation()
        let generation = bridge.generationSnapshot()
        let profile = OtzariaDataProfileRegistry.activeProfileID
        guard coordinator === BackendCoordinator.shared, !coordinator.isTransitioning,
              coordinator.pendingBackendID == nil, coordinator.activeBackendID == .otzaria,
              coordinator.committedBackendID == .otzaria, coordinator.usesNativeMaktabahDataPath,
              let url = selection.url, url == bridge.databaseURL,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let inode = attributes[.systemFileNumber] as? NSNumber,
              let size = attributes[.size] as? NSNumber,
              let modified = attributes[.modificationDate] as? Date,
              selection == access.selectionObservation(), generation == bridge.generationSnapshot(),
              profile == OtzariaDataProfileRegistry.activeProfileID else { return nil }
        return Library(backendGeneration: coordinator.generation, databaseGeneration: generation,
                       profile: profile, selection: selection, inode: inode.uint64Value,
                       size: size.uint64Value, modified: modified)
    }
}

@MainActor
@Observable
final class iOSBootstrapManager {
    var isReady = false
    var coreDownloadState = CoreDownloadProgressState()
    var isChecking: Bool
    var requiresInitialSourceSelection: Bool
    var requiresSefariaConfirmation = false
    var isUpdating = false
    var isCancellable = false

    // Core update alert state
    var showCoreUpdateAlert = false
    var availableCoreVersion: String?

    private let downloader = CoreDatabaseDownloader()
    private var didPrepare = false
    private var explicitReload = false
    private var managedDownloadTask: Task<Void, Never>?
    private var managedDownloadGeneration = UUID()
    private let backendCoordinator: BackendCoordinator
    private var isInitialDownload = false

    init(backendCoordinator: BackendCoordinator = .shared) {
        self.backendCoordinator = backendCoordinator
        requiresInitialSourceSelection = false
        isChecking = true

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-bootstrapInsufficientSpacePreview") {
            requiresInitialSourceSelection = false
            didPrepare = true
            presentInsufficientSpace(
                required: 8_500_000_000,
                available: 1_200_000_000
            )
        }
        #endif
    }

    func prepareIfNeeded() async {
        guard !didPrepare else { return }
        didPrepare = true
        let allowReuse = !explicitReload
        explicitReload = false

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-smokeBypassBootstrap") {
            if backendCoordinator.committedBackendID == .otzaria {
                _ = try? await OtzariaBootstrapAdapter.restoreForAppLaunch()
            }
            finishSetup()
            return
        }
        #endif

        if AppConfig.hasCustomDatabaseFolder() {
            if let customPath = AppConfig.databaseFilesPath {
                let customUrl = URL(fileURLWithPath: customPath)
                let parentUrl = customUrl.deletingLastPathComponent()
                if DatabaseManager.validateDatabaseFolder(parentUrl) == nil {
                    finishSetup()
                    return
                } else {
                    AppConfig.resetCustomModeKey()
                    if !AppConfig.setupBundleMode() {
                        Logger.app.error("Failed to setup bundle mode during custom mode validation fallback")
                    }
                }
            } else {
                AppConfig.resetCustomModeKey()
                if !AppConfig.setupBundleMode() {
                    Logger.app.error("Failed to setup bundle mode during custom path fallback")
                }
            }
        }

        if backendCoordinator.committedBackendID == .sefaria || backendCoordinator.committedBackendID == .sefariaEmbedded {
            finishSetup()
            return
        }

        let restored: Bool
        do {
            restored = try await OtzariaWindowStartup.restore()
        } catch {
            OtzariaWindowStartup.prepared = nil
            presentError(
                title: String(localized: "bootstrap.error.savedDatabase.title"),
                detail: String(localized: "bootstrap.error.savedDatabase.detail")
            )
            return
        }

        switch backendCoordinator.resolveStartup(hasValidOtzariaInstallation: restored) {
        case .ready(.otzaria) where restored && allowReuse:
            finishSetup(windowStartup: OtzariaWindowStartup.current(backendCoordinator))
        case .ready:
            finishSetup()
        case .chooseSource:
            OtzariaWindowStartup.prepared = nil
            showSourceSelection()
        case .configureOtzaria:
            OtzariaWindowStartup.prepared = nil
            showOtzariaConfiguration()
        }
    }

    func selectInitialSource(_ source: BackendID) {
        switch source {
        case .sefaria:
            backendCoordinator.beginConfiguration(of: .sefaria)
            requiresInitialSourceSelection = false
            requiresSefariaConfirmation = true
            isChecking = false
        case .sefariaEmbedded:
            backendCoordinator.commit(.sefariaEmbedded)
            requiresInitialSourceSelection = false
            isChecking = false
            finishSetup()
        case .otzaria:
            backendCoordinator.beginConfiguration(of: .otzaria)
            showOtzariaConfiguration()
        }
    }

    func confirmSefariaSelection() {
        backendCoordinator.commit(.sefaria)
        requiresSefariaConfirmation = false
        finishSetup()
    }

    func returnFromSefariaConfirmation() {
        backendCoordinator.cancelConfiguration()
        showSourceSelection()
    }

    func installOtzariaDatabase(from url: URL) {
        do {
            try OtzariaBootstrapAdapter.installDatabase(from: url)
            backendCoordinator.commit(.otzaria)
            finishSetup()
        } catch {
            presentError(
                title: String(localized: "bootstrap.error.selectedDatabase.title"),
                detail: String(localized: "bootstrap.error.selectedDatabase.detail")
            )
        }
    }

    func handleDatabaseImportFailure() {
        presentError(
            title: String(localized: "bootstrap.error.selectedDatabase.title"),
            detail: String(localized: "bootstrap.error.selectedDatabase.detail")
        )
    }

    func startDownload() {
        isInitialDownload = true
        managedDownloadTask?.cancel()
        managedDownloadGeneration = UUID()
        let generation = managedDownloadGeneration
        isChecking = false
        coreDownloadState.phase = .downloading
        coreDownloadState.progress = 0
        coreDownloadState.errorPresentation = nil
        coreDownloadState.detail = String(localized: "bootstrap.status.connecting")

        managedDownloadTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if managedDownloadGeneration == generation {
                    // Retire queued progress without clearing a newer attempt.
                    managedDownloadGeneration = UUID()
                    managedDownloadTask = nil
                }
            }
            do {
                try Task.checkCancellation()
                try await OtzariaBootstrapAdapter.downloadAndInstallManagedDatabase { [weak self] update in
                    Task { @MainActor in
                        guard let self, self.managedDownloadGeneration == generation else { return }
                        self.coreDownloadState.phase = .downloading
                        self.coreDownloadState.progress = update.fraction * 0.25
                        self.coreDownloadState.detail = update.detail
                    }
                }
                guard !Task.isCancelled, managedDownloadGeneration == generation else { return }
                // Database is activated and verified; commit Otzaria so reader and library are functional
                backendCoordinator.commit(.otzaria)
                finishSetup()

                // Decouple search package download/install into a background task without blocking UI setup
                Task.detached(priority: .utility) {
                    do {
                        _ = try await OtzariaMagicDictionaryManager.shared.refreshIfNeeded(force: false)
                        OtzariaFileLogger.shared.log("[BootstrapManager] Background search package install completed successfully")
                    } catch {
                        OtzariaFileLogger.shared.log("[BootstrapManager] Background search package install skipped or failed: \(error.localizedDescription)")
                    }
                }
            } catch let error as OtzariaDatabaseBootstrapError {
                guard managedDownloadGeneration == generation else { return }
                if case .cancelled = error {
                    coreDownloadState.phase = .confirmation
                    coreDownloadState.progress = 0
                    coreDownloadState.detail = ""
                    coreDownloadState.errorPresentation = nil
                } else {
                    presentBootstrapError(error)
                }
            } catch is CancellationError {
                guard managedDownloadGeneration == generation else { return }
                coreDownloadState.phase = .confirmation
                coreDownloadState.progress = 0
                coreDownloadState.detail = ""
                coreDownloadState.errorPresentation = nil
            } catch {
                guard managedDownloadGeneration == generation else { return }
                presentInstallError(error)
            }
        }
    }

    func cancelManagedDownload() {
        managedDownloadGeneration = UUID()
        // The adapter propagates this task's cancellation to its own preparation.
        // A different scene or optional search download has a separate owner.
        managedDownloadTask?.cancel()
        managedDownloadTask = nil
        coreDownloadState.phase = .confirmation
        coreDownloadState.progress = 0
        coreDownloadState.detail = ""
        coreDownloadState.errorPresentation = nil
    }

    func continueWithLibraryOnly() {
        if OtzariaMaktabahBridge.shared.isEnabled {
            backendCoordinator.commit(.otzaria)
            finishSetup()
        } else {
            presentError(
                title: String(localized: "bootstrap.error.databaseRequired.title"),
                detail: String(localized: "bootstrap.error.databaseRequired.detail")
            )
        }
    }

    private func installRecommendedSearchData(generation: UUID) async throws {
        coreDownloadState.detail = String(localized: "bootstrap.status.sharedLexical")
        do {
            _ = try await OtzariaMagicDictionaryManager.shared.refreshIfNeeded(force: true)
        } catch {
            OtzariaFileLogger.shared.log("[BootstrapManager] Shared lexical dictionary refresh skipped: \(error.localizedDescription)")
        }
        coreDownloadState.progress = 0.35
        guard managedDownloadGeneration == generation,
              let databasePath = OtzariaMaktabahBridge.shared.databasePath,
              let databaseURL = OtzariaMaktabahBridge.shared.databaseURL else {
            return
        }
        let lexicalURL = OtzariaMagicDictionaryManager.shared.validatedDatabaseURL

        do {
            _ = try await OtzariaSearchArtifactService.shared.install(databasePath: databasePath) { [weak self] update in
                Task { @MainActor in
                    guard let self, self.managedDownloadGeneration == generation else { return }
                    let fraction = update.totalBytes > 0
                        ? Double(update.completedBytes) / Double(update.totalBytes) : 0
                    self.coreDownloadState.progress = 0.35 + min(1, fraction) * 0.35
                    self.coreDownloadState.detail = String(localized: "bootstrap.status.otzariaSearch")
                }
            }
        } catch {
            OtzariaFileLogger.shared.log("[BootstrapManager] Otzaria search artifact install skipped: \(error.localizedDescription)")
        }

        if let lexicalURL {
            do {
                try await ZayitSearchArtifactService.shared.install(
                    databaseURL: databaseURL,
                    lexicalDatabaseURL: lexicalURL
                ) { [weak self] state in
                    Task { @MainActor in
                        guard let self, self.managedDownloadGeneration == generation else { return }
                        switch state {
                        case .downloading(let completed, let total), .installing(let completed, let total):
                            let fraction = total > 0 ? Double(completed) / Double(total) : 0
                            self.coreDownloadState.progress = 0.70 + min(1, fraction) * 0.30
                        default: break
                        }
                        self.coreDownloadState.detail = String(localized: "bootstrap.status.zayitSearch")
                    }
                }
            } catch {
                OtzariaFileLogger.shared.log("[BootstrapManager] Zayit search artifact install skipped: \(error.localizedDescription)")
            }
        }
        coreDownloadState.progress = 1
    }

    private func presentBootstrapError(_ error: OtzariaDatabaseBootstrapError) {
        if !presentStorageErrorIfNeeded(error) {
            presentError(
                title: String(localized: "bootstrap.error.install.title"),
                detail: String(localized: "bootstrap.error.install.detail")
            )
        }
    }

    private func presentInstallError(_ error: Error) {
        if !presentStorageErrorIfNeeded(error) {
            presentError(
                title: String(localized: "bootstrap.error.install.title"),
                detail: String(localized: "bootstrap.error.install.detail")
            )
        }
    }

    @discardableResult
    private func presentStorageErrorIfNeeded(_ error: Error) -> Bool {
        guard let failure = OtzariaStorageErrorNormalizer.failure(
            for: error,
            fallbackAvailableBytes: currentAvailableStorageBytes()
        ) else { return false }
        presentInsufficientSpace(failure)
        return true
    }

    private func presentInsufficientSpace(required: Int64, available: Int64) {
        presentInsufficientSpace(OtzariaStorageCapacityFailure(
            requiredBytes: max(0, required),
            availableBytes: max(0, available)
        ))
    }

    private func presentInsufficientSpace(_ failure: OtzariaStorageCapacityFailure) {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let detail: String
        if let required = failure.requiredBytes,
           let available = failure.availableBytes,
           let missing = failure.missingBytes {
            let format = String(localized: "bootstrap.error.space.detail")
            detail = String(
                format: format,
                locale: .current,
                formatter.string(fromByteCount: required),
                formatter.string(fromByteCount: available),
                formatter.string(fromByteCount: missing)
            )
        } else if let available = failure.availableBytes {
            let format = String(localized: "bootstrap.error.space.detail.availableOnly")
            detail = String(
                format: format,
                locale: .current,
                formatter.string(fromByteCount: available)
            )
        } else {
            detail = String(localized: "bootstrap.error.space.detail.unknown")
        }
        presentError(
            title: String(localized: "bootstrap.error.space.title"),
            detail: detail,
            guidance: String(localized: "bootstrap.error.space.guidance")
        )
    }

    private func currentAvailableStorageBytes() -> Int64? {
        guard let storage = try? OtzariaDatabaseStorage() else { return nil }
        for url in [storage.downloadsRoot, storage.otzariaRoot, storage.appSupportRoot] {
            let available = storage.availableCapacity(at: url)
            if available > 0 { return available }
        }
        return nil
    }

    private func presentError(title: String, detail: String, guidance: String? = nil) {
        isChecking = false
        coreDownloadState.progress = 0
        coreDownloadState.errorPresentation = CoreDownloadErrorPresentation(
            title: title,
            detail: detail,
            guidance: guidance
        )
        coreDownloadState.phase = .error(detail)
    }

    private func finishSetup(windowStartup: OtzariaWindowStartup.Library? = nil) {
        if isInitialDownload {
            WelcomeScreenManager.suppressForFreshInstall()
        }
        // Reload posts libraryFolderChanged to every reader. A second scene
        // opening the same prepared library is not a change of library.
        if windowStartup == nil || windowStartup != OtzariaWindowStartup.prepared {
            OtzariaWindowStartup.prepared = nil
            if backendCoordinator.usesNativeMaktabahDataPath {
                DatabaseManager.shared.reloadConnectionAndLibrary()
            } else {
                LibraryDataManager.shared.resetState()
            }
            if let windowStartup, OtzariaWindowStartup.current(backendCoordinator) == windowStartup {
                OtzariaWindowStartup.prepared = windowStartup
            }
        }
        isChecking = false
        requiresSefariaConfirmation = false
        coreDownloadState.errorPresentation = nil
        isReady = true

        // Check for core database updates (non-blocking, throttled 6 months)
        if backendCoordinator.usesNativeMaktabahDataPath,
           OtzariaBootstrapAdapter.shouldCheckCoreDatabaseUpdate {
            checkCoreDatabaseUpdate()
        }
    }

    private func checkCoreDatabaseUpdate() {
        // Hanya check jika di bundle mode dan core files sudah ada
        guard AppConfig.isUsingBundleMode, downloader.areCoreFilesReady() else { return }

        Task.detached(priority: .low) { [weak self] in
            let result = await CoreUpdateChecker.checkAsync()

            guard case let .updateAvailable(newVersion) = result else { return }

            await MainActor.run { [weak self] in
                self?.availableCoreVersion = newVersion
                self?.showCoreUpdateAlert = true
            }
        }
    }

    func performCoreUpdate() {
        guard let version = availableCoreVersion else { return }
        isUpdating = true
        resetDownloadState()

        downloader.updateToVersion(
            version,
            onProgress: makeProgressHandler(),
            onCompletion: { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self else { return }

                    if let error {
                        handleDownloadError(error)
                        showCoreUpdateAlert = false
                        isUpdating = false
                        return
                    }

                    // Berhasil - reload database
                    DatabaseManager.shared.reloadConnectionAndLibrary()
                    showCoreUpdateAlert = false
                    availableCoreVersion = nil
                    isUpdating = false
                }
            }
        )
    }

    private func resetDownloadState() {
        coreDownloadState.phase = .downloading
        coreDownloadState.progress = 0
        coreDownloadState.detail = ""
    }

    private func makeProgressHandler() -> @Sendable (Double, String) -> Void {
        { [weak self] progress, detail in
            Task { @MainActor [weak self] in
                self?.handleDownloadProgress(progress: progress, detail: detail)
            }
        }
    }

    private func handleDownloadProgress(progress: Double, detail: String) {
        coreDownloadState.progress = progress
        coreDownloadState.detail = detail
    }

    private func handleDownloadError(_ error: Error) {
        coreDownloadState.phase = .error(error.localizedDescription)
        coreDownloadState.progress = 0
    }

    func reloadLibrary(isCancellable: Bool = false) {
        self.isCancellable = isCancellable
        explicitReload = true
        didPrepare = false
        isInitialDownload = false
        isReady = false
        Task { [weak self] in
            await self?.prepareIfNeeded()
        }
    }

    func configureBackend(_ backendID: BackendID) {
        guard backendID != backendCoordinator.activeBackendID else { return }
        if backendID == .sefaria {
            backendCoordinator.commit(.sefaria)
            return
        }
        if backendID == .sefariaEmbedded {
            backendCoordinator.commit(.sefariaEmbedded)
            return
        }
        if OtzariaMaktabahBridge.shared.isEnabled {
            backendCoordinator.commit(.otzaria)
            return
        }
        backendCoordinator.beginConfiguration(of: .otzaria)
        isReady = false
        showOtzariaConfiguration()
    }

    func returnFromOtzariaConfiguration() {
        cancelManagedDownload()
        backendCoordinator.cancelConfiguration()
        coreDownloadState.errorPresentation = nil
        if backendCoordinator.committedBackendID != .sefaria && backendCoordinator.committedBackendID != .sefariaEmbedded {
            showSourceSelection()
        } else {
            requiresInitialSourceSelection = false
            isChecking = false
            isReady = true
        }
    }

    private func showSourceSelection() {
        requiresInitialSourceSelection = true
        requiresSefariaConfirmation = false
        isChecking = false
        isReady = false
        coreDownloadState.errorPresentation = nil
    }

    private func showOtzariaConfiguration() {
        requiresInitialSourceSelection = false
        requiresSefariaConfirmation = false
        isChecking = false
        isReady = false
        coreDownloadState.totalSizeString = ""
        coreDownloadState.errorPresentation = nil
        coreDownloadState.phase = .confirmation
    }

    func cancelDownload() {
        SettingsActions.cancelBundleModeSwitch()
        isChecking = false
        isReady = true
    }

    func chooseLibraryFolder() {
        _ = SettingsActions.selectLibraryFolder(showSuccessAlert: false, shouldTerminateOnCancel: false, onCompletion: { [weak self] success in
            if success {
                Task { @MainActor in
                    if OtzariaMaktabahBridge.shared.isEnabled {
                        self?.backendCoordinator.commit(.otzaria)
                    }
                    self?.finishSetup()
                }
            }
        })
    }
}
