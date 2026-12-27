//
//  SettingsView.swift
//  Maktabah
//

import SwiftUI

// MARK: - Settings View

struct SettingsView: View {
    @Bindable var viewModel = SettingsViewModel.shared
    @ObservedObject var backendCoordinator = BackendCoordinator.shared
    var ftsManager = FtsMigrationManager.shared
    #if os(iOS)
    @State private var showFtsMigrationOverlay = false
    #if os(iOS)
    @State private var noteWindow = MaayanotShortcutNoteWindow()
    #endif
    @Environment(\.maayanotNativeRoutingSession) private var nativeRoutingSession
    @Environment(\.otzariaHanlinBridgeScene) private var hanlinBridgeScene
    #endif

    /// Bundle mode, library folder, full download and version checks manage the
    /// original Maktabah library. Otzaria shares its data path, not its files.
    private var hasMaayanotLibrary: Bool {
        MaayanotBookUpdateSafety.supportsLegacyUpdates(backendCoordinator.activeBackendID)
    }

    var body: some View {
        Group {
            #if os(macOS)
            macOSForm
            #else
            iOSForm
            #endif
        }
        .onAppear {
            if hasMaayanotLibrary {
                ftsManager.checkNeedsMigration()
            }
        }
    }

    @ViewBuilder
    private var searchIndexSection: some View {
        if ftsManager.needsMigration {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(ftsManager.isOptimizationOnly ? .ftsOptimizationAvailable : .ftsMigrationAvailable)
                        .font(.caption)
                        .foregroundColor(.primary)

                    if !ftsManager.isMigrating || ftsManager.isCancelled {
                        Button {
                            #if os(macOS)
                            SettingsActions.showFtsMigrationModal()
                            #else
                            MaayanotNativeSettingsComponents.originalOverlayWillChange(nativeRoutingSession)
                            showFtsMigrationOverlay = true
                            #endif
                        } label: {
                            Label {
                                Text(ftsManager.isOptimizationOnly
                                    ? .ftsOptimizationNowCountBtn(ftsManager.totalArchivesToMigrate)
                                    : .ftsMigrationUpdateIndexBtn(ftsManager.totalArchivesToMigrate))
                            } icon: {
                                Image(systemName: "arrow.triangle.2.circlepath")
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                .maayanotSettingsComponent(.searchIndex)
            } header: {
                Text(.Setting.searchIndex)
            }
        }
    }
}

// MARK: - macOS Form

#if os(macOS)
extension SettingsView {
    private var macOSForm: some View {
        Form {
            librarySourceSection
            if hasMaayanotLibrary {
                databaseModeSection
                searchIndexSection
                libraryStorageSection
            }
            annotationsSection
            searchSection
            if hasMaayanotLibrary {
                downloadsSection
                if shouldShowUpdatesSection { updatesSection }
            }
        }
        .formStyle(.grouped)
        .controlSize(.large)
        .frame(minWidth: 520, minHeight: 480)
        .alert(.Setting.annotationMoveFolderFileExistsTitle, isPresented: $viewModel.showCollisionAlert) {
            collisionAlertButtons
        } message: {
            Text(.Setting.annotationsMoveFolderFileExistsDesc)
        }
    }
}
#endif

// MARK: - iOS Form

#if os(iOS)
extension SettingsView {
    private var iOSForm: some View {
        ScrollViewReader { proxy in
        Form {
            librarySourceSection
                .listRowBackground(Color.appCellBackground)
            if hasMaayanotLibrary {
                databaseModeSection
                    .listRowBackground(Color.appCellBackground)
                searchIndexSection
                    .listRowBackground(Color.appCellBackground)
                libraryStorageSection
                    .listRowBackground(Color.appCellBackground)
            }
            annotationsSection
                .listRowBackground(Color.appCellBackground)
            #if !MAKTABAH_EXTENSION
            AnnotationEditorSettingsRows()
                .listRowBackground(Color.appCellBackground)
            #endif
            #if DEBUG
            debugSyncSection
                .listRowBackground(Color.appCellBackground)
            #endif
            searchSection
                .listRowBackground(Color.appCellBackground)
            appearanceSection
                .listRowBackground(Color.appCellBackground)
            assistantSection
                .listRowBackground(Color.appCellBackground)

            if hasMaayanotLibrary,
               AppConfig.isUsingBundleMode,
               viewModel.hasPendingVacuum || viewModel.isVacuuming
            {
                optimizationSection
                    .listRowBackground(Color.appCellBackground)
            }

            if hasMaayanotLibrary, shouldShowUpdatesSection {
                updatesSection
                    .listRowBackground(Color.appCellBackground)
            }

            if hasMaayanotLibrary {
                downloadsSection
                    .listRowBackground(Color.appCellBackground)
            }

            helpSection
                .listRowBackground(Color.appCellBackground)
        }
        .modifier(SettingsPageStyle())
        .alert(.Setting.annotationMoveFolderFileExistsTitle, isPresented: $viewModel.showCollisionAlert) {
            collisionAlertButtons
        } message: {
            Text(.Setting.annotationsMoveFolderFileExistsDesc)
        }
        .overlay {
            if showFtsMigrationOverlay {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .zIndex(10)
                FtsMigrationProgressView(
                    onCancel: {
                        MaayanotNativeSettingsComponents.originalOverlayWillChange(nativeRoutingSession)
                        showFtsMigrationOverlay = false
                    },
                    onUpdate: {
                        try await ftsManager.performMigration()
                        await MainActor.run {
                            MaayanotNativeSettingsComponents.originalOverlayWillChange(nativeRoutingSession)
                            showFtsMigrationOverlay = false
                        }
                    }
                )
                .zIndex(11)
                .transition(.opacity.combined(with: .scale))
            }
        }
        .animation(.easeInOut, value: showFtsMigrationOverlay)
        .modifier(MaayanotNativeComponentContainer(
            owner: nativeRoutingSession?.componentOwner(for: MaayanotNativeSettingsComponents.destination),
            blocked: { showFtsMigrationOverlay || viewModel.showCollisionAlert },
            reveal: { anchor in proxy.scrollTo(anchor.rawValue, anchor: .center) }
        ))
        }
    }

    private var appearanceSection: some View {
        Section {
            Toggle(isOn: $viewModel.useDefaultTheme) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.Setting.useSystemTheme)
                        Text(.Setting.useSystemThemeDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "paintpalette")
                }
            }
            .controlSize(.regular)
            .accessibilityIdentifier("settings-component-appearance")
            .maayanotSettingsComponent(.appearance)
        } header: {
            Text(.Setting.appearance)
        }
    }

    /// The assistant and the add-ons are ours; the original has neither.
    private var assistantSection: some View {
        Section {
            MaayanotHanlinLauncherSettingsRow()
            if let hanlinBridgeScene {
                NavigationLink {
                    OtzariaHanlinBridgeSettingsProjection(scene: hanlinBridgeScene)
                } label: {
                    Label { Text(.Setting.assistantConnection) } icon: { Image(systemName: "link.circle") }
                }
                .accessibilityIdentifier("settings-hanlin-bridge")
            }
            NavigationLink {
                OtzariaMiniAppsPreferences()
            } label: {
                Label(MaayanotName.addOns.text, systemImage: "square.grid.2x2")
            }
            .accessibilityIdentifier("settings-miniapps-preferences")
            .maayanotSettingsComponent(.miniApps)
        } header: {
            Text(.Setting.assistantAndAddOns)
        }
    }

    private var helpSection: some View {
        Section {
            ReportProblemRow()
            #if DEBUG
            NavigationLink {
                SearchDiagnosticsView()
            } label: {
                Text(verbatim: "Search Diagnostics")
            }
            .accessibilityIdentifier("settings-search-diagnostics")
            #endif
            NavigationLink {
                ZayitSearchAttributionView()
            } label: {
                Label { Text(.Setting.credits) } icon: { Image(systemName: "doc.plaintext") }
            }
            .maayanotSettingsComponent(.searchCredits)
        }
    }

    #if DEBUG
    /// The app has no address to notify unless a developer enters one, so the
    /// switch has no effect outside development builds.
    private var debugSyncSection: some View {
        Section {
            crossPlatformSyncToggle
            TextField(String(localized: .Setting.debugWorkerURL), text: Binding(
                get: { viewModel.customWorkerURL },
                set: { viewModel.setCustomWorkerURL($0) }
            ))
            .font(.caption)
            .controlSize(.regular)
        }
    }
    #endif

    private var optimizationSection: some View {
        Section {
            Button(action: {
                viewModel.runVacuum()
            }) {
                HStack {
                    Label { Text(.Setting.optimizeDatabase) } icon: { Image(systemName: "speedometer") }
                    if viewModel.isVacuuming {
                        Spacer()
                        ProgressView()
                            .controlSize(.regular)
                    }
                }
            }
            .disabled(viewModel.isVacuuming)
            .maayanotSettingsComponent(.optimization)

            Text(.Setting.optimizationDesc)
                .padding(2)
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text(.Setting.optimization)
        }
    }
}
#endif

// MARK: - Shared Sections

extension SettingsView {
    private var librarySourceSection: some View {
        Section {
            Picker(selection: Binding(
                get: { backendCoordinator.activeBackendID },
                set: { requestedBackend in
                    guard !backendCoordinator.isTransitioning else { return }
                    guard requestedBackend != backendCoordinator.activeBackendID else { return }
                    #if os(iOS)
                    if requestedBackend == .otzaria, !OtzariaMaayanotBridge.shared.isEnabled {
                        backendCoordinator.beginConfiguration(of: .otzaria)
                        NotificationCenter.default.post(
                            name: .libraryBackendConfigurationRequested,
                            object: BackendID.otzaria
                        )
                    } else {
                        Task { @MainActor in
                            await backendCoordinator.commitAsync(requestedBackend)
                        }
                    }
                    #else
                    Task { @MainActor in
                        await backendCoordinator.commitAsync(requestedBackend)
                    }
                    #endif
                }
            )) {
                ForEach(BackendID.allCases) { backend in
                    Text(backend.maayanotName.text).tag(backend)
                }
            } label: {
                Label { Text(.Setting.bookSource) } icon: { Image(systemName: "books.vertical") }
            }
            .accessibilityIdentifier("settings-library-source-picker")
            .maayanotSettingsComponent(.backend)
            .disabled(backendCoordinator.isTransitioning)

            #if DEBUG
            Text(backendCoordinator.activeBackendID.rawValue)
                .frame(width: 1, height: 1)
                .clipped()
                .accessibilityIdentifier("settings-active-backend-id")
                .accessibilityValue(backendCoordinator.activeBackendID.rawValue)
            Text(backendCoordinator.isTransitioning ? "transitioning" : "idle")
                .frame(width: 1, height: 1)
                .clipped()
                .accessibilityIdentifier("settings-transition-state")
                .accessibilityValue(backendCoordinator.isTransitioning ? "transitioning" : "idle")
            #endif

            if backendCoordinator.isTransitioning {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Switching library backend...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let error = backendCoordinator.lastTransitionErrorMessage, !error.isEmpty {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            #if os(iOS)
            if backendCoordinator.activeBackendID == .otzaria {
                NavigationLink {
                    OtzariaLibraryUpdateView()
                } label: {
                    Label("otzaria.update.title", systemImage: "arrow.triangle.2.circlepath")
                }
                .accessibilityIdentifier("settings-otzaria-library-updates")
                .disabled(backendCoordinator.isTransitioning)
            }
            #endif

            if backendCoordinator.activeCapabilities.contains(.offlineLibrary),
               backendCoordinator.offlineProvider() != nil {
                NavigationLink {
                    OfflineLibraryManagementView()
                } label: {
                    // Not the drive: the search data row below has it.
                    Label("Manage Offline Library", systemImage: "arrow.down.circle")
                }
                .maayanotSettingsComponent(.offline)
            }

            #if os(iOS)
            NavigationLink {
                SearchDataView(showsCloseButton: false)
            } label: {
                Label(MaayanotName.searchData.text, systemImage: "internaldrive")
            }
            .accessibilityIdentifier("settings-component-search-data")
            .maayanotSettingsComponent(.searchData)
            #endif
        } header: {
            Text(MaayanotName.library.text)
        } footer: {
            Text(backendCoordinator.activeBackendID.maayanotName.summary ?? backendCoordinator.activeSourceDescription)
        }
    }

    private var databaseModeSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { viewModel.isBundleMode },
                set: { viewModel.setBundleMode($0) }
            )) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.Setting.bundleMode)
                        Text(.Setting.bundleModeDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "shippingbox")
                }
            }.controlSize(.regular)
            .maayanotSettingsComponent(.databaseMode)
        } header: {
            Text(.Setting.databaseMode)
        }
    }

    private var searchSection: some View {
        Section {
            Toggle(isOn: $viewModel.recordSearchHistory) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.Setting.readingHistory)
                        Text(.Setting.readingHistoryDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "clock")
                }
            }
            .controlSize(.regular)
            .accessibilityIdentifier("settings-component-history")
            .maayanotSettingsComponent(.history)
        } header: {
            Text(.Setting.history)
        }
    }

    private var libraryStorageSection: some View {
        Section {
            if !viewModel.isBundleMode {
                PathRow(label: .Setting.databaseFiles, path: viewModel.databaseFilesPath, systemImage: "externaldrive")
                PathRow(label: .Setting.archiveFiles, path: viewModel.archiveFilesPath, systemImage: "books.vertical")
            }

            #if os(macOS)
            HStack(spacing: 8) { libraryButtons }
            #else
            libraryButtons
            #endif

            if !viewModel.isBundleMode, viewModel.hasBundledData {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        viewModel.cleanupBundledData()
                    } label: {
                        Label { Text(.Setting.cleanupDownloadedDataBundleMode) } icon: { Image(systemName: "trash") }
                    }
                    .foregroundColor(.red)

                    Text(.Setting.cleanupDownloadedDataBundleModeDesc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(.Setting.libraryStorage)
        }
    }

    private var annotationsSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { viewModel.useICloud },
                set: { viewModel.setICloud($0) }
            )) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.Setting.useCloudKit)
                        Text(.Setting.useCloudKitDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "icloud")
                }
            }
            .controlSize(.regular)
            .disabled(viewModel.isProcessingICloud)
            .accessibilityIdentifier("settings-component-cloud")
            .maayanotSettingsComponent(.cloud)

            #if os(iOS)
            if NotesSync.shared.isAvailable { NotesSyncSettingsRow() }
            if TextCorrections.shared.isAvailable {
                NavigationLink { MyCorrectionsView() } label: {
                    Label(MyCorrectionsView.title(StudyWorkspaceText(locale: .current)), icon: .suggestCorrection)
                }
                .accessibilityIdentifier("settings-my-corrections")
            }
            Button { MaayanotShortcutNote.chooseNotesApp(in: noteWindow.scene) } label: {
                Label(StudyWorkspaceText(locale: .current)("Choose Notes App", "בחירת אפליקציית ההערות"), icon: .noteElsewhere)
            }
            .accessibilityIdentifier("settings-notes-app")
            .background { MaayanotShortcutNoteAnchor(window: noteWindow).accessibilityHidden(true) }
            #endif

            Toggle(isOn: $viewModel.hideMissingBookAnnotations) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.Setting.hideMissingBookAnnotations)
                        Text(.Setting.hideMissingBookAnnotationsDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "eye.slash")
                }
            }
            .controlSize(.regular)
            .accessibilityIdentifier("settings-component-missing-books")
            .maayanotSettingsComponent(.annotations)

            #if os(macOS)
            if viewModel.useICloud {
                crossPlatformSyncToggle
            } else {
                PathRow(label: .Setting.currentPath, path: viewModel.annotationsPath, systemImage: "externaldrive")
            }
            HStack {
                chooseAnnotationsFolderButton
                resynchroniseButton
            }
            .padding(.top, 4)
            #else
            // Only the action that applies now; the original showed the other one disabled.
            if viewModel.useICloud {
                resynchroniseButton
            } else {
                PathRow(label: .Setting.currentPath, path: viewModel.annotationsPath, systemImage: "externaldrive")
                chooseAnnotationsFolderButton
            }
            #endif
        } header: {
            Text(MaayanotName.annotations.text)
        } footer: {
            #if os(iOS)
            if viewModel.useICloud { Text(.Setting.reSynchroniseAllDataDesc) }
            #endif
        }
    }

    private var crossPlatformSyncToggle: some View {
        Toggle(isOn: Binding(
            get: { viewModel.useCrossPlatformSync },
            set: { viewModel.setCrossPlatformSync($0) }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text(.Setting.crossPlatformSync)
                Text(.Setting.crossPlatformSyncDesc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .controlSize(.regular)
    }

    @ViewBuilder
    private var libraryButtons: some View {
        Button {
            viewModel.chooseLibraryFolder()
        } label: {
            Label { Text(.Setting.chooseLibraryFolder) } icon: { Image(systemName: "folder") }
        }
        .maayanotSettingsComponent(.storage)

        Button {
            viewModel.setBundleMode(true)
        } label: {
            Label { Text(.Setting.switchToBundleMode) } icon: { Image(systemName: "shippingbox") }
        }
        .disabled(viewModel.isBundleMode)
    }

    private var chooseAnnotationsFolderButton: some View {
        Button {
            viewModel.chooseAnnotationsFolder()
        } label: {
            Label { Text(.Setting.chooseAnnotationsFolder) } icon: { Image(systemName: "folder") }
        }
        .disabled(viewModel.useICloud)
    }

    private var resynchroniseButton: some View {
        Button {
            viewModel.resetCloudKitToken()
        } label: {
            Label { Text(.Setting.reSynchroniseAllData) } icon: { Image(systemName: "arrow.counterclockwise.icloud") }
        }
        // It fetches everything again and deletes nothing, so it is not shown as destructive.
        .disabled(!viewModel.useICloud)
    }

    @ViewBuilder
    private var collisionAlertButtons: some View {
        Button {
            viewModel.resolveCollision(.keepDestination)
        } label: {
            Text(.Setting.keepExistingDeleteOld)
        }
        Button(role: .destructive) {
            viewModel.resolveCollision(.overwriteDestination)
        } label: {
            Text(.Setting.overwriteExisting)
        }
        Button("Cancel", role: .cancel) {
            viewModel.resolveCollision(.ask) // used as cancel
        }
    }

    private var shouldShowUpdatesSection: Bool {
        #if os(macOS) && DIRECT_DISTRIBUTION
        // Jika build macOS & Direct Distribution, Toggle pertama PASTI ada
        return true
        #else
        // Jika build lain, tergantung pada runtime config ini
        return AppConfig.isUsingBundleMode
        #endif
    }

    private var updatesSection: some View {
        Section {
            #if os(macOS) && DIRECT_DISTRIBUTION
            Toggle(isOn: Binding(
                get: { viewModel.autoCheckAppUpdates },
                set: { viewModel.setAutoCheckAppUpdates($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(.Setting.applicationUpdate)
                    Text(.Setting.checkAtStart)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }.controlSize(.regular)
            #endif

            if AppConfig.isUsingBundleMode {
                Toggle(isOn: Binding(
                    get: { viewModel.enableAutoCoreVersionCheck },
                    set: { viewModel.setEnableAutoCoreVersionCheck($0) }
                )) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(.Setting.libraryUpdate)
                            Text(.Setting.semiAnnualCheck)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(.Setting.biAnnualRoutineCheckDesc)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                }
                .controlSize(.regular)
                .maayanotSettingsComponent(.updates)
            }
        } header: {
            Text(.Setting.updates)
        }
    }

    private var downloadsSection: some View {
        Section {
            HStack(spacing: 8) {
                Button {
                    viewModel.openFullLibraryDownload()
                } label: {
                    Label { Text(.Setting.downloadFullLibraryGoogleDrive) } icon: { Image(systemName: "icloud.and.arrow.down") }
                }
                .maayanotSettingsComponent(.downloads)
                #if os(macOS)
                Button {
                    viewModel.openSelectiveDownload()
                } label: {
                    Text(.Setting.downloadSelectiveLibrary)
                }
                #endif
            }
            Label {
                Text(.Setting.fullLibraryBrowserDesc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: "exclamationmark.circle")
                    .foregroundColor(.accentColor)
            }
        } header: {
            Text(.Setting.downloads)
        }
    }
}

// MARK: - Helpers

#if os(iOS)
/// The look of the original's one Settings form, shared by its pages.
private struct SettingsPageStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .formStyle(.grouped)
            .controlSize(.large)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            // The original's Settings switches take its orange, not the app's green.
            .toggleStyle(SwitchToggleStyle(tint: .header))
    }
}
#endif

private struct PathRow: View {
    let label: LocalizedStringResource
    let path: String
    let systemImage: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(path)
                    .font(.footnote)
                    .monospaced()
                    .textSelection(.enabled)
                    .foregroundStyle(path == "N/A" ? .tertiary : .primary)
            }
        } icon: {
            Image(systemName: systemImage)
        }
    }
}

// MARK: - Preview

#Preview {
    SettingsView()
}
