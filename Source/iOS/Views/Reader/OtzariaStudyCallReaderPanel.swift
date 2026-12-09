import SwiftUI
import iTorahCommunicationKit

/// The application owns one study-call session across reader views. A call
/// is created lazily, only after the user opens the communication panel.
@MainActor
final class OtzariaStudyCallHost: ObservableObject {
    let configuration: InvitationConfiguration?
    @Published private(set) var meeting: MeetingController?

    init(bundle: Bundle = .main) {
        let broker = bundle.object(forInfoDictionaryKey: "ITorahCommunicationBrokerURL") as? String
        let signal = bundle.object(forInfoDictionaryKey: "ITorahCommunicationSignalingURL") as? String
        if let broker, let signal, let brokerURL = URL(string: broker),
           let signalingURL = URL(string: signal) {
            let candidate = InvitationConfiguration(brokerURL: brokerURL, signalingURL: signalingURL)
            configuration = candidate.isValid ? candidate : nil
        } else {
            configuration = nil
        }
    }

    func activate() {
        guard meeting == nil, let configuration else { return }
        meeting = MeetingController(configuration: configuration)
    }
}

private struct OtzariaStudyCallHostKey: EnvironmentKey {
    static let defaultValue: OtzariaStudyCallHost? = nil
}

extension EnvironmentValues {
    var otzariaStudyCallHost: OtzariaStudyCallHost? {
        get { self[OtzariaStudyCallHostKey.self] }
        set { self[OtzariaStudyCallHostKey.self] = newValue }
    }
}

/// The existing reader provides its own book and content identifiers.
/// The panel does not replace the book renderer or introduce a second reader.
@MainActor
struct OtzariaStudyCallReaderPanel: View {
    @ObservedObject var host: OtzariaStudyCallHost
    let bookKey: String
    let contentID: Int
    let onNavigate: (Int) -> Bool
    let onCollapse: () -> Void

    @Environment(\.locale) private var locale
    private var hebrew: Bool { locale.language.languageCode?.identifier == "he" }
    private func t(_ en: String, _ he: String) -> String { hebrew ? he : en }

    private var anchor: StudyAnchor? {
        guard contentID > 0 else { return nil }
        let candidate = StudyAnchor(bookID: bookKey, locationID: String(contentID), sequence: 0)
        return candidate.isValid ? candidate : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(t("Study together", "חברותא"), systemImage: "person.2")
                    .font(.headline)
                Spacer()
                Button(action: onCollapse) {
                    Image(systemName: "chevron.down")
                }
                .accessibilityLabel(t("Collapse call panel", "כווץ חלונית שיחה"))
                .accessibilityIdentifier("communication.collapse")
            }
            if let meeting = host.meeting {
                ScrollView {
                    MeetingInvitationPanel(controller: meeting)
                    StudyReaderSyncControls(meeting: meeting, current: anchor) { value in
                        guard value.bookID == bookKey, let id = Int(value.locationID), id > 0 else { return false }
                        return onNavigate(id)
                    }
                }
                .frame(maxHeight: 290)
            }
        }
        .padding(12)
        .background(.regularMaterial)
        .overlay(alignment: .top) { Divider() }
        .accessibilityIdentifier("communication.reader.panel")
    }
}
