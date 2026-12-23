#if os(iOS)
import SwiftUI

// PROPOSAL ONLY, on the branch of the three icon styles. Not for the app's branch
// before the owner chooses.
//
// The files of the original Maktabah name Apple's symbols themselves. Inside this
// app, the initialisers below take the place of SwiftUI's and UIKit's own with the
// same form, so those files show our drawings without a change to any of them. With
// no style chosen, or no drawing for a symbol, the symbol is Apple's as before.

extension MaayanotIconStyle {
    /// Our drawing for a symbol that the original files name.
    static func drawing(replacing symbol: String) -> String? {
        guard let current, let drawing = replacements[symbol] else { return nil }
        return "\(current.rawValue).\(drawing)"
    }

    private static let replacements = [
        "books.vertical": "library", "books.vertical.fill": "library",
        "book.closed": "book", "book.closed.fill": "book", "book.fill": "book",
        "book": "openBook", "book.pages": "openBook", "book.pages.fill": "openBook",
        "list.bullet": "contents", "magnifyingglass": "search",
        "note.text": "note", "quote.closing": "note", "square.and.pencil": "addNote",
        "clock": "history", "clock.fill": "history", "clock.arrow.circlepath": "history",
        "bookmark": "bookmark", "person.crop.circle": "profile", "gear": "settings", "gearshape": "settings",
        "square.and.arrow.up": "share", "square.grid.2x2": "addOns", "sparkles": "navon",
    ]
}

extension Image {
    init(systemName: String) {
        if let drawing = MaayanotIconStyle.drawing(replacing: systemName) { self.init(drawing) }
        // The form with a value is SwiftUI's own; without it this would call itself.
        else { self.init(systemName: systemName, variableValue: nil) }
    }
}

extension Label where Title == Text, Icon == Image {
    init(_ title: LocalizedStringKey, systemImage: String) {
        self.init { Text(title) } icon: { Image(systemName: systemImage) }
    }

    @_disfavoredOverload
    init(_ title: LocalizedStringResource, systemImage: String) {
        self.init { Text(title) } icon: { Image(systemName: systemImage) }
    }

    @_disfavoredOverload
    init(_ title: some StringProtocol, systemImage: String) {
        self.init { Text(title) } icon: { Image(systemName: systemImage) }
    }
}

extension Tab where Value: Hashable, Label == DefaultTabLabel, Content: View {
    init(_ title: some StringProtocol, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        if let drawing = MaayanotIconStyle.drawing(replacing: systemImage) {
            self.init(title, image: drawing, value: value, content: content)
        } else {
            self.init(LocalizedStringKey(String(title)), systemImage: systemImage, value: value, content: content)
        }
    }
}

extension UIImage {
    convenience init?(systemName: String) {
        if let drawing = MaayanotIconStyle.drawing(replacing: systemName) { self.init(named: drawing) }
        else { self.init(systemName: systemName, withConfiguration: nil) }
    }
}
#endif
