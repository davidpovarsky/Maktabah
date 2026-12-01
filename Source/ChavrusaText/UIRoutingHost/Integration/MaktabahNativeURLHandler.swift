#if os(iOS)
import Foundation
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// Called once by the existing onOpenURL handler, before WidgetDeepLink.
/// Legacy URLs return false and retain the original implementation unchanged.
@MainActor
enum MaktabahNativeURLHandler {
    static func handle(_ url: URL, manager: iOSNavigationManager) -> Bool {
        if MaktabahStudyURLHandler.handle(url, manager: manager) { return true }
        #if DEBUG
        let scheme = "maktabah-debug"
        #else
        let scheme = "maktabah"
        #endif
        let routeURL: URL
        if url.scheme == scheme, url.host == "action" {
            routeURL = url
        } else if let universalLink = NativePublicNavigationURLV2.customURL(forUniversalLink: url, scheme: scheme) {
            routeURL = universalLink
        } else {
            return false
        }

        Task { @MainActor in
            do {
                if try await MaktabahNativeRoutingComposition.shared.handlePublicSearchContinuationURL(routeURL, manager: manager) {
                    return
                }
                guard let result = try await MaktabahNativeRoutingComposition.shared.open(url: routeURL, manager: manager) else { return }
                try NativeIntentOutcome.requireVisibleAcknowledgement(result)
            } catch {
                // Fixed error category only; never export the incoming URL,
                // its private payload, or an arbitrary Error description.
                let continuation = error as? NativeSearchContinuationIntentService.Failure
                let category = (error as? UIRouteError)?.code ?? (error as? NativeIntentOutcome)?.code
                    ?? continuation?.code ?? "native_link_not_acknowledged"
                OtzariaFileLogger.shared.log("[NativeNavigationFailure] code=\(category)")
                let message = (error as? NativeIntentOutcome)?.errorDescription ?? continuation?.errorDescription
                    ?? NSLocalizedString("This link could not be displayed in the selected library and window.", comment: "Public navigation failure when no localized outcome is available")
                manager.alertMessage = .init(title: NSLocalizedString("Unable to open link", comment: "Public navigation failure alert title"), message: message)
            }
        }
        return true
    }
}
#endif
