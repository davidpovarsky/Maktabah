#if os(iOS)
import HanlinMiniAppsBridge
import SwiftUI

/// The add-ons window, built from the app's own list components. The shared
/// store still owns the catalogue, preferences and requests.
@MainActor @Observable
final class MaayanotAddOnsModel {
    private(set) var items: [MiniAppCatalogItem] = []
    private(set) var preferences = MiniAppPreferences()
    private(set) var isLoading = true
    var errorMessage: String?
    @ObservationIgnored private let store: MiniAppBridgeStore

    init(store: MiniAppBridgeStore) { self.store = store }

    /// The companion app publishes the catalogue and runs what is chosen.
    static var companionURL: URL? { URL(string: MiniAppBridgeStore.urlScheme + "://") }
    static var isCompanionInstalled: Bool { companionURL.map(UIApplication.shared.canOpenURL) ?? false }

    /// Only add-ons that declare Maayanot. The companion publishes one list for every app, and the window and Settings
    /// both read it here. This decides what is listed, never what may run.
    nonisolated static func listed(_ catalog: [MiniAppCatalogItem]) -> [MiniAppCatalogItem] {
        catalog.filter { MiniAppCatalogHost.lists($0.hosts, in: .maayanot) }
    }

    func refresh() async {
        let store = store
        do {
            let loaded = try await Task.detached { (Self.listed(try store.loadCatalog()), try store.preferences()) }.value
            (items, preferences) = loaded
        } catch { errorMessage = error.localizedDescription }
        isLoading = false
    }

    func update(_ change: @escaping @Sendable (inout MiniAppPreferences) -> Void) {
        let store = store
        Task {
            do {
                preferences = try await Task.detached {
                    try store.updatePreferences(change)
                    return try store.preferences()
                }.value
            } catch { errorMessage = error.localizedDescription }
        }
    }

    func setFavorite(_ item: MiniAppCatalogItem, _ value: Bool) {
        let id = item.id
        update { $0.setFavorite(id, value) }
    }

    func setVisible(_ item: MiniAppCatalogItem, _ value: Bool) {
        let id = item.id
        update { $0.setVisible(id, value) }
    }

    func enqueue(_ request: MiniAppInvocation) async -> URL? {
        let store = store
        do { return try await Task.detached { try store.enqueue(request) }.value }
        catch { errorMessage = error.localizedDescription; return nil }
    }
}

struct MaayanotAddOnsSheet: View {
    let source: MiniAppSourceContext
    let inputs: [MiniAppContent]
    let selectedText: String
    let operation: MiniAppOperation
    let callbacks: MiniAppCallbacks
    let onOpen: (URL) -> Void
    @State private var model: MaayanotAddOnsModel
    @State private var isLaunching = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(store: MiniAppBridgeStore, source: MiniAppSourceContext, inputs: [MiniAppContent], selectedText: String,
         operation: MiniAppOperation, callbacks: MiniAppCallbacks, onOpen: @escaping (URL) -> Void) {
        self.source = source
        self.inputs = inputs
        self.selectedText = selectedText
        self.operation = operation
        self.callbacks = callbacks
        self.onOpen = onOpen
        _model = State(initialValue: MaayanotAddOnsModel(store: store))
    }

    private var available: [MiniAppCatalogItem] {
        model.preferences.orderedItems(model.items).filter { $0.accepts(inputs) }
    }
    private var favorites: [MiniAppCatalogItem] { available.filter { model.preferences.favorites.contains($0.id) } }
    private var others: [MiniAppCatalogItem] { available.filter { !model.preferences.favorites.contains($0.id) } }

    var body: some View {
        NavigationStack {
            ThemeList(isGrouped: true) {
                if !selectedText.isEmpty {
                    ThemeSection {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(selectedText).font(.body).lineLimit(3)
                            if let title = source.documentTitle {
                                Text(title).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                if !favorites.isEmpty {
                    ThemeSection(String(localized: .Library.favorites)) { rows(favorites) }
                }
                if !others.isEmpty {
                    ThemeSection(MaayanotName.addOns.text) { rows(others) }
                }
            }
            .overlay { placeholder }
            .navigationTitle(MaayanotName.addOns.text)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Done")) { dismiss() }
                        .accessibilityIdentifier("miniapps-picker-dismiss")
                }
                if !model.items.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { MaayanotAddOnsSettingsList(model: model) } label: {
                            Image(icon: .searchOptions)
                        }
                        .accessibilityLabel(String(localized: "Manage \(MaayanotName.addOns.text)"))
                        .accessibilityIdentifier("miniapps-more")
                    }
                }
            }
            .modifier(MaayanotAddOnsError(model: model))
        }
        .themeTint()
        .presentationBackground(Color.appBackground)
        .task { await model.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refresh() } }
        }
    }

    private func rows(_ items: [MiniAppCatalogItem]) -> some View {
        ForEach(items) { item in
            Button { launch(item) } label: { MaayanotAddOnRow(item: item, showsChevron: true) }
                .buttonStyle(.plain)
                .disabled(isLaunching)
                .accessibilityIdentifier("miniapps-launch-\(item.id)")
                .swipeActions(edge: .leading) { favoriteButton(item).tint(.yellow) }
                .contextMenu {
                    favoriteButton(item)
                    Button { model.setVisible(item, false) } label: {
                        Label(String(localized: "Hide"), icon: .hide)
                    }
                }
        }
    }

    private func favoriteButton(_ item: MiniAppCatalogItem) -> some View {
        let isFavorite = model.preferences.favorites.contains(item.id)
        return Button { model.setFavorite(item, !isFavorite) } label: {
            if isFavorite { Label(String(localized: "Remove Favorite"), icon: .removeFavorite) }
            else { Label(String(localized: "Add Favorite"), icon: .addFavorite) }
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if model.isLoading {
            ProgressView()
        } else if available.isEmpty {
            ContentUnavailableView {
                Label(String(localized: "No \(MaayanotName.addOns.text) Yet"), icon: .addOns)
            } description: {
                Text(MaayanotAddOnsModel.isCompanionInstalled
                    ? String(localized: "Open the companion app once, and its \(MaayanotName.addOns.text) will appear here.")
                    : String(localized: "\(MaayanotName.addOns.text) run in the \(MaayanotName.addOnsApp.text) app, which is not installed on this device."))
            } actions: {
                // Never offer a button that can only fail.
                if MaayanotAddOnsModel.isCompanionInstalled, let url = MaayanotAddOnsModel.companionURL {
                    Button(String(localized: "Open App"), icon: .openApp) { onOpen(url) }
                        .prominentButtonStyleIfAvailable()
                }
            }
            // Below the selected text, which stays visible.
            .padding(.top, selectedText.isEmpty ? 0 : 130)
        }
    }

    private func launch(_ item: MiniAppCatalogItem) {
        guard !isLaunching else { return }
        isLaunching = true
        let request = MiniAppInvocation(appID: item.id, actionID: item.actionID, source: source, inputs: inputs,
                                        operation: operation, callbacks: callbacks,
                                        opensInNewWindow: model.preferences.opensInNewWindow)
        Task {
            let url = await model.enqueue(request)
            isLaunching = false
            guard let url else { return }
            dismiss()
            onOpen(url)
        }
    }
}

private struct MaayanotAddOnRow: View {
    let item: MiniAppCatalogItem
    var showsChevron = false
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let image = item.iconData.flatMap(UIImage.init(data:)) {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Image(systemName: item.systemImage).font(.title3).foregroundStyle(.tint)
                }
            }
            .frame(width: 34, height: 34)
            .clipShape(.rect(cornerRadius: 8))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title(locale: locale)).font(.body)
                if let subtitle = item.subtitle(locale: locale), !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if showsChevron {
                Image(icon: .forward).font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .contentShape(.rect)
    }
}

/// Which add-ons appear, and in what order; shared by the window and Settings.
struct MaayanotAddOnsSettingsList: View {
    let model: MaayanotAddOnsModel

    private var favorites: [MiniAppCatalogItem] {
        model.preferences.orderedItems(model.items, includeHidden: true).filter { model.preferences.favorites.contains($0.id) }
    }

    var body: some View {
        ThemeList(isGrouped: true) {
            if !favorites.isEmpty {
                ThemeSection(String(localized: .Library.favorites)) {
                    ForEach(favorites) { MaayanotAddOnRow(item: $0) }
                        .onDelete { offsets in
                            let ids = Set(offsets.map { favorites[$0].id })
                            model.update { $0.favorites.removeAll(where: ids.contains) }
                        }
                        .onMove { offsets, destination in
                            var order = favorites.map(\.id)
                            order.move(fromOffsets: offsets, toOffset: destination)
                            let moved = order
                            model.update { $0.reorderFavorites(moved) }
                        }
                }
            }
            if !model.items.isEmpty {
                ThemeSection(String(localized: "Shown \(MaayanotName.addOns.text)")) {
                    ForEach(model.items) { item in
                        Toggle(isOn: Binding(get: { !model.preferences.hidden.contains(item.id) },
                                             set: { model.setVisible(item, $0) })) {
                            MaayanotAddOnRow(item: item)
                        }
                        .accessibilityIdentifier("miniapps-visible-\(item.id)")
                    }
                }
            }
            ThemeSection {
                Toggle(String(localized: "Open in a New Window"), icon: .openWindow,
                       isOn: Binding(get: { model.preferences.opensInNewWindow },
                                     set: { value in model.update { $0.opensInNewWindow = value } }))
                    .accessibilityIdentifier("miniapps-new-window")
            }
        }
        .navigationTitle(MaayanotName.addOns.text)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !favorites.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { EditButton().accessibilityIdentifier("miniapps-editor-edit") }
            }
        }
        .modifier(MaayanotAddOnsError(model: model))
        .task { await model.refresh() }
    }
}

private struct MaayanotAddOnsError: ViewModifier {
    let model: MaayanotAddOnsModel

    func body(content: Content) -> some View {
        content.alert(MaayanotName.addOns.text, isPresented: Binding(
            get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button(String(localized: "OK"), role: .cancel) {}
        } message: { Text(model.errorMessage ?? "") }
    }
}
#endif
