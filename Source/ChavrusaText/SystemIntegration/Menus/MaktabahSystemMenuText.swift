#if os(iOS)
import Foundation

/// The native system supplies direction, typography and menu layout. Content
/// titles continue to use the app's original LibraryPresentationPolicy.
enum MaktabahSystemMenuText {
    static func string(_ key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: key, table: "SystemMenus")
    }

    static func range(_ bounds: Range<Int>) -> String {
        String(format: string("Items %1$@–%2$@"), locale: Locale.current,
               LibraryPresentationPolicy.localizedNumber(bounds.lowerBound + 1),
               LibraryPresentationPolicy.localizedNumber(bounds.upperBound))
    }
}
#endif
