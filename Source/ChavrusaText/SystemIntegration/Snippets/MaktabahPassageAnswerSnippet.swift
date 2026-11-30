#if os(iOS) && canImport(AppIntents)
import AppIntents
import Foundation
import SwiftUI
import MaktabahBackgroundCore

/// System re-evaluation renders retained parameters only. This type imports no
/// Hanlin SDK, loads no config/credential and never calls the responder. Plain
/// retained reference parameters also avoid a system EntityQuery re-resolution.
struct MaktabahPassageAnswerSnippet: SnippetIntent {
    static let title = LocalizedStringResource("Passage response", table: "SystemIntegration")
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @Parameter(title: LocalizedStringResource("Response", table: "SystemIntegration")) var answer: String
    @Parameter(title: LocalizedStringResource("Passage", table: "SystemIntegration")) var passageTitle: String
    @Parameter(title: LocalizedStringResource("Reference", table: "SystemIntegration")) var passageID: String
    @Parameter(title: LocalizedStringResource("Passage text", table: "SystemIntegration")) var sourceText: String
    @Parameter(title: LocalizedStringResource("Show passage", table: "SystemIntegration"), default: false) var showsPassage: Bool

    init() { }
    init(answer: String, passage: MaktabahBackgroundLocationEntity, sourceText: String, showsPassage: Bool = false) {
        self.init(answer: answer, passageTitle: passage.name, passageID: passage.id,
                  sourceText: sourceText, showsPassage: showsPassage)
    }
    init(answer: String, passageTitle: String, passageID: String, sourceText: String, showsPassage: Bool) {
        self.answer = answer
        self.passageTitle = passageTitle
        self.passageID = passageID
        self.sourceText = sourceText
        self.showsPassage = showsPassage
    }

    @MainActor func perform() async throws -> some IntentResult & ShowsSnippetView {
        guard !answer.isEmpty, answer.utf8.count <= MaktabahHanlinRequestPolicy.maximumAnswerBytes,
              !sourceText.isEmpty, sourceText.utf8.count <= MaktabahHanlinRequestPolicy.maximumPassageBytes,
              !passageTitle.isEmpty,
              passageTitle.utf8.count <= MaktabahHanlinRequestPolicy.maximumReferenceBytes else {
            throw MaktabahHanlinFailure.outputLimit
        }
        _ = try BackgroundEntityIdentity.decodeLocation(passageID)
        return .result(view: MaktabahPassageAnswerSnippetView(value: self))
    }
}

private struct MaktabahPassageAnswerSnippetView: View {
    let value: MaktabahPassageAnswerSnippet
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(String(localized: "Passage response", table: "SystemIntegration"), systemImage: "sparkles")
                .font(.headline)
            Text(value.passageTitle).font(.subheadline).foregroundStyle(.secondary)
            Text(value.showsPassage ? value.sourceText : value.answer)
                .font(.body).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("system-hanlin-snippet-text")
            Button(intent: MaktabahPassageAnswerSnippet(answer: value.answer,
                passageTitle: value.passageTitle, passageID: value.passageID,
                sourceText: value.sourceText, showsPassage: !value.showsPassage)) {
                Label(value.showsPassage
                    ? String(localized: "Show response", table: "SystemIntegration")
                    : String(localized: "Show passage", table: "SystemIntegration"), systemImage: "text.book.closed")
            }
            .accessibilityIdentifier("system-hanlin-snippet-toggle")
        }
        .padding()
        .accessibilityIdentifier("system-hanlin-snippet")
    }
}
#endif
