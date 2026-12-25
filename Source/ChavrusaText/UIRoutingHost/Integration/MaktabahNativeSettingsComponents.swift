import SwiftUI
#if os(iOS)
import OtzariaUIRouting
#endif

/// Fixed original controls. Revealing these never activates their action or
/// changes the setting value. Conditional controls keep their original rules.
enum MaayanotSettingsComponent: String, CaseIterable {
    case backend, offline, databaseMode, history, storage, annotations, cloud
    case appearance, searchData, searchCredits, searchIndex, optimization, updates, downloads, miniApps
    var anchorString: String { "native.settings." + rawValue }
}

#if os(iOS)
@MainActor enum MaktabahNativeSettingsComponents {
    static let destination = UIDestinationID(rawValue: "native.settings")!
    static let descriptors = MaayanotSettingsComponent.allCases.map { component in
        MaayanotNativeComponentDescriptor(anchor: UIDestinationID(rawValue: component.anchorString)!,
                                          title: title(component))
    }
    static func title(_ component: MaayanotSettingsComponent) -> String {
        switch component {
        case .backend: "Library Source".localized
        case .offline: "Manage Offline Library".localized
        case .databaseMode: String(localized: .Setting.databaseMode)
        case .history: String(localized: .Setting.history)
        case .storage: String(localized: .Setting.libraryStorage)
        case .annotations: String(localized: .Setting.annotationsAndSearchResults)
        case .cloud: String(localized: .Setting.useCloudKit)
        case .appearance: String(localized: .Setting.appearance)
        case .searchData: MaayanotName.searchData.text
        case .searchCredits: String(localized: "\(MaayanotName.zayit.text) Search Credits")
        case .searchIndex: String(localized: .Setting.searchIndex)
        case .optimization: String(localized: .Setting.optimization)
        case .updates: String(localized: .Setting.updates)
        case .downloads: String(localized: .Setting.downloads)
        case .miniApps: MaayanotName.addOns.text
        }
    }
    static func makeOwner() -> MaayanotNativeComponentOwner {
        .init(destination: destination, presentation: .sheet, descriptors: descriptors, available: { anchor in
            guard let component = MaayanotSettingsComponent.allCases.first(where: { $0.anchorString == anchor.rawValue }) else { return false }
            let backend = BackendCoordinator.shared, model = SettingsViewModel.shared
            guard !backend.isTransitioning, !model.showCollisionAlert else { return false }
            // Same condition as the sections in SettingsView.
            let hasMaayanotLibrary = MaktabahBookUpdateSafety.supportsLegacyUpdates(backend.activeBackendID)
            switch component {
            case .offline:
                return backend.activeCapabilities.contains(.offlineLibrary) && backend.offlineProvider() != nil
            case .databaseMode, .storage, .downloads:
                return hasMaayanotLibrary
            case .searchIndex:
                return hasMaayanotLibrary && FtsMigrationManager.shared.needsMigration
            case .optimization:
                return hasMaayanotLibrary && AppConfig.isUsingBundleMode
                    && (model.hasPendingVacuum || model.isVacuuming)
            case .updates:
                return hasMaayanotLibrary && AppConfig.isUsingBundleMode
            default: return true
            }
        }, captureSourceWithObservations: { anchor in
            guard let component = MaayanotSettingsComponent.allCases.first(where: { $0.anchorString == anchor.rawValue }) else {
                throw UIRouteError(.unavailable, "native_settings_component_unavailable")
            }
            let model = SettingsViewModel.shared, migration = FtsMigrationManager.shared
            let bundleMode = AppConfig.isUsingBundleMode
            let observation = MaayanotNativeComponentSourceObservation {
                _ = model.showCollisionAlert
                _ = model.isBundleMode
                switch component {
                case .appearance: _ = model.useDefaultTheme
                case .history: _ = model.recordSearchHistory
                case .annotations: _ = model.hideMissingBookAnnotations
                case .cloud:
                    _ = model.useICloud; _ = model.isProcessingICloud
                case .storage:
                    _ = model.databaseFilesPath; _ = model.archiveFilesPath
                case .optimization:
                    _ = model.hasPendingVacuum; _ = model.isVacuuming
                case .updates: _ = model.enableAutoCoreVersionCheck
                case .searchIndex:
                    _ = migration.needsMigration; _ = migration.isMigrating
                    _ = migration.isCancelled; _ = migration.isOptimizationOnly
                    _ = migration.totalArchivesToMigrate
                default: break
                }
            }
            let validate: @MainActor () throws -> Void = { [weak model, weak migration] in
                try observation.validate()
                guard let model, let migration,
                      SettingsViewModel.shared === model, FtsMigrationManager.shared === migration,
                      !model.showCollisionAlert, AppConfig.isUsingBundleMode == bundleMode else {
                    throw UIRouteError(.staleState, "native_settings_component_source_changed")
                }
            }
            return (validate, [observation.retainedClaimObservation])
        })
    }

    /// Called synchronously by the original overlay setters. SwiftUI @State is
    /// not claimed as an Observation source and an onChange callback can coalesce
    /// a complete open/close cycle while a retained request is suspended.
    static func originalOverlayWillChange(_ session: MaktabahNativeSceneSession?) {
        session?.componentOwner(for: destination)?.retirePresentation()
    }
}

private struct MaayanotNativeSettingsComponentMarker: ViewModifier {
    let component: MaayanotSettingsComponent
    @Environment(\.maayanotNativeRoutingSession) private var session
    func body(content: Content) -> some View {
        content.id(component.anchorString).background {
            if let owner = session?.componentOwner(for: MaktabahNativeSettingsComponents.destination),
               let anchor = UIDestinationID(rawValue: component.anchorString) {
                MaayanotNativeComponentWitness(anchor: anchor, owner: owner)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
#endif

extension View {
    @ViewBuilder func maktabahSettingsComponent(_ component: MaayanotSettingsComponent) -> some View {
        #if os(iOS)
        modifier(MaayanotNativeSettingsComponentMarker(component: component))
        #else
        self
        #endif
    }
}
