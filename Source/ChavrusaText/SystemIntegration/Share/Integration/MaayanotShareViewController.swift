#if os(iOS)
import UIKit
import SwiftUI
import UniformTypeIdentifiers

/// Principal controller for the read-only native Action extension target.
@MainActor
final class MaayanotShareViewController: UIViewController {
    private var model: MaayanotCompactShareModel?
    private var inputTask: Task<Void, Never>?
    private var didFinish = false

    override func viewDidLoad() {
        super.viewDidLoad()
        MaayanotSystemAppearance.prepare()
        let model = MaayanotCompactShareModel()
        self.model = model
        let root = MaayanotCompactShareView(model: model, cancel: { [weak self] in
            self?.cancel()
        }, finish: { [weak self] text in
            self?.complete(text: text)
        })
        MaayanotExtensionViewHost.install(root, in: self)

        inputTask = Task { [weak self, weak model] in
            guard let self, let model, let context = extensionContext else { return }
            do {
                let input = try await MaayanotExtensionInputLoader.load(from: context)
                try Task.checkCancellation()
                guard !didFinish else { return }
                model.receive(input)
            } catch {
                guard !didFinish else { return }
                model.receiveInputError(error)
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // The host may dismiss its sheet without tapping our Cancel button.
        inputTask?.cancel()
        model?.cancelAll()
    }

    private func cancel() {
        guard !didFinish else { return }
        didFinish = true
        inputTask?.cancel()
        model?.cancelAll()
        extensionContext?.cancelRequest(withError:
            NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }

    private func complete(text: String) {
        guard !didFinish else { return }
        didFinish = true
        inputTask?.cancel()
        model?.cancelAll()
        // The explicit Copy Source button is a user-initiated clipboard write.
        UIPasteboard.general.string = text
        let item = NSExtensionItem()
        item.attributedTitle = NSAttributedString(string: MaayanotShareCopy.source)
        item.attributedContentText = NSAttributedString(string: text)
        item.attachments = [NSItemProvider(object: text as NSString)]
        extensionContext?.completeRequest(returningItems: [item])
    }
}
#endif
