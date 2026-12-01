import Foundation
extension UserDefaults {
    var textViewFontName: String {
        get { string(forKey: TextViewKeys.fontName) ?? "KFGQPC Uthman Taha Naskh" }
        set { set(newValue, forKey: TextViewKeys.fontName) }
    }
    enum TextViewKeys { static let fontName = "textViewFontName" }
}
