//
//  BootstrapView.swift
//  Maktabah-iOS
//
//  Created by Ghoys Mawahib on 03/05/26.
//

import SwiftUI
import UniformTypeIdentifiers

struct iOSBootstrapView: View {
    var libraryOnly = false
    @State private var bootstrapManager = iOSBootstrapManager()
    @State private var showingOtzariaImporter = false
    @State private var showWelcomeScreen = false

    var body: some View {
        Group {
            if bootstrapManager.isReady {
                iOSMainView(libraryOnly: libraryOnly)
            } else {
                ZStack {
                    Color.appBackground
                        .ignoresSafeArea()

                    if bootstrapManager.isChecking {
                        ProgressView {
                            Text(.Library.preparingLibrary)
                        }
                    } else if bootstrapManager.requiresInitialSourceSelection {
                        BootstrapSourceSelectionView { source in
                            bootstrapManager.selectInitialSource(source)
                        }
                        .padding()
                    } else if bootstrapManager.requiresSefariaConfirmation {
                        BootstrapSefariaConfirmationView(
                            onContinue: { bootstrapManager.confirmSefariaSelection() },
                            onBack: { bootstrapManager.returnFromSefariaConfirmation() }
                        )
                        .padding()
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                bootstrapManager.returnFromOtzariaConfiguration()
                            } label: {
                                Label(String(localized: "bootstrap.source.change"), systemImage: "chevron.backward")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.tint)

                            CoreDownloadProgressView(
                                state: bootstrapManager.coreDownloadState,
                                onDownload: { bootstrapManager.startDownload() },
                                onChooseFolder: { showingOtzariaImporter = true },
                                onQuit: { bootstrapManager.continueWithLibraryOnly() },
                                configuration: .otzaria,
                                onCancelDownload: { bootstrapManager.cancelManagedDownload() }
                            )
                        }
                        .frame(maxWidth: 400)
                        .padding()
                    }
                }
            }
        }
        .task {
            await bootstrapManager.prepareIfNeeded()
        }
        .onChange(of: bootstrapManager.isChecking && !bootstrapManager.isReady, initial: true) { _, checking in
            MaayanotOpening.shared.libraryChecking(checking)
        }
        .onReceive(NotificationCenter.default.publisher(for: .requireCoreDownload)) { notification in
            let isCancellable = notification.userInfo?["isCancellable"] as? Bool ?? false
            bootstrapManager.reloadLibrary(isCancellable: isCancellable)
        }
        .onReceive(NotificationCenter.default.publisher(for: .libraryBackendConfigurationRequested)) { notification in
            guard let backendID = notification.object as? BackendID else { return }
            bootstrapManager.configureBackend(backendID)
        }
        .fileImporter(
            isPresented: $showingOtzariaImporter,
            allowedContentTypes: [.database, .data, .item],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                bootstrapManager.installOtzariaDatabase(from: url)
            } else if case .failure = result {
                bootstrapManager.handleDatabaseImportFailure()
            }
        }
        .onChange(of: bootstrapManager.isReady) { oldValue, newValue in
            guard !libraryOnly, newValue else { return }
            if AppConfig.useICloud {
                CloudKitSyncManager.shared.fetchChanges()
            }
            // Not tied to iCloud. The app is ready only after the first-run
            // source chooser, so the news never covers it.
            if WelcomeScreenManager.shouldShow {
                showWelcomeScreen = true
            }
        }
        .sheet(isPresented: $showWelcomeScreen) {
            WelcomeScreenView(onDismiss: {
                WelcomeScreenManager.markAsPrompted()
                showWelcomeScreen = false
            })
            .interactiveDismissDisabled()
        }
        .overlay {
            if bootstrapManager.showCoreUpdateAlert {
                ZStack {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { }
                        .simultaneousGesture(DragGesture())

                    CoreUpdateAlertView(
                        newVersion: bootstrapManager.availableCoreVersion ?? "",
                        onUpdate: { bootstrapManager.performCoreUpdate() },
                        onDismiss: { bootstrapManager.showCoreUpdateAlert = false }
                    )
                    .zIndex(1)
                }
            }

            if bootstrapManager.isUpdating {
                iOSCoreUpdateProgressOverlayView(
                    state: bootstrapManager.coreDownloadState
                )
            }
        }
    }

    private func cancellation() {
        if bootstrapManager.isCancellable {
            bootstrapManager.cancelDownload()
        } else {
            ReusableFunc.showAlert(
                title: "core.modal.missingFiles.title".localized,
                message: "Database File Needed".localized
            )
        }
    }
}

/// The text of the first-run source screens. A bordered button writes its label in the tint, and `.secondary` in a paler
/// tint, which on the pale fill read at 2.6:1 and 1.7:1. The icons keep the tint.
enum BootstrapSourceText {
    static let title = UIColor.label
    /// `.secondaryLabel` is too pale on paper; the same quiet text the notes list uses.
    static let detail = UIColor.label.withAlphaComponent(0.7)
}

private struct BootstrapSefariaConfirmationView: View {
    let onContinue: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button(action: onBack) {
                Label(String(localized: "bootstrap.source.back"), systemImage: "chevron.backward")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)

            Label(MaayanotName.sefaria.text, systemImage: "cloud.fill")
                .font(.headline)
            Text(String(format: String(localized: "bootstrap.source.sefaria.confirmation"), MaayanotName.sefaria.text))
                .font(.callout)
                .foregroundStyle(Color(uiColor: BootstrapSourceText.detail))
            Button(String(format: String(localized: "bootstrap.source.sefaria.continue"), MaayanotName.sefaria.text), systemImage: "checkmark.circle", action: onContinue)
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.regularMaterial))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
        .frame(maxWidth: 400)
        .fixedSize(horizontal: false, vertical: true)
        .controlSize(.large)
    }
}

private struct BootstrapSourceSelectionView: View {
    let onSelect: (BackendID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [Color.accentColor.opacity(0.95), Color.accentColor.opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                    Image(systemName: "books.vertical.fill")
                        .foregroundStyle(.white)
                        .imageScale(.medium)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "bootstrap.source.title"))
                        .font(.headline)
                    Text(String(localized: "bootstrap.source.badge"))
                        .font(.caption2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.secondary.opacity(0.15)))
                        .foregroundStyle(Color(uiColor: BootstrapSourceText.detail))
                }
                Spacer(minLength: 0)
            }

            Text(String(localized: "bootstrap.source.message"))
                .font(.callout)
                .foregroundStyle(Color(uiColor: BootstrapSourceText.detail))

            VStack(spacing: 10) {
                sourceButton(
                    title: MaayanotName.otzaria.text,
                    detail: MaayanotName.otzaria.summary ?? "",
                    systemImage: "externaldrive.fill",
                    source: .otzaria
                )
                sourceButton(
                    title: MaayanotName.sefaria.text,
                    detail: MaayanotName.sefaria.summary ?? "",
                    systemImage: "cloud.fill",
                    source: .sefaria
                )
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.regularMaterial))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
        .frame(maxWidth: 400)
        .fixedSize(horizontal: false, vertical: true)
        .controlSize(.large)
    }

    private func sourceButton(
        title: String,
        detail: String,
        systemImage: String,
        source: BackendID
    ) -> some View {
        Button { onSelect(source) } label: {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color(uiColor: BootstrapSourceText.title))
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color(uiColor: BootstrapSourceText.detail))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
    }
}
