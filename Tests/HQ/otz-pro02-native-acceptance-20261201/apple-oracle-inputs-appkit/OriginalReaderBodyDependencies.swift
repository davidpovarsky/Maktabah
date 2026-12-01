import Foundation
enum ArabicFont: String, CaseIterable {
    case kfgqpcUthmanTahaNaskh = "KFGQPC Uthman Taha Naskh"
    case scheherazadeNew = "Scheherazade New"
    case lateef = "Lateef"
    case lateefBold = "Lateef Bold"
    case geezaPro = "Geeza Pro"
    case damascus = "Damascus"
    case alBayan = "Al Bayan Plain"
    case baghdad = "Baghdad"
    case nadeem = "Nadeem"

}

extension UserDefaults {
    var textViewFontName: String {
        get { string(forKey: TextViewKeys.fontName) ?? "KFGQPC Uthman Taha Naskh" }
        set { set(newValue, forKey: TextViewKeys.fontName) }
    }

    enum TextViewKeys {
        static let fontName = "textViewFontName"
    }
}

struct CleanedTextResult {
    let text: String
    let coloredRanges: [NSRange] // Range dalam string 'text'
}

