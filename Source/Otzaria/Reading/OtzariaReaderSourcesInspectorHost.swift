#if os(iOS)
import SwiftUI
import TorahInspectorCore
import TorahInspectorUI
import HanlinHostContracts
import OtzariaActionCore
#if DEBUG
import CryptoKit
import Darwin
import notify
import UIKit
#endif

/// Citations of this passage found by the library's automatic linker. They are
/// numerous and unreviewed, so they stay closed under the list, with their
/// count, and are read only when opened.
struct OtzariaAutomaticLinksGroup: View {
    struct Scope: Hashable, Sendable {
        let generation: UInt64
        let bookID: Int
        let line: Int
        let wholeUnit: Bool

        nonisolated func lineIndices() -> [Int] {
            guard wholeUnit else { return [line] }
            let bridge = OtzariaMaktabahBridge.shared
            return bridge.getReadingUnit(bookId: bookID, containingLineIndex: line,
                                         mode: bridge.currentReadingUnitMode)?.sourceLineIndices ?? [line]
        }
    }

    let scope: Scope
    let open: (TextLocator) -> Void
    @State private var count = 0
    @State private var isExpanded = false
    @State private var sources: [OtzariaLinkedSource]?
    @State private var error: String?
    @Environment(\.locale) private var locale

    var body: some View {
        // The stack exists before the count does: tasks need a view to run on.
        VStack(spacing: 0) {
            if count > 0 {
                Divider()
                DisclosureGroup(isExpanded: $isExpanded) { rows } label: {
                    HStack {
                        Text(StudyWorkspaceText(locale: locale)("Detected Automatically", "קישורים שזוהו אוטומטית"))
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 8)
                        Text(count, format: .number).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 32)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .accessibilityIdentifier("torah-inspector-automatic-links")
            }
        }
        .frame(maxWidth: .infinity)
        .background(.bar)
        .task {
            // The panel's own links come first on the shared database connection.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            let scope = self.scope
            let work = Task.detached(priority: .utility) {
                try OtzariaMaktabahBridge.shared.countAutomaticLinks(bookID: scope.bookID, sourceLineIndices: scope.lineIndices())
            }
            let found = try? await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            if !Task.isCancelled { count = found ?? 0 }
        }
        .task(id: isExpanded) {
            guard isExpanded, sources == nil else { return }
            error = nil
            let scope = self.scope
            let work = Task.detached(priority: .userInitiated) {
                try OtzariaMaktabahBridge.shared.getAutomaticLinks(bookID: scope.bookID, sourceLineIndices: scope.lineIndices())
            }
            do {
                let found = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
                if !Task.isCancelled { sources = found }
            } catch is CancellationError {
            } catch { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder
    private var rows: some View {
        if let sources {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(sources) { source in
                        Button {
                            open(TextLocator(backend: .otzaria, workKey: "book:\(source.linkedBookId)",
                                             position: .legacyLine(source.linkedLineIndex)))
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(source.heRef ?? source.bookTitle).font(.subheadline)
                                Text(source.linkedCategoryPath.first ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
            }
            .frame(maxHeight: 280)
        } else if let error {
            Text(error).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}

struct OtzariaReaderSourcesInspectorHost: View {
    var viewModel: ReaderViewModel
    var navigationManager: iOSNavigationManager
    @Binding var inspectorSession: MaayanotTorahInspectorSession
    @Binding var selectedTool: TorahStudyTool
    @Binding var selectedToolID: TorahStudyToolID
    let showsCloseButton: Bool
    let chrome: TorahInspectorChrome
    var contentID: UUID = UUID()
    let onAddNote: ((TorahInspectorSelection, @escaping TorahInspectorHostActions.NotesDidChange) -> Void)?
    let onOpenNote: ((TorahInspectorNote, TorahInspectorSelection, @escaping TorahInspectorHostActions.NotesDidChange) -> Void)?
    let onDeleteNote: ((TorahInspectorNote, TorahInspectorSelection, @escaping TorahInspectorHostActions.NotesDidChange) -> Void)?
    var onNoteUnavailable: ((Error) -> Void)? = nil
    var nativeSheet: NativeStudySheetContent? = nil
    var nativeNavigation: MaayanotNativeInspectorWorkspace? = nil
    @ObservedObject private var backendCoordinator = BackendCoordinator.shared
    @Environment(\.otzariaHanlinChatOwner) private var hanlinOwner
    var hanlinPresenter: OtzariaHanlinInspectorPresenter? = nil
    var hanlinScope: OtzariaHanlinInspectorScope? = nil

    var body: some View {
        @Bindable var viewModel = viewModel

        Group {
            if viewModel.readerInspectorVisible,
               let selection = inspectorSession.selection(
                    sefariaLocator: viewModel.selectedSegmentLocator,
                    otzariaLine: viewModel.otzariaSelectedLineAnchor
               ) {
                presentedInspector(selection: selection)
                    .id("\(backendCoordinator.generation):\(viewModel.currentReaderTextMode.rawValue):\(contentID)")
                    .modifier(MaktabahNativeRoutingSurface(kind: .inspector, inspectorReader: viewModel))
            } else {
                EmptyView()
            }
        }
        .onChange(of: selectedTool) { _, value in
            if selectedToolID != value.toolID { selectedToolID = value.toolID }
        }
        .onChange(of: nativeSheet?.isPeek) { _, peek in
            if peek == true, selectedToolID == .ai {
                extensibleTool.wrappedValue = selectedTool.toolID
            }
        }
        .onChange(of: backendCoordinator.generation, initial: true) { previous, current in
            // This observer belongs to the host, including its hidden branch.
            // Initial admission refreshes a retained session without consuming
            // the user's open action when the host itself has just remounted.
            inspectorSession.refreshForCurrentGeneration()
            if previous != current { viewModel.closeReaderInspector() }
        }
        .onChange(of: viewModel.currentReaderTextMode, initial: true) { _, mode in
            if let replacement = inspectorSession.replacementForTextMode(mode, viewModel: viewModel) {
                inspectorSession = replacement
            }
        }
        .onChange(of: ObjectIdentifier(navigationManager.unifiedSearchSession.zayitSession)) { _, _ in
            // A new original engine/controller is a new source lifetime. Retire
            // old registration callbacks before replacing the native session.
            inspectorSession.retireProviderSources()
            viewModel.closeReaderInspector()
            inspectorSession = MaayanotTorahInspectorSession(viewModel: viewModel,
                preferredMode: viewModel.currentReaderTextMode)
        }
    }

    @ViewBuilder
    private func presentedInspector(selection: TorahInspectorSelection) -> some View {
        Group {
            if let nativeSheet {
                ZStack(alignment: .top) {
                    // Never remove/recreate the Kit at a detent boundary. Its
                    // private NavigationStack and expanded source state stay owned
                    // by this exact Reader/session/contentID.
                    originalInspector(selection: selection)
                        .opacity(nativeSheet.isPeek ? 0 : 1)
                        .allowsHitTesting(!nativeSheet.isPeek)
                        .accessibilityHidden(nativeSheet.isPeek)
                    if nativeSheet.isPeek {
                        NativeStudySheetPeek(content: nativeSheet, selectedTool: selectedTool,
                            close: closeOriginalInspector)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            } else {
                originalInspector(selection: selection)
            }
        }
        .background {
            if let hanlinPresenter, let hanlinScope {
                ReaderSceneIdentityReader(observeWindow: { view, window in
                    hanlinPresenter.observeSource(view, window: window,
                        presentationID: hanlinScope.presentationID)
                }, resolve: { _ in })
                .frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .background {
            if let nativeNavigation {
                let context = MaktabahNativeInspectorSelection.HostContext(
                    session: inspectorSession, repository: inspectorSession.repository, selection: selection,
                    contentID: contentID, expandOriginalPeek: nativeSheet?.expand)
                let marker = MaayanotNativeInspectorMarkerView(workspace: nativeNavigation, context: context, role: .host)
                marker.id(marker.identity)
            }
        }
    }

    private func originalInspector(selection: TorahInspectorSelection) -> some View {
        let originalSession = inspectorSession
        let repository = originalSession.repository
        let originalNavigation = MaktabahNativeInspectorSelection.HostContext(
            session: inspectorSession, repository: repository, selection: selection,
            contentID: contentID, expandOriginalPeek: nativeSheet?.expand)
        var actions = TorahInspectorHostActions(
            onClose: closeOriginalInspector,
            showsCloseButton: showsCloseButton
        )
        configureNativeOpenAction(&actions, selection: selection, session: originalSession, repository: repository)
        configureNativeNoteActions(&actions, selection: selection, session: originalSession, repository: repository)
        actions.search = sourceSearchCapability(selection: selection, session: originalSession, repository: repository)
        return TorahInspectorUI.TorahInspectorView(
                repository: repository,
                selection: selection,
                entryMode: .relationships,
                chrome: chrome,
                selectedTool: extensibleTool,
                configuration: .maayanotPanel(paper: TextViewState.shared.backgroundColor),
                presentationOptions: .init(showsDetailsInPlace: chrome == .floatingPanel),
                actions: actions
            )
            .torahInspectorNavigation(nativeNavigation?.hooks(context: originalNavigation))
            // The panel's light or dark follows the paper, not the system, so
            // its text keeps the contrast its palette was checked for.
            .environment(\.colorScheme, MaayanotPanelPalette(paper: TextViewState.shared.backgroundColor).colorScheme)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if selectedToolID == .links, backendCoordinator.activeBackendID == .otzaria,
                   let scope = originalSession.automaticLinksScope(for: selection) {
                    OtzariaAutomaticLinksGroup(scope: scope) {
                        navigationManager.openTorahInspectorLocationInNewTab($0)
                    }
                    .id(scope)
                }
            }
            .id(ObjectIdentifier(repository))
            .task(id: ObjectIdentifier(repository)) {
                await originalSession.prepareProviderRegistry(zayit: navigationManager.unifiedSearchSession.zayitSession)
            }
            #if DEBUG
            .background {
                if FullV32InspectorCacheObservation.enabled {
                    let session = inspectorSession
                    let reader = viewModel
                    let generation = backendCoordinator.generation
                    let source = reader.backendSection?.locator.persistenceKey
                    let segment = reader.selectedSegmentLocator?.persistenceKey
                    let lineID = reader.otzariaSelectedLineAnchor?.id
                    let textMode = reader.currentReaderTextMode
                    FullV32InspectorCacheObservation {
                        guard inspectorSession === session, viewModel === reader,
                              backendCoordinator.activeBackendID == .otzaria,
                              backendCoordinator.generation == generation,
                              reader.readerInspectorVisible,
                              reader.currentReaderTextMode == textMode,
                              reader.backendSection?.locator.persistenceKey == source,
                              reader.selectedSegmentLocator?.persistenceKey == segment,
                              reader.otzariaSelectedLineAnchor?.id == lineID,
                              let source else { return nil }
                        return FullV32InspectorObservationContext(
                            repository: repository, selection: selection, sourceLocator: source,
                            backendGeneration: String(generation),
                            readerIdentity: String(describing: ObjectIdentifier(reader)),
                            sessionIdentity: String(describing: ObjectIdentifier(session)),
                            contentID: contentID, selectedTool: String(describing: selectedTool),
                            isPeek: nativeSheet?.isPeek ?? false)
                    }
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            #endif
    }


    @MainActor
    private struct CapturedSourceScope {
        let ownerID: String
        let registry: TorahProviderRegistry
        let zayit: ZayitSearchSessionController
        let validate: @MainActor @Sendable () throws -> Void
    }

    @MainActor
    private func capturedSourceScope(selection: TorahInspectorSelection,
                                     session: MaayanotTorahInspectorSession,
                                     repository: TorahInspectorRepository) -> CapturedSourceScope? {
        guard nativeSheet?.isPeek != true, let registry = repository.sourceRegistry else { return nil }
        let reader = viewModel
        let generation = backendCoordinator.generation
        let backend = backendCoordinator.activeBackendID
        let mode = reader.currentReaderTextMode
        let section = reader.backendSection?.locator.persistenceKey
        let selected = reader.selectedSegmentLocator?.persistenceKey
        let lineID = reader.otzariaSelectedLineAnchor?.id
        let tabs = navigationManager.openTabs.filter { $0.id == navigationManager.activeTabId && $0.viewModel === reader }
        guard tabs.count == 1, let originalTab = tabs.first else { return nil }
        let originalTabID = originalTab.id
        let originalWork = originalTab.book.backendLocator
        let originalPath = originalTab.book.backendSearchPath
        let originalZayit = navigationManager.unifiedSearchSession.zayitSession
        let identity: [String?] = [String(describing: ObjectIdentifier(reader)),
            String(describing: ObjectIdentifier(session)), String(describing: ObjectIdentifier(repository)),
            String(describing: ObjectIdentifier(registry)), contentID.uuidString,
            String(generation), backend.rawValue, mode.rawValue, selection.id,
            section, selected, lineID.map { String($0) }, String(describing: originalTabID),
            originalWork?.persistenceKey, originalPath, String(describing: ObjectIdentifier(originalZayit))]
        guard let encoded = try? JSONEncoder().encode(identity) else { return nil }
        let validateSource: @MainActor @Sendable () throws -> Void = {
            try Task.checkCancellation()
            guard inspectorSession === session, viewModel === reader,
                  reader.readerInspectorVisible, navigationManager.activeReaderViewModel === reader,
                  navigationManager.activeTabId == originalTabID,
                  backendCoordinator.generation == generation, backendCoordinator.activeBackendID == backend,
                  reader.currentReaderTextMode == mode,
                  (reader.backendSection?.locator.persistenceKey).map({ Data($0.utf8) }) == section.map({ Data($0.utf8) }),
                  (reader.selectedSegmentLocator?.persistenceKey).map({ Data($0.utf8) }) == selected.map({ Data($0.utf8) }),
                  reader.otzariaSelectedLineAnchor?.id == lineID,
                  navigationManager.unifiedSearchSession.zayitSession === originalZayit else {
                throw TorahProviderError.staleProvider("shared-torah")
            }
            let current = navigationManager.openTabs.filter { $0.id == originalTabID }
            guard current.count == 1, current[0].viewModel === reader,
                  current[0].book.backendLocator.map({ Data($0.persistenceKey.utf8) }) == originalWork.map({ Data($0.persistenceKey.utf8) }),
                  current[0].book.backendSearchPath.map({ Data($0.utf8) }) == originalPath.map({ Data($0.utf8) }),
                  session.nativeNavigationSource(for: reader)?.repository === repository,
                  repository.sourceRegistry === registry else { throw TorahProviderError.staleSource }
            try session.validateProviderSource(repository: repository, generation: generation)
        }
        return .init(ownerID: encoded.base64EncodedString(), registry: registry,
                     zayit: originalZayit, validate: validateSource)
    }

    @MainActor
    private func sourceSearchCapability(selection: TorahInspectorSelection,
                                        session: MaayanotTorahInspectorSession,
                                        repository: TorahInspectorRepository) -> TorahInspectorSearchCapability? {
        guard let scope = capturedSourceScope(selection: selection, session: session, repository: repository) else { return nil }
        let corpus = TorahInspectorCorpusCapability(availability: {
            try scope.validate()
            let value = try await session.corpusAvailability(zayit: scope.zayit)
            try scope.validate()
            return value
        })
        return TorahInspectorSearchCapability(registry: scope.registry, ownerID: scope.ownerID,
            allowNetwork: true, corpus: corpus, theme: TorahInspectorConfiguration.maayanotPanel(paper: TextViewState.shared.backgroundColor).theme,
            validate: scope.validate)
    }

    @MainActor
    private func configureNativeOpenAction(_ actions: inout TorahInspectorHostActions,
                                           selection: TorahInspectorSelection,
                                           session: MaayanotTorahInspectorSession,
                                           repository: TorahInspectorRepository) {
        guard let scope = capturedSourceScope(selection: selection, session: session, repository: repository) else { return }
        actions.onOpenInNewTab = { requested in
            Task { @MainActor in
                do {
                    try scope.validate()
                    guard let locator = session.locator(for: requested),
                          locator.backend == backendCoordinator.activeBackendID else {
                        throw TorahProviderError.capabilityUnavailable(requested.providerID)
                    }
                    if requested.expectedSource != nil || requested.sourceContext != nil {
                        // The original native Sefaria tab API accepts only a
                        // locator, not a named-edition intent. Do not substitute
                        // its default display projection for this exact source.
                        guard locator.backend == .otzaria else {
                            throw TorahProviderError.capabilityUnavailable(requested.providerID)
                        }
                        let reference = requested.relationshipRef
                        let expected = requested.expectedSource.flatMap {
                            $0.canonicalRef.utf8.elementsEqual(reference.utf8) ? $0 : nil
                        }
                        let context = expected == nil ? (requested.expectedSource ?? requested.sourceContext) : requested.sourceContext
                        _ = try await scope.registry.read(.init(reference: reference, expectedSource: expected,
                            textRequest: .init(fillInMissingSegments: false), sourceContext: context),
                            providerID: requested.providerID, allowNetwork: false)
                        try scope.validate()
                    }
                    try scope.validate()
                    navigationManager.openTorahInspectorLocationInNewTab(locator)
                } catch is CancellationError { }
                catch {
                    guard (try? scope.validate()) != nil else { return }
                    navigationManager.alertMessage = .init(title: String(localized: "Error"), message: error.localizedDescription)
                }
            }
        }
    }

    @MainActor
    private func configureNativeNoteActions(_ actions: inout TorahInspectorHostActions,
                                            selection: TorahInspectorSelection,
                                            session: MaayanotTorahInspectorSession,
                                            repository: TorahInspectorRepository) {
        guard let scope = capturedSourceScope(selection: selection, session: session, repository: repository) else { return }
        if let onAddNote {
            actions.onAddNote = { requested, completion in
                performNativeNoteAction(selection: requested, session: session, scope: scope,
                    requiresCurrentSelection: true) { onAddNote(requested, completion) }
            }
        }
        if let onOpenNote {
            actions.onOpenNote = { note, requested, completion in
                performNativeNoteAction(selection: requested, note: note, session: session, scope: scope,
                    requiresCurrentSelection: false) { onOpenNote(note, requested, completion) }
            }
        }
        if let onDeleteNote {
            actions.onDeleteNote = { note, requested, completion in
                performNativeNoteAction(selection: requested, note: note, session: session, scope: scope,
                    requiresCurrentSelection: false) { onDeleteNote(note, requested, completion) }
            }
        }
    }

    @MainActor
    private func performNativeNoteAction(selection: TorahInspectorSelection, note: TorahInspectorNote? = nil,
                                          session: MaayanotTorahInspectorSession, scope: CapturedSourceScope,
                                          requiresCurrentSelection: Bool,
                                          action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            do {
                try scope.validate()
                try await session.validateNativeNoteAction(selection: selection, note: note,
                    requiresCurrentSelection: requiresCurrentSelection)
                try scope.validate()
                action()
            } catch is CancellationError { }
            catch {
                guard (try? scope.validate()) != nil else { return }
                onNoteUnavailable?(error)
            }
        }
    }


    @MainActor
    private func aiCapability(selection: TorahInspectorSelection,
                              session: MaayanotTorahInspectorSession,
                              repository: TorahInspectorRepository) -> TorahInspectorAICapability? {
        guard let owner = hanlinOwner, let presenter = hanlinPresenter, let scope = hanlinScope,
              nativeSheet?.isPeek != true else { return nil }
        let reader = viewModel
        let generation = backendCoordinator.generation
        let backend = backendCoordinator.activeBackendID
        let mode = reader.currentReaderTextMode
        let section = reader.backendSection?.locator.persistenceKey
        let selected = reader.selectedSegmentLocator?.persistenceKey
        let lineID = reader.otzariaSelectedLineAnchor?.id
        let tabs = navigationManager.openTabs.filter { $0.id == navigationManager.activeTabId && $0.viewModel === reader }
        let originalTab = tabs.count == 1 ? tabs[0] : nil
        let originalTabID = originalTab?.id
        let originalBookBackend = originalTab?.book.backendLocator?.backend
        let originalWorkKey = originalTab?.book.backendLocator?.workKey
        let originalPath = originalTab?.book.backendSearchPath
        let originalBookID = originalWorkKey.flatMap(MaayanotTorahInspectorFormatting.otzariaBookID(from:))
        let originalZayit = navigationManager.unifiedSearchSession.zayitSession
        let values: [String?] = [
            String(describing: ObjectIdentifier(reader)), String(describing: ObjectIdentifier(session)),
            String(describing: ObjectIdentifier(repository)), contentID.uuidString,
            String(generation), String(describing: backend), String(describing: mode.rawValue),
            section, selected, lineID.map { String($0) }, selection.id,
            originalTabID.map { String(describing: $0) },
            originalBookBackend.map { String(describing: $0) }, originalWorkKey, originalPath,
            String(describing: ObjectIdentifier(originalZayit)),
        ]
        guard let sourceKey = try? JSONEncoder().encode(values) else { return nil }
        let validateCapturedSource: @MainActor @Sendable () throws -> Void = {
            guard let originalTabID,
                  inspectorSession === session, inspectorSession.repository === repository,
                  navigationManager.activeTabId == originalTabID,
                  navigationManager.activeReaderViewModel === reader,
                  backendCoordinator.generation == generation, backendCoordinator.activeBackendID == backend,
                  reader.currentReaderTextMode == mode,
                  (reader.backendSection?.locator.persistenceKey).map({ Data($0.utf8) }) == section.map({ Data($0.utf8) }),
                  (reader.selectedSegmentLocator?.persistenceKey).map({ Data($0.utf8) }) == selected.map({ Data($0.utf8) }),
                  reader.otzariaSelectedLineAnchor?.id == lineID,
                  navigationManager.unifiedSearchSession.zayitSession === originalZayit else {
                throw HanlinHostError.staleContext
            }
            let current = navigationManager.openTabs.filter { $0.id == originalTabID }
            guard current.count == 1, current[0].viewModel === reader,
                  current[0].book.backendLocator?.backend == originalBookBackend,
                  (current[0].book.backendLocator?.workKey).map({ Data($0.utf8) }) == originalWorkKey.map({ Data($0.utf8) }),
                  current[0].book.backendSearchPath.map({ Data($0.utf8) }) == originalPath.map({ Data($0.utf8) }) else {
                throw HanlinHostError.staleContext
            }
        }
        let validateSource: @MainActor @Sendable () throws -> Void = {
            try validateCapturedSource()
            try scope.validateOriginalSource()
            try validateCapturedSource()
        }
        return TorahInspectorAICapability(
            id: presenter.id.uuidString + ":" + scope.presentationID.uuidString,
            onContextRetired: { presenter.contextRetired($0) }
        ) { context in
            OtzariaHanlinInspectorChat(owner: owner, presenter: presenter, context: context,
                scope: scope, sourceKey: sourceKey, validateSource: validateSource,
                prepareOriginalTools: { identity, host in
                    // This callback runs only AFTER the original current-work
                    // consent/connection activation, before the first catalog.
                    // Identity comes from the actual original Book, not a title
                    // or a model-provided expected source.
                    guard backend == .otzaria, originalBookBackend == .otzaria,
                          context.focus.selection.providerID.utf8.elementsEqual(OtzariaCorpusIdentity.providerID.utf8),
                          let originalBookID, let originalWorkKey, let originalPath,
                          originalWorkKey.utf8.elementsEqual("book:\(originalBookID)".utf8) else {
                        throw HanlinHostError.denied
                    }
                    let stableBookID = OtzariaCorpusIdentity.stableBookID(bookID: originalBookID, filePath: originalPath)
                    let validateMountedSource: @MainActor @Sendable () throws -> Void = {
                        try context.validate()
                        try validateSource()
                        try presenter.validateMountedContext(context.id)
                        try context.validate()
                        try presenter.validateMountedContext(context.id)
                    }
                    try validateMountedSource()
                    await session.prepareProviderRegistry(zayit: originalZayit)
                    try Task.checkCancellation()
                    try validateMountedSource()
                    guard let registry = session.providerRegistry else { throw HanlinHostError.staleContext }
                    let validateRegistry: @MainActor @Sendable () throws -> Void = {
                        try validateMountedSource()
                        guard session.providerRegistry === registry else { throw HanlinHostError.staleContext }
                    }
                    let installation = try OtzariaHanlinTorahInstallation(registry: registry,
                        workRef: ActionWorkRef(backend: .otzaria, workKey: originalWorkKey),
                        validateSource: validateRegistry,
                        resolveReference: { reference in
                            try validateRegistry()
                            let address = try OtzariaCorpusAddress(reference: reference)
                            // Refuse another book BEFORE the shared registry can
                            // read it; the original Core independently checks the
                            // numeric work grant and bounds the returned source.
                            let count = address.endLine - address.startLine + 1
                            guard address.bookID == originalBookID, (1...100).contains(count) else {
                                throw HanlinHostError.denied
                            }
                            return try OtzariaHanlinTorahReference(
                                locator: ActionTextRef(backend: .otzaria, workKey: originalWorkKey,
                                                       position: .legacyLine(Int64(address.startLine))),
                                maximumSegments: count, stableBookID: stableBookID)
                        })
                    try await host.installReadOnlyTorah(installation, for: identity)
                    try Task.checkCancellation()
                    try validateRegistry()
                },
                presentation: owner.presentation, isPresented: owner.isPresented,
                canAdmit: owner.canAdmitInspector)
        }
    }

    private var extensibleTool: Binding<TorahStudyToolID> {
        Binding(get: { selectedToolID }, set: { value in
            // The original legacy binding invalidates its own tool witness.
            // AI has no fabricated legacy value, so invalidate that same
            // witness explicitly before changing the actual visible tool.
            if let original = TorahStudyTool(rawValue: value.rawValue) { selectedTool = original }
            else { nativeNavigation?.originalWillChange(.tool) }
            selectedToolID = value
        })
    }

    private func closeOriginalInspector() {
        #if DEBUG
        OtzariaFileLogger.shared.log("[NativeInspector] originalClose invoked visible=\(viewModel.readerInspectorVisible)")
        #endif
        viewModel.closeReaderInspector()
        #if DEBUG
        OtzariaFileLogger.shared.log("[NativeInspector] originalClose returned visible=\(viewModel.readerInspectorVisible)")
        #endif
    }
}

#if DEBUG
/// Request-only observation of the repository already used by the mounted
/// original Inspector. cachedLinks is a pure dictionary read in pinned Kit
/// 23db0f84; this observer never calls a fetcher or changes selection/cache state.
@MainActor
private struct FullV32InspectorObservationContext {
    let repository: TorahInspectorRepository
    let selection: TorahInspectorSelection
    let sourceLocator: String
    let backendGeneration: String
    let readerIdentity: String
    let sessionIdentity: String
    let contentID: UUID
    let selectedTool: String
    let isPeek: Bool
}

@MainActor
private struct FullV32InspectorCacheObservation: UIViewRepresentable {
    let current: @MainActor () -> FullV32InspectorObservationContext?

    static var enabled: Bool {
        ProcessInfo.processInfo.environment["CHAVRUSA_FULL_V32_SOURCE_OBSERVATION"] == "1"
            && ProcessInfo.processInfo.environment["CHAVRUSA_FULL_V32_INSPECTOR_OBSERVATION"] != nil
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        context.coordinator.start(view, current: current)
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { context.coordinator.current = current }
    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.stop() }

    @MainActor final class Coordinator {
        struct Request: Decodable {
            let schema: Int
            let requestID: String
            let processID: Int32
            let sourceLocator: String
            let relationshipRef: String
            let backendGeneration: String
            let afterResourceEpoch: Bool
            let visibleSourceIDs: [String]
        }
        var current: (@MainActor () -> FullV32InspectorObservationContext?)?
        private weak var view: UIView?
        private var notificationToken: Int32?
        private var prefix: URL?
        private var lastRequest: String?
        private let ownerID = UUID()

        func start(_ view: UIView, current: @escaping @MainActor () -> FullV32InspectorObservationContext?) {
            guard FullV32InspectorCacheObservation.enabled,
                  let name = ProcessInfo.processInfo.environment["CHAVRUSA_FULL_V32_INSPECTOR_OBSERVATION"],
                  name.hasPrefix("full-v32-inspector-"), name.utf8.count <= 80,
                  UUID(uuidString: String(name.dropFirst("full-v32-inspector-".count))) != nil,
                  URL(fileURLWithPath: name).lastPathComponent == name,
                  ProcessInfo.processInfo.environment["MAKTABAH_SMOKE_READY_FILE"] == nil else { return }
            self.view = view
            self.current = current
            // XCTest may reinstall into another container. The unique basename
            // is resolved inside the application's actual current Documents.
            prefix = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent(name)
            // Registration does not stat/open/read a request. The original
            // mounted Inspector stays passive until the XCTest, after the
            // collector's resource-epoch ACK, posts this unique Darwin event.
            // Apple's notify_register_dispatch delivers on the specified queue.
            var token: Int32 = 0
            let notification = "com.davidpovarsky.chavrusatext." + name
            let status = notify_register_dispatch(notification, &token, DispatchQueue.main) { [weak self] _ in
                MainActor.assumeIsolated { self?.observeIfRequested() }
            }
            guard status == NOTIFY_STATUS_OK else { stop(); return }
            notificationToken = token
        }
        func stop() {
            if let notificationToken { _ = notify_cancel(notificationToken) }
            notificationToken = nil
            current = nil; view = nil; prefix = nil
        }

        private func observeIfRequested() {
            guard let prefix, let window = view?.window,
                  window.windowScene?.activationState == .foregroundActive else { return }
            let input = URL(fileURLWithPath: prefix.path + ".request.json")
            guard let data = Self.boundedRequest(input),
                  let request = try? JSONDecoder().decode(Request.self, from: data),
                  request.schema == 1, UUID(uuidString: request.requestID) != nil,
                  request.requestID != lastRequest, request.afterResourceEpoch,
                  request.processID == ProcessInfo.processInfo.processIdentifier,
                  request.sourceLocator.utf8.count <= 512,
                  request.relationshipRef.utf8.count <= 512,
                  request.backendGeneration.utf8.count <= 32,
                  request.visibleSourceIDs.count <= 12,
                  Set(request.visibleSourceIDs).count == request.visibleSourceIDs.count,
                  request.visibleSourceIDs.allSatisfy({ $0.utf8.prefix(4097).count <= 4096 })
            else { return }
            let observedUptime = ProcessInfo.processInfo.systemUptime
            var report: [String: Any] = [
                "schema": 1, "requestID": request.requestID, "status": "UNAVAILABLE",
                "processID": ProcessInfo.processInfo.processIdentifier,
                "observedUptime": observedUptime, "ownerID": ownerID.uuidString,
                "delivery": "UUID-scoped Darwin event after collector resource-epoch ACK",
                "scope": "passive full cached membership and bounded identities after resource epochs; not row rendering or first-pixel proof"
            ]
            if let context = current?(),
               context.selection.providerID == "otzaria",
               context.selection.scope == .section,
               context.selection.preferredSegmentRef == nil,
               context.selection.relationshipRef == request.relationshipRef,
               context.sourceLocator == request.sourceLocator,
               context.backendGeneration == request.backendGeneration,
               !context.isPeek {
                report["selectionID"] = context.selection.id
                report["relationshipRef"] = context.selection.relationshipRef
                report["sourceLocator"] = context.sourceLocator
                report["backendGeneration"] = context.backendGeneration
                report["readerIdentity"] = context.readerIdentity
                report["sessionIdentity"] = context.sessionIdentity
                report["contentID"] = context.contentID.uuidString
                report["selectedTool"] = context.selectedTool
                report["isPeek"] = context.isPeek
                // Pinned TorahInspectorRepository.cachedLinks only reads
                // linksCache[normalizedKey(...)]. In particular, it does not
                // perform the LRU touch made by repository.links or cachedDocument.
                if let links = context.repository.cachedLinks(
                    for: context.selection.relationshipRef, providerID: context.selection.providerID
                ) {
                    report["fullCachedCount"] = links.count
                    if let observation = Self.membership(links, requested: Set(request.visibleSourceIDs)) {
                        report.merge(observation) { _, new in new }
                        report["status"] = "AVAILABLE"
                    } else { report["reason"] = "bounded-membership-or-visible-identity-unavailable" }
                } else { report["reason"] = "original-cache-not-populated" }
            } else { report["reason"] = "current-original-reader-session-or-section-mismatch" }
            // Re-read only current identity; the synchronous cached read/hash
            // cannot introduce an actor suspension or mutate the original state.
            if let context = current?(),
               report["readerIdentity"] as? String == context.readerIdentity,
               report["sessionIdentity"] as? String == context.sessionIdentity,
               report["contentID"] as? String == context.contentID.uuidString,
               report["selectionID"] as? String == context.selection.id,
               report["selectedTool"] as? String == context.selectedTool,
               context.sourceLocator == request.sourceLocator,
               context.selection.relationshipRef == request.relationshipRef,
               context.backendGeneration == request.backendGeneration,
               !context.isPeek {
                report["currentnessRechecked"] = true
            } else {
                report["status"] = "UNAVAILABLE"
                report["reason"] = "current-context-no-longer-matches"
            }
            guard let bytes = try? JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]),
                  bytes.count <= 65536 else { return }
            do {
                try bytes.write(to: URL(fileURLWithPath: prefix.path + ".observation.json"), options: .atomic)
                lastRequest = request.requestID
            } catch {
                // Missing evidence fails the test; observation never alters UI.
            }
        }

        private static func boundedRequest(_ input: URL) -> Data? {
            // A stat followed by unbounded Data(contentsOf:) would race a
            // growing/replaced file. The descriptor is no-follow, regular,
            // capped before allocation and checked against its current path.
            let descriptor = open(input.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
            guard descriptor >= 0 else { return nil }
            let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            defer { try? handle.close() }
            var before = stat()
            guard fstat(descriptor, &before) == 0,
                  before.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
                  before.st_size > 0, before.st_size <= 16384,
                  let bytes = try? handle.read(upToCount: 16385),
                  bytes.count > 0, bytes.count <= 16384 else { return nil }
            var after = stat()
            var atPath = stat()
            guard fstat(descriptor, &after) == 0, lstat(input.path, &atPath) == 0,
                  after.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
                  atPath.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
                  before.st_dev == after.st_dev, before.st_ino == after.st_ino,
                  after.st_dev == atPath.st_dev, after.st_ino == atPath.st_ino,
                  before.st_size == after.st_size, after.st_size == atPath.st_size,
                  after.st_size == bytes.count,
                  before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
                  before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec,
                  after.st_mtimespec.tv_sec == atPath.st_mtimespec.tv_sec,
                  after.st_mtimespec.tv_nsec == atPath.st_mtimespec.tv_nsec else { return nil }
            return bytes
        }

        private static func membership(_ links: [TorahLinkedSource], requested: Set<String>) -> [String: Any]? {
            guard links.count <= 100000 else { return nil }
            var hash = SHA256()
            var hashedBytes = 0
            func append(_ value: String) -> Bool {
                // Bound before Data/String copies. A long metadata field is
                // unavailable evidence, never a silently truncated identity.
                guard value.utf8.prefix(8193).count <= 8192 else { return false }
                let bytes = Data(value.utf8)
                guard hashedBytes <= 32 * 1024 * 1024 - bytes.count - 8 else { return false }
                var length = UInt64(bytes.count).bigEndian
                withUnsafeBytes(of: &length) { hash.update(data: Data($0)) }
                hash.update(data: bytes)
                hashedBytes += bytes.count + 8
                return true
            }
            guard append("otzaria.original-inspector-membership/1"), append(String(links.count)) else { return nil }
            let fixed = Set([0, links.count / 2, max(0, links.count - 1)])
            var samples: [[String: Any]] = []
            var found = Set<String>()
            for (ordinal, link) in links.enumerated() {
                // TorahLinkedSource.id joins these six original fields. Check
                // every input before invoking that computed identity.
                let values = [link.canonicalBookID, link.sourceRef, link.type, link.category, link.versionTitle ?? ""]
                guard link.anchorRefs.count <= 32,
                      values.allSatisfy({ $0.utf8.prefix(1025).count <= 1024 }),
                      link.anchorRefs.allSatisfy({ $0.utf8.prefix(1025).count <= 1024 }),
                      values.reduce(0, { $0 + $1.utf8.count })
                        + link.anchorRefs.reduce(0, { $0 + $1.utf8.count }) + link.anchorRefs.count + 6 <= 4096,
                      link.rawProviderPayload.utf8.prefix(1025).count <= 1024,
                      (link.sourceHebrewRef?.utf8.prefix(2049).count ?? 0) <= 2048 else { return nil }
                let identity = link.id
                guard append(String(ordinal)), append(identity), append(link.sourceRef),
                      append(link.rawProviderPayload) else { return nil }
                let wanted = requested.contains(identity)
                if wanted { found.insert(identity) }
                if fixed.contains(ordinal) || wanted {
                    guard samples.count < 15 else { return nil }
                    samples.append([
                        "ordinal": ordinal, "id": identity, "sourceRef": link.sourceRef,
                        "sourceHebrewRef": link.sourceHebrewRef as Any? ?? NSNull(),
                        "canonicalBookID": link.canonicalBookID, "category": link.category, "type": link.type,
                        "anchorRefs": link.anchorRefs, "rawProviderPayload": link.rawProviderPayload
                    ])
                }
            }
            guard found == requested, samples.count <= 15 else { return nil }
            return [
                "orderedIdentitySHA256": hash.finalize().map { String(format: "%02x", $0) }.joined(),
                "identityDigestEncoding": "SHA256 of eight-byte unsigned big-endian UTF8 byte lengths then exact UTF8; header,count,then original array ordinal,id,sourceRef,rawProviderPayload",
                "hashedBytes": hashedBytes, "identitySamples": samples,
                "requestedVisibleIdentitiesMatched": found.count,
                "readOnlyCacheMethod": "TorahInspectorRepository.cachedLinks(for:providerID:)"
            ]
        }
    }
}
#endif

#endif

#if os(iOS)
/// The study panel's colours on each reader paper. The panel stands on the
/// paper itself and its surfaces are a shade of it, so it sits right on white,
/// sepia, grey, dark-brown and black paper alike (the package's default is the
/// system background, which left the panel black beside brown paper and white
/// beside sepia). Text and accent are set here rather than taken from the
/// system, and the panel's colour scheme follows the paper, so they read at
/// 4.5:1 on every paper whatever the system appearance is
/// (MaayanotPanelPaletteTests).
struct MaayanotPanelPalette {
    let isDark: Bool
    /// sRGB channels, 0...1.
    let paper: [Double]
    let primaryText: [Double]
    let secondaryText: [Double]
    /// The accent as given to the panel; see `drawnAccent`.
    let accent: [Double]

    init(paper background: BackgroundColor) {
        isDark = background.isDark
        let traits = UITraitCollection(userInterfaceStyle: background.isDark ? .dark : .light)
        paper = MaayanotCoverPalette.rgb(background.nsColor.resolvedColor(with: traits))
        primaryText = Self.rgb(isDark ? (250, 248, 244) : (28, 24, 20))
        secondaryText = Self.rgb(isDark ? (236, 232, 226) : (92, 80, 66))
        // Mid-grey paper leaves little room, so its accent is nearly white.
        accent = Self.rgb(background == .gray ? (255, 246, 230) : isDark ? (255, 228, 186) : (150, 100, 50))
    }

    /// Cards and capsules: the paper with 5% of the primary colour, as the
    /// panel draws them (`Color.primary.opacity(0.05)`).
    var surface: [Double] {
        MaayanotCoverPalette.mix(paper, isDark ? [1, 1, 1] : [0, 0, 0], amount: 0.05)
    }

    /// The accent as the panel draws it: darkened by 30% in light mode
    /// (TorahStudyTint in the package).
    var drawnAccent: [Double] { isDark ? accent : accent.map { $0 * 0.7 } }

    var colorScheme: ColorScheme { isDark ? .dark : .light }

    // The package's theme and configuration are main-actor types.
    @MainActor var theme: TorahInspectorTheme {
        var theme = TorahInspectorConfiguration.legacy.theme
        theme.background = Self.color(paper)
        theme.elevatedSurface = Color.primary.opacity(0.05)
        theme.primaryText = Self.color(primaryText)
        theme.secondaryText = Self.color(secondaryText)
        theme.accent = Self.color(accent)
        theme.divider = Self.color(secondaryText).opacity(0.25)
        return theme
    }

    private static func rgb(_ c: (Int, Int, Int)) -> [Double] {
        [Double(c.0) / 255, Double(c.1) / 255, Double(c.2) / 255]
    }

    private static func color(_ c: [Double]) -> Color {
        Color(.sRGB, red: c[0], green: c[1], blue: c[2])
    }
}

private extension TorahInspectorConfiguration {
    static func maayanotPanel(paper: BackgroundColor) -> Self {
        var configuration = Self.legacy
        configuration.theme = MaayanotPanelPalette(paper: paper).theme
        return configuration
    }
}
#endif
