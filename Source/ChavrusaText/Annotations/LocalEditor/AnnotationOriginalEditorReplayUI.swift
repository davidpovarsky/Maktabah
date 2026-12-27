#if os(iOS) && canImport(AnytypeOriginalEditor)
import SwiftUI
@preconcurrency import Combine

/// Mounted in the existing scene workspace. Scanning is read-only and resumes
/// on foreground/store publications. Selecting the original account is an
/// explicit action; an app relaunch never reconstructs it from saved IDs.
@MainActor
struct AnnotationOriginalEditorReplayHost: ViewModifier {
    @Environment(\.exact9401Workspace) private var workspace
    @Environment(\.scenePhase) private var phase
    @State private var rows: [AnnotationExchangeReplayRow] = []
    @State private var scan: Task<Void, Never>?
    @State private var scanID = UUID()
    @State private var failed = false
    @State private var model: AnnotationOriginalEditorReplayPresentation?
    @State private var coordinator = AnnotationOriginalEditorReplayCoordinator.shared

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !rows.isEmpty || failed || coordinator.owner?.hasAccount == true
                    || coordinator.owner?.stage == .closeFailed {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(coordinator.owner?.hasAccount == true ? "Linked note sync is active" : "Linked notes are waiting", tableName: "OriginalAnnotationEditor")
                                .font(.subheadline.weight(.semibold))
                            if failed {
                                Text("The saved queue could not be read. Your notes remain saved.", tableName: "OriginalAnnotationEditor")
                            } else if rows.contains(where: \.requiresReview) {
                                Text("Some linked notes need review in their note editor. Other notes can continue syncing.", tableName: "OriginalAnnotationEditor")
                            } else if coordinator.owner?.hasAccount == true {
                                Text("Saved linked notes resume when the app is active and the connection returns.", tableName: "OriginalAnnotationEditor")
                            } else {
                                Text("Choose the original Anytype account to continue syncing saved notes, including closed notes.", tableName: "OriginalAnnotationEditor")
                            }
                        }.font(.caption)
                        Button { open() } label: {
                            Label {
                                Text("Continue note sync", tableName: "OriginalAnnotationEditor")
                            } icon: { Image(icon: .synchronizeLinked) }
                        }
                        .buttonStyle(.bordered)
                        .disabled(workspace == nil || model != nil || failed)
                        .accessibilityIdentifier("annotation-anytype-replay-open")
                        if failed {
                            Button { refresh() } label: { Label { Text("Retry", tableName: "OriginalAnnotationEditor") } icon: { Image(icon: .retry) } }
                        }
                    }
                    .padding(12)
                    .background(.regularMaterial)
                    .accessibilityIdentifier("annotation-anytype-pending-queue")
                }
            }
            .sheet(item: $model, onDismiss: { refresh() }) { model in
                AnnotationOriginalEditorReplayView(model: model)
                    .interactiveDismissDisabled()
            }
            .onAppear { refresh() }
            .onChange(of: phase) { _, next in
                if next == .active { refresh() }
                else { coordinator.refresh(foreground: false); scan?.cancel() }
            }
            .onChange(of: workspace?.mappingOwnershipSource.event) { _, event in
                if event?.phase == .available { refresh() }
                else { scan?.cancel(); rows = []; model?.close() }
            }
            .onReceive(AnnotationStore.shared.events.receive(on: DispatchQueue.main)) { _ in refresh() }
            .onDisappear { scan?.cancel(); model?.close() }
    }

    private func open() {
        guard phase == .active, let workspace, model == nil else { return }
        do { model = try coordinator.presentation(store: .shared, workspace: workspace) }
        catch { failed = true }
    }

    private func refresh() {
        coordinator.refresh(foreground: phase == .active)
        scan?.cancel()
        let generation = UUID(); scanID = generation
        guard phase == .active, workspace?.mappingOwnershipObservation()?.coverage == .liveNativeSetters else {
            rows = []; return
        }
        do {
            let connection = try AnnotationStore.shared.repository.captureLocalEditorConnection()
            scan = Task {
                do {
                    let found = try await Task.detached {
                        try AnnotationOriginalEditorReplayInventory.rows(connection: connection,
                            digest: AnnotationExchangePlatformDigest())
                    }.value
                    try Task.checkCancellation(); try connection.lifetime.requireCurrent()
                    guard scanID == generation else { return }
                    rows = found; failed = false
                } catch {
                    guard !Task.isCancelled, scanID == generation else { return }
                    failed = true
                }
            }
        } catch { failed = true }
    }
}

@MainActor
private struct AnnotationOriginalEditorReplayView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var model: AnnotationOriginalEditorReplayPresentation

    var body: some View {
        NavigationStack {
            Group {
                switch model.stage {
                case .opening, .running, .closing:
                    ProgressView { Text("Syncing saved linked notes…", tableName: "OriginalAnnotationEditor") }
                case .authenticating:
                    if let controller = model.controller {
                        AnnotationOriginalEditorProductionController(controller: controller)
                            .accessibilityIdentifier("annotation-anytype-replay-account")
                    }
                case .waiting:
                    Form {
                        LabeledContent {
                            Text(model.verifiedCount, format: .number)
                        } label: { Label { Text("Verified updates", tableName: "OriginalAnnotationEditor") } icon: { Image(icon: .done) } }
                        LabeledContent {
                            Text(model.reviewCount, format: .number)
                        } label: { Label { Text("Notes requiring review", tableName: "OriginalAnnotationEditor") } icon: { Image(icon: .differentVersions) } }
                        LabeledContent {
                            Text(model.retainedCount, format: .number)
                        } label: { Label { Text("Notes still waiting", tableName: "OriginalAnnotationEditor") } icon: { Image(icon: .waitingForSync) } }
                        Text("Pending notes remain saved. Open a note to review conflicting versions, or continue with its linked account.", tableName: "OriginalAnnotationEditor")
                        Button { dismiss() } label: { Label { Text("Done", tableName: "OriginalAnnotationEditor") } icon: { Image(icon: .selected) } }
                        if model.hasAccount {
                            Button { model.close() } label: {
                                Label {
                                    Text("Pause sync and close account", tableName: "OriginalAnnotationEditor")
                                } icon: { Image(icon: .pause) }
                            }
                        }
                    }
                case .closeFailed:
                    VStack(spacing: 16) {
                        Text("The original account could not finish closing. Retry before opening another editor.", tableName: "OriginalAnnotationEditor")
                        Button { model.close(retrying: true) } label: {
                            Label {
                                Text("Retry closing", tableName: "OriginalAnnotationEditor")
                            } icon: { Image(icon: .retry) }
                        }
                    }.padding()
                case .failed:
                    VStack(spacing: 16) {
                        Text("Sync could not finish. Pending notes and uncertain operations remain saved for review.", tableName: "OriginalAnnotationEditor")
                        if model.localStopNeedsRetry {
                            Button { Task { await model.begin(retryingLocalStop: true) } } label: {
                                Label {
                                    Text("Retry", tableName: "OriginalAnnotationEditor")
                                } icon: { Image(icon: .retry) }
                            }
                        }
                    }.padding()
                case .closed: Color.clear
                }
            }
            .navigationTitle(Text("Linked note sync", tableName: "OriginalAnnotationEditor"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if ![.closing, .closeFailed, .closed].contains(model.stage) {
                        if model.hasAccount {
                            Button { dismiss() } label: { Text("Continue in background", tableName: "OriginalAnnotationEditor") }
                        } else {
                            Button { model.close() } label: { Text("Close", tableName: "OriginalAnnotationEditor") }
                        }
                    }
                }
            }
            .task { await model.begin() }
            .onChange(of: model.stage) { _, stage in if stage == .closed { dismiss() } }
            .onChange(of: model.hasAccount) { _, selected in if selected { dismiss() } }
            .onDisappear { model.pickerDisappeared() }
        }
    }
}
#else
import SwiftUI

struct AnnotationOriginalEditorReplayHost: ViewModifier {
    func body(content: Content) -> some View { content }
}
#endif
