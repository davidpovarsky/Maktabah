#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// A finite record of the ORIGINAL TOC parent's literal publications.
/// It owns no grant, setter, renderer or deadline. Existing generic publication
/// latches are always invalidated by the original setters, including this path.
/// Only this separately retained proof can derive its next image from an
/// actually consumed original will/did pair and the same fixed caller return.
@MainActor
final class MaktabahNativeTOCQueryParentPublication {
    enum Path: Equatable { case pad, phone }
    enum Step: Equatable {
        case padSettings, padContents, padColumn, padSelection
        case phoneSelection, phoneMode, phoneBook
    }
    private enum Event: Equatable { case selection, settings, column, mode }
    private enum Phase: Equatable { case capturing, retained, bound, calling, returned, completed, retired }
    private enum StepPhase: Equatable { case idle, validating, armed, publishing, published }
    private struct Image {
        let selection: UInt64
        let settings: UInt64
        let column: UInt64
        let mode: UInt64
        let tab: iOSTab
        let settingsPresented: Bool
        let columnVisibility: NavigationSplitViewVisibility
        let appMode: AppMode
        let book: BooksData?
        let bookMode: AppMode?
        let bookRevision: UInt64
    }
    private struct PublicationReceipt {
        let event: Event
        let step: Step
        let before: UInt64
        var after: UInt64?
    }

    /// Issued only for the actual fixed original parent invocation. It exposes
    /// read checks, never an effect or generic readiness. The query's captured
    /// SAME Source validates it before and after every callback-bearing getter.
    @MainActor
    final class Callsite {
        fileprivate weak var publication: MaktabahNativeTOCQueryParentPublication?
        fileprivate let identity = UUID()
        fileprivate init(_ publication: MaktabahNativeTOCQueryParentPublication) {
            self.publication = publication
        }
        func validate(query: MaktabahNativeTOCQueryFocusBinding, command: UISceneCommand) throws {
            guard let publication, publication.query === query, publication.command == command else {
                throw UIRouteError(.staleState, "native_toc_parent_callsite_changed")
            }
            try publication.requireCallsite(self)
        }
        func validateOriginalPhoneData() throws {
            guard let publication else {
                throw UIRouteError(.staleState, "native_toc_parent_callsite_released")
            }
            try publication.requireCallsite(self)
            if publication.path == .phone {
                guard let phoneRead = publication.phoneRead else { throw publication.changed() }
                try phoneRead.validate()
            }
            try publication.requireCallsite(self)
        }
        var requestID: UUID? { publication?.requestID }
    }

    let requestID: UUID
    let path: Path
    private let invocation: ActionPortInvocation
    private let bindings: MaktabahNativeSceneBindings
    private let root: MaktabahNativeRootPublicationSource
    private weak var manager: iOSNavigationManager?
    private weak var query: MaktabahNativeTOCQueryFocusBinding?
    private var image: Image?
    private var phase: Phase = .capturing
    private var command: UISceneCommand?
    private var admission: (@MainActor () throws -> Void)?
    private var admissionIdentity: (@MainActor () throws -> Void)?
    private var sourceAccess: MaktabahNativeTOCQueryFocusBinding.OriginalParentPublicationAccess?
    private var phoneRead: MaktabahNativePhoneTOCPresentationBinding.OriginalParentPublicationRead?
    private var callsite: Callsite?
    private var callStarted = false
    private var stepIndex = 0
    private var stepPhase: StepPhase = .idle
    private var currentStep: Step?
    private var receipt: PublicationReceipt?
    private var reading = false
    private var validatingCallsite = false

    init(invocation: ActionPortInvocation, query: MaktabahNativeTOCQueryFocusBinding,
         bindings: MaktabahNativeSceneBindings) throws {
        guard let root = bindings.rootPublications else {
            throw UIRouteError(.unavailable, "native_toc_parent_publication_missing")
        }
        self.invocation = invocation; requestID = invocation.requestId
        self.query = query; self.bindings = bindings; self.root = root
        manager = bindings.manager
        path = MaktabahApp.isIpad ? .pad : .phone
        // Both fixed weak registrations precede the first original State getter.
        try root.attachNativeTOCQueryParent(self)
        do {
            try bindings.manager.attachNativeTOCQueryParent(self)
            // No original State getter here. The fixed Session capture hook
            // reads values only after its foreign observation is installed.
            try requireIdentity()
        } catch {
            retire()
            throw error
        }
    }

    func captureOriginalValues() throws {
        guard phase == .capturing, image == nil else { retire(); throw changed() }
        do {
            let original = try readImage()
            try requireIdentity()
            guard phase == .capturing, original.tab == .viewer, original.appMode == .viewer,
                  !original.settingsPresented else { throw changed() }
            image = original; phase = .retained
            try validate()
        } catch { retire(); throw error }
    }

    private var steps: [Step] {
        path == .pad ? [.padSettings, .padContents, .padColumn, .padSelection]
            : [.phoneSelection, .phoneMode, .phoneBook]
    }
    private func changed() -> UIRouteError {
        UIRouteError(.staleState, "native_toc_parent_publication_changed")
    }
    private func requireIdentity() throws {
        guard phase != .retired, let manager, bindings.manager === manager,
              bindings.rootPublications === root, root.nativeTOCQueryParent === self,
              manager.nativeTOCQueryParent === self, let query,
              query.sceneID.rawValue.isEmpty == false,
              SystemActionClock().now() < invocation.deadlineUptimeNanoseconds else { throw changed() }
    }
    /// Pure original owner/request/deadline check used before the first getter.
    func validateRetainedIdentity() throws { try requireIdentity() }

    private func readImage() throws -> Image {
        try requireIdentity()
        let tab = bindings.selectedTab.wrappedValue
        let settingsPresented = bindings.showSettings.wrappedValue
        let columnVisibility = bindings.columnVisibility.wrappedValue
        guard let manager else { throw changed() }
        let appMode = manager.currentMode
        let book = manager.selectedBook
        let bookMode = manager.selectedBookPresentationMode
        guard let selection = root.selectionRevision, let settings = root.settingsRevision,
              let column = root.nativeTOCColumnRevision, let mode = manager.nativeModePresentationRevision,
              let bookRevision = manager.selectedBookPresentationRevision else { throw changed() }
        try requireIdentity()
        return Image(selection: selection, settings: settings, column: column, mode: mode,
            tab: tab, settingsPresented: settingsPresented, columnVisibility: columnVisibility,
            appMode: appMode, book: book, bookMode: bookMode, bookRevision: bookRevision)
    }
    private func same(_ a: Image, _ b: Image, except event: Event? = nil,
                      exceptBook: Bool = false) -> Bool {
        (event == .selection || (a.selection == b.selection && a.tab == b.tab))
            && (event == .settings || (a.settings == b.settings && a.settingsPresented == b.settingsPresented))
            && (event == .column || (a.column == b.column && a.columnVisibility == b.columnVisibility))
            && (event == .mode || (a.mode == b.mode && a.appMode == b.appMode))
            && (exceptBook || (a.book === b.book && a.bookMode == b.bookMode && a.bookRevision == b.bookRevision))
    }
    private func revision(_ event: Event, in image: Image) -> UInt64 {
        switch event {
        case .selection: image.selection
        case .settings: image.settings
        case .column: image.column
        case .mode: image.mode
        }
    }
    private func expectedEvent(_ step: Step) -> Event? {
        switch step {
        case .padSettings: .settings
        case .padColumn: .column
        case .padSelection, .phoneSelection: .selection
        case .phoneMode: .mode
        case .padContents, .phoneBook: nil
        }
    }

    /// Pure publication/source checks plus actual original getters. No admission,
    /// query validator or readiness callback is invoked by this method.
    func validate() throws {
        guard !reading, root.nativeTOCRootWriteDepth == 0,
              manager?.nativeTOCModeWriteDepth == 0,
              stepPhase != .armed, stepPhase != .publishing,
              stepPhase != .published, let expected = image else {
            retire(); throw changed()
        }
        reading = true
        defer { reading = false }
        do {
            try Task.checkCancellation(); try requireIdentity()
            let actual = try readImage()
            guard same(expected, actual), image?.selection == expected.selection,
                  image?.settings == expected.settings, image?.column == expected.column,
                  image?.mode == expected.mode else { throw changed() }
            try requireIdentity()
        } catch { retire(); throw error }
    }

    /// The original Composition admits its existing context once. This retains
    /// only that request's read-only liveness before the first await.
    func bindAdmission(_ validate: @escaping @MainActor () throws -> Void,
                       validateIdentity: @escaping @MainActor () throws -> Void) throws {
        guard phase == .retained, admission == nil, admissionIdentity == nil else { retire(); throw changed() }
        admission = validate; admissionIdentity = validateIdentity
        do { try self.validate(); try validate(); try self.validate() }
        catch { retire(); throw error }
    }

    func bind(_ value: UISceneCommand,
              sourceAccess: MaktabahNativeTOCQueryFocusBinding.OriginalParentPublicationAccess,
              phoneRead: MaktabahNativePhoneTOCPresentationBinding.OriginalParentPublicationRead?) throws {
        guard phase == .retained, command == nil, admission != nil,
              value.invocation == invocation, value.route.route.requestId == requestID,
              value.scene.sceneID == query?.sceneID,
              value.route.route.destination == MaktabahNativeTOCQueryFocusBinding.destination,
              value.route.route.focus == .init(kind: .component,
                anchor: MaktabahNativeTOCQueryFocusBinding.anchor),
              value.route.route.content == nil,
              value.route.route.presentation == .init(kind: .currentTab),
              (path == .phone) == (phoneRead != nil) else { retire(); throw changed() }
        command = value; self.sourceAccess = sourceAccess; self.phoneRead = phoneRead
        phase = .bound
        do { try validate(); try admission?(); try validate() }
        catch { retire(); throw error }
    }

    private func requireCallsite(_ value: Callsite) throws {
        try requireIdentity()
        guard phase == .calling, callStarted, callsite === value,
              value.publication === self, command?.invocation == invocation,
              stepPhase != .armed && stepPhase != .publishing && stepPhase != .published else {
            retire(); throw changed()
        }
        if path == .phone {
            guard let phoneRead else { retire(); throw changed() }
            try phoneRead.requireOriginalInvocation()
        }
    }

    /// Invoked only from the fixed original SceneBindings method. For Phone,
    /// the SAME Phone pending/source must already have opened its original call.
    func beginOriginalCall(_ value: UISceneCommand? = nil) throws {
        guard phase == .bound, !callStarted, callsite == nil,
              value == nil || value == command else { retire(); throw changed() }
        callStarted = true // before all callback-bearing checks
        if path == .phone {
            guard let phoneRead else { retire(); throw changed() }
            try phoneRead.requireOriginalInvocation()
        }
        let next = Callsite(self)
        callsite = next; phase = .calling
        do { try validateCallsite(next) }
        catch { retire(); throw error }
    }

    private func validateCallsite(_ value: Callsite) throws {
        guard !validatingCallsite, let sourceAccess, let admission, let admissionIdentity else {
            retire(); throw changed()
        }
        validatingCallsite = true
        defer { validatingCallsite = false }
        do {
            try requireCallsite(value); try validate()
            try admission(); try requireCallsite(value); try validate()
            try sourceAccess.validate(value); try requireCallsite(value); try validate()
            // This fixed Composition facet reads only the SAME stored authority/
            // scene/context identities. It does not call the backend provider.
            try admissionIdentity()
            try sourceAccess.validateFinalLatches(value)
            try requireCallsite(value)
        } catch { retire(); throw error }
    }

    func willCall(_ step: Step) throws {
        try willCall(step, beforeOriginalEffect: nil)
    }

    func willCall(_ step: Step, beforeOriginalEffect: (@MainActor () throws -> Void)?) throws {
        guard phase == .calling, stepPhase == .idle, stepIndex < steps.count,
              steps[stepIndex] == step, let callsite else { retire(); throw changed() }
        currentStep = step; stepPhase = .validating
        do {
            try validateCallsite(callsite)
            guard self.callsite === callsite, phase == .calling, currentStep == step,
                  stepPhase == .validating, stepIndex < steps.count, steps[stepIndex] == step else {
                throw changed()
            }
            if let beforeOriginalEffect {
                try beforeOriginalEffect()
                // Close the new callback with the SAME original pure latches.
                // Never re-run backend/source callbacks after publisher arming.
                guard let admissionIdentity, let sourceAccess else { throw changed() }
                try admissionIdentity()
                try sourceAccess.validateFinalLatches(callsite)
                try requireCallsite(callsite)
                guard self.callsite === callsite, phase == .calling, currentStep == step,
                      stepPhase == .validating, stepIndex < steps.count, steps[stepIndex] == step else {
                    throw changed()
                }
            }
            // No callback may be inserted between this arm and the following
            // fixed ORIGINAL literal. Publisher forwarding consumes it first.
            if step == .padContents {
                guard let sourceAccess else { throw changed() }
                try sourceAccess.armOriginalContents(callsite)
                guard self.callsite === callsite, phase == .calling, currentStep == step,
                      stepPhase == .validating else { throw changed() }
            }
            stepPhase = .armed
        } catch { retire(); throw error }
    }

    func didCall(_ step: Step) throws {
        guard phase == .calling, currentStep == step, stepIndex < steps.count,
              steps[stepIndex] == step, let previous = image, let callsite else { retire(); throw changed() }
        do {
            let event = expectedEvent(step)
            if let event {
                guard stepPhase == .published, let receipt, receipt.step == step,
                      receipt.event == event, receipt.before == revision(event, in: previous),
                      let after = receipt.after else { throw changed() }
                let actual = try readImage()
                guard same(previous, actual, except: event), revision(event, in: actual) == after,
                      actual.tab == .viewer, actual.appMode == .viewer,
                      !actual.settingsPresented,
                      step != .padColumn || actual.columnVisibility == .all else { throw changed() }
                image = actual // derived ONLY from the actual will/did receipt
            } else {
                guard stepPhase == .armed else { throw changed() }
                if step == .phoneBook {
                    guard let phoneRead else { throw changed() }
                    // This marks the return of the existing conditional statement;
                    // original Phone bookTransition validates its declared effect.
                    try phoneRead.originalBookStatementReturned()
                }
                let actual = try readImage()
                guard same(previous, actual, exceptBook: step == .phoneBook) else { throw changed() }
                image = actual
            }
            receipt = nil; stepIndex += 1; currentStep = nil; stepPhase = .idle
            try validateCallsite(callsite)
        } catch { retire(); throw error }
    }

    func finishOriginalCall() throws {
        guard phase == .calling, stepIndex == steps.count, currentStep == nil,
              stepPhase == .idle, let callsite else { retire(); throw changed() }
        do {
            try validateCallsite(callsite)
            guard self.callsite === callsite, phase == .calling else { throw changed() }
            self.callsite = nil; phase = .returned
        } catch { retire(); throw error }
    }
    func closeUnfinishedOriginalCall() {
        if phase == .calling { retire() }
    }

    private func willPublish(_ event: Event, matches: Bool, revision: UInt64?) {
        guard phase == .calling, stepPhase == .armed, let step = currentStep,
              expectedEvent(step) == event, matches, let image, let revision,
              revision == self.revision(event, in: image) else { retire(); return }
        do { try requireIdentity() } catch { retire(); return }
        // Consume before original generic latch invalidation, revision write,
        // transaction setter or any original Observation callback.
        stepPhase = .publishing
        receipt = PublicationReceipt(event: event, step: step, before: revision, after: nil)
    }
    private func didPublish(_ event: Event, matches: Bool, revision: UInt64?) {
        guard phase == .calling, stepPhase == .publishing, let step = currentStep,
              var value = receipt, value.event == event, value.step == step,
              matches, let revision, revision > value.before else { retire(); return }
        do { try requireIdentity() } catch { retire(); return }
        // Existing immutable publisher bodies advance once. This received value
        // corroborates the consumed event; no numeric delta grants permission.
        value.after = revision; receipt = value; stepPhase = .published
    }

    func originalSelectionWillChange(root: MaktabahNativeRootPublicationSource, to value: iOSTab) {
        willPublish(.selection, matches: self.root === root && value == .viewer, revision: root.selectionRevision)
    }
    func originalSelectionDidChange(root: MaktabahNativeRootPublicationSource, actual: iOSTab) {
        didPublish(.selection, matches: self.root === root && actual == .viewer, revision: root.selectionRevision)
    }
    func originalSettingsWillChange(root: MaktabahNativeRootPublicationSource, to value: Bool) {
        willPublish(.settings, matches: self.root === root && value == false, revision: root.settingsRevision)
    }
    func originalSettingsDidChange(root: MaktabahNativeRootPublicationSource, actual: Bool) {
        didPublish(.settings, matches: self.root === root && actual == false, revision: root.settingsRevision)
    }
    func originalColumnWillChange(root: MaktabahNativeRootPublicationSource, to value: NavigationSplitViewVisibility) {
        willPublish(.column, matches: self.root === root && value == .all, revision: root.nativeTOCColumnRevision)
    }
    func originalColumnDidChange(root: MaktabahNativeRootPublicationSource, actual: NavigationSplitViewVisibility) {
        didPublish(.column, matches: self.root === root && actual == .all, revision: root.nativeTOCColumnRevision)
    }
    func originalModeWillChange(manager: iOSNavigationManager, to value: AppMode) {
        willPublish(.mode, matches: self.manager === manager && value == .viewer, revision: manager.nativeModePresentationRevision)
    }
    func originalModeDidChange(manager: iOSNavigationManager, actual: AppMode) {
        didPublish(.mode, matches: self.manager === manager && actual == .viewer, revision: manager.nativeModePresentationRevision)
    }

    func finish(requestID: UUID, completed: Bool) {
        guard self.requestID == requestID else { return }
        guard completed, phase == .returned else { retire(); return }
        do { try validate(); phase = .completed }
        catch { retire() }
    }
    var isCompleted: Bool { phase == .completed }
    func retire() {
        guard phase != .retired else { return }
        phase = .retired; stepPhase = .idle; currentStep = nil; receipt = nil
        callsite = nil; sourceAccess?.retire(); sourceAccess = nil; admission = nil; admissionIdentity = nil
        phoneRead?.retire(); phoneRead = nil
        root.detachNativeTOCQueryParent(self)
        manager?.detachNativeTOCQueryParent(self)
    }
}
#endif
