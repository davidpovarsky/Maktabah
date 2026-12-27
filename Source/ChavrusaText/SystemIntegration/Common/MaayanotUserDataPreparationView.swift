import SwiftUI

/// Uses the app's original error title and theme while data preparation is retryable.
struct MaayanotUserDataPreparationView: View {
    let message: String
    let retry: @MainActor () -> Void
    let openLibrary: @MainActor () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(String(localized: "Notes unavailable", table: "SystemIntegration"), icon: .notesUnavailable)
        } description: {
            Text(message == String(localized: "The shared notes location could not be verified. Open the app and try again.", table: "SystemIntegration")
                ? String(localized: "Cannot verify the shared notes location.", table: "SystemIntegration")
                : message)
        } actions: {
            Button(String(localized: "Open Library", table: "SystemIntegration"), icon: .library, action: openLibrary)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("user-data-open-library")
            Button(String(localized: "Try Again", table: "SystemIntegration"), icon: .retry, action: retry)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("user-data-retry")
        }
        .themeBackground()
    }
}
