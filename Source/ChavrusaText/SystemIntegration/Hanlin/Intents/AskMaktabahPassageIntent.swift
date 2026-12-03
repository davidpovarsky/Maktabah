#if os(iOS) && canImport(AppIntents)
import AppIntents
import Foundation
import OtzariaActionCore

/// Ordinary discovery only. The existing ten AppShortcuts remain unchanged.
struct AskMaktabahPassageIntent: ProgressReportingIntent, CancellableIntent {
    static let title = LocalizedStringResource("Ask about a passage", table: "SystemIntegration")
    static let description = IntentDescription(LocalizedStringResource(
        "Ask your saved model about a passage without opening the app. Background use must be enabled in the model connection form.",
        table: "SystemIntegration"))
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension

    @Parameter(title: LocalizedStringResource("Question", table: "SystemIntegration")) var question: String
    @Parameter(title: LocalizedStringResource("Passage", table: "SystemIntegration")) var passage: MaktabahBackgroundLocationEntity
    @Parameter(title: LocalizedStringResource("Saved model connection", table: "SystemIntegration")) var connection: MaktabahHanlinConnectionEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$question) about \(\.$passage)", table: "SystemIntegration") { \.$connection }
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetIntent {
        let selection = MaktabahHanlinPassageSelection(locator: try ActionAppIdentityBridge.appLocator(passage.reference))
        let control = MaktabahHanlinRequestControl()
        let report = progress
        report.totalUnitCount = -1
        report.completedUnitCount = 0
        report.localizedDescription = String(localized: "Ask about a passage", table: "SystemIntegration")
        let answer = try await withIntentCancellationHandler {
            try await MaktabahHanlinResponder.shared.answer(question: question, selection: selection,
                connectionID: connection.id, control: control) { event in
                    switch event {
                    case .preparing:
                        report.completedUnitCount = 1
                        report.localizedAdditionalDescription = String(localized: "Preparing the passage", table: "SystemIntegration")
                    case .passageReady:
                        report.completedUnitCount = 2
                    case .responding:
                        report.completedUnitCount = 3
                        report.localizedAdditionalDescription = String(localized: "Receiving the response", table: "SystemIntegration")
                    case .received(let bytes): report.completedUnitCount = Int64(bytes + 3)
                    case .finished:
                        report.totalUnitCount = report.completedUnitCount
                        report.localizedAdditionalDescription = String(localized: "Response complete", table: "SystemIntegration")
                    }
                }
        } onCancel: { reason in
            control.cancel(reason == .timeout ? .deadline : .cancelled)
        }
        let resolved = try MaktabahBackgroundLocationEntity(reference: answer.source.reference,
            title: answer.source.title, excerpt: answer.source.text)
        return .result(value: answer.text,
            dialog: IntentDialog(LocalizedStringResource("Response complete", table: "SystemIntegration")),
            snippetIntent: MaktabahPassageAnswerSnippet(answer: answer.text, passage: resolved,
                                                       sourceText: answer.source.text))
    }
}
#endif
