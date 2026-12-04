#if os(iOS)
import UIKit
import SwiftUI

/// Native Share principal. All content selection and note editing stays inside
/// the host's extension sheet; completion follows the original durable write.
@MainActor
final class MaktabahSaveShareViewController: UIViewController {
    private var session: MaktabahShareWriteSession?
    private var inputTask: Task<Void, Never>?
    private var didFinish = false

    override func viewDidLoad() {
        super.viewDidLoad()
        MaktabahSystemAppearance.prepare()
        let session = MaktabahShareWriteSession()
        self.session = session
        MaktabahExtensionViewHost.install(
            MaktabahSaveShareView(session: session, cancel: { [weak self] in
                self?.cancel()
            }, saved: { [weak self] _ in
                self?.complete()
            }, finish: { [weak self] text in
                self?.complete(text: text)
            }), in: self)
        inputTask = Task { [weak self, weak session] in
            guard let self, let session, let context = extensionContext else { return }
            do {
                let input = try await MaktabahExtensionInputLoader.load(from: context)
                try Task.checkCancellation()
                guard !didFinish else { return }
                session.reader.receive(input)
            } catch {
                guard !didFinish else { return }
                session.reader.receiveInputError(error)
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        inputTask?.cancel()
        session?.hostDidDisappear()
    }

    private func cancel() {
        guard !didFinish, session?.isAddingFavorite != true else { return }
        didFinish = true
        inputTask?.cancel()
        session?.hostDidDisappear()
        extensionContext?.cancelRequest(withError:
            NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }

    private func complete(text: String) {
        guard !didFinish, let session, session.draft == nil, !session.isBusy else { return }
        didFinish = true
        inputTask?.cancel()
        session.hostDidDisappear()
        // The explicit original Copy Source action authorizes this export.
        UIPasteboard.general.string = text
        let item = NSExtensionItem()
        item.attributedTitle = NSAttributedString(string: MaktabahShareCopy.source)
        item.attributedContentText = NSAttributedString(string: text)
        item.attachments = [NSItemProvider(object: text as NSString)]
        extensionContext?.completeRequest(returningItems: [item])
    }

    private func complete() {
        guard !didFinish else { return }
        didFinish = true
        inputTask?.cancel()
        session?.hostDidDisappear()
        extensionContext?.completeRequest(returningItems: [])
    }
}
#endif
