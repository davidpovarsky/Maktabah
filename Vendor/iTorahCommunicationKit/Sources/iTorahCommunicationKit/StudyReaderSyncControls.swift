import SwiftUI
@preconcurrency import LiveKit

/// Native, opt-in study location controls. The application owns the page resolver.
/// Only the authenticated room host can lead; a guest must explicitly opt in.
@MainActor
public struct StudyReaderSyncControls: View {
    @ObservedObject private var meeting: MeetingController
    @ObservedObject private var session: CommunicationSession
    @ObservedObject private var room: Room
    @Environment(\.locale) private var locale
    @State private var follow = false
    @State private var sharing = false
    @State private var shareFailed = false
    @State private var differentBook = false
    private let current: StudyAnchor?
    private let apply: (StudyAnchor) -> Bool

    public init(meeting: MeetingController, current: StudyAnchor?,
                apply: @escaping (StudyAnchor) -> Bool) {
        self.meeting = meeting
        self.session = meeting.session
        self.room = meeting.session.room
        self.current = current
        self.apply = apply
    }
    private var hebrew: Bool { locale.language.languageCode?.identifier == "he" }
    private func t(_ en: String, _ he: String) -> String { hebrew ? he : en }

    public var body: some View {
        if room.connectionState == .connected, let details = meeting.details {
            VStack(alignment: .leading, spacing: 6) {
                if details.role == .host {
                    Toggle(t("Share reading position", "שתף מקום לימוד"), isOn: $sharing)
                        .accessibilityIdentifier("communication.study.share")
                        .onChange(of: sharing) { enabled in
                            if enabled { publishCurrent() }
                        }
                } else {
                    Toggle(t("Follow study host", "עקוב אחר מקום הלימוד"), isOn: $follow)
                        .accessibilityIdentifier("communication.study.follow")
                        .onChange(of: follow) { enabled in
                            if enabled { receive(session.lastRemoteAnchorEvent) }
                            else { differentBook = false }
                        }
                }
                if shareFailed {
                    Text(t("Could not share the current position.", "לא ניתן לשתף את מקום הלימוד."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if differentBook {
                    Text(t("The host is studying a different or unavailable page.", "המארח לומד בספר אחר או בדף שאינו זמין."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .onChange(of: current) { _ in if sharing { publishCurrent() } }
            .onReceive(session.$lastRemoteAnchorEvent) { receive($0) }
            .onChange(of: details.roomID) { _ in reset() }
            .onDisappear { reset() }
        }
    }

    private func reset() {
        follow = false; sharing = false; shareFailed = false; differentBook = false
    }
    private func publishCurrent() {
        guard sharing, let anchor = current, anchor.isValid else { return }
        Task { @MainActor in
            do {
                try await meeting.sharePosition(bookID: anchor.bookID, locationID: anchor.locationID)
                shareFailed = false
            } catch { shareFailed = true }
        }
    }
    private func receive(_ event: StudyAnchorEvent?) {
        guard follow, let details = meeting.details, details.role == .guest,
              let event, event.identity == details.hostIdentity else { return }
        guard event.anchor.bookID == current?.bookID else { differentBook = true; return }
        differentBook = !apply(event.anchor)
    }
}
