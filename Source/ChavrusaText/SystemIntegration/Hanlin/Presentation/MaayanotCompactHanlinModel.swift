#if os(iOS)
import Foundation
import Observation
import HanlinChatUI

/// Transient extension presentation. The original SDK remains the model and
/// renderer owner; this object saves no conversation or response history.
@MainActor @Observable
final class MaayanotCompactHanlinModel {
    let selection: MaayanotHanlinPassageSelection
    let passageTitle: String
    private(set) var question = "" { didSet { if !question.utf8.elementsEqual(oldValue.utf8) { draftRevision = UUID() } } }
    var connectionID = ""
    private(set) var connections: [MaayanotHanlinConnections.Saved] = []
    private(set) var response: MaayanotHanlinAnswer?
    private(set) var errorMessage: String?
    private(set) var isRunning = false
    private(set) var progressText = ""
    @ObservationIgnored private let draftOwner = UUID()
    @ObservationIgnored private var draftRevision = UUID()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var control: MaayanotHanlinRequestControl?

    init(selection: MaayanotHanlinPassageSelection, title: String) {
        self.selection = selection
        passageTitle = title
    }

    var canSend: Bool {
        !isRunning && connections.contains(where: { $0.id == connectionID })
            && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func currentDraft() -> NativeMultilineTextEditor.TextState? {
        .init(ownerID: draftOwner, revision: draftRevision, text: question)
    }

    func updateQuestion(_ value: String) {
        guard !isRunning else { return }
        question = value
    }

    func loadConnections() {
        guard !isRunning else { return }
        do {
            connections = try MaayanotHanlinConnections.available(for: selection.locator.backend)
            if !connections.contains(where: { $0.id == connectionID }) { connectionID = "" }
            errorMessage = connections.isEmpty ? MaayanotHanlinFailure.unavailable.errorDescription : nil
        } catch {
            connections = []
            connectionID = ""
            errorMessage = MaayanotHanlinFailure.unavailable.errorDescription
        }
    }

    func send() {
        guard canSend, task == nil else { return }
        let question = question
        let connectionID = connectionID
        let control = MaayanotHanlinRequestControl()
        self.control = control
        isRunning = true
        response = nil
        errorMessage = nil
        progressText = String(localized: "Preparing the passage", table: "SystemIntegration")
        task = Task { [weak self] in
            guard let self else { return }
            defer { self.task = nil; self.control = nil; self.isRunning = false }
            do {
                response = try await MaayanotHanlinResponder.shared.answer(question: question,
                    selection: selection, connectionID: connectionID, control: control) { [weak self] event in
                        guard let self else { return }
                        switch event {
                        case .preparing, .passageReady:
                            progressText = String(localized: "Preparing the passage", table: "SystemIntegration")
                        case .responding, .received:
                            progressText = String(localized: "Receiving the response", table: "SystemIntegration")
                        case .finished:
                            progressText = String(localized: "Response complete", table: "SystemIntegration")
                        }
                    }
            } catch { errorMessage = MaayanotHanlinFailure.message(error) }
        }
    }

    func cancel() {
        guard isRunning else { return }
        progressText = String(localized: "Stopping the response", table: "SystemIntegration")
        control?.cancel()
        task?.cancel()
        // Remain busy until the owned original invocation returns. Repeated
        // taps cannot start a replacement while this presentation is settling.
    }
}
#endif
