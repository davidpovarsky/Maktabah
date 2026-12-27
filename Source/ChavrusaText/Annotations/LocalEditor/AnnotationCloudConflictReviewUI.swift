#if os(iOS)
import Foundation
import SwiftUI

/// The UI carries the exact opaque review snapshot back to its owner. It never
/// rebuilds authority from a receipt identifier or from the text preview.
enum AnnotationCloudConflictChoice: Sendable, Equatable {
    case keepLocal, acceptIncoming

    fileprivate var confirmationTitle: String {
        switch self {
        case .keepLocal: "Keep the version on this device?"
        case .acceptIncoming: "Use the received version?"
        }
    }

    fileprivate var confirmationMessage: String {
        switch self {
        case .keepLocal:
            "The version you reviewed on this device will remain the current note. The received version stays in the saved history."
        case .acceptIncoming:
            "The received version you reviewed will become the current note. The previous version stays in the saved history."
        }
    }
}

enum AnnotationCloudConflictKind: Sendable, Equatable {
    case rich, plain, deletion, unsupported
}

@MainActor
struct AnnotationCloudConflictReviewItem<Snapshot: Sendable>: Identifiable {
    let id: String
    let snapshot: Snapshot
    let kind: AnnotationCloudConflictKind
    let currentPreview: String?
    let incomingPreview: String?
    let canKeepLocal: Bool
    let canAcceptIncoming: Bool
}

/// A native review surface. The supplied owner must capture the original
/// account/profile lifetime and atomically compare the displayed snapshot on
/// resolution. A successful resolution and a later failed reload are distinct
/// states, so a refresh failure cannot invite repeating an already saved choice.
@MainActor
struct AnnotationCloudConflictReviewView<Snapshot: Sendable>: View {
    let load: @MainActor () async throws -> [AnnotationCloudConflictReviewItem<Snapshot>]
    let resolve: @MainActor (Snapshot, AnnotationCloudConflictChoice) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var rows: [AnnotationCloudConflictReviewItem<Snapshot>] = []
    @State private var refreshID = UUID()
    @State private var loading = true
    @State private var loaded = false
    @State private var loadFailed = false
    @State private var resolutionFailed = false
    @State private var savedOutcome: SavedOutcome?
    @State private var pending: Resolution?
    @State private var approved: Resolution?

    private struct Resolution: Identifiable {
        let id = UUID()
        let row: AnnotationCloudConflictReviewItem<Snapshot>
        let choice: AnnotationCloudConflictChoice

        var isDeletion: Bool { choice == .acceptIncoming && row.kind == .deletion }
        var confirmationTitle: String {
            isDeletion ? "Delete this note on this device?" : choice.confirmationTitle
        }
        var confirmationMessage: String {
            isDeletion
                ? "This removes the note from this device and keeps its saved content in history. Copies already saved in Anytype are kept."
                : choice.confirmationMessage
        }
        var confirmationButton: String {
            if isDeletion { return "Delete this note" }
            return choice == .keepLocal ? "Keep this version" : "Use received version"
        }
    }

    private enum SavedOutcome {
        case keptLocal, acceptedIncoming, acceptedDeletion

        var message: String {
            switch self {
            case .keptLocal: "The version on this device was kept."
            case .acceptedIncoming: "The received version was applied."
            case .acceptedDeletion: "The note was deleted. Its saved history and Anytype copies were kept."
            }
        }
    }

    private var busy: Bool { loading || approved != nil }
    private var canChoose: Bool { loaded && !busy && !loadFailed && !resolutionFailed }

    var body: some View {
        NavigationStack {
            Form {
                status
                ForEach(rows) { row in
                    review(row)
                }
                if loaded && rows.isEmpty && !loadFailed && approved == nil {
                    ContentUnavailableView {
                        Label {
                            Text("No iCloud conflicts to review", tableName: "OriginalAnnotationEditor")
                        } icon: {
                            Image(icon: .iCloudInOrder)
                        }
                    } description: {
                        Text("Any new conflict will remain saved until you review it.", tableName: "OriginalAnnotationEditor")
                    }
                    .accessibilityIdentifier("annotation-icloud-conflicts-empty")
                }
            }
            .navigationTitle(Text("iCloud note conflicts", tableName: "OriginalAnnotationEditor"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("annotation-icloud-conflict-review")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Text("Done", tableName: "OriginalAnnotationEditor")
                    }
                    .disabled(approved != nil)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { requestReload() } label: {
                        Label {
                            Text("Reload saved versions", tableName: "OriginalAnnotationEditor")
                        } icon: {
                            Image(icon: .retry)
                        }
                    }
                    .disabled(busy)
                    .accessibilityIdentifier("annotation-icloud-conflicts-reload")
                }
            }
            .interactiveDismissDisabled(approved != nil)
            .confirmationDialog(
                Text(LocalizedStringKey(pending?.confirmationTitle ?? "Review your choice"),
                     tableName: "OriginalAnnotationEditor"),
                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                titleVisibility: .visible,
                presenting: pending
            ) { resolution in
                Button(role: resolution.isDeletion ? .destructive : nil) {
                    // Retain the exact displayed token through confirmation.
                    // Reloading by row ID here could accept a different head.
                    approved = resolution
                    pending = nil
                } label: {
                    Text(LocalizedStringKey(resolution.confirmationButton),
                         tableName: "OriginalAnnotationEditor")
                }
                Button(role: .cancel) {} label: {
                    Text("Cancel", tableName: "OriginalAnnotationEditor")
                }
            } message: { resolution in
                Text(LocalizedStringKey(resolution.confirmationMessage),
                     tableName: "OriginalAnnotationEditor")
            }
            .task(id: refreshID) { await reload() }
            .task(id: approved?.id) {
                if let approved { await apply(approved) }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active, !busy, pending == nil { requestReload() }
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        if loading {
            Section {
                ProgressView {
                    Text("Loading saved versions…", tableName: "OriginalAnnotationEditor")
                }
            }
        } else if approved != nil {
            Section {
                ProgressView {
                    Text("Saving your choice…", tableName: "OriginalAnnotationEditor")
                }
            }
        }
        if let savedOutcome {
            Section {
                Label {
                    Text(LocalizedStringKey(savedOutcome.message),
                         tableName: "OriginalAnnotationEditor")
                } icon: {
                    Image(icon: .done)
                }
                .accessibilityIdentifier("annotation-icloud-conflict-saved")
            }
        }
        if loadFailed || resolutionFailed {
            Section {
                if resolutionFailed {
                    Text("This choice could not be confirmed. Reload the saved versions before choosing again.",
                         tableName: "OriginalAnnotationEditor")
                } else {
                    Text("The saved versions could not be loaded. Try again, or reopen the note if you changed accounts.",
                         tableName: "OriginalAnnotationEditor")
                }
                Button { requestReload() } label: {
                    Label {
                        Text("Reload saved versions", tableName: "OriginalAnnotationEditor")
                    } icon: { Image(icon: .retry) }
                }
                .disabled(busy)
            }
            .accessibilityIdentifier("annotation-icloud-conflict-error")
        }
    }

    @ViewBuilder
    private func review(_ row: AnnotationCloudConflictReviewItem<Snapshot>) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("On this device", tableName: "OriginalAnnotationEditor")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if let preview = row.currentPreview {
                    previewText(preview)
                } else {
                    Text("No current note is saved on this device.", tableName: "OriginalAnnotationEditor")
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("annotation-icloud-conflict-local-" + row.id)

            VStack(alignment: .leading, spacing: 8) {
                Text("Received from iCloud", tableName: "OriginalAnnotationEditor")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if row.kind == .deletion {
                    Text("This note was deleted on another device.", tableName: "OriginalAnnotationEditor")
                } else if let preview = row.incomingPreview {
                    previewText(preview)
                } else {
                    Text("This received version has no text preview.", tableName: "OriginalAnnotationEditor")
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("annotation-icloud-conflict-incoming-" + row.id)

            if row.kind == .unsupported {
                Text("This version uses a format this app cannot open. Its original content remains saved for review.",
                     tableName: "OriginalAnnotationEditor")
                    .foregroundStyle(.secondary)
            } else if !row.canAcceptIncoming {
                Text("This received change cannot be applied yet. Both saved versions remain available for review.",
                     tableName: "OriginalAnnotationEditor")
                    .foregroundStyle(.secondary)
            }

            Button { pending = .init(row: row, choice: .keepLocal) } label: {
                Label {
                    Text("Keep the version on this device", tableName: "OriginalAnnotationEditor")
                } icon: { Image(icon: .keepLocalVersion) }
            }
            .disabled(!canChoose || !row.canKeepLocal)
            .accessibilityIdentifier("annotation-icloud-conflict-keep-" + row.id)

            Button { pending = .init(row: row, choice: .acceptIncoming) } label: {
                Label {
                    Text(row.kind == .deletion ? "Apply received deletion" : "Use received version",
                         tableName: "OriginalAnnotationEditor")
                } icon: { Image(icon: row.kind == .deletion ? .delete : .receive) }
            }
            .disabled(!canChoose || !row.canAcceptIncoming)
            .accessibilityIdentifier("annotation-icloud-conflict-accept-" + row.id)
        } header: {
            Text("Review the saved versions", tableName: "OriginalAnnotationEditor")
        } footer: {
            Text("These are text previews. The original saved content is preserved when you choose a version.",
                 tableName: "OriginalAnnotationEditor")
        }
    }

    @ViewBuilder
    private func previewText(_ value: String) -> some View {
        if value.isEmpty {
            Text("No text in this preview", tableName: "OriginalAnnotationEditor")
                .foregroundStyle(.secondary)
        } else {
            // Bound only presentation. The opaque snapshot retains the full
            // version and its owner must never use this preview as note data.
            Text(String(value.prefix(1_200)))
                .textSelection(.enabled)
                .lineLimit(8)
                .multilineTextAlignment(.leading)
        }
    }

    private func requestReload() {
        guard approved == nil else { return }
        pending = nil
        loading = true
        refreshID = UUID()
    }

    private func reload() async {
        guard approved == nil else { return }
        loading = true
        do {
            let result = try await load()
            try Task.checkCancellation()
            rows = result
            loaded = true
            loadFailed = false
            resolutionFailed = false
            loading = false
        } catch {
            guard !Task.isCancelled else { return }
            loaded = true
            loadFailed = true
            loading = false
        }
    }

    private func apply(_ resolution: Resolution) async {
        guard approved?.id == resolution.id else { return }
        savedOutcome = nil
        resolutionFailed = false
        do {
            try await resolve(resolution.row.snapshot, resolution.choice)
            try Task.checkCancellation()
        } catch {
            guard !Task.isCancelled else { return }
            resolutionFailed = true
            approved = nil
            return
        }
        // Resolution already committed. A subsequent load has its own error
        // surface and must never report that the committed choice failed.
        savedOutcome = resolution.choice == .keepLocal ? .keptLocal
            : resolution.isDeletion ? .acceptedDeletion : .acceptedIncoming
        rows.removeAll { $0.id == resolution.row.id }
        approved = nil
        requestReload()
    }
}
#endif
