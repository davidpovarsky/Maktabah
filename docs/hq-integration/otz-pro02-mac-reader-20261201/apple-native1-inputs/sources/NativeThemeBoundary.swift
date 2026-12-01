import AppKit
extension NSColor {
    static var header: NSColor { NSColor(named: "HeaderColor") ?? .textColor }
    static var highlightText: NSColor { NSColor(named: "HighlightText") ?? .systemYellow }
}
@MainActor enum ReusableFunc {
    static func showProgressWindow(_ view: NSView) {}
    static func closeProgressWindow(_ view: NSView) {}
}
