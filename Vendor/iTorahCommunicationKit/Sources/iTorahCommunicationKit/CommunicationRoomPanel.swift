import SwiftUI
@preconcurrency import LiveKit
import LiveKitComponents

/// Host the session above navigation so the reading pane can be dismissed
/// without ending an active call. The host must explicitly leave when done.
@MainActor
public struct CommunicationRoomPanel: View {
    @ObservedObject private var session: CommunicationSession
    @ObservedObject private var room: Room
    @Environment(\.locale) private var locale
    @ObservedObject private var local: LocalParticipant
    @State private var screenBusy = false
    @State private var screenFailed = false
    private let tokenProvider: CommunicationSession.TokenProvider?
    private let hostedLeave: (@MainActor () async -> Void)?

    public init(session: CommunicationSession,
                tokenProvider: @escaping CommunicationSession.TokenProvider) {
        self.session = session
        self.room = session.room
        self.local = session.room.localParticipant
        self.tokenProvider = tokenProvider
        self.hostedLeave = nil
    }

    /// A host that owns the grant and study transport also owns every exit.
    /// It provides the next grant through its own join form.
    public init(hostedSession session: CommunicationSession, hostedLeave: @escaping @MainActor () async -> Void) {
        self.session = session
        self.room = session.room
        self.local = session.room.localParticipant
        self.tokenProvider = nil
        self.hostedLeave = hostedLeave
    }

    func leaveRoom() async {
        if let hostedLeave {
            await hostedLeave()
        } else {
            await session.leave()
        }
    }

    private var hebrew: Bool { locale.language.languageCode?.identifier == "he" }
    private func t(_ en: String, _ he: String) -> String { hebrew ? he : en }
    private func control(_ icon: String, _ title: String) -> some View {
        Image(systemName: icon)
            .font(.title3.weight(.medium))
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel(title)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(t("Study together", "לימוד בחברותא"), systemImage: "person.2")
                    .font(.headline)
                Spacer()
                if room.connectionState == .connected {
                    Label(t("Connected", "מחובר"), systemImage: "circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
            if room.connectionState == .connected || room.connectionState == .reconnecting {
                if room.connectionState == .reconnecting {
                    ProgressView(t("Reconnecting", "מתחבר מחדש"))
                }
                ForEachParticipant { participant in
                    if participant.isScreenShareEnabled() {
                        VideoTrackView(trackReference: TrackReference(participant: participant, source: .screenShareVideo), layoutMode: .fit)
                            .aspectRatio(16.0 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                        ForEachParticipant { _ in
                            ParticipantView()
                                .aspectRatio(1.5, contentMode: .fit)
                                .background(.quaternary)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                HStack(spacing: 8) {
                    MicrophoneToggleButton {
                        control("mic.slash", t("Enable microphone", "הפעל מיקרופון"))
                    } published: {
                        control("mic", t("Mute microphone", "השתק מיקרופון"))
                    }
                    .disabled(session.busy || room.connectionState != .connected)
                    CameraToggleButton {
                        control("video.slash", t("Enable camera", "הפעל מצלמה"))
                    } published: {
                        control("video", t("Disable camera", "כבה מצלמה"))
                    }
                    .disabled(session.busy || room.connectionState != .connected)
                    Button {
                        screenBusy = true; screenFailed = false
                        Task { @MainActor in
                            defer { screenBusy = false }
                            do { try await local.setScreenShare(enabled: !local.isScreenShareEnabled()) }
                            catch { screenFailed = true }
                        }
                    } label: {
                        control(local.isScreenShareEnabled() ? "rectangle.on.rectangle.slash" : "rectangle.inset.filled.and.person.filled",
                                local.isScreenShareEnabled() ? t("Stop screen sharing", "הפסק שיתוף מסך") : t("Share screen", "שתף מסך"))
                    }
                    .disabled(screenBusy || session.busy || room.connectionState != .connected)
                    .accessibilityIdentifier("communication.screenShare")
                    Spacer()
                    Button(role: .destructive) {
                        Task { await leaveRoom() }
                    } label: {
                        control("phone.down.fill", t("Leave call", "סיים שיחה"))
                    }
                }
                .buttonStyle(.bordered)
                .disabled(session.busy)
                if screenFailed {
                    Text(t("Screen sharing could not start or stop.", "לא ניתן להתחיל או להפסיק שיתוף מסך."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                if session.busy || room.connectionState != .disconnected {
                    ProgressView(t("Connecting", "מתחבר"))
                        .frame(maxWidth: .infinity, minHeight: 100)
                    Button(t("Cancel connection", "בטל התחברות"), role: .cancel) {
                        Task { await leaveRoom() }
                    }
                    .accessibilityIdentifier("communication.connection.cancel")
                } else if let tokenProvider {
                    Button {
                        Task { await session.join(using: tokenProvider) }
                    } label: {
                        Label(t("Join study session", "הצטרף לחברותא"), systemImage: "video")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    // A terminal SDK disconnect also invalidates this host's grant.
                    ProgressView()
                        .onAppear { Task { await leaveRoom() } }
                }
                if session.connectionFailed {
                    Text(t("Unable to connect. Try again.", "לא ניתן להתחבר. נסה שוב."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .environmentObject(room)
    }
}
