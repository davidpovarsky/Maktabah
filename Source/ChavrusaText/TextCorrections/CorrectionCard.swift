#if os(iOS)
import PhotosUI
import SwiftUI
import UIKit

/// One correction while it is written: the words, what they change, and sending them.
@MainActor
@Observable
final class CorrectionCardModel {
    /// More than this in one line is another version of the text, not a mistake in it.
    private static let mostChanges = 5

    let place: CorrectionPlace
    private let book: Int
    private let version: String?
    private let corrections = TextCorrections.shared
    /// The same proposal keeps its key when it is sent again after a lost answer.
    private var keys: [CorrectionProposal: String] = [:]

    var text: String { didSet { if text != oldValue { isTouched = true } } }
    var isVariant = false
    var note = ""
    var photo: Data?
    private(set) var isSuggested = false
    private(set) var isTouched = false
    private(set) var isSending = false
    private(set) var problem: String?

    init(_ target: CorrectionTarget) {
        place = target.place
        book = target.book
        version = target.version
        text = target.place.selected
        if target.place.isRepeatedWord { suggest("") }
    }

    var proposals: [CorrectionProposal] { place.proposals(replacingWith: text) }

    private func suggest(_ suggestion: String) {
        text = suggestion
        isTouched = false
        isSuggested = true
    }

    /// Asks the server for the one clear correction. After a moment without an answer the learner writes, and a
    /// later answer doesn't change what is on screen. Returns whether there is a suggestion.
    func findSuggestion() async -> Bool {
        guard !isSuggested else { return true }
        let asking = Task { await corrections.suggestion(for: place) }
        let limit = Task {
            try await Task.sleep(for: .seconds(1))
            asking.cancel()
        }
        let suggestion = await asking.value
        limit.cancel()
        guard let suggestion, !isTouched, !place.proposals(replacingWith: suggestion).isEmpty else { return false }
        suggest(suggestion)
        return true
    }

    func addWord() { text = place.selected + " " }
    func deleteWords() { text = "" }

    /// Sends what was written, after signing in when that is needed. Returns what the server took, or nil.
    func send() async -> [CorrectionsClient.Receipt]? {
        let proposals = proposals
        guard !isSending, !proposals.isEmpty else { return nil }
        let words = StudyWorkspaceText(locale: .current)
        guard proposals.count <= Self.mostChanges else {
            problem = words("These are many changes. Send a few words at a time.", "יש כאן הרבה שינויים. שלחו כמה מילים בכל פעם.")
            return nil
        }
        isSending = true
        problem = nil
        defer { isSending = false }
        var receipts: [CorrectionsClient.Receipt] = []
        do {
            let title = await Task.detached { [book] in AnnotationBookResolver.Library.current.title(book) }.value
            guard let title, !title.isEmpty else {
                problem = words("The book was not found in the library.", "הספר לא נמצא בספרייה.")
                return nil
            }
            if !corrections.isSignedIn { try await corrections.signIn() }
            for proposal in proposals {
                let key = keys[proposal, default: UUID().uuidString]
                keys[proposal] = key
                receipts.append(try await corrections.send(proposal, title: title, version: version, at: place, isVariant: isVariant,
                                                           note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                                                           photo: photo, key: key))
            }
        } catch is CancellationError {
            // The approval page was closed. The card stays as it is.
        } catch {
            problem = TextCorrections.explanation(error)
        }
        if !receipts.isEmpty { Task { try? await corrections.load() } }
        return receipts.count == proposals.count ? receipts : nil
    }

    /// Other details under the same key are refused, and nothing was sent with them yet.
    func detailsChanged() { keys = [:] }
}

/// The small card beside the word. Everything that isn't needed for a plain mistake is folded.
struct CorrectionCard: View {
    @Bindable private var model: CorrectionCardModel
    @Bindable private var corrections = TextCorrections.shared
    @State private var showsDetails = false
    @State private var photoItem: PhotosPickerItem?
    @FocusState private var isWriting: Bool
    private let palette = MaayanotPanelPalette(paper: TextViewState.shared.backgroundColor)
    private let words = StudyWorkspaceText(locale: .current)
    private let close: @MainActor ([CorrectionsClient.Receipt]?) -> Void

    init(target: CorrectionTarget, close: @escaping @MainActor ([CorrectionsClient.Receipt]?) -> Void) {
        model = CorrectionCardModel(target)
        self.close = close
    }

    var body: some View {
        // Over the keyboard of a small iPhone there may be less room than the card needs.
        ScrollView { card }
            .scrollBounceBehavior(.basedOnSize)
            .foregroundStyle(palette.primary)
            .tint(palette.tint)
            .environment(\.colorScheme, palette.colorScheme)
            .task { if await !model.findSuggestion(), !model.isTouched { isWriting = true } }
            .onChange(of: model.isVariant) { model.detailsChanged() }
            .onChange(of: model.note) { model.detailsChanged() }
            .onChange(of: model.photo) { model.detailsChanged() }
            .sheet(item: $corrections.approvalPage, onDismiss: corrections.approvalPageClosed) { page in
                ApprovalPageView(url: page.url).ignoresSafeArea()
            }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            CorrectionPreview(place: model.place, proposed: model.text, palette: palette)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.isSuggested && !model.isTouched
                    ? words("This is the correction we found. If it is right, just send it.", "זה התיקון שמצאנו. אם הוא נכון, פשוט שולחים")
                    : words("Write the correct text", "כתבו את הטקסט הנכון"))
                    .font(.footnote)
                    .foregroundStyle(palette.secondary)
                TextField(words("Correct text", "הטקסט הנכון"), text: $model.text, prompt: Text(verbatim: ""))
                    .font(.correctionText)
                    .environment(\.layoutDirection, .rightToLeft)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .focused($isWriting)
                    .onSubmit(send)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background(palette.background, in: .rect(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).stroke(palette.tint, lineWidth: 1) }
                    .accessibilityIdentifier("correction-text")
            }
            HStack(spacing: 8) {
                Button(action: send) {
                    Group {
                        if model.isSending { ProgressView().tint(palette.onTint) } else { Text(words("Send", "שליחה")).fontWeight(.semibold) }
                    }
                    .foregroundStyle(model.proposals.isEmpty ? palette.secondary : palette.onTint)
                    .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.proposals.isEmpty || model.isSending)
                .accessibilityIdentifier("correction-send")
                Button(words("Cancel", "ביטול")) { close(nil) }
                    .frame(minHeight: 44)
                    .padding(.horizontal, 8)
            }
            HStack(spacing: 8) {
                Button(words("Add a Word", "להוסיף מילה")) { model.addWord(); isWriting = true }
                Button(model.place.wordCount == 1 ? words("Delete the Word", "למחוק את המילה") : words("Delete the Words", "למחוק את המילים"),
                       action: model.deleteWords)
            }
            .buttonStyle(.bordered)
            .disabled(model.isSending)
            Text(kind)
                .font(.footnote)
                .foregroundStyle(palette.secondary)
            if let code = corrections.approvalCode {
                Text(words("Approve the connection to your iTorah account. The code is \(code).",
                           "אשרו את החיבור לחשבון iTorah. הקוד הוא \(code)."))
                    .font(.footnote)
            } else if let problem = model.problem {
                Label(problem, icon: .problem)
                    .font(.footnote)
                    .accessibilityIdentifier("correction-problem")
            }
            DisclosureGroup(words("Add a Photo or a Note", "להוסיף צילום או הערה"), isExpanded: $showsDetails) { details }
                .font(.subheadline)
        }
        .padding(16)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotosPicker(selection: $photoItem, matching: .images) { [hasPhoto = model.photo != nil, words] in
                Label(hasPhoto ? words("Photo Added", "הצילום צורף") : words("Photo of the Printed Book", "צילום מהספר"),
                      icon: hasPhoto ? .done : .photo)
            }
            .frame(minHeight: 44)
            TextField(words("Edition or note", "מהדורה או הערה"), text: $model.note, axis: .vertical)
                .lineLimit(1...3)
                .textFieldStyle(.roundedBorder)
            Toggle(isOn: $model.isVariant) {
                Label(words("Another version, not a mistake", "זה נוסח אחר, ולא טעות"), icon: .differentVersions)
            }
        }
        .padding(.top, 8)
        .onChange(of: photoItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                model.photo = await Task.detached { CorrectionPhoto.prepare(data) }.value
            }
        }
    }

    private var kind: String {
        let proposals = model.proposals
        guard let first = proposals.first else {
            return words("Change the text to send a correction.", "משנים את הטקסט, ואז שולחים.")
        }
        let name = proposals.count > 1 ? words("\(proposals.count) corrections", "\(proposals.count) תיקונים")
            : CorrectionNames(words).kind(model.isVariant ? .variant : first.kind, isPointing: !model.isVariant && first.isOnlyPointing)
        return words("Kind of correction, found by itself: \(name)", "סוג התיקון, זוהה לבד: \(name)")
    }

    private func send() {
        Task { if let receipts = await model.send() { close(receipts) } }
    }
}

/// The words around, with the old text and the new one.
struct CorrectionPreview: View {
    private let text: Text

    init(place: CorrectionPlace, proposed: String, palette: MaayanotPanelPalette) {
        let around = place.surroundings
        let new = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        text = Text(Self.old(place.selected, new: new == place.selected ? nil : new, before: around.before, after: around.after))
    }

    init(_ correction: SentCorrection) {
        text = Text(Self.old(correction.old, new: correction.proposed, before: "", after: ""))
    }

    var body: some View {
        text
            .font(.correctionText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .rightToLeft)
    }

    private static func old(_ old: String, new: String?, before: String, after: String) -> AttributedString {
        var result = AttributedString(before), wrong = AttributedString(old)
        if let new {
            wrong.strikethroughStyle = .single
            wrong.backgroundColor = Color.red.opacity(0.18)
            result += wrong
            if !new.isEmpty {
                var right = AttributedString(new)
                right.backgroundColor = Color.green.opacity(0.22)
                result += AttributedString(" ") + right
            }
        } else {
            result += wrong
        }
        return result + AttributedString(after)
    }
}

/// The names of kinds, outcomes and ranks, the same as on the website.
struct CorrectionNames {
    private let words: StudyWorkspaceText

    init(_ words: StudyWorkspaceText) { self.words = words }

    func kind(_ kind: CorrectionKind, isPointing: Bool) -> String {
        switch kind {
        case .typo where isPointing: words("Vowels", "ניקוד")
        case .typo: words("Typing mistake", "טעות הקלדה")
        case .missingWord: words("Missing word", "מילה חסרה")
        case .extraWord: words("Extra word", "מילה מיותרת")
        case .variant: words("Another version", "נוסח אחר")
        }
    }

    func outcome(_ outcome: SentCorrection.Outcome) -> String {
        switch outcome {
        case .pending: words("In review", "בבדיקה")
        case .approved: words("Approved", "אושר")
        case .wording: words("Approved in other words", "אושר בניסוח אחר")
        case .rejected: words("Not accepted", "לא התקבל")
        case .variant: words("Kept as another version", "נשמר כנוסח אחר")
        case .superseded: words("Handled in another correction", "טופל בהצעה אחרת")
        case .withdrawn: words("Withdrawn", "בוטל")
        }
    }

    func role(_ role: CorrectionsProfile.Role) -> String {
        switch role {
        case .learner: words("Learner", "לומד")
        case .reviewer: words("Reviewer", "מגיה")
        case .senior: words("Senior Reviewer", "מגיה בכיר")
        case .editor: words("Editor", "עורך")
        }
    }

    func others(_ count: Int) -> String {
        count == 1 ? words("One more learner reported this.", "עוד לומד אחד דיווח על זה.")
            : words("\(count) more learners reported this.", "עוד \(count) לומדים דיווחו על זה.")
    }

    func credits(_ count: Int) -> String {
        count == 1 ? words("One credit", "קרדיט אחד") : words("\(count) credits", "\(count) קרדיטים")
    }

    /// What there is to say about a correction beyond its outcome. It never tells how many reviewers looked at it.
    func note(_ correction: SentCorrection) -> String? {
        switch correction.outcome {
        case .pending:
            return (correction.others > 0 ? others(correction.others) + " " : "") + words("Waiting for review.", "מחכה למגיהים.")
        case .approved, .wording:
            var parts: [String] = []
            if correction.outcome == .wording, let accepted = correction.accepted {
                parts.append(accepted.isEmpty ? words("The words were deleted.", "המילים נמחקו.")
                    : words("The accepted text: \(accepted).", "הנוסח שהתקבל: \(accepted)."))
            }
            if correction.credits > 0 { parts.append(words("You received \(credits(correction.credits)).", "קיבלתם \(credits(correction.credits)).")) }
            if correction.publication == "withdrawn" { parts.append(words("It was later removed from the book.", "התיקון הוסר אחר כך מהספר.")) }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        case .rejected:
            switch correction.reason {
            case "incorrect": return words("The text in the book is right.", "הטקסט בספר נכון.")
            case "insufficient_context": return words("There was no way to check it.", "לא היה איך לבדוק.")
            case "duplicate": return words("It was already handled.", "כבר טופל.")
            case "unclear": return words("The suggestion was not clear.", "ההצעה לא הייתה ברורה.")
            default: return nil
            }
        case .variant: return words("The text in the book did not change.", "הטקסט בספר לא השתנה.")
        case .superseded:
            // It was approved, and then a new text of the book left another correction in its place.
            return correction.publication == "withdrawn" ? words("The book's text was updated, and another correction stayed in this place. Its credits were taken back.",
                                                                 "הטקסט של הספר התעדכן, ותיקון אחר נשאר במקום הזה. הקרדיטים עליו בוטלו.") : nil
        case .withdrawn: return nil
        }
    }
}

enum CorrectionPhoto {
    /// The server takes two megabytes.
    private static let limit = 1_900_000

    /// Small enough to send. Drawing it again also drops where and when it was taken.
    nonisolated static func prepare(_ data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        for (side, quality) in [(2400.0, 0.85), (2000, 0.8), (1600, 0.75), (1200, 0.7), (800, 0.65)] {
            let scale = min(1, side / max(image.size.width, image.size.height))
            let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let small = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: quality) { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            if small.count <= limit { return small }
        }
        return nil
    }
}

extension Font {
    /// The letters of the book, in the size of the interface.
    @MainActor static var correctionText: Font {
        Font(HebrewFont.font(named: TextViewState.shared.fontName, size: UIFontMetrics(forTextStyle: .body).scaledValue(for: 21)))
    }
}

private extension MaayanotPanelPalette {
    var background: Color { color(paper) }
    var primary: Color { color(primaryText) }
    var secondary: Color { color(secondaryText) }
    var tint: Color { color(drawnAccent) }
    var onTint: Color { isDark ? .black : .white }

    private func color(_ channels: [Double]) -> Color { Color(.sRGB, red: channels[0], green: channels[1], blue: channels[2]) }
}

// MARK: - On the page

/// Shows the cards beside the word, over the open book.
@MainActor
enum CorrectionPresenter {
    /// The menu's action for the chosen words. `isCurrent` tells whether the page is still the one the menu opened on.
    static func action(for target: CorrectionTarget, range: NSRange, in textView: UITextView, identifier: String,
                       isCurrent: @escaping @MainActor () -> Bool) -> UIAction {
        UIAction(title: TextCorrections.menuTitle, image: UIImage(icon: .suggestCorrection), identifier: .init(identifier)) { [weak textView] _ in
            guard isCurrent(), let textView, textView.window != nil else { return }
            show(from: textView, range: range) { dismiss in
                CorrectionCard(target: target) { [weak textView] receipts in
                    dismiss()
                    guard let receipts, let window = textView?.window else { return }
                    textView?.selectedRange = NSRange(location: NSMaxRange(range), length: 0)
                    thank(for: receipts, in: window)
                }
            }
        }
    }

    /// The card of a word that already waits for review.
    static func showStatus(of id: String, range: NSRange, in textView: UITextView) {
        guard let correction = TextCorrections.shared.sent.first(where: { $0.id == id }) else { return }
        show(from: textView, range: range) { dismiss in CorrectionStatusCard(correction: correction, close: dismiss) }
    }

    private static func show(from textView: UITextView, range: NSRange,
                             @ViewBuilder content: (@escaping @MainActor () -> Void) -> some View) {
        guard var presenter = textView.window?.rootViewController else { return }
        while let next = presenter.presentedViewController, !next.isBeingDismissed { presenter = next }
        weak var shown: UIViewController?
        let controller = CorrectionPopover(rootView: AnyView(content { shown?.dismiss(animated: true) }))
        shown = controller
        controller.popoverPresentationController?.sourceView = textView
        controller.popoverPresentationController?.sourceRect = rect(of: range, in: textView)
        // On a small screen with the keyboard there is no room beside the word. The card repeats the words itself.
        controller.popoverPresentationController?.canOverlapSourceViewRect = true
        presenter.present(controller, animated: true)
    }

    private static func rect(of range: NSRange, in textView: UITextView) -> CGRect {
        guard let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
              let end = textView.position(from: start, offset: range.length),
              let words = textView.textRange(from: start, to: end) else { return textView.bounds }
        let rect = textView.firstRect(for: words)
        return rect.isNull || rect.isInfinite || rect.isEmpty ? textView.bounds : rect
    }

    private static func thank(for receipts: [CorrectionsClient.Receipt], in window: UIWindow) {
        let words = StudyWorkspaceText(locale: .current)
        var text = receipts.count > 1 ? words("\(receipts.count) corrections were sent for review.", "\(receipts.count) תיקונים נשלחו לבדיקה.")
            : words("Sent for review.", "נשלח לבדיקה.")
        if receipts.count == 1, receipts[0].others > 0 { text += " " + CorrectionNames(words).others(receipts[0].others) }
        CorrectionToast.show(text, in: window, undo: {
            do {
                try await TextCorrections.shared.withdraw(receipts.map(\.id))
                return words("The correction was withdrawn.", "התיקון בוטל.")
            } catch { return TextCorrections.explanation(error) }
        })
    }
}

/// A popover on the iPhone too, so the book stays in view around the card.
private final class CorrectionPopover: UIHostingController<AnyView>, UIPopoverPresentationControllerDelegate {
    override init(rootView: AnyView) {
        super.init(rootView: rootView)
        modalPresentationStyle = .popover
        sizingOptions = .preferredContentSize
        let palette = MaayanotPanelPalette(paper: TextViewState.shared.backgroundColor)
        overrideUserInterfaceStyle = palette.isDark ? .dark : .light
        let card = palette.surface
        view.backgroundColor = UIColor(red: card[0], green: card[1], blue: card[2], alpha: 1)
        popoverPresentationController?.backgroundColor = view.backgroundColor
        popoverPresentationController?.permittedArrowDirections = [.up, .down]
        popoverPresentationController?.delegate = self
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError("init(coder:) is not used") }

    func adaptivePresentationStyle(for _: UIPresentationController, traitCollection _: UITraitCollection) -> UIModalPresentationStyle { .none }
}

/// What became of a word that the learner corrected, with a way back.
struct CorrectionStatusCard: View {
    let correction: SentCorrection
    let close: @MainActor () -> Void
    @State private var problem: String?
    @State private var isWithdrawing = false
    private let palette = MaayanotPanelPalette(paper: TextViewState.shared.backgroundColor)
    private let words = StudyWorkspaceText(locale: .current)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(words("Your Correction", "ההצעה שלך")).font(.headline)
                Spacer()
                Text(CorrectionNames(words).outcome(correction.outcome)).font(.footnote).foregroundStyle(palette.secondary)
            }
            CorrectionPreview(correction)
            if let note = problem ?? CorrectionNames(words).note(correction) {
                Text(note).font(.footnote).foregroundStyle(palette.secondary)
            }
            HStack {
                if correction.outcome == .pending {
                    Button(words("Withdraw the Correction", "לבטל את ההצעה"), role: .destructive) {
                        isWithdrawing = true
                        Task {
                            do {
                                try await TextCorrections.shared.withdraw([correction.id])
                                close()
                            } catch { problem = TextCorrections.explanation(error) }
                            isWithdrawing = false
                        }
                    }
                    .disabled(isWithdrawing)
                }
                Spacer()
                Button(words("Close", "סגירה"), action: close)
            }
            .frame(minHeight: 44)
        }
        .padding(16)
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(palette.primary)
        .tint(palette.tint)
        .environment(\.colorScheme, palette.colorScheme)
    }
}

/// A line at the bottom of the window that goes away by itself.
@MainActor
enum CorrectionToast {
    private static weak var shown: UIView?

    static func show(_ text: String, in window: UIWindow, undo: (@MainActor () async -> String)? = nil) {
        shown?.removeFromSuperview()
        var tap: (@MainActor () -> Void)?
        if let undo {
            tap = { [weak window] in
                shown?.removeFromSuperview()
                Task {
                    let answer = await undo()
                    if let window { show(answer, in: window) }
                }
            }
        }
        let host = UIHostingController(rootView: Content(text: text, undo: tap))
        guard let view = host.view else { return }
        view.backgroundColor = .clear
        view.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(view)
        NSLayoutConstraint.activate([
            view.centerXAnchor.constraint(equalTo: window.centerXAnchor),
            view.widthAnchor.constraint(lessThanOrEqualTo: window.widthAnchor, constant: -24),
            // Above the reader's bottom bar.
            view.bottomAnchor.constraint(equalTo: window.safeAreaLayoutGuide.bottomAnchor, constant: -64),
        ])
        shown = view
        UIAccessibility.post(notification: .announcement, argument: text)
        // The controller lives as long as its line is shown.
        Task { [host] in
            try? await Task.sleep(for: .seconds(undo == nil ? 4 : 8))
            host.view.removeFromSuperview()
        }
    }

    private struct Content: View {
        let text: String
        let undo: (@MainActor () -> Void)?

        var body: some View {
            HStack(spacing: 12) {
                Text(text)
                if let undo {
                    Button(StudyWorkspaceText(locale: .current)("Undo", "ביטול"), action: undo)
                        .fontWeight(.semibold)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("correction-undo")
                }
            }
            .font(.subheadline)
            .tint(.header)
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: .rect(cornerRadius: 22))
            .shadow(radius: 8, y: 3)
        }
    }
}
#endif
