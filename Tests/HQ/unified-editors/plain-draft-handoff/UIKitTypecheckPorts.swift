import Foundation
import UIKit
struct Annotation {
    enum Kind { case underline, highlight }
    var id: Int64?
    var ckRecordId: String?
    var note: String?
    var colorHex: String
    var type: Kind
    var tags: [String]
}
extension UIColor {
    // Formatting helper is a typecheck boundary only; no color conversion test.
    func hexString() -> String { "#000000" }
}
