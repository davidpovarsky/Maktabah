#if os(iOS)
import SafariServices
import SwiftUI

/// The same row as the iCloud one above it, with the state of the sync as its second line.
struct NotesSyncSettingsRow: View {
    @Bindable private var sync = NotesSync.shared

    var body: some View {
        Toggle(isOn: Binding(
            get: { sync.isOn },
            set: { $0 ? sync.turnOn() : sync.turnOff() }
        )) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(.Setting.notesSync)
                    detail
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(icon: .otherComputer)
            }
        }
        .controlSize(.regular)
        .accessibilityIdentifier("settings-component-notes-sync")
        .sheet(item: $sync.approvalPage) { page in
            ApprovalPageView(url: page.url).ignoresSafeArea()
        }
    }

    private var detail: Text {
        switch sync.status {
        case .idle: Text(.Setting.notesSyncDesc)
        case let .waiting(code): Text(.Setting.notesSyncWaiting(code))
        case .syncing: Text(.Setting.notesSyncRunning)
        case let .synced(date): Text(.Setting.notesSyncDone(date.formatted(date: .omitted, time: .shortened)))
        case .offline: Text(.Setting.notesSyncOffline)
        case .failed: Text(.Setting.notesSyncFailed)
        case .refused: Text(.Setting.notesSyncRefused)
        case .signedOut: Text(.Setting.notesSyncSignedOut)
        }
    }
}

/// Where the learner approves a connection to the iTorah account.
struct ApprovalPageView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context _: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_: SFSafariViewController, context _: Context) {}
}
#endif
