import OSLog

#if os(iOS) && !MAKTABAH_EXTENSION
/// App-only composition. Every scene continues observing the original owners;
/// the extension never creates a second UI model or sends data in a signal.
@MainActor
final class MaktabahSharedUserDataObserver {
    static let shared = MaktabahSharedUserDataObserver()

    private let logger = Logger(subsystem: "com.davidpovarsky.chavrusatext", category: "UserDataRefresh")
    private var observation: SharedUserDataChangeSignal.Observation?

    private init() {}

    /// Called only after the original app stores have been prepared. Repeated
    /// activation is harmless and retries a previous registration failure.
    func start() {
        guard observation == nil else { return }
        observation = SharedUserDataChangeSignal.userData.observe {
            AnnotationStore.shared.reloadAfterExternalChanges()
            HistoryViewModel.shared.reloadFromDatabase()
            // Original annotation insertion already queued the upload in its
            // SQLite transaction. This existing owner honors the user's
            // iCloud choice and coalesces its own pending upload/delete work.
            CloudKitSyncManager.shared.retryAllPendingOperations()
        }
        if observation == nil {
            logger.error("User-data change observation could not start; activation reload remains available.")
        }
    }
}
#endif
