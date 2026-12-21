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
    @Environment(\.maktabahNativeRoutingSession) private var nativeRoutingSession
    @Environment(\.otzariaHanlinBridgeScene) private var hanlinBridgeScene
    #endif

    /// Bundle mode, library folder, full download and version checks manage the
    /// original Maktabah library. Otzaria shares its data path, not its files.
    private var hasMaktabahLibrary: Bool {
        MaktabahBookUpdateSafety.supportsLegacyUpdates(backendCoordinator.activeBackendID)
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
            if hasMaktabahLibrary {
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
                            MaktabahNativeSettingsComponents.originalOverlayWillChange(nativeRoutingSession)
                            showFtsMigrationOverlay = true
                            #endif
                        } label: {
                            Text(ftsManager.isOptimizationOnly
                                ? .ftsOptimizationNowCountBtn(ftsManager.totalArchivesToMigrate)
                                : .ftsMigrationUpdateIndexBtn(ftsManager.totalArchivesToMigrate))
                        }
                    }
                }
                .padding(.vertical, 4)
                .maktabahSettingsComponent(.searchIndex)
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
            if hasMaktabahLibrary {
                databaseModeSection
                searchIndexSection
                libraryStorageSection
            }
            annotationsSection
            searchSection
            if hasMaktabahLibrary {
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
            if hasMaktabahLibrary {
                databaseModeSection
                    .listRowBackground(Color.appCellBackground)
                searchIndexSection
                    .listRowBackground(Color.appCellBackground)
                libraryStorageSection
                    .listRowBackground(Color.appCellBackground)
            }
            annotationsSection
                .listRowBackground(Color.appCellBackground)
            searchSection
                .listRowBackground(Color.appCellBackground)
            appearanceSection
                .listRowBackground(Color.appCellBackground)
            MaayanotHanlinLauncherSettingsSection()
                .listRowBackground(Color.appCellBackground)
            if let hanlinBridgeScene {
                Section {
                    NavigationLink {
                        OtzariaHanlinBridgeSettingsProjection(scene: hanlinBridgeScene)
                    } label: {
                        Label(MaayanotName.hanlin.text, systemImage: "sparkles")
                    }
                    .accessibilityIdentifier("settings-hanlin-bridge")
                }
                .listRowBackground(Color.appCellBackground)
            }
            Section {
                NavigationLink {
                    OtzariaMiniAppsPreferences()
                } label: {
                    Label(MaayanotName.addOns.text, systemImage: "square.grid.2x2")
                }
                .accessibilityIdentifier("settings-miniapps-preferences")
                .maktabahSettingsComponent(.miniApps)
            }
            .listRowBackground(Color.appCellBackground)
            zayitCreditsSection
                .listRowBackground(Color.appCellBackground)

            if hasMaktabahLibrary,
               AppConfig.isUsingBundleMode,
               viewModel.hasPendingVacuum || viewModel.isVacuuming
            {
                optimizationSection
                    .listRowBackground(Color.appCellBackground)
            }

            if hasMaktabahLibrary, shouldShowUpdatesSection {
                updatesSection
                    .listRowBackground(Color.appCellBackground)
            }

            if hasMaktabahLibrary {
                downloadsSection
                    .listRowBackground(Color.appCellBackground)
            }
        }
        .formStyle(.grouped)
        .controlSize(.large)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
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
                        MaktabahNativeSettingsComponents.originalOverlayWillChange(nativeRoutingSession)
                        showFtsMigrationOverlay = false
                    },
                    onUpdate: {
                        try await ftsManager.performMigration()
                        await MainActor.run {
                            MaktabahNativeSettingsComponents.originalOverlayWillChange(nativeRoutingSession)
                            showFtsMigrationOverlay = false
                        }
                    }
                )
                .zIndex(11)
                .transition(.opacity.combined(with: .scale))
            }
        }
        .animation(.easeInOut, value: showFtsMigrationOverlay)
        .modifier(MaktabahNativeComponentContainer(
            owner: nativeRoutingSession?.componentOwner(for: MaktabahNativeSettingsComponents.destination),
            blocked: { showFtsMigrationOverlay || viewModel.showCollisionAlert },
            reveal: { anchor in proxy.scrollTo(anchor.rawValue, anchor: .center) }
        ))
        }
    }

    private var appearanceSection: some View {
        Section {
            Toggle(isOn: $viewModel.useDefaultTheme) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(.Setting.useSystemTheme)
                    Text(.Setting.useSystemThemeDesc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .controlSize(.regular)
            .accessibilityIdentifier("settings-component-appearance")
            .maktabahSettingsComponent(.appearance)
        } header: {
            Text(.Setting.appearance)
        }
    }

    private var zayitCreditsSection: some View {
        Section(MaayanotName.search.text) {
            NavigationLink(MaayanotName.searchData.text) {
                SearchDataView()
            }
            .accessibilityIdentifier("settings-component-search-data")
            .maktabahSettingsComponent(.searchData)
            NavigationLink("\(MaayanotName.zayit.text) Search Credits") {
                ZayitSearchAttributionView()
            }
            .maktabahSettingsComponent(.searchCredits)
        }
    }

    private var optimizationSection: some View {
        Section {
            Button(action: {
                viewModel.runVacuum()
            }) {
                HStack {
                    Text(.Setting.optimizeDatabase)
                    if viewModel.isVacuuming {
                        Spacer()
                        ProgressView()
                            .controlSize(.regular)
                    }
                }
            }
            .disabled(viewModel.isVacuuming)
            .maktabahSettingsComponent(.optimization)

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
        Section("Library Source") {
            Picker("Source", selection: Binding(
                get: { backendCoordinator.activeBackendID },
                set: { requestedBackend in
                    guard !backendCoordinator.isTransitioning else { return }
                    guard requestedBackend != backendCoordinator.activeBackendID else { return }
                    #if os(iOS)
                    if requestedBackend == .otzaria, !OtzariaMaktabahBridge.shared.isEnabled {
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
            }
            .accessibilityIdentifier("settings-library-source-picker")
            .maktabahSettingsComponent(.backend)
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

            Text(backendCoordinator.activeBackendID.maayanotName.summary ?? backendCoordinator.activeSourceDescription)
                .font(.caption)
                .foregroundStyle(.secondary)

            #if os(iOS)
            if backendCoordinator.activeBackendID == .otzaria {
                NavigationLink("otzaria.update.title") {
                    OtzariaLibraryUpdateView()
                }
                .accessibilityIdentifier("settings-otzaria-library-updates")
                .disabled(backendCoordinator.isTransitioning)
            }
            #endif

            if backendCoordinator.activeCapabilities.contains(.offlineLibrary),
               backendCoordinator.offlineProvider() != nil {
                NavigationLink("Manage Offline Library") {
                    OfflineLibraryManagementView()
                }
                .maktabahSettingsComponent(.offline)
            }
        }
    }

    private var databaseModeSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { viewModel.isBundleMode },
                set: { viewModel.setBundleMode($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(.Setting.bundleMode)
                    Text(.Setting.bundleModeDesc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }.controlSize(.regular)
            .maktabahSettingsComponent(.databaseMode)
        } header: {
            Text(.Setting.databaseMode)
        }
    }

    private var searchSection: some View {
        Section {
            Toggle(isOn: $viewModel.recordSearchHistory) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(.Setting.readingHistory)
                    Text(.Setting.readingHistoryDesc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .controlSize(.regular)
            .accessibilityIdentifier("settings-component-history")
            .maktabahSettingsComponent(.history)
        } header: {
            Text(.Setting.history)
        }
    }

    private var libraryStorageSection: some View {
        Section {
            if !viewModel.isBundleMode {
                PathRow(label: .Setting.databaseFiles, path: viewModel.databaseFilesPath)
                PathRow(label: .Setting.archiveFiles, path: viewModel.archiveFilesPath)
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
                        Text(.Setting.cleanupDownloadedDataBundleMode)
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
            #if !MAKTABAH_EXTENSION
            AnnotationEditorSettingsRows()
            #endif

            #if os(iOS)
            NavigationLink {
                AnnotationBackfillView()
            } label: {
                Text("Prepare existing notes", tableName: "AnnotationBackfill")
            }
            .accessibilityIdentifier("annotation-backfill-settings")
            #endif

            Toggle(isOn: $viewModel.hideMissingBookAnnotations) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(.Setting.hideMissingBookAnnotations)
                    Text(.Setting.hideMissingBookAnnotationsDesc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .controlSize(.regular)
            .maktabahSettingsComponent(.annotations)

            Toggle(isOn: Binding(
                get: { viewModel.useICloud },
                set: { viewModel.setICloud($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(.Setting.useCloudKit)
                    Text(.Setting.useCloudKitDesc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .controlSize(.regular)
            .disabled(viewModel.isProcessingICloud)
            .maktabahSettingsComponent(.cloud)

            if viewModel.useICloud {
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

                #if DEBUG
                TextField(String(localized: .Setting.debugWorkerURL), text: Binding(
                    get: { viewModel.customWorkerURL },
                    set: { viewModel.setCustomWorkerURL($0) }
                ))
                .font(.caption)
                .controlSize(.regular)
                #endif
            }

            if !viewModel.useICloud {
                PathRow(label: .Setting.currentPath, path: viewModel.annotationsPath)
            }

            #if os(macOS)
            HStack { actionButtons }
                .padding(.top, 4)
            #else
            actionButtons
            #endif
        } header: {
            Text(.Setting.annotationsAndSearchResults)
        }
    }

    @ViewBuilder
    private var libraryButtons: some View {
        Button {
            viewModel.chooseLibraryFolder()
        } label: {
            Text(.Setting.chooseLibraryFolder)
        }
        .maktabahSettingsComponent(.storage)

        Button {
            viewModel.setBundleMode(true)
        } label: {
            Text(.Setting.switchToBundleMode)
        }
        .disabled(viewModel.isBundleMode)
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button {
            viewModel.chooseAnnotationsFolder()
        } label: {
            Text(.Setting.chooseAnnotationsFolder)
        }
        .disabled(viewModel.useICloud)

        Button {
            viewModel.resetCloudKitToken()
        } label: {
            Text(.Setting.reSynchroniseAllData)
        }
        .foregroundColor(.red)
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.Setting.libraryUpdate)
                        Text(.Setting.semiAnnualCheck)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(.Setting.biAnnualRoutineCheckDesc)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .controlSize(.regular)
                .maktabahSettingsComponent(.updates)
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
                    Text(.Setting.downloadFullLibraryGoogleDrive)
                }
                .maktabahSettingsComponent(.downloads)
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

private struct PathRow: View {
    let label: LocalizedStringResource
    let path: String

    var body: some View {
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
    }
}

// MARK: - Preview

#Preview {
    SettingsView()
}
