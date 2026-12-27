import SwiftUI

struct AnnotationListView: View {
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager
    @Environment(\.maayanotNativeRoutingSession) private var nativeRoutingSession
    @State private var nativeRoutingOwner = UUID()
    @State private var showMissingBookAlert = false
    @State private var missingBookId: Int = 0
    @AppStorage("hideMissingBookAnnotations") private var hideMissingBookAnnotations: Bool = false

    @State private var isExporting = false
    @State private var exportDocument: AnnotationJsonDocument?
    @State private var isImporting = false
    @State private var pendingImportAnnotations: [Annotation] = []
    @State private var showOverwriteDialog = false
    @State private var importAlertTitle = ""
    @State private var importAlertMessage: String?
    @State private var showImportAlert = false
    @State private var editingAnnotation: Annotation?

    var body: some View {
        let viewModel = navigationManager.annotationViewModel
        annotationContent(viewModel)
            .overlay {
                if viewModel.state == .loading {
                    ProgressView()
                        .controlSize(.large)
                        .background(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color.appBackground)
                        )
                }
            }
            .task {
                await viewModel.loadAnnotations()
            }
            .onAppear {
                nativeRoutingSession?.observeAnnotationPresentation(owner: nativeRoutingOwner, isBlocked: {
                    isExporting || isImporting || showOverwriteDialog || showImportAlert
                        || showMissingBookAlert || editingAnnotation != nil
                })
                nativeRoutingSession?.annotationEditorOpening?.attachList(owner: nativeRoutingOwner,
                    read: { nativeEditorOpeningState },
                    edit: { annotation, permit in
                        try presentOriginalAnnotationEditor(annotation, permit: permit)
                    })
            }
            .onDisappear {
                let opening = nativeRoutingSession?.annotationEditorOpening
                let coverage = opening?.originalListWillDisappear(owner: nativeRoutingOwner,
                    annotation: editingAnnotation)
                nativeRoutingSession?.removeAnnotationPresentation(owner: nativeRoutingOwner)
                opening?.originalListDidDisappear(owner: nativeRoutingOwner, coverage: coverage)
            }
    }

    private func annotationContent(_ viewModel: AnnotationViewModel) -> some View {
        AnnotationViewControllerWrapper(
            navigationManager: navigationManager,
            viewModel: viewModel,
            onEditAnnotation: { try? presentOriginalAnnotationEditor($0) },
            onShowBookInfo: { navigationManager.selectedBookForInfo = $0 },
            nativeRoutingBinding: nativeRoutingSession?.annotationSelectionBinding,
            nativeRoutingOwner: nativeRoutingOwner,
            nativeRoutingBlocked: {
                isExporting || isImporting || showOverwriteDialog || showImportAlert
                    || showMissingBookAlert || editingAnnotation != nil
            }
        )
        .themeTint()
        .ignoresSafeArea()
        .annotationSearch(viewModel: viewModel)
        .missingBookAlert(
            missingBookId: $missingBookId,
            showAlert: nativeModalBinding($showMissingBookAlert),
            hideAnnotations: hideMissingBookAnnotations,
            onFilterChange: { viewModel.applyFilter() }
        )
        .withActiveIntegrationStates()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                annotationToolbarMenu(viewModel: viewModel)
            }
        }
        .fileExportImportModifiers(
            isExporting: nativeModalBinding($isExporting),
            exportDocument: exportDocument,
            isImporting: nativeModalBinding($isImporting),
            handleImportResult: handleImportResult,
            onExportFailed: { error in
                showImportAlert(title: "Export Failed".localized, message: error.localizedDescription)
            }
        )
        .importOverwriteConfirmation(
            showDialog: nativeModalBinding($showOverwriteDialog),
            pendingAnnotations: nativeModalBinding($pendingImportAnnotations),
            onPerformImport: { overwrite in
                performImport(overwrite: overwrite, viewModel: viewModel)
            }
        )
        .importResultAlert(
            title: importAlertTitle,
            message: importAlertMessage,
            isPresented: nativeModalBinding($showImportAlert)
        )
        .annotationEditorSheet(
            editingAnnotation: nativeModalBinding($editingAnnotation),
            viewModel: viewModel,
            nativeControls: nativeRoutingSession?.annotationEditorControls,
            nativeListOwner: nativeRoutingOwner,
            nativeParentAvailable: {
                !isExporting && !isImporting && !showOverwriteDialog && !showImportAlert && !showMissingBookAlert
            }, nativeSurface: nativeRoutingSession.map { session in
                { AnyView(MaayanotNativeRoutingWitness(kind: .annotationEditor)
                    .environment(\.maayanotNativeRoutingSession, session)) }
            }
        )
    }

    @ViewBuilder
    private func annotationToolbarMenu(viewModel: AnnotationViewModel) -> some View {
        @Bindable var viewModel = viewModel
        Menu {
            // Submenus: with every choice in one list the iPad's menu was too tall and its last row began cut.
            Picker("Group By", systemImage: "square.stack.3d.up", selection: $viewModel.groupingMode) {
                Label("Book", systemImage: "book.closed").tag(AnnotationGroupingMode.book)
                Label("Tag", systemImage: "tag").tag(AnnotationGroupingMode.tag)
                Label(.Annotation.timeline, systemImage: "calendar.day.timeline.left").tag(AnnotationGroupingMode.timeline)
            }
            .pickerStyle(.menu)

            Divider()

            Picker("Sort By", systemImage: "arrow.up.arrow.down", selection: $viewModel.sortField) {
                Label("Date Created", systemImage: "calendar").tag(AnnotationSortField.createdAt)
                Label("Context", systemImage: "text.quote").tag(AnnotationSortField.context)
                Label("Place in Book", systemImage: "book.pages.fill").tag(AnnotationSortField.page)
                Label("Part", systemImage: "text.book.closed.fill").tag(AnnotationSortField.part)
            }
            .pickerStyle(.menu)

            Picker("Order", systemImage: "arrow.up.arrow.down.circle", selection: $viewModel.sortAscending) {
                Label("Ascending", systemImage: "arrow.up").tag(true)
                Label("Descending", systemImage: "arrow.down").tag(false)
            }
            .pickerStyle(.menu)

            Divider()

            Button {
                exportAnnotations()
            } label: {
                Label(String(localized: .Annotation.exportAnnotationsJson), systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("original-annotations-export-json")

            Button {
                nativeModalWillChange()
                isImporting = true
            } label: {
                Label(String(localized: .Annotation.importAnnotationsJson), systemImage: "square.and.arrow.down")
            }
            .accessibilityIdentifier("original-annotations-import-json")

            Divider()

            Button(role: .destructive) {
                CloudKitSyncManager.shared.resetChangeToken()
            } label: {
                Label(String(localized: .Annotation.reSynchroniseAllData), systemImage: "arrow.counterclockwise.icloud")
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down.circle")
        }
        .accessibilityIdentifier("original-annotations-file-menu")
    }

    private func nativeModalWillChange() {
        nativeRoutingSession?.originalAnnotationPresentationWillChange(owner: nativeRoutingOwner)
    }

    private var nativeEditorOpeningState: MaayanotNativeAnnotationEditorOpening.ListState {
        .init(editingAnnotation: editingAnnotation,
            blockedByOtherPresentation: isExporting || isImporting || showOverwriteDialog
                || showImportAlert || showMissingBookAlert)
    }

    /// The original List Edit owner. The default-nil ordinary UI call keeps its
    /// original publication and State assignment, in that same order.
    private func presentOriginalAnnotationEditor(_ annotation: Annotation,
        permit: MaayanotNativeAnnotationEditorOpening.EditPermit? = nil) throws {
        try permit?.willSet(owner: nativeRoutingOwner, annotation: annotation)
        nativeModalWillChange()
        try permit?.didPublish(owner: nativeRoutingOwner)
        editingAnnotation = annotation
        try permit?.didSet(owner: nativeRoutingOwner, annotation: annotation)
    }

    /// Preserve the exact original State setter; only publication metadata is
    /// invalidated, including an equal write from a presentation binding.
    private func nativeModalBinding<Value>(_ original: Binding<Value>) -> Binding<Value> {
        Binding(get: { original.wrappedValue }, set: { value in
            nativeModalWillChange(); original.wrappedValue = value
        })
    }

    private func exportAnnotations() {
        Task.detached(priority: .userInitiated) {
            let allAnnotations = AnnotationStore.shared.loadAnnotations()
            if let jsonString = AnnotationJsonSerializer.encode(
                annotations: allAnnotations, bookTitle: AnnotationBookResolver(library: .current).title
            ) {
                await MainActor.run {
                    nativeModalWillChange()
                    exportDocument = AnnotationJsonDocument(jsonString: jsonString)
                    isExporting = true
                }
            }
        }
    }

    private func handleImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            guard let url = urls.first else { return }
            guard url.startAccessingSecurityScopedResource() else {
                showImportAlert(title: "Import Failed".localized, message: "Unable to access selected file.".localized)
                return
            }
            Task.detached(priority: .userInitiated) {
                defer { url.stopAccessingSecurityScopedResource() }
                do {
                    let data = try Data(contentsOf: url)
                    // The numbers of the books may be of another version of the library.
                    let decoded = try AnnotationJsonSerializer.decode(
                        from: data, resolve: AnnotationBookResolver(library: .current).resolve
                    )
                    await MainActor.run {
                        guard !decoded.isEmpty else {
                            showImportAlert(title: String(localized: .Annotation.importAnnotations), message: String(localized: .Annotation.noAnnotationsFoundInFile))
                            return
                        }
                        nativeModalWillChange()
                        pendingImportAnnotations = decoded
                        showOverwriteDialog = true
                    }
                } catch {
                    await MainActor.run {
                        showImportAlert(title: "Import Failed".localized, message: error.localizedDescription)
                    }
                }
            }
        case let .failure(error):
            showImportAlert(title: "Import Failed".localized, message: error.localizedDescription)
        }
    }

    private func showImportAlert(title: String, message: String) {
        nativeModalWillChange()
        importAlertTitle = title
        importAlertMessage = message
        showImportAlert = true
    }

    private func performImport(overwrite: Bool, viewModel: AnnotationViewModel) {
        let annotations = pendingImportAnnotations
        nativeModalWillChange()
        pendingImportAnnotations = []
        Task.detached(priority: .userInitiated) {
            do {
                let count = try AnnotationStore.shared.importAnnotations(annotations, overwrite: overwrite)
                await MainActor.run {
                    nativeModalWillChange()
                    importAlertTitle = String(localized: .Annotation.importAnnotations)
                    importAlertMessage = String(localized: .Annotation.annotationsImportedSuccess(count))
                    showImportAlert = true
                }
                await viewModel.loadAnnotations()
            } catch {
                await MainActor.run {
                    nativeModalWillChange()
                    importAlertTitle = "Import Failed".localized
                    importAlertMessage = error.localizedDescription
                    showImportAlert = true
                }
            }
        }
    }
}

private extension View {
    func annotationSearch(viewModel: AnnotationViewModel) -> some View {
        @Bindable var viewModel = viewModel
        return searchable(
            text: $viewModel.searchText,
            // On an iPhone launched on this tab the system folded its automatic field to no height and
            // kept its space empty, as in the reader's contents (ReaderSidebarContentsSearch).
            placement: UIDevice.current.userInterfaceIdiom == .phone
                ? .navigationBarDrawer(displayMode: .always) : .toolbar,
            prompt: Text(.Annotation.searchAnnotations)
        )
        .searchScopes($viewModel.searchScope) {
            ForEach(AnnotationSearchScope.allCases) { scope in
                Text(scope.title).tag(scope)
            }
        }
    }

    func fileExportImportModifiers(
        isExporting: Binding<Bool>,
        exportDocument: AnnotationJsonDocument?,
        isImporting: Binding<Bool>,
        handleImportResult: @escaping (Result<[URL], Error>) -> Void,
        onExportFailed: @escaping (Error) -> Void
    ) -> some View {
        fileExporter(
            isPresented: isExporting,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "maayanot_annotations.json"
        ) { result in
            if case let .failure(error) = result {
                onExportFailed(error)
            }
        }
        .fileImporter(
            isPresented: isImporting,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false,
            onCompletion: handleImportResult
        )
    }

    func importOverwriteConfirmation(
        showDialog: Binding<Bool>,
        pendingAnnotations: Binding<[Annotation]>,
        onPerformImport: @escaping (Bool) -> Void
    ) -> some View {
        confirmationDialog(
            String(localized: .Annotation.importAnnotations),
            isPresented: showDialog,
            titleVisibility: .visible
        ) {
            Button("Overwrite Existing".localized) {
                onPerformImport(true)
            }
            Button("Skip Duplicates".localized) {
                onPerformImport(false)
            }
            Button("Cancel".localized, role: .cancel) {
                pendingAnnotations.wrappedValue = []
            }
        } message: {
            Text(.Annotation.duplicateAnnotationsPrompt)
        }
        .onChange(of: showDialog.wrappedValue) { _, isPresented in
            if !isPresented {
                pendingAnnotations.wrappedValue = []
            }
        }
    }

    func importResultAlert(
        title: String,
        message: String?,
        isPresented: Binding<Bool>
    ) -> some View {
        alert(title, isPresented: isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            if let msg = message {
                Text(msg)
            }
        }
    }

    func missingBookAlert(
        missingBookId: Binding<Int>,
        showAlert: Binding<Bool>,
        hideAnnotations: Bool,
        onFilterChange: @escaping () -> Void
    ) -> some View {
        onReceive(NotificationCenter.default.publisher(for: .annotationMissingBook)) { notification in
            if let bookId = notification.object as? Int {
                missingBookId.wrappedValue = bookId
                showAlert.wrappedValue = true
            }
        }
        .onChange(of: hideAnnotations) { _, _ in
            onFilterChange()
        }
        .alert(.Library.bookNotFound(missingBookId.wrappedValue), isPresented: showAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(.Library.bookMissingOnAnnotationClick)
        }
    }

    func annotationEditorSheet(
        editingAnnotation: Binding<Annotation?>,
        viewModel: AnnotationViewModel,
        nativeControls: MaayanotNativeAnnotationEditorControls? = nil,
        nativeListOwner: UUID? = nil,
        nativeParentAvailable: @escaping @MainActor () -> Bool = { true },
        nativeSurface: (@MainActor () -> AnyView)? = nil
    ) -> some View {
        sheet(item: editingAnnotation) { ann in
            iOSAnnotationEditorSheet(
                annotation: ann,
                onSave: { updated in
                    do {
                        try AnnotationStore.shared.updateAnnotation(updated)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    } catch {
                        UINotificationFeedbackGenerator().notificationOccurred(.error)
                        throw error
                    }
                },
                onDelete: { id in
                    try AnnotationStore.shared.deleteAnnotation(id: id)
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                }, nativeSurface: nativeSurface,
                nativeControls: nativeControls.flatMap { controls in
                    nativeListOwner.map { owner in
                        .init(controls: controls, listOwner: owner,
                            parentCurrent: { editingAnnotation.wrappedValue == ann && nativeParentAvailable() })
                    }
                }
            )
        }
    }
}
