#if os(iOS)
import QuickLook
import SwiftUI
import UIKit

/// Native Quick Look principal controller. This class is constructed by the
/// system in a cold extension process; no registration in the main app is used.
@MainActor
final class MaktabahSpotlightPreviewController: UIViewController, QLPreviewingController {
    private var preparation: Task<Void, Never>?
    private var hosting: UIHostingController<SpotlightPreviewView>?

    nonisolated func preparePreviewOfSearchableItem(identifier: String, queryString: String?,
        completionHandler handler: @escaping @Sendable ((any Error)?) -> Void) {
        Task { @MainActor [weak self] in
            guard let self else { handler(SpotlightLibraryError.missingItem); return }
            self.prepare(identifier: identifier, queryString: queryString, completionHandler: handler)
        }
    }

    private func prepare(identifier: String, queryString: String?,
        completionHandler handler: @escaping @Sendable ((any Error)?) -> Void) {
        preparation?.cancel()
        MaktabahSystemAppearance.prepare()
        preparation = Task { [weak self] in
            do {
                guard let self, SpotlightLibraryIdentity(searchableIdentifier: identifier) != nil else {
                    throw SpotlightLibraryError.invalidIdentity
                }
                let store = try SpotlightProjectionStore(url: SpotlightLibraryStorage.databaseURL(), readOnly: true)
                guard let item = try await store.item(identifier: identifier) else { throw SpotlightLibraryError.missingItem }
                try Task.checkCancellation()
                var section: LibraryTextSection?
                var isTruncated = false
                var message: String?
                if let locator = item.locator {
                    do {
                        let preview = try await MaktabahBackgroundLibraryService.shared.textPreview(at: locator, maximumSegments: 12)
                        let loaded = preview.section
                        guard loaded.locator.backend == locator.backend, loaded.locator.workKey == locator.workKey,
                              loaded.segments.allSatisfy({ $0.locator.backend == locator.backend && $0.locator.workKey == locator.workKey }) else {
                            throw SpotlightLibraryError.inconsistentSource
                        }
                        section = loaded
                        isTruncated = preview.isTruncated
                    } catch is CancellationError { throw CancellationError() }
                    catch { message = error.localizedDescription }
                }
                try Task.checkCancellation()
                let terms = queryString.map { String($0.prefix(256)) }.map { [$0] } ?? []
                self.install(SpotlightPreviewView(item: item, section: section,
                    highlightTerms: terms, isTruncated: isTruncated, unavailableMessage: message))
                handler(nil)
            } catch { handler(error) }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        preparation?.cancel()
    }

    private func install(_ content: SpotlightPreviewView) {
        loadViewIfNeeded()
        if let hosting { hosting.rootView = content; return }
        let hosting = UIHostingController(rootView: content)
        addChild(hosting)
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hosting.didMove(toParent: self)
        self.hosting = hosting
        preferredContentSize = CGSize(width: 560, height: 620)
    }
}
#endif
