#if os(iOS)
import Foundation
import UIKit
import ChavrusaUIRoutingHost
import OtzariaActionCore
import OtzariaUIRouting

/// NEW original-TOC query owner. This file is not a recovery of an unavailable
/// earlier draft. Root must wire the finite anchor to this separate owner while
/// leaving the original three TOC anchors and their owner byte-exact.
@MainActor
final class MaktabahNativeTOCQueryFocusBinding {
    static let destination = UIDestinationID(rawValue: "native.reader.toc")!
    static let anchor = UIDestinationID(rawValue: "native.reader.toc.query")!
    let sceneID: UIStableID
    private weak var manager: iOSNavigationManager?
    private weak var sidebar: ReaderSidebarPageCoordinator?
    private weak var phone: MaktabahNativePhoneTOCPresentationBinding?
    private let captureCommonSource: @MainActor () throws -> (@MainActor () throws -> Void)
    @MainActor
    struct OriginalParentCommonSource {
        let validate: @MainActor (MaktabahNativeTOCQueryParentPublication.Callsite) throws -> Void
        let validateFinalLatches: @MainActor (MaktabahNativeTOCQueryParentPublication.Callsite) throws -> Void
    }
    private let captureOriginalParentCommonSource: (@MainActor () throws -> OriginalParentCommonSource)?
    private let captureWindow: @MainActor () throws -> MaktabahNativeWindowObservation
    private let isViewerRoot: @MainActor () -> Bool
    private var capturing: UUID?
    private var capturePoisoned = false
    private var active: Source?
    private var completed: Source?
    private var pending: Pending?
    private var host: Host?
    private var retired = false
    private var changed: @MainActor () -> Void = {}
    private var invalidated: @MainActor () -> Void = {}

    @MainActor
    private final class Host {
        weak var controller: MaktabahNativeTOCQueryFieldController?
        weak var context: MaktabahNativeTOCQueryOriginalField?
        let attachment: UUID
        var layoutRevision: UInt64 = 0
        init(controller: MaktabahNativeTOCQueryFieldController,
             context: MaktabahNativeTOCQueryOriginalField, attachment: UUID) {
            self.controller = controller; self.context = context; self.attachment = attachment
        }
    }

    @MainActor
    private final class Source {
        enum Phase: Equatable { case retained, parentApplying, presented, applied, completed, retired }
        let requestID: UUID
        let reader: ReaderViewModel
        let model: BookTOCViewModel
        let common: @MainActor () throws -> Void
        let data: @MainActor () throws -> Void
        let dataBeforePhone: @MainActor () throws -> Void
        let parentPublicationCommon: OriginalParentCommonSource?
        var parentPublicationAccess: OriginalParentPublicationAccess?
        var pageArmClaimed = false
        let observation: MaktabahNativeComponentSourceObservation
        let window: MaktabahNativeWindowObservation
        weak var originalWindow: UIWindow?
        let expectedQuery: String
        let pageWitness: MaktabahNativeTOCQueryPublication.Witness?
        let sharedQueryWitness: MaktabahNativeTOCQueryPublication.Witness?
        var context: MaktabahNativeTOCQueryOriginalField?
        var queryWitness: MaktabahNativeTOCQueryPublication.Witness?
        var attachmentWitness: MaktabahNativeTOCQueryPublication.Witness?
        var host: Host?
        var phase = Phase.retained
        var validating = false
        var rendering = false
        var reporting = false
        var parentValidationInProgress = false
        var initialQuery: String?
        var fieldQualified = false
        var copy: OriginalCopy?
        var copyConsumed = false
        var copySettled = false
        var command: UISceneCommand?
        var parentRead: MaktabahNativeTOCQueryParentReadLease?
        var pagePermit: MaktabahNativeTOCQueryPublication.Permit?

        init(requestID: UUID, reader: ReaderViewModel, common: @escaping @MainActor () throws -> Void,
             data: @escaping @MainActor () throws -> Void,
             dataBeforePhone: @escaping @MainActor () throws -> Void,
             parentPublicationCommon: OriginalParentCommonSource?,
             observation: MaktabahNativeComponentSourceObservation,
             window: MaktabahNativeWindowObservation, originalWindow: UIWindow,
             expectedQuery: String,
             pageWitness: MaktabahNativeTOCQueryPublication.Witness?,
             sharedQueryWitness: MaktabahNativeTOCQueryPublication.Witness?) {
            self.requestID = requestID; self.reader = reader; model = reader.tocViewModel
            self.common = common; self.data = data; self.observation = observation
            self.dataBeforePhone = dataBeforePhone; self.parentPublicationCommon = parentPublicationCommon
            self.window = window; self.originalWindow = originalWindow; self.expectedQuery = expectedQuery
            self.pageWitness = pageWitness; self.sharedQueryWitness = sharedQueryWitness
        }
        func retire() {
            phase = .retired
            parentPublicationAccess?.retire()
            parentRead?.retire(); queryWitness?.retire(); attachmentWitness?.retire()
            pageWitness?.retire(); sharedQueryWitness?.retire(); observation.invalidate()
        }
    }

    @MainActor
    private final class Pending {
        let source: Source
        let command: UISceneCommand
        let validate: @MainActor () throws -> Void
        var beforeOriginalEffect: (@MainActor () throws -> Void)? = nil
        var applying = false
        var applied = false
        init(source: Source, command: UISceneCommand, validate: @escaping @MainActor () throws -> Void) {
            self.source = source; self.command = command; self.validate = validate
        }
    }

    @MainActor
    final class OriginalCopy {
        fileprivate weak var binding: MaktabahNativeTOCQueryFocusBinding?
        fileprivate weak var context: MaktabahNativeTOCQueryOriginalField?
        fileprivate let requestID: UUID
        fileprivate let expected: String
        fileprivate let permit: MaktabahNativeTOCQueryPublication.Permit?
        fileprivate var ended = false
        fileprivate init(binding: MaktabahNativeTOCQueryFocusBinding,
                         context: MaktabahNativeTOCQueryOriginalField, requestID: UUID,
                         expected: String, permit: MaktabahNativeTOCQueryPublication.Permit?) {
            self.binding = binding; self.context = context; self.requestID = requestID
            self.expected = expected; self.permit = permit
        }
    }

    lazy var owner: MaktabahNativeComponentOwner = MaktabahNativeComponentOwner(
        destination: Self.destination, presentation: .currentTab,
        descriptors: [.init(anchor: Self.anchor, title: String(localized: "Search Table of Contents"))],
        available: { [weak self] anchor in
            guard let self, anchor == Self.anchor, !self.retired else { return false }
            if let source = self.active ?? self.completed {
                // No getter, capture or broad parent-applying readiness here.
                return source.phase == .retained || source.phase == .presented
                    || source.phase == .applied || source.phase == .completed
            }
            return self.canOfferOriginal()
        },
        captureSource: { [weak self] anchor in
            guard let self, anchor == Self.anchor, let source = self.active else {
                throw UIRouteError(.unavailable, "native_toc_query_source_not_retained")
            }
            return { [weak self, source] in
                guard let self else { throw UIRouteError(.staleState, "native_toc_query_owner_released") }
                try self.validate(source)
            }
        })

    init(sceneID: UIStableID, manager: iOSNavigationManager,
         sidebar: ReaderSidebarPageCoordinator?,
         phone: MaktabahNativePhoneTOCPresentationBinding?,
         captureCommonSource: @escaping @MainActor () throws -> (@MainActor () throws -> Void),
         captureWindow: @escaping @MainActor () throws -> MaktabahNativeWindowObservation,
         isViewerRoot: @escaping @MainActor () -> Bool,
         captureOriginalParentCommonSource: (@MainActor () throws -> OriginalParentCommonSource)? = nil) {
        self.sceneID = sceneID; self.manager = manager; self.sidebar = sidebar; self.phone = phone
        self.captureCommonSource = captureCommonSource; self.captureWindow = captureWindow
        self.captureOriginalParentCommonSource = captureOriginalParentCommonSource
        self.isViewerRoot = isViewerRoot
    }

    func install(changed: @escaping @MainActor () -> Void, invalidated: @escaping @MainActor () -> Void) {
        self.changed = changed; self.invalidated = invalidated
        owner.install(changed: changed, invalidated: { [weak self] in
            self?.active?.retire(); self?.completed?.retire()
            self?.invalidated()
        })
    }

    private func canOfferOriginal() -> Bool {
        guard !retired, let manager, isViewerRoot(),
              manager.currentMode == .viewer,
              MaktabahNativeTOCComponents.currentReader(manager) != nil else { return false }
        return MaktabahApp.isIpad ? sidebar != nil : phone?.isAvailable() == true
    }

    /// Root sets its exact finite capture request slot around this call. Common
    /// source is installed BEFORE original availability/window/model getters.
    func retainSource(requestID: UUID) throws {
        if capturing != nil || active != nil || pending != nil {
            capturePoisoned = true; active?.retire()
            throw stale("native_toc_query_capture_reentered")
        }
        guard !retired, let manager else { throw stale("native_toc_query_owner_missing") }
        completed?.retire(); completed = nil
        let token = UUID()
        capturing = token; capturePoisoned = false
        defer { if capturing == token { capturing = nil } }
        func captureStillCurrent() throws {
            guard !retired, capturing == token, !capturePoisoned,
                  self.manager === manager, active == nil, pending == nil else {
                throw stale("native_toc_query_capture_changed")
            }
        }
        do {
            let common = try captureCommonSource()
            try captureStillCurrent()
            let parentCommon = try captureOriginalParentCommonSource?()
            try common(); try captureStillCurrent()
            try common(); try captureStillCurrent()
            // Observe the ORIGINAL tab/mapping BEFORE resolving the reader.
            let mapping = MaktabahNativeComponentSourceObservation {
                _ = manager.activeTabId; _ = manager.openTabs
            }
            try common(); try captureStillCurrent()
            guard isViewerRoot(), manager.currentMode == .viewer else {
                throw UIRouteError(.notSupported, "native_toc_query_requires_current_viewer")
            }
            try common(); try captureStillCurrent()
            let reader: ReaderViewModel
            if MaktabahApp.isIpad {
                guard let current = MaktabahNativeTOCComponents.currentReader(manager), sidebar != nil else {
                    throw UIRouteError(.unavailable, "native_toc_query_original_reader_missing")
                }
                reader = current
            } else {
                guard let phone else { throw UIRouteError(.unavailable, "native_toc_query_phone_parent_missing") }
                reader = try phone.retainedReader()
            }
            try common(); try mapping.validate(); try captureStillCurrent()
            let model = reader.tocViewModel
            let observation = MaktabahNativeComponentSourceObservation {
                _ = manager.activeTabId; _ = manager.openTabs
                _ = reader.backendSection; _ = reader.currentDestination; _ = reader.currentContentId
                _ = model.tocNodes; _ = model.tocRanges; _ = model.navigationStructures
                _ = model.selectedStructureID; _ = model.isLoading
                _ = model.loadingStatus; _ = model.loadFailure
            }
            try common(); try mapping.validate(); try captureStillCurrent()
            let originalData = try MaktabahNativeTOCComponents.captureOriginalSource(.contents, manager: manager)
            let phoneData = try phone?.captureComponentSource()
            try common(); try observation.validate(); try mapping.validate(); try captureStillCurrent()
            let window = try captureWindow()
            let originalWindow = try window.validate()
            try common(); try observation.validate(); try mapping.validate(); try captureStillCurrent()
            guard originalWindow.windowScene?.session.persistentIdentifier == sceneID.rawValue else {
                throw stale("native_toc_query_window_scene_changed")
            }
            let pageWitness = try sidebar?.nativeTOCPagePublication.capture()
            let sharedQueryWitness = try sidebar?.nativeTOCQueryPublication.capture()
            let existingHost = host
            let existingContext = existingHost?.context
            let contextMatches = existingContext?.model === model && existingContext?.binding === self
            let contextQuery = contextMatches ? try existingContext?.queryPublication.capture() : nil
            let contextAttachment = contextMatches ? try existingContext?.attachmentPublication.capture() : nil
            let localQuery = contextMatches ? try existingContext?.originalQuery() : nil
            let query = sidebar?.contentsQuery ?? localQuery ?? ""
            try common(); try observation.validate(); try mapping.validate()
            try pageWitness?.validate(); try sharedQueryWitness?.validate()
            try contextQuery?.validate(); try contextAttachment?.validate()
            try captureStillCurrent()
            guard host === existingHost else { throw stale("native_toc_query_capture_field_replaced") }
            let source = Source(requestID: requestID, reader: reader, common: common,
                data: { try mapping.validate(); try originalData(); try phoneData?()
                        try mapping.retainedClaimObservation.validate() },
                dataBeforePhone: { try mapping.validate(); try originalData()
                        try mapping.retainedClaimObservation.validate() },
                parentPublicationCommon: parentCommon,
                observation: observation, window: window, originalWindow: originalWindow,
                expectedQuery: query, pageWitness: pageWitness, sharedQueryWitness: sharedQueryWitness)
            active = source
            if let host = existingHost, let context = existingContext, contextMatches,
               let controller = host.controller, controller.attachment == host.attachment {
                source.context = context
                source.queryWitness = contextQuery; source.attachmentWitness = contextAttachment
                source.initialQuery = localQuery
                try join(context, to: source, allowsFirstCopy: false)
                source.host = host
            }
            try validate(source)
            try owner.retainSource(requestID: requestID, anchor: Self.anchor)
            try validate(source)
            guard active === source else { throw stale("native_toc_query_capture_replaced") }
        } catch {
            active?.retire()
            if active?.requestID == requestID { active = nil }
            owner.releaseSource(requestID: requestID)
            throw error
        }
    }


    /// Read-only validation of the SAME retained query source between fixed
    /// original parent statements. It cannot render, focus, report or authorize.
    @MainActor
    final class OriginalParentPublicationAccess {
        private var valid = true
        private var reading = false
        private var arming = false
        private let read: @MainActor (OriginalParentPublicationAccess,
            MaktabahNativeTOCQueryParentPublication.Callsite) throws -> Void
        private let finalRead: @MainActor (OriginalParentPublicationAccess,
            MaktabahNativeTOCQueryParentPublication.Callsite) throws -> Void
        private let arm: @MainActor (OriginalParentPublicationAccess,
            MaktabahNativeTOCQueryParentPublication.Callsite) throws -> Void
        private let invalidateSource: @MainActor () -> Void

        fileprivate init(read: @escaping @MainActor (OriginalParentPublicationAccess,
                             MaktabahNativeTOCQueryParentPublication.Callsite) throws -> Void,
                         finalRead: @escaping @MainActor (OriginalParentPublicationAccess,
                             MaktabahNativeTOCQueryParentPublication.Callsite) throws -> Void,
                         arm: @escaping @MainActor (OriginalParentPublicationAccess,
                             MaktabahNativeTOCQueryParentPublication.Callsite) throws -> Void,
                         invalidateSource: @escaping @MainActor () -> Void) {
            self.read = read; self.finalRead = finalRead; self.arm = arm
            self.invalidateSource = invalidateSource
        }
        func validate(_ callsite: MaktabahNativeTOCQueryParentPublication.Callsite) throws {
            guard valid, !reading, !arming else { retire(); throw changed() }
            reading = true
            defer { reading = false }
            do { try read(self, callsite); guard valid else { throw changed() } }
            catch { retire(); throw error }
        }
        func validateFinalLatches(_ callsite: MaktabahNativeTOCQueryParentPublication.Callsite) throws {
            guard valid, !reading, !arming else { retire(); throw changed() }
            reading = true
            defer { reading = false }
            do { try finalRead(self, callsite); guard valid else { throw changed() } }
            catch { retire(); throw error }
        }
        func armOriginalContents(_ callsite: MaktabahNativeTOCQueryParentPublication.Callsite) throws {
            guard valid, !reading, !arming else { retire(); throw changed() }
            arming = true
            defer { arming = false }
            do { try arm(self, callsite); guard valid else { throw changed() } }
            catch { retire(); throw error }
        }
        private func changed() -> UIRouteError {
            UIRouteError(.staleState, "native_toc_query_publication_access_changed")
        }
        func retire() {
            guard valid else { return }
            valid = false
            invalidateSource()
        }
    }

    /// Reserve this exact pending/source association before any original
    /// validation callback. It is not recaptured inside a parent setter.
    func captureOriginalParentPublicationAccess(requestID: UUID) throws -> OriginalParentPublicationAccess {
        guard let value = pending, let source = active, value.source === source,
              source.requestID == requestID, source.phase == .retained,
              source.parentPublicationAccess == nil, source.parentPublicationCommon != nil,
              !value.applying, !value.applied else {
            active?.retire(); throw stale("native_toc_query_publication_access_reentered")
        }
        let result = OriginalParentPublicationAccess(
            read: { [weak self, weak source, weak value] access, callsite in
                guard let self, let source, let value,
                      source.parentPublicationAccess === access, self.active === source,
                      self.pending === value, value.source === source,
                      source.phase == .parentApplying, value.applying, !value.applied else {
                    throw UIRouteError(.staleState, "native_toc_query_publication_source_changed")
                }
                try callsite.validate(query: self, command: value.command)
                try self.validate(source, originalParent: callsite)
                try self.requirePending(value)
                guard source.parentPublicationAccess === access,
                      source.phase == .parentApplying, value.applying, !value.applied else {
                    throw self.stale("native_toc_query_publication_source_changed")
                }
                try callsite.validate(query: self, command: value.command)
            }, finalRead: { [weak self, weak source, weak value] access, callsite in
                guard let self, let source, let value,
                      source.parentPublicationAccess === access, self.active === source,
                      self.pending === value, value.source === source,
                      source.phase == .parentApplying, value.applying, !value.applied,
                      let common = source.parentPublicationCommon else {
                    throw UIRouteError(.staleState, "native_toc_query_final_source_changed")
                }
                try callsite.validate(query: self, command: value.command)
                try common.validateFinalLatches(callsite)
                try source.observation.retainedClaimObservation.validate()
                try source.pageWitness?.validate(); try source.sharedQueryWitness?.validate()
                if source.copy == nil { try source.queryWitness?.validate() }
                try source.attachmentWitness?.validate()
                try self.requirePending(value)
                guard source.parentPublicationAccess === access,
                      source.phase == .parentApplying, value.applying, !value.applied else {
                    throw self.stale("native_toc_query_final_source_changed")
                }
                try callsite.validate(query: self, command: value.command)
            }, arm: { [weak self, weak source, weak value] access, callsite in
                guard let self, let source, let value, MaktabahApp.isIpad,
                      source.parentPublicationAccess === access, self.active === source,
                      self.pending === value, value.source === source,
                      source.phase == .parentApplying, value.applying, !value.applied,
                      !source.pageArmClaimed, let sidebar = self.sidebar,
                      let permit = source.pagePermit else {
                    throw UIRouteError(.staleState, "native_toc_query_page_callsite_changed")
                }
                // All operations below are fixed metadata checks. Root already
                // finished callback-bearing source/admission validation, and
                // the next original statement is sidebar.showContents().
                try callsite.validate(query: self, command: value.command)
                source.pageArmClaimed = true
                try sidebar.nativeTOCPagePublication.arm(permit)
                guard source.parentPublicationAccess === access, self.active === source,
                      self.pending === value, source.phase == .parentApplying else {
                    throw self.stale("native_toc_query_page_callsite_changed")
                }
            }, invalidateSource: { [weak source] in source?.retire() })
        source.parentPublicationAccess = result
        do {
            try validate(source); try requirePending(value)
            guard source.parentPublicationAccess === result, source.phase == .retained,
                  !value.applying, !value.applied else { throw stale("native_toc_query_publication_capture_changed") }
            return result
        } catch { result.retire(); throw error }
    }

    func begin(_ command: UISceneCommand, validate: @escaping @MainActor () throws -> Void) throws {
        guard let source = active, pending == nil, source.phase == .retained,
              source.command == nil, command.route.route.requestId == source.requestID,
              command.invocation.requestId == source.requestID, command.scene.sceneID == sceneID,
              command.route.route.destination == Self.destination,
              command.route.route.focus?.kind == .component,
              command.route.route.focus?.anchor == Self.anchor,
              command.route.route.focus?.locator == nil, command.route.route.focus?.range == nil,
              command.route.route.content == nil, command.route.route.state.privateState == nil,
              command.route.route.presentation.kind == .currentTab else {
            active?.retire(); throw stale("native_toc_query_command_mismatch")
        }
        source.command = command
        let value = Pending(source: source, command: command, validate: validate)
        pending = value // reserve before admission callbacks
        do {
            try self.validate(source); try validate(); try requirePending(value)
            try owner.begin(requestID: source.requestID, anchor: Self.anchor) { [weak self, weak value] in
                guard let self, let value else { throw UIRouteError(.staleState, "native_toc_query_pending_missing") }
                try self.requirePending(value)
                try value.validate()
                try self.requirePending(value)
                try self.validate(value.source)
            }
            try requirePending(value)
        } catch { source.retire(); throw error }
    }

    /// Call AFTER original phone.begin, BEFORE canonical apply. The preparation
    /// identity is consumed before Phone's throwing capture callback.
    func prepareOriginalPhoneParentReadiness(requestID: UUID) throws {
        guard let source = active, source.requestID == requestID, source.phase == .retained,
              pending?.source === source, source.parentRead == nil, let phone else {
            active?.retire(); throw stale("native_toc_query_parent_preparation_reentered")
        }
        let lease = MaktabahNativeTOCQueryParentReadLease { [weak self, weak source] in
            guard let self, let source else { return false }
            return !self.retired && self.active === source && self.pending?.source === source
                && (source.phase == .retained || source.phase == .parentApplying)
        }
        source.parentRead = lease // before capture; nested preparation poisons this source
        do {
            try lease.prepare { try phone.captureOriginalParentPreEffectReadiness(requestID: requestID) }
            try validate(source)
        } catch { source.retire(); throw error }
    }

    /// Root wraps the ORIGINAL phone Pending.validate callback, not phone.apply
    /// as a whole. Initial begin is ordinary retained validation; only the first
    /// invocation inside apply borrows the pre-effect readiness proof.
    func withOriginalPhoneParentValidation<T>(requestID: UUID,
        _ originalValidation: @MainActor () throws -> T) throws -> T {
        guard let source = active, source.requestID == requestID else { throw stale("native_toc_query_parent_source_missing") }
        guard !source.parentValidationInProgress else {
            source.retire(); throw stale("native_toc_query_parent_validator_reentered")
        }
        source.parentValidationInProgress = true
        defer { source.parentValidationInProgress = false }
        do {
            switch source.phase {
            case .retained:
                let result = try originalValidation()
                try validate(source)
                return result
            case .parentApplying:
                guard let lease = source.parentRead else { throw stale("native_toc_query_parent_lease_missing") }
                if lease.isPrepared {
                    return try lease.withFirstInvocation {
                        let result = try originalValidation()
                        // Phone is still .retained here. Its independent data
                        // proof/common latch is nonrecursive and must close the
                        // LAST admission callback before original parent effects.
                        try validate(source)
                        try requireMetadata(source)
                        guard active === source, pending?.source === source,
                              source.phase == .parentApplying, source.parentRead === lease,
                              lease.invocationIsActive else {
                            source.retire()
                            throw stale("native_toc_query_parent_validation_changed")
                        }
                        return result
                    }
                }
                guard lease.isConsumed, phone?.isContinuingOriginalReaderPresentation(requestID: requestID) == true else {
                    lease.retire(); throw stale("native_toc_query_parent_invocation_reentered")
                }
                let result = try originalValidation()
                try validate(source)
                return result
            case .presented, .applied:
                guard phone?.isContinuingOriginalReaderPresentation(requestID: requestID) == true else {
                    throw stale("native_toc_query_original_parent_not_presented")
                }
                let result = try originalValidation()
                try validate(source)
                return result
            default: throw stale("native_toc_query_parent_phase_changed")
            }
        } catch { source.retire(); throw error }
    }

    /// Read-only, finite Root readiness facet. No generic .applying allowance.
    func validateOriginalParentReadiness(requestID: UUID) throws {
        guard let source = active, source.requestID == requestID else { throw stale("native_toc_query_parent_source_missing") }
        do {
            if MaktabahApp.isIpad {
                // The original Pad parent has no Phone pending/continuation.
                // This finite read never admits its in-progress publication:
                // retained/prepared or returned/applied sources still pass the
                // SAME full common/data/window/publication validation below.
                guard source.phase == .retained || source.phase == .presented || source.phase == .applied else {
                    throw stale("native_toc_query_pad_parent_not_ready")
                }
                try validate(source)
                return
            }
            if source.phase == .parentApplying, let lease = source.parentRead, lease.invocationIsActive {
                try lease.read()
                try validate(source)
                return
            }
            guard source.phase == .retained || source.phase == .presented || source.phase == .applied
                    || (source.phase == .parentApplying && source.parentRead?.isConsumed == true),
                  source.phase == .retained ||
                    phone?.isContinuingOriginalReaderPresentation(requestID: requestID) == true else {
                throw stale("native_toc_query_parent_not_ready")
            }
            try validate(source)
        } catch { source.retire(); throw error }
    }

    /// Invoked only in the existing synchronous Core-authorized apply. Root
    /// binds the SAME command in CommonSource immediately before this method.
    func bindOriginalEffect(requestID: UUID,
                            beforeEffect: @escaping @MainActor () throws -> Void) throws {
        guard let value = pending, value.source.requestID == requestID, active === value.source, !value.applying, !value.applied, value.source.phase == .retained,
              value.beforeOriginalEffect == nil else {
            throw UIRouteError(.staleState, "native_public_effect_observation_changed")
        }
        value.beforeOriginalEffect = beforeEffect
    }

    private func beforeOriginalEffect(_ value: Pending) throws {
        guard let before = value.beforeOriginalEffect else { return }
        guard pending === value, active === value.source, value.source.phase != .retired else {
            throw UIRouteError(.staleState, "native_public_effect_owner_changed")
        }
        try before()
        guard pending === value, active === value.source, value.source.phase != .retired else {
            throw UIRouteError(.staleState, "native_public_effect_owner_changed")
        }
        try value.source.observation.retainedClaimObservation.validate()
        try value.source.pageWitness?.validate(); try value.source.sharedQueryWitness?.validate()
        try value.source.queryWitness?.validate(); try value.source.attachmentWitness?.validate()
    }

    func apply(requestID: UUID, originalParent: @MainActor () throws -> Void) throws {
        guard let value = pending, value.source.requestID == requestID,
              !value.applying, !value.applied, value.source.phase == .retained else {
            active?.retire(); throw stale("native_toc_query_apply_reentered")
        }
        let source = value.source
        value.applying = true // claim before callback-bearing admission
        do {
            try requirePending(value); try validate(source)
            try value.validate(); try requirePending(value); try validate(source)
            if MaktabahApp.isIpad {
                guard let sidebar, let witness = source.pageWitness else { throw stale("native_toc_query_sidebar_missing") }
                source.pagePermit = try sidebar.nativeTOCPagePublication.reserve(witness, expected: .page(ReaderSidebarPageCoordinator.Page.contents.rawValue))
                try validate(source); try requirePending(value)
                guard source.parentPublicationAccess != nil else {
                    throw stale("native_toc_query_original_page_callsite_missing")
                }
                source.phase = .parentApplying
                // Reservation stays early. Only the fixed showContents callsite
                // may arm it after all earlier parent/settings callbacks.
                try originalParent() // original bindings.apply -> showContents, unchanged order
                guard source.pageArmClaimed else { throw stale("native_toc_query_page_callsite_not_observed") }
                try sidebar.nativeTOCPagePublication.complete(source.pagePermit!, actual: .page(sidebar.page.rawValue))
            } else {
                guard source.parentRead?.isPrepared == true else { throw stale("native_toc_query_parent_lease_not_prepared") }
                source.phase = .parentApplying
                try originalParent() // Root wraps original common/phone apply; no second grant
                guard source.parentRead?.isConsumed == true,
                      phone?.isContinuingOriginalReaderPresentation(requestID: requestID) == true else {
                    throw stale("native_toc_query_original_phone_parent_incomplete")
                }
            }
            source.phase = .presented
            try requirePending(value); try validate(source)
            try owner.apply(requestID: requestID)
            try requirePending(value); try validate(source)
            value.applied = true; value.applying = false; source.phase = .applied
            renderCurrentOriginalField()
        } catch {
            if let permit = source.pagePermit { sidebar?.nativeTOCPagePublication.close(permit) }
            source.retire(); throw error
        }
    }

    private func requireMetadata(_ source: Source) throws {
        guard !retired, active === source || completed === source, source.phase != .retired,
              manager != nil, source.originalWindow != nil else {
            throw stale("native_toc_query_source_changed")
        }
        if let command = source.command {
            guard command.invocation.requestId == source.requestID, command.scene.sceneID == sceneID,
                  SystemActionClock().now() < command.invocation.deadlineUptimeNanoseconds else {
                throw UIRouteError(.cancelled, "native_toc_query_deadline")
            }
        }
    }

    private func requirePending(_ value: Pending) throws {
        try requireMetadata(value.source)
        guard pending === value, active === value.source, value.source.command == value.command else {
            value.source.retire(); throw stale("native_toc_query_pending_changed")
        }
    }

    private func validate(_ source: Source,
        originalParent: MaktabahNativeTOCQueryParentPublication.Callsite? = nil) throws {
        guard !source.validating else { source.retire(); throw stale("native_toc_query_validation_reentered") }
        source.validating = true
        defer { source.validating = false }
        do {
            try Task.checkCancellation(); try requireMetadata(source)
            if let originalParent {
                guard source.phase == .parentApplying, let parentCommon = source.parentPublicationCommon,
                      let command = source.command else { throw stale("native_toc_query_parent_facet_missing") }
                try originalParent.validate(query: self, command: command)
                try parentCommon.validate(originalParent)
            } else { try source.common() }
            try requireMetadata(source)
            try source.observation.validate(); try requireMetadata(source)
            if let originalParent {
                try source.dataBeforePhone()
                try originalParent.validateOriginalPhoneData()
            } else { try source.data() }
            try requireMetadata(source)
            guard let manager, isViewerRoot(), manager.currentMode == .viewer,
                  manager.activeReaderViewModel === source.reader,
                  source.reader.tocViewModel === source.model else { throw stale("native_toc_query_original_reader_changed") }
            try source.sharedQueryWitness?.validate()
            if let sidebar {
                guard sidebar.contentsQuery.utf8.elementsEqual(source.expectedQuery.utf8) else { throw stale("native_toc_query_shared_query_changed") }
            }
            if source.phase != .parentApplying || originalParent != nil { try source.pageWitness?.validate() }
            if let context = source.context {
                guard context.model === source.model, context.binding === self else { throw stale("native_toc_query_original_view_changed") }
                try source.attachmentWitness?.validate()
                if source.copy == nil {
                    try source.queryWitness?.validate()
                    let current = try context.originalQuery()
                    if source.copySettled {
                        guard current.utf8.elementsEqual(source.expectedQuery.utf8) else { throw stale("native_toc_query_original_query_changed") }
                    } else {
                        guard context.usesSharedSearch, !context.originalCopyObserved,
                              !source.copyConsumed, let initial = source.initialQuery,
                              current.utf8.elementsEqual(initial.utf8) else {
                            throw stale("native_toc_query_initial_copy_source_changed")
                        }
                    }
                }
                if let host = source.host {
                    guard self.host === host, host.context === context,
                          let controller = host.controller,
                          context.controller === controller, controller.attachment == host.attachment else {
                        throw stale("native_toc_query_field_replaced")
                    }
                }
            }
            let window = try source.window.validate()
            guard window === source.originalWindow else { throw stale("native_toc_query_window_changed") }
            if let originalParent {
                guard let parentCommon = source.parentPublicationCommon, let command = source.command else {
                    throw stale("native_toc_query_parent_facet_missing")
                }
                try originalParent.validate(query: self, command: command)
                try parentCommon.validate(originalParent)
            } else { try source.common() }
            try source.observation.validate()
            // SAME one-way latch is last after all backend/window callbacks.
            try source.observation.retainedClaimObservation.validate()
            try source.sharedQueryWitness?.validate()
            if source.phase != .parentApplying || originalParent != nil { try source.pageWitness?.validate() }
            if source.copy == nil { try source.queryWitness?.validate() }
            try source.attachmentWitness?.validate()
            try Task.checkCancellation(); try requireMetadata(source)
            if let originalParent, let command = source.command {
                try originalParent.validate(query: self, command: command)
            }
        } catch { source.retire(); throw error }
    }

    private func join(_ context: MaktabahNativeTOCQueryOriginalField, to source: Source,
                      allowsFirstCopy: Bool) throws {
        guard source.context == nil || source.context === context,
              context.model === source.model, context.binding === self else { throw stale("native_toc_query_context_replaced") }
        if source.context == nil {
            source.context = context // bind identity before getters
            source.queryWitness = try context.queryPublication.capture()
            source.attachmentWitness = try context.attachmentPublication.capture()
        }
        let query = try context.originalQuery()
        try requireMetadata(source)
        guard source.context === context else { throw stale("native_toc_query_context_changed") }
        if source.initialQuery == nil { source.initialQuery = query }
        if !allowsFirstCopy {
            guard query.utf8.elementsEqual(source.expectedQuery.utf8),
                  !context.usesSharedSearch || context.originalCopyObserved else {
                throw UIRouteError(.unavailable, "native_toc_query_original_copy_unsettled")
            }
            source.copySettled = true
        }
    }

    func beginOriginalQueryCopy(context: MaktabahNativeTOCQueryOriginalField, value: String) throws -> OriginalCopy? {
        guard let source = active else { return nil }
        guard !source.copyConsumed, source.copy == nil, source.phase == .parentApplying
                    || source.phase == .presented || source.phase == .applied,
              sidebar != nil, context.usesSharedSearch,
              value.utf8.elementsEqual(source.expectedQuery.utf8) else {
            source.retire(); throw stale("native_toc_query_first_copy_changed")
        }
        source.copyConsumed = true // before context/getter callbacks
        do {
            try join(context, to: source, allowsFirstCopy: true)
            let before = try context.originalQuery()
            try requireMetadata(source)
            guard let witness = source.queryWitness, source.context === context else { throw stale("native_toc_query_copy_source_missing") }
            let permit: MaktabahNativeTOCQueryPublication.Permit?
            if before.utf8.elementsEqual(value.utf8) { permit = nil }
            else { permit = try context.queryPublication.reserve(witness, expected: .query(value)) }
            let copy = OriginalCopy(binding: self, context: context, requestID: source.requestID, expected: value, permit: permit)
            source.copy = copy
            if let permit { try context.queryPublication.arm(permit) }
            return copy
        } catch { source.retire(); throw error }
    }

    func endOriginalQueryCopy(_ copy: OriginalCopy, context: MaktabahNativeTOCQueryOriginalField, actual: String) throws {
        guard let source = active, source.copy === copy, source.context === context,
              copy.binding === self, copy.context === context,
              copy.requestID == source.requestID, !copy.ended else {
            active?.retire(); throw stale("native_toc_query_copy_end_reentered")
        }
        copy.ended = true
        do {
            if let permit = copy.permit { try context.queryPublication.complete(permit, actual: .query(actual)) }
            guard actual.utf8.elementsEqual(copy.expected.utf8) else { throw stale("native_toc_query_copy_value_changed") }
            try source.queryWitness?.validate(); try source.attachmentWitness?.validate()
            try requireMetadata(source)
            source.copy = nil; source.copySettled = true
            // During the unchanged synchronous parent operation this is only
            // metadata. Full original source validates when that operation returns.
            if source.phase != .parentApplying { try validate(source) }
        } catch { source.retire(); throw error }
    }

    func attachOriginalField(controller: MaktabahNativeTOCQueryFieldController,
                             context: MaktabahNativeTOCQueryOriginalField, attachment: UUID) {
        guard !retired, context.binding === self, context.controller === controller,
              controller.attachment == attachment else { return }
        if let host, host.controller === controller, host.context === context,
           host.attachment == attachment { return }
        if let old = host {
            host = nil; active?.retire(); completed?.retire()
            if let oldContext = old.context { owner.detach(viewID: oldContext.viewID) }
            guard !retired, context.controller === controller, controller.attachment == attachment,
                  host == nil else { return }
        }
        let next = Host(controller: controller, context: context, attachment: attachment)
        host = next // before snapshot/getters/owner callbacks
        if let source = active {
            do {
                guard source.phase == .parentApplying || source.phase == .presented || source.phase == .applied else {
                    throw UIRouteError(.unavailable, "native_toc_query_cold_field_before_parent")
                }
                try join(context, to: source, allowsFirstCopy: context.usesSharedSearch && !context.originalCopyObserved)
                source.host = next
                if source.phase != .parentApplying { try validate(source) }
            } catch { source.retire(); return }
        }
        owner.attach(viewID: context.viewID, blocked: { [weak self, weak next] in
            guard let self, let next else { return true }
            return self.retired || self.host !== next || next.controller == nil || next.context == nil
        }, componentAvailable: { $0 == Self.anchor })
        guard host === next, next.controller === controller, context.controller === controller,
              controller.attachment == attachment, !retired else { return }
        owner.observe(anchor: Self.anchor, token: attachment) { [weak self, weak next] in
            guard let self, let next, self.host === next,
                  let source = self.active ?? self.completed, source.host === next else { return nil }
            do {
                try self.validate(source)
                let result = next.controller?.evidence()
                try self.validate(source)
                guard self.host === next, source.host === next else { return nil }
                return result
            } catch { return nil }
        }
        renderCurrentOriginalField()
    }

    func removeOriginalField(controller: MaktabahNativeTOCQueryFieldController,
                             context: MaktabahNativeTOCQueryOriginalField?, attachment: UUID) {
        guard let old = host, old.controller === controller, old.context === context,
              old.attachment == attachment else { return }
        host = nil
        active?.retire(); completed?.retire()
        owner.remove(anchor: Self.anchor, token: attachment)
        if let context { owner.detach(viewID: context.viewID) }
    }

    func originalFieldRetired(_ context: MaktabahNativeTOCQueryOriginalField?) {
        if let context {
            // A dismantled original view may deliver a late callback. It must
            // not revoke a later view's unrelated retained request.
            guard host?.context === context || active?.context === context
                    || completed?.context === context else { return }
            if active?.context === context { active?.retire() }
            if completed?.context === context { completed?.retire() }
        } else { active?.retire(); completed?.retire() }
        owner.retirePresentation()
    }

    func originalFieldFocusChanged(controller: MaktabahNativeTOCQueryFieldController, attachment: UUID) {
        guard let host, host.controller === controller, host.attachment == attachment,
              controller.attachment == attachment else { return }
        // Passive notification only. A focus event cannot resume a layout wait.
        owner.geometryChanged()
    }

    func originalFieldLayout(controller: MaktabahNativeTOCQueryFieldController, attachment: UUID, revision: UInt64) {
        guard let host, host.controller === controller, host.attachment == attachment,
              controller.attachment == attachment, revision > host.layoutRevision else { return }
        host.layoutRevision = revision
        if active?.rendering != true { renderCurrentOriginalField() }
        owner.geometryChanged()
    }

    private func renderCurrentOriginalField() {
        guard let value = pending, value.applied, let host, value.source.host === host,
              let context = host.context, let controller = host.controller,
              !value.source.rendering, value.source.copySettled,
              value.source.phase == .applied else { return }
        let source = value.source
        // First original query/field synchronization may settle at a later real
        // layout. It is not evidence and never earns an early render/ACK.
        guard let snapshot = try? controller.snapshot() else {
            if source.fieldQualified { source.retire() }
            return
        }
        guard snapshot.attachment == host.attachment, snapshot.window === source.originalWindow,
              snapshot.query.utf8.elementsEqual(source.expectedQuery.utf8) else {
            source.retire(); return
        }
        source.fieldQualified = true
        source.rendering = true
        defer { source.rendering = false }
        owner.render(viewID: context.viewID, layoutRevision: host.layoutRevision) { [weak self, weak value] anchor, _ in
            guard let self, let value, anchor == Self.anchor, self.host === host else { return .awaitingOriginalLayout }
            do {
                try self.requirePending(value); try self.validate(source)
                var beforeEffect: (@MainActor () throws -> Void)?
                if value.beforeOriginalEffect != nil {
                    beforeEffect = { try self.beforeOriginalEffect(value) }
                }
                return try controller.reveal(requestID: source.requestID,
                    beforeOriginalEffect: beforeEffect) {
                    try self.requirePending(value); try self.validate(source)
                    guard self.host === host, source.host === host,
                          controller.attachment == host.attachment else {
                        throw self.stale("native_toc_query_render_attachment_changed")
                    }
                }
            } catch { source.retire(); return .awaitingOriginalLayout }
        }
    }

    /// Initial manually active search is metadata, never a source capture or
    /// effect. Root may use it only alongside all its ORIGINAL unrelated gates.
    func isSettledOriginalField(in window: UIWindow) -> Bool {
        guard !retired, let host, let context = host.context,
              context.controller === host.controller,
              host.controller?.attachment == host.attachment else { return false }
        return host.controller?.isSettledOriginalPresentation(in: window) == true
    }

    func validateSource(requestID: UUID) throws {
        guard let source = active ?? completed, source.requestID == requestID else {
            throw stale("native_toc_query_retained_source_missing")
        }
        try validate(source)
    }

    func withValidatedSurface<T>(requestID: UUID, _ report: @MainActor () throws -> T) throws -> T {
        guard let value = pending, value.applied, value.source.requestID == requestID,
              value.source.phase == .applied, !value.source.reporting else {
            active?.retire(); throw stale("native_toc_query_surface_not_applied")
        }
        let source = value.source
        source.reporting = true
        defer { source.reporting = false }
        do {
            try requirePending(value); try value.validate(); try validate(source)
            guard owner.actualFocus(in: sceneID)?.anchor == Self.anchor else { throw UIRouteError(.unavailable, "native_toc_query_field_not_focused") }
            try requirePending(value); try validate(source)
            let result = try report()
            try requirePending(value); try value.validate(); try validate(source)
            guard owner.actualFocus(in: sceneID)?.anchor == Self.anchor else { throw stale("native_toc_query_focus_changed_after_report") }
            try requirePending(value); try validate(source)
            return result
        } catch { source.retire(); throw error }
    }

    func finish(requestID: UUID, completed didComplete: Bool) {
        guard let value = pending, value.source.requestID == requestID else { return }
        let source = value.source
        pending = nil
        source.host?.controller?.releaseFocus(requestID: requestID)
        source.parentRead?.retire()
        if didComplete, value.applied, source.phase == .applied {
            source.phase = .completed; completed = source
        } else { source.retire() }
        owner.finish(requestID: requestID, completed: didComplete && source.phase == .completed)
    }

    func releaseSource(requestID: UUID) {
        if let value = pending, value.source.requestID == requestID {
            value.source.retire()
            value.source.host?.controller?.releaseFocus(requestID: requestID)
            pending = nil
            owner.finish(requestID: requestID, completed: false)
        }
        if let source = active, source.requestID == requestID {
            if completed !== source { source.retire() }
            active = nil
        }
        owner.releaseSource(requestID: requestID)
    }

    func unmount() {
        retired = true; capturePoisoned = true
        active?.retire(); completed?.retire(); pending = nil
        if let old = host, let context = old.context { owner.detach(viewID: context.viewID) }
        host = nil; active = nil; completed = nil
        owner.retirePresentation()
    }

    private func stale(_ detail: String) -> UIRouteError { UIRouteError(.staleState, detail) }
}
#endif
