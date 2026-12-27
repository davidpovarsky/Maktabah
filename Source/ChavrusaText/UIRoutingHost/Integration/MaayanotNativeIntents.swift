#if os(iOS)
import AppIntents
import Foundation
import ChavrusaUIRoutingHost

/// App-bundle metadata association. Existing WidgetKit intents are untouched.
struct MaayanotNativeIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [ChavrusaRoutingIntents.self] }
}

/// This foreground action uses the live app scene. Background reading permissions stay separate.
enum MaayanotLibraryMetadataAction: String, AppEnum {
    case backends = "system.listBackends"
    case authors = "catalog.listAuthors"
    case work = "catalog.resolveWork"
    case reference = "catalog.resolveReference"

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Library action")
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .backends: "List libraries", .authors: "List authors",
        .work: "Resolve work", .reference: "Resolve reference",
    ]
}

struct MaayanotLibraryMetadataIntent: AppIntent {
    static let title: LocalizedStringResource = "Query the Maayanot library"
    static let supportedModes: IntentModes = .foreground
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Action") var action: MaayanotLibraryMetadataAction
    @Parameter(title: "Arguments (JSON)", default: "{}") var arguments: String

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$action) with \(\.$arguments)")
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        do {
            let value = try await MaayanotNativeRoutingComposition.shared.invokeLibraryMetadata(
                action: action.rawValue, arguments: arguments)
            return .result(value: value)
        } catch {
            try Task.checkCancellation()
            return .result(value: "not available")
        }
    }
}
#endif
