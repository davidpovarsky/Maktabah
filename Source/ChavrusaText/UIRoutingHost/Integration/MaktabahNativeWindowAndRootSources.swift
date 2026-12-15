#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// The original root identity view owns this observation. Both UIKit references
/// are weak, and a detached older view cannot erase a newer registration.
@MainActor final class MaktabahNativeWindowSource {
    let nativePublication = NativeComponentSourcePublication()
    private weak var source: UIView?
    private weak var window: UIWindow?
    private var observationRevision: UInt64? = 0

    @discardableResult
    func observe(_ window: UIWindow?, from source: UIView) -> Bool {
        if window == nil {
            guard self.source === source else { return false }
            nativePublication.invalidateRetainedSources()
            self.source = nil; self.window = nil
            advanceObservation()
            return true
        }
        guard self.source !== source || self.window !== window else { return false }
        nativePublication.invalidateRetainedSources()
        self.source = source; self.window = window
        advanceObservation()
        return true
    }

    private func advanceObservation() {
        guard let revision = observationRevision, revision < .max else {
            observationRevision = nil; return
        }
        observationRevision = revision + 1
    }

    /// Retain identity before foreground/layout awaits. Actual presentation
    /// readiness remains the independent unchanged original predicate below.
    func retainOriginalWindow(in sceneID: UIStableID,
                              isCurrentSource: @escaping @MainActor () -> Bool) throws -> MaktabahNativeWindowObservation {
        guard let originalSource = source, let originalWindow = window,
              let revision = observationRevision,
              originalSource.window === originalWindow,
              originalWindow.windowScene?.session.persistentIdentifier == sceneID.rawValue,
              isCurrentSource(), source === originalSource, window === originalWindow,
              observationRevision == revision else {
            throw UIRouteError(.staleState, "native_original_window_source_unavailable")
        }
        return MaktabahNativeWindowObservation(window: originalWindow) { [weak self, weak originalSource] actual in
            guard let self, let originalSource,
                  self.source === originalSource, self.window === actual,
                  originalSource.window === actual, self.observationRevision == revision,
                  actual.windowScene?.session.persistentIdentifier == sceneID.rawValue,
                  isCurrentSource() else { return false }
            return self.source === originalSource && self.window === actual
                && originalSource.window === actual && self.observationRevision == revision
        }
    }

    func isPresentationReady(in sceneID: UIStableID) -> Bool {
        guard let source, let window, source.window === window,
              window.isKeyWindow, !window.isHidden, window.alpha >= 0.95,
              let scene = window.windowScene, scene.activationState == .foregroundActive,
              scene.session.persistentIdentifier == sceneID.rawValue,
              let root = window.rootViewController, root.viewIfLoaded?.window === window else { return false }
        // Read the original controller tree now, including the dismissal
        // interval after a SwiftUI sheet binding has already become false.
        var controllers = [root]
        while let controller = controllers.popLast() {
            guard controller.presentedViewController == nil,
                  !controller.isBeingPresented, !controller.isBeingDismissed,
                  controller.transitionCoordinator == nil else { return false }
            controllers.append(contentsOf: controller.children)
        }
        return true
    }
}

/// The RN sheet may cover the original root, but it never selects a tab, pops a
/// book or dismisses Settings. Retain those ORIGINAL publication histories at
/// +0, separately from the feature's runtime/React/host proof. Values stay in
/// their original owners; equal writes and A→B→A cannot renew this observation.
@MainActor final class MaktabahNativeSefariaRootSource {
    private let observation: NativeComponentSourceObservation
    private let originalWindow: MaktabahNativeWindowObservation?
    private let annotationValidation: @MainActor () throws -> Void
    private let managerID: ObjectIdentifier
    private let root: MaktabahNativeRootPublicationSource
    private weak var workspacePresentation: MaktabahNativeWorkspacePresentationBinding?
    private let workspaceRevision: UInt64
    private let selectionRevision: UInt64
    private let settingsRevision: UInt64
    private let modeRevision: UInt64
    private let bookRevision: UInt64
    private let tab: iOSTab
    private let mode: AppMode
    private let bookID: ObjectIdentifier?
    private let bookMode: AppMode?

    static func isAvailable(_ bindings: MaktabahNativeSceneBindings,
                            workspace: MaktabahNativeWorkspacePresentationBinding?) -> Bool {
        bindings.rootPublications?.selectionRevision != nil
            && bindings.rootPublications?.settingsRevision != nil
            && bindings.manager.nativeModePresentationRevision != nil
            && bindings.manager.selectedBookPresentationRevision != nil
            && workspace?.originalStateRevision != nil
            && bindings.selectedTab.wrappedValue == bindings.selectedTab.wrappedValue.canonical
            && bindings.manager.currentMode == bindings.selectedTab.wrappedValue.appMode
            && !bindings.showSettings.wrappedValue && bindings.isPresentationReady
    }

    init(bindings: MaktabahNativeSceneBindings,
         workspace: MaktabahNativeWorkspacePresentationBinding,
         originalWindow: MaktabahNativeWindowObservation? = nil,
         windowPublication: NativeComponentSourcePublication? = nil,
         annotationPublication: NativeComponentSourcePublication,
         retainAnnotationObservation: @MainActor () throws -> (@MainActor () throws -> Void),
         readForeignPresentations: @MainActor () -> Void) throws {
        let manager = bindings.manager
        self.originalWindow = originalWindow
        let publications = [bindings.rootPublications?.nativePublication,
            manager.nativeModePresentationPublication, manager.nativeBookInfoSetterPublication.publication,
            windowPublication, annotationPublication].compactMap { $0 }
        var retainedAnnotation: (@MainActor () throws -> Void)?
        var annotationError: (any Error)?
        let captured = NativeComponentSourceObservation(publications: publications) {
            // The fixed publisher is registered before the first original
            // modal getter. Its callback cannot make an old source current.
            do { retainedAnnotation = try retainAnnotationObservation() }
            catch { annotationError = error }
            _ = bindings.rootPublications?.selectionRevision; _ = bindings.rootPublications?.settingsRevision
            _ = manager.nativeModePresentationRevision; _ = manager.selectedBookPresentationRevision
            _ = manager.currentMode; _ = manager.selectedBook; _ = manager.selectedBookPresentationMode
            _ = manager.selectedBookForInfo; _ = manager.showingTabsList
            _ = manager.activeReaderViewModel?.isPopoverPresented
            _ = DonationManager.shared.showDonationSheet
            _ = bindings.sidebar?.overview.blocksRouting
            _ = workspace.originalStateRevision
            readForeignPresentations()
        }
        if let annotationError { throw annotationError }
        guard let retainedAnnotation else {
            throw UIRouteError(.unavailable, "native_sefaria_annotation_source_unavailable")
        }
        try captured.validate()
        observation = captured; annotationValidation = retainedAnnotation
        guard Self.isAvailable(bindings, workspace: workspace),
              let root = bindings.rootPublications,
              let selection = root.selectionRevision, let settings = root.settingsRevision,
              let mode = manager.nativeModePresentationRevision,
              let book = manager.selectedBookPresentationRevision,
              let workspaceRevision = workspace.originalStateRevision else {
            throw UIRouteError(.unavailable, "native_sefaria_original_root_unavailable")
        }
        self.root = root; managerID = ObjectIdentifier(manager)
        workspacePresentation = workspace; self.workspaceRevision = workspaceRevision
        selectionRevision = selection; settingsRevision = settings
        modeRevision = mode; bookRevision = book
        tab = bindings.selectedTab.wrappedValue; self.mode = manager.currentMode
        bookID = manager.selectedBook.map(ObjectIdentifier.init)
        bookMode = manager.selectedBookPresentationMode
        try validate(bindings, workspace: workspace)
    }

    func validate(_ bindings: MaktabahNativeSceneBindings,
                  workspace: MaktabahNativeWorkspacePresentationBinding?) throws {
        try observation.validate()
        _ = try originalWindow?.validate()
        try annotationValidation()
        try observation.validate()
        let manager = bindings.manager
        guard ObjectIdentifier(manager) == managerID, bindings.rootPublications === root,
              let workspace, workspacePresentation === workspace,
              workspace.originalStateRevision == workspaceRevision,
              root.selectionRevision == selectionRevision, root.settingsRevision == settingsRevision,
              manager.nativeModePresentationRevision == modeRevision,
              manager.selectedBookPresentationRevision == bookRevision,
              bindings.selectedTab.wrappedValue == tab, manager.currentMode == mode,
              manager.selectedBook.map(ObjectIdentifier.init) == bookID,
              manager.selectedBookPresentationMode == bookMode,
              !bindings.showSettings.wrappedValue, bindings.isPresentationReady else {
            throw UIRouteError(.staleState, "native_sefaria_original_root_changed")
        }
        try observation.validate()
        _ = try originalWindow?.validate()
        try annotationValidation()
        try observation.validate()
    }
    var claimObservation: NativeComponentSourceObservation { observation }
    func invalidate() { observation.invalidate() }
}
#endif
