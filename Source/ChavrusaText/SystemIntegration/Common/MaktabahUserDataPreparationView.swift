import SwiftUI

/// Uses the app's original error title and theme while data preparation is retryable.
struct MaktabahUserDataPreparationView: View {
    let message: String
    let retry: @MainActor () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(String(localized: "errorFolderAnnotations"), systemImage: "folder.badge.questionmark")
        } description: {
            Text(message)
        } actions: {
            Button(String(localized: "Try Again", table: "SystemIntegration"), action: retry)
                .buttonStyle(.borderedProminent)
        }
        .themeBackground()
    }
}
