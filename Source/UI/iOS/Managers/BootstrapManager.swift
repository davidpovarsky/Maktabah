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
            restored = try await OtzariaBootstrapAdapter.restoreForAppLaunch()
        } catch {
            presentError(
                title: String(localized: "bootstrap.error.savedDatabase.title"),
                detail: String(format: String(localized: "bootstrap.error.savedDatabase.detail"), MaayanotName.otzaria.text)
            )
            return
        }

        switch backendCoordinator.resolveStartup(hasValidOtzariaInstallation: restored) {
        case .ready:
            finishSetup()
        case .chooseSource:
            showSourceSelection()
        case .configureOtzaria:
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
                detail: String(format: String(localized: "bootstrap.error.selectedDatabase.detail"), MaayanotName.otzaria.text)
            )
        }
    }

    func handleDatabaseImportFailure() {
        presentError(
            title: String(localized: "bootstrap.error.selectedDatabase.title"),
            detail: String(format: String(localized: "bootstrap.error.selectedDatabase.detail"), MaayanotName.otzaria.text)
        )
    }

    func startDownload(includingSearchData: Bool = true) {
        isInitialDownload = true
        managedDownloadTask?.cancel()
        managedDownloadGeneration = UUID()
        let generation = managedDownloadGeneration
        isChecking = false
        coreDownloadState.phase = .downloading
        coreDownloadState.progress = 0
        coreDownloadState.errorPresentation = nil
        coreDownloadState.detail = String(format: String(localized: "bootstrap.status.connecting"), MaayanotName.otzaria.text)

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
                        self.coreDownloadState.progress = update.fraction
                        self.coreDownloadState.detail = update.detail
                    }
                }
                guard !Task.isCancelled, managedDownloadGeneration == generation else { return }
                // Database is activated and verified; commit Otzaria so reader and library are functional
                backendCoordinator.commit(.otzaria)
                finishSetup()

                // The books can be read now; the search data follows in the background.
                guard includingSearchData else { return }
                Task { [weak self] in await self?.installRecommendedSearchData() }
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

    /// Installs the library if there is none yet, without the search data.
    func continueWithLibraryOnly() {
        if OtzariaMaayanotBridge.shared.isEnabled {
            backendCoordinator.commit(.otzaria)
            finishSetup()
        } else {
            startDownload(includingSearchData: false)
        }
    }

    /// The parts of "Download and install all" that search needs: the shared
    /// dictionary and both indexes, one after another to limit peak storage.
    /// An index exists only if one was published for this exact library version.
    private func installRecommendedSearchData() async {
        func log(_ message: String) {
            OtzariaFileLogger.shared.log("[BootstrapManager] Search data: \(message)")
        }
        var missing: [String] = []

        do {
            _ = try await OtzariaMagicDictionaryManager.shared.refreshIfNeeded(force: false)
            log("shared dictionary ready")
        } catch {
            missing.append(String(localized: "bootstrap.component.sharedLexical.title"))
            log("shared dictionary not installed: \(error.localizedDescription)")
        }

        guard let databasePath = OtzariaMaayanotBridge.shared.databasePath else {
            log("stopped, the library database is no longer selected")
            return
        }
        let hasOtzariaIndex = await Task.detached(priority: .utility) {
            (try? OtzariaSearchIndexManager.shared.validateCurrentIndex(databasePath: databasePath)) != nil
        }.value
        let otzaria = OtzariaTextSearchViewModel()
        var otzariaIsReady = hasOtzariaIndex
        if !otzariaIsReady { otzariaIsReady = await otzaria.installManagedArtifactAndWait() }
        if otzariaIsReady {
            log("Otzaria index ready")
        } else {
            missing.append(String(format: String(localized: "bootstrap.component.otzariaSearch.title"), MaayanotName.otzaria.text))
            log("Otzaria index not installed: \(otzaria.errorMessage ?? "unknown reason")")
        }

        // The shared controller also tells an open search screen about the change.
        let zayit = ZayitSearchDataController.shared
        await zayit.refresh()
        if !zayit.state.isReady { await zayit.install() }
        if zayit.state.isReady {
            log("Zayit index ready")
        } else {
            missing.append(String(format: String(localized: "bootstrap.component.zayit.title"), MaayanotName.zayit.text))
            log("Zayit index not installed: \(zayit.state)")
        }

        guard !missing.isEmpty else {
            log("all components installed")
            return
        }
        log("finished with \(missing.count) missing component(s)")
        guard backendCoordinator.activeBackendID == .otzaria else { return }
        ReusableFunc.showAlert(
            title: String(localized: "bootstrap.searchData.missing.title"),
            message: String(
                format: String(localized: "bootstrap.searchData.missing.detail"),
                missing.joined(separator: ", "), MaayanotName.settings.text, MaayanotName.searchData.text
            )
        )
    }

    private func presentBootstrapError(_ error: OtzariaDatabaseBootstrapError) {
        if !presentStorageErrorIfNeeded(error) {
            presentError(
                title: String(format: String(localized: "bootstrap.error.install.title"), MaayanotName.otzaria.text),
                detail: String(format: String(localized: "bootstrap.error.install.detail"), MaayanotName.otzaria.text)
            )
        }
    }

    private func presentInstallError(_ error: Error) {
        if !presentStorageErrorIfNeeded(error) {
            presentError(
                title: String(format: String(localized: "bootstrap.error.install.title"), MaayanotName.otzaria.text),
                detail: String(format: String(localized: "bootstrap.error.install.detail"), MaayanotName.otzaria.text)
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
                formatter.string(fromByteCount: missing),
                MaayanotName.otzaria.text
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

    private func finishSetup() {
        if isInitialDownload {
            WelcomeScreenManager.suppressForFreshInstall()
        }
        if backendCoordinator.usesNativeMaayanotDataPath {
            BookMutationEngine.shared.switchLibraryFolder()
        } else {
            LibraryCatalogStore.shared.resetState()
        }
        isChecking = false
        requiresSefariaConfirmation = false
        coreDownloadState.errorPresentation = nil
        isReady = true

        // Check for core database updates (non-blocking, throttled 6 months)
        if backendCoordinator.usesNativeMaayanotDataPath,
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
                    BookMutationEngine.shared.switchLibraryFolder()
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
        if OtzariaMaayanotBridge.shared.isEnabled {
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
        // Only a new installation gets here, and it has no older version to compare.
        WelcomeScreenManager.suppressForFreshInstall()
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
                    if OtzariaMaayanotBridge.shared.isEnabled {
                        self?.backendCoordinator.commit(.otzaria)
                    }
                    self?.finishSetup()
                }
            }
        })
    }
}
