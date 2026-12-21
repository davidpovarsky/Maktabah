import AppIntents
import Foundation
import iTorahCommunicationKit

struct CheckMeetingCodeFormatIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Meeting Invitation Code Format"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Invitation Code")
    var code: String

    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        return .result(value: InvitationClient.isValidCode(trimmed))
    }
}
