import SwiftUI
@preconcurrency import LiveKit

@MainActor
public struct MeetingInvitationPanel: View {
    @ObservedObject private var controller: MeetingController
    @ObservedObject private var room: Room
    @Environment(\.locale) private var locale
    @State private var role: InvitationRole = .guest
    @State private var code = ""
    private let voiceAccessory: (@MainActor (CommunicationSession) -> AnyView)?

    public init(controller: MeetingController,
                voiceAccessory: (@MainActor (CommunicationSession) -> AnyView)? = nil) {
        self.controller = controller
        self.room = controller.session.room
        self.voiceAccessory = voiceAccessory
    }
    private var hebrew: Bool { locale.language.languageCode?.identifier == "he" }
    private func t(_ en: String, _ he: String) -> String { hebrew ? he : en }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if room.connectionState == .connected || room.connectionState == .reconnecting {
                if let invite = controller.details?.inviteCode {
                    ShareLink(item: invite) {
                        Label(t("Invite study partner", "הזמן חברותא"), systemImage: "person.badge.plus")
                    }
                    .accessibilityHint(t("Shares a single-use room code", "משתף קוד חד־פעמי לחדר"))
                }
                CommunicationRoomPanel(session: controller.session,
                                       voiceAccessory: voiceAccessory) {
                    throw InvitationError.refused
                }
            } else {
                Picker(t("Meeting", "חברותא"), selection: $role) {
                    Text(t("Join", "הצטרפות")).tag(InvitationRole.guest)
                    Text(t("Host", "אירוח")).tag(InvitationRole.host)
                }
                .pickerStyle(.segmented)
                .disabled(controller.busy)
                SecureField(role == .host ? t("Host code", "קוד מארח") : t("Invitation code", "קוד הזמנה"), text: $code)
                    .textFieldStyle(.roundedBorder)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("communication.invitation.code")
                Button {
                    let submitted = code.trimmingCharacters(in: .whitespacesAndNewlines)
                    let submittedRole = role
                    code = ""
                    Task { await controller.redeem(submitted, role: submittedRole) }
                } label: {
                    if controller.busy { ProgressView() }
                    else {
                        Label(role == .host ? t("Start study session", "התחל חברותא") : t("Join study session", "הצטרף לחברותא"), systemImage: "person.2")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(controller.busy || !InvitationClient.isValidCode(code.trimmingCharacters(in: .whitespacesAndNewlines)))
                .accessibilityIdentifier("communication.invitation.submit")
                if controller.busy {
                    Button(t("Cancel connection", "בטל התחברות"), role: .cancel) {
                        Task { await controller.cancelPendingJoin() }
                    }
                    .accessibilityIdentifier("communication.invitation.cancel")
                }
                if controller.failed {
                    Text(t("Unable to join. Check the invitation or request a new one.", "לא ניתן להתחבר. בדוק את ההזמנה או בקש קוד חדש."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .onChange(of: room.connectionState) { _ in controller.clearDisconnectedMeeting() }
    }
}
