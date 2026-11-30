#if os(iOS)
import UIKit
import SwiftUI
import UniformTypeIdentifiers

/// Principal controller for both the native Share and Action extension targets.
@MainActor
final class MaktabahShareViewController: UIViewController {
    private var model: MaktabahCompactShareModel?
    private var inputTask: Task<Void, Never>?
    private var didFinish = false

    override func viewDidLoad() {
        super.viewDidLoad()
        MaktabahSystemAppearance.prepare()
        let model = MaktabahCompactShareModel()
        self.model = model
        let root = MaktabahCompactShareView(model: model, cancel: { [weak self] in
            self?.cancel()
        }, finish: { [weak self] text in
            self?.complete(text: text)
        })
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
        preferredContentSize = CGSize(width: 520, height: 620)

        inputTask = Task { [weak self, weak model] in
            guard let self, let model, let context = extensionContext else { return }
            do {
                let input = try await MaktabahExtensionInputLoader.load(from: context)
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
        item.attributedTitle = NSAttributedString(string: MaktabahShareCopy.source)
        item.attributedContentText = NSAttributedString(string: text)
        item.attachments = [NSItemProvider(object: text as NSString)]
        extensionContext?.completeRequest(returningItems: [item])
    }
}
#endif
