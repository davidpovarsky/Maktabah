#if os(iOS)
import SwiftUI

/// "My Corrections" in the settings: the account, the credits, and everything that was sent.
struct MyCorrectionsView: View {
    @Bindable private var corrections = TextCorrections.shared
    @State private var problem: String?
    @State private var isWorking = false
    private let words = StudyWorkspaceText(locale: .current)
    private var names: CorrectionNames { CorrectionNames(words) }

    static func title(_ words: StudyWorkspaceText) -> String { words("My Corrections", "התיקונים שלי") }

    var body: some View {
        Form {
            Group {
                if let problem {
                    Section { Label(problem, icon: .problem) }
                }
                if corrections.isSignedIn { signedIn } else { signedOut }
            }
            .listRowBackground(Color.appCellBackground)
        }
        // The look of the settings that it opens from.
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .themeBackground()
        .navigationTitle(Self.title(words))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { if corrections.isSignedIn { await load() } }
        .sheet(item: $corrections.approvalPage, onDismiss: corrections.approvalPageClosed) { page in
            ApprovalPageView(url: page.url).ignoresSafeArea()
        }
    }

    private var signedOut: some View {
        Section {
            Button {
                isWorking = true
                problem = nil
                Task {
                    do { try await corrections.signIn() } catch is CancellationError {} catch { problem = TextCorrections.explanation(error) }
                    isWorking = false
                }
            } label: {
                Label(words("Sign In to iTorah", "כניסה לחשבון iTorah"), icon: .connect)
            }
            .disabled(isWorking)
            .accessibilityIdentifier("corrections-sign-in")
        } footer: {
            if let code = corrections.approvalCode {
                Text(words("Approve the connection. The code is \(code).", "אשרו את החיבור. הקוד הוא \(code)."))
            } else {
                Text(words("Found a mistake in a book? Hold the word and choose “\(TextCorrections.menuTitle)”. Reviewers check every correction.",
                           "מצאתם טעות בספר? לוחצים לחיצה ארוכה על המילה ובוחרים \"\(TextCorrections.menuTitle)\". מגיהים בודקים כל תיקון."))
            }
        }
    }

    @ViewBuilder
    private var signedIn: some View {
        if let profile = corrections.profile {
            Section {
                if profile.credits {
                    LabeledContent(words("My Credits", "הקרדיטים שלי")) { Text(profile.balance, format: .number) }
                }
                LabeledContent(words("Rank", "דרגה"), value: names.role(profile.role))
                LabeledContent(words("Approved", "אושרו"), value: profile.approved, format: .number)
            } footer: {
                Text(progress(profile))
            }
        }
        Section {
            if corrections.sent.isEmpty, corrections.profile != nil {
                Text(words("You have not sent a correction yet.", "עוד לא שלחתם תיקון.")).foregroundStyle(.secondary)
            }
            ForEach(corrections.sent) { row($0) }
        }
        Section {
            Button(role: .destructive) { Task { await corrections.signOut() } } label: {
                Label(words("Disconnect from iTorah", "ניתוק מחשבון iTorah"), icon: .leave)
            }
        }
    }

    private func row(_ correction: SentCorrection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text([correction.title, correction.reference].filter { !$0.isEmpty }.joined(separator: ", "))
                Spacer()
                Text(names.outcome(correction.outcome)).fontWeight(.medium)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            CorrectionPreview(correction)
            if let note = names.note(correction) {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .swipeActions {
            if correction.outcome == .pending { withdrawButton(correction) }
        }
        .contextMenu {
            if correction.outcome == .pending { withdrawButton(correction) }
        }
    }

    private func withdrawButton(_ correction: SentCorrection) -> some View {
        Button(role: .destructive) {
            Task {
                do { try await corrections.withdraw([correction.id]) } catch { problem = TextCorrections.explanation(error) }
            }
        } label: {
            Label(words("Withdraw", "לבטל את ההצעה"), icon: .cancel)
        }
    }

    private func progress(_ profile: CorrectionsProfile) -> String {
        var parts: [String] = []
        if profile.frozen {
            parts.append(words("Credits are paused until an editor looks at the latest corrections.", "הקרדיטים מוקפאים עד שעורך יבדוק את התיקונים האחרונים."))
        }
        if profile.credits {
            parts.append(profile.redemption ? words("\(profile.weekCost) credits are a week of subscription.", "\(profile.weekCost) קרדיטים הם שבוע מנוי.")
                : words("Exchanging credits for a subscription will open later.", "ההמרה למנוי תיפתח בהמשך."))
        }
        if let next = profile.nextRole, profile.needed > 0 {
            parts.append(profile.needed == 1
                ? words("One more approved correction to \(names.role(next)), with at least \(profile.requiredPercent)% accepted.",
                        "עוד תיקון אחד שיאושר, ולפחות \(profile.requiredPercent)% שהתקבלו, עד דרגת \(names.role(next)).")
                : words("\(profile.needed) more approved corrections to \(names.role(next)), with at least \(profile.requiredPercent)% accepted.",
                        "עוד \(profile.needed) תיקונים שיאושרו, ולפחות \(profile.requiredPercent)% שהתקבלו, עד דרגת \(names.role(next))."))
        }
        return parts.joined(separator: " ")
    }

    private func load() async {
        do {
            try await corrections.load()
            problem = nil
        } catch is CancellationError {} catch { problem = TextCorrections.explanation(error) }
    }
}
#endif
