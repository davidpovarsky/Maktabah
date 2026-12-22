#if os(iOS)
import SwiftUI
import AI_Hanlin
import HanlinMiniAppsUI

/// Mounts the original catalog, package management and engine destinations.
/// Requires the full original composition, including HanlinMiniAppsUI exports.
@MainActor
struct OtzariaMiniAppsCatalogView: View {
    let session: OtzariaMiniAppsCatalogSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let services = session.services, !session.isRetired {
                HanlinMiniAppsLibrary(services: services)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { closeButton }
                    }
            } else if !session.isRetired {
                NavigationStack {
                    ProgressView()
                        .accessibilityLabel(MaayanotName.addOns.text)
                        .navigationTitle(MaayanotName.addOns.text)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { closeButton }
                        }
                }
            }
        }
        .task { await session.prepare() }
        .onChange(of: session.isRetired) { _, retired in if retired { dismiss() } }
        .onAppear { if session.isRetired { dismiss() } }
        .accessibilityIdentifier("otzaria-miniapps-catalog")
        .maayanotHanlinColors()
    }

    private var closeButton: some View {
        Button(String(localized: "Close")) {
            session.retire()
            dismiss()
        }
        .accessibilityIdentifier("otzaria-miniapps-catalog-close")
    }
}
#endif
