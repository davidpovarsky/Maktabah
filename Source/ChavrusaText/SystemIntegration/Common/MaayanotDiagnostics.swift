import Core
import FeedbackUI
import SwiftUI

@MainActor
enum MaayanotDiagnostics {
    static let privacy = DiagnosticsPrivacy()
    static func begin(_ component: DiagnosticEvent.Component) -> @MainActor @Sendable (DiagnosticsPrivacy.OperationResult) -> Void {
        let operation = privacy.beginOperation(component)
        return { result in
            if let operation { privacy.endOperation(operation, as: result) }
        }
    }
}

struct MaayanotSupport: View {
    @State private var feedback = false
    @State private var enabled = MaayanotActions.enabled
    var body: some View {
        Section {
            Toggle("iTorah Actions", isOn: Binding(get: { enabled }, set: { value in
                MaayanotActions.setEnabled(value)
                enabled = MaayanotActions.enabled
            }))
            .disabled(!MaayanotActions.available)
            .accessibilityIdentifier("maayanot-actions")
            Button { feedback = true } label: {
                Label(String(localized: "Feedback", table: "SystemIntegration"), systemImage: "bubble.left")
            }
            .accessibilityIdentifier("maayanot-feedback")
            .sheet(isPresented: $feedback) {
                NavigationStack {
                    FeedbackComposeView(privacy: MaayanotDiagnostics.privacy, isSheet: true, transport: nil)
                }
            }
        }
    }
}
