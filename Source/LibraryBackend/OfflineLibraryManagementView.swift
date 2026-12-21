#if canImport(SwiftUI)
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class OfflineLibraryManagementViewModel: ObservableObject {
    @Published var packages: [OfflinePackage] = []
    @Published var installed: Set<String> = []
    @Published var selected: Set<String> = []
    @Published var progress: OfflineInstallProgress?
    @Published var updateSummary: OfflineUpdateSummary?
    @Published var errorMessage: String?
    @Published var isWorking = false

    private var work: Task<Void, Never>?

    func load(force: Bool = false) {
        work?.cancel()
        work = Task {
            guard let provider = BackendCoordinator.shared.offlineProvider() else { return }
            do {
                packages = try await provider.packages(forceRefresh: force)
                installed = await provider.installedPackageIDs()
                selected = installed
                await LibraryOfflineAvailabilityController.shared.refresh()
            } catch { errorMessage = error.localizedDescription }
        }
    }

    func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    func apply() {
        work?.cancel()
        isWorking = true
        work = Task {
            guard let provider = BackendCoordinator.shared.offlineProvider() else { isWorking = false; return }
            do {
                selected = Set(OfflinePackageSelection.resolve(selected, from: packages).map(\.id))
                let removals = installed.subtracting(selected)
                if !removals.isEmpty { try await provider.remove(packageIDs: removals) }
                let additions = selected.subtracting(installed)
                if !additions.isEmpty {
                    try await provider.install(packageIDs: additions) { [weak self] update in
                        Task { @MainActor in self?.progress = update }
                    }
                }
                installed = await provider.installedPackageIDs()
                await LibraryOfflineAvailabilityController.shared.refresh()
            } catch is CancellationError {
                errorMessage = nil
            } catch { errorMessage = error.localizedDescription }
            isWorking = false
        }
    }

    func checkForUpdates() {
        work?.cancel()
        work = Task {
            guard let provider = BackendCoordinator.shared.offlineProvider() else { return }
            do { updateSummary = try await provider.availableUpdates() }
            catch { errorMessage = error.localizedDescription }
        }
    }

    func update() {
        work?.cancel()
        isWorking = true
        work = Task {
            guard let provider = BackendCoordinator.shared.offlineProvider() else { isWorking = false; return }
            do {
                try await provider.update { [weak self] update in
                    Task { @MainActor in self?.progress = update }
                }
                updateSummary = try await provider.availableUpdates()
                await LibraryOfflineAvailabilityController.shared.refresh()
            } catch is CancellationError {
                errorMessage = nil
            } catch { errorMessage = error.localizedDescription }
            isWorking = false
        }
    }

    #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
    func importEditions(_ result: Result<URL, Error>) {
        guard !isWorking else { return }
        guard case let .success(folder) = result else {
            if case let .failure(error) = result, (error as? CocoaError)?.code != .userCancelled {
                errorMessage = error.localizedDescription
            }
            return
        }
        guard folder.startAccessingSecurityScopedResource() else {
            errorMessage = CocoaError(.fileReadNoPermission).localizedDescription
            return
        }
        work?.cancel()
        progress = nil
        isWorking = true
        work = Task {
            defer {
                folder.stopAccessingSecurityScopedResource()
                isWorking = false
            }
            do {
                try await BackendComposition.importEditions(from: folder)
                await LibraryOfflineAvailabilityController.shared.refresh()
            } catch is CancellationError {
            } catch { errorMessage = error.localizedDescription }
        }
    }
    #endif

    func cancel() {
        work?.cancel()
        Task { await BackendCoordinator.shared.offlineProvider()?.cancelInstall() }
        isWorking = false
    }
}

struct OfflineLibraryManagementView: View {
    @StateObject private var model = OfflineLibraryManagementViewModel()

    #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
    @State private var choosingEdition = false
    #endif

    var body: some View {
        List {
            #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
            if BackendComposition.canImportEditions {
                Button(LibraryPresentationPolicy.prefersHebrew() ? "ייבוא ספרייה פרטית" : "Import Private Library") {
                    choosingEdition = true
                }
                .accessibilityIdentifier("offline-library-import-private")
                .disabled(model.isWorking)
            }
            #endif
            if let update = model.updateSummary, update.hasUpdates {
                Section("Updates") {
                    Text("\(update.changedWorkCount) downloaded works have updates.")
                    Button("Update Downloaded Library") { model.update() }
                        .disabled(model.isWorking)
                }
            }
            if let progress = model.progress, model.isWorking {
                Section("Progress") {
                    ProgressView(value: progress.totalBytes > 0
                        ? Double(progress.completedBytes) / Double(progress.totalBytes) : nil)
                    Text([progress.phase.rawValue.capitalized, progress.packageID].compactMap { $0 }.joined(separator: " — "))
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Cancel", role: .destructive) { model.cancel() }
                }
            }
            Section("Sefaria Packages") {
                ForEach(model.packages) { package in
                    Button { model.toggle(package.id) } label: {
                        HStack {
                            Image(systemName: model.selected.contains(package.id) ? "checkmark.circle.fill" : "circle")
                            VStack(alignment: .leading) {
                                Text(LibraryPresentationPolicy.workTitle(title: package.title, heTitle: package.heTitle))
                                Text(ByteCountFormatter.string(fromByteCount: package.compressedSize, countStyle: .file))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if model.installed.contains(package.id) { Text("Downloaded").font(.caption) }
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("Offline Library")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Apply") { model.apply() }.disabled(model.isWorking) }
            ToolbarItem(placement: .secondaryAction) {
                Button("Check for Updates") { model.checkForUpdates() }.disabled(model.isWorking)
            }
        }
        #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
        .fileImporter(isPresented: $choosingEdition, allowedContentTypes: [.folder]) { result in
            model.importEditions(result)
        }
        #endif
        .task {
            if !model.isWorking { model.load() }
        }

        .alert("Offline Library", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
    }
}
#endif
