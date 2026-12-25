import SwiftUI
import UIKit
// The colours Xcode makes from the asset catalogue.
extension ShapeStyle where Self == Color {
    static var bgDark: Color { Color("bgDark") }
    static var bgGray: Color { Color("bgGray") }
    static var bgSepia: Color { Color("bgSepia") }
    static var bgSepiaDark: Color { Color("bgSepiaDark") }
    static var fontResize: Color { Color("fontResize") }
    static var headerColor: Color { Color("headerColor") }
    static var highlightBlue: Color { Color("highlightBlue") }
    static var highlightText: Color { Color("highlightText") }
    static var iosTint: Color { Color("iosTint") }
}
extension Color {
    static var bgDark: Color { Color("bgDark") }
    static var bgGray: Color { Color("bgGray") }
    static var bgSepia: Color { Color("bgSepia") }
    static var bgSepiaDark: Color { Color("bgSepiaDark") }
    static var fontResize: Color { Color("fontResize") }
    static var headerColor: Color { Color("headerColor") }
    static var highlightBlue: Color { Color("highlightBlue") }
    static var highlightText: Color { Color("highlightText") }
    static var iosTint: Color { Color("iosTint") }
}
extension UIColor {
    static var bgDark: UIColor { UIColor(named: "bgDark")! }
    static var bgGray: UIColor { UIColor(named: "bgGray")! }
    static var bgSepia: UIColor { UIColor(named: "bgSepia")! }
    static var bgSepiaDark: UIColor { UIColor(named: "bgSepiaDark")! }
    static var fontResize: UIColor { UIColor(named: "fontResize")! }
    static var headerColor: UIColor { UIColor(named: "headerColor")! }
    static var highlightBlue: UIColor { UIColor(named: "highlightBlue")! }
    static var highlightText: UIColor { UIColor(named: "highlightText")! }
    static var iosTint: UIColor { UIColor(named: "iosTint")! }
}
