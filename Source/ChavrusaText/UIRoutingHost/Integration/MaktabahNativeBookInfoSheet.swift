#if os(iOS)
import SwiftUI
import UIKit
import OtzariaUIRouting

/// Passive observation of the existing MainView book-information sheet.
/// The original iOSBookInfoView and its loading, segments and dismissal remain
/// the owners of their UI; this modifier creates no replacement presentation.
struct MaktabahNativeBookInfoSheet: ViewModifier {
    let book: BooksData
    @Environment(\.maktabahNativeRoutingSession) private var session
    @State private var viewID = UUID()
    func body(content: Content) -> some View {
        content.background {
            if let owner = session?.bookInfoPresentation {
                MaktabahNativeBookInfoSheetWitness(owner: owner, book: book, viewID: viewID)
                // Independent actual UIKit surface evidence, in addition to
                // the immutable book/item/attachment proof above. Neither
                // marker is a metadata-loaded or selected-segment assertion.
                if owner.isShowingOriginalBook(book) {
                    MaktabahNativeRoutingWitness(kind: .bookInformation)
                }
            }
        }
    }
}

private struct MaktabahNativeBookInfoSheetWitness: UIViewRepresentable {
    let owner: MaktabahNativeBookInfoPresentation
    let book: BooksData
    let viewID: UUID
    func makeUIView(context: Context) -> MaktabahNativeBookInfoSheetMarker {
        .init(owner: owner, book: book, viewID: viewID)
    }
    func updateUIView(_ view: MaktabahNativeBookInfoSheetMarker, context: Context) {
        guard view.matches(owner: owner, book: book, viewID: viewID) else { view.detach(); return }
        view.register()
    }
    static func dismantleUIView(_ view: MaktabahNativeBookInfoSheetMarker, coordinator: ()) {
        view.detach()
    }
}

/// One immutable book/view identity and one current UIKit attachment. All
/// registration, layout and transition callbacks rejoin that same attachment.
@MainActor final class MaktabahNativeBookInfoSheetMarker: UIView {
    let token = UUID()
    let book: BooksData
    let viewID: UUID
    private weak var owner: MaktabahNativeBookInfoPresentation?
    private var active = true
    private var attachment = UUID()
    private var registering = false
    private var publishing = false
    private var previous: MaktabahNativeSavedResultsGeometry.Evidence?
    private var waitingCoordinator: ObjectIdentifier?

    init(owner: MaktabahNativeBookInfoPresentation, book: BooksData, viewID: UUID) {
        self.owner = owner; self.book = book; self.viewID = viewID
        super.init(frame: .zero)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func matches(owner: MaktabahNativeBookInfoPresentation, book: BooksData, viewID: UUID) -> Bool {
        active && self.owner === owner && self.book === book && self.viewID == viewID
    }
    func isCurrentAttachment(_ identity: UUID, owner: MaktabahNativeBookInfoPresentation) -> Bool {
        active && self.owner === owner && attachment == identity && window != nil
    }
    func isVisible(in window: UIWindow, sceneID: UIStableID) -> Bool {
        MaktabahNativeSavedResultsGeometry.isVisible(self, in: self, window: window, sceneID: sceneID)
    }

    func register() {
        guard !registering, active, let owner, let window else { return }
        registering = true
        defer { registering = false }
        let originalAttachment = attachment
        owner.attachOriginalSheet(marker: self, attachment: originalAttachment)
        // An original getter/callback may detach even the first registering
        // marker. It may not be installed or published after that detachment.
        guard isCurrentAttachment(originalAttachment, owner: owner), self.window === window else { return }
        publishLayout()
    }

    func detach() {
        guard active else { return }
        active = false
        let oldAttachment = attachment
        attachment = UUID(); waitingCoordinator = nil; previous = nil
        let oldOwner = owner
        owner = nil
        oldOwner?.detachOriginalSheet(marker: self, attachment: oldAttachment)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            let oldAttachment = attachment
            attachment = UUID(); waitingCoordinator = nil; previous = nil
            owner?.detachOriginalSheet(marker: self, attachment: oldAttachment)
        } else { register() }
    }
    override func didMoveToSuperview() { super.didMoveToSuperview(); register() }
    override func layoutSubviews() { super.layoutSubviews(); register() }

    private func publishLayout() {
        guard !publishing, active, let owner, let window else { return }
        publishing = true
        defer { publishing = false }
        let originalAttachment = attachment
        let evidence = MaktabahNativeSavedResultsGeometry.evidence(self)
        guard isCurrentAttachment(originalAttachment, owner: owner), self.window === window else { return }
        if previous != evidence {
            previous = evidence
            owner.originalSheetLayoutDidChange(marker: self, attachment: originalAttachment)
        }
        guard isCurrentAttachment(originalAttachment, owner: owner), self.window === window else { return }
        guard let coordinator = MaktabahNativeSavedResultsGeometry.transitionCoordinator(self) else {
            waitingCoordinator = nil; return
        }
        let identity = ObjectIdentifier(coordinator as AnyObject)
        guard waitingCoordinator != identity else { return }
        waitingCoordinator = identity
        coordinator.animate(alongsideTransition: nil) { [weak self, weak owner] _ in
            guard let self, let owner,
                  self.isCurrentAttachment(originalAttachment, owner: owner),
                  self.window === window, self.waitingCoordinator == identity else { return }
            self.publishLayout()
        }
    }
}
#endif
