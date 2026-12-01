import Foundation

enum MaktabahStudyURLScheme {
    static var current: String {
        #if DEBUG
        "maktabah-debug"
        #else
        "maktabah"
        #endif
    }
}

#if os(iOS)
import ChavrusaUIRoutingHost

@MainActor
enum MaktabahStudyURLHandler {
    static func handle(_ url: URL, manager: iOSNavigationManager) -> Bool {
        let scheme = MaktabahStudyURLScheme.current
        guard MaktabahStudyLinkRequest.recognizes(url, scheme: scheme) else { return false }
        Task { @MainActor in
            do {
                let request = try MaktabahStudyLinkRequest.decode(url, scheme: scheme)
                let result = try await MaktabahNativeRoutingComposition.shared.open(study: request, manager: manager)
                try NativeIntentOutcome.requireVisibleAcknowledgement(result)
            } catch {
                // Never log the URL, OCR text, title, request ID, or arbitrary
                // provider error. The original navigation result stays real.
                let sourceFailure = error as? MaktabahStudyLinkFailure
                let nativeFailure = error as? NativeIntentOutcome
                let category = sourceFailure?.code ?? nativeFailure?.code ?? "study_link_not_acknowledged"
                OtzariaFileLogger.shared.log("[NativeNavigationFailure] code=\(category)")
                manager.alertMessage = .init(
                    title: NSLocalizedString("Unable to open link", comment: "Public navigation failure alert title"),
                    message: sourceFailure?.errorDescription ?? nativeFailure?.errorDescription
                        ?? NSLocalizedString("This link could not be displayed in the selected library and window.", comment: "Public navigation failure when no localized outcome is available"))
            }
        }
        return true
    }
}
#endif

#if os(macOS)
import AppKit

/// Explicit admission failure until the original Mac provider can prove and
/// open these sources. Its numeric legacy books are not the iOS Otzaria catalog.
/// This hook deliberately leaves all original widget/navigation tasks intact.
@MainActor
final class MaktabahStudyURLReceiver {
    private var pending: Result<MaktabahStudyLinkRequest, MaktabahStudyLinkFailure>?

    func handle(_ url: URL, ready: Bool) -> Bool {
        let scheme = MaktabahStudyURLScheme.current
        guard MaktabahStudyLinkRequest.recognizes(url, scheme: scheme) else { return false }
        do { pending = .success(try MaktabahStudyLinkRequest.decode(url, scheme: scheme)) }
        catch { pending = .failure((error as? MaktabahStudyLinkFailure) ?? .malformed) }
        if ready { finishLaunching() }
        return true
    }

    func finishLaunching() {
        guard let pending else { return }
        self.pending = nil
        let failure: MaktabahStudyLinkFailure
        switch pending {
        case .success: failure = .platformUnavailable
        case .failure(let error): failure = error
        }
        ReusableFunc.showAlert(
            title: NSLocalizedString("Unable to open link", comment: "Public navigation failure alert title"),
            message: failure.errorDescription ?? "")
    }
}
#endif
