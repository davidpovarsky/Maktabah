import SwiftUI

/// Refreshes the original display owner for a reused system-extension process.
@MainActor
enum MaktabahSystemAppearance {
    private static var registeredFonts = false

    static func prepare() {
        MaktabahSystemDefaults.applyPresentationToExtensionDefaults()
        if !registeredFonts {
            ArabicFont.registerCustomFonts()
            registeredFonts = true
        }
        TextViewState.shared.reloadStoredPreferences()
    }
}
