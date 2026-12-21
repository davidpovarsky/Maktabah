//
//  ArabicFont.swift
//  maktab
//
//  Created by MacBook on 16/12/25.
//

import Foundation
import OSLog
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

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

    static func registerSingleFont(name: String, extension fileExtension: String) {
        guard let fontURL = Bundle.main.url(forResource: name, withExtension: fileExtension, subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: name, withExtension: fileExtension)
        else {
            return
        }

        var error: Unmanaged<CFError>?
        if !CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, &error) {
            if let error = error?.takeRetainedValue() {
                Logger.app.error("Error registering font \(name).\(fileExtension, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
    }

    static func registerWidgetFonts() {
        registerSingleFont(name: "NotoNaskhArabic-Medium", extension: "ttf")
    }

    static func registerCustomFonts() {
        #if os(iOS)
        HebrewFont.files.forEach { registerSingleFont(name: $0, extension: "ttf") }
        #endif
        let fontFiles = [
            "UthmanTN1-Ver10.otf",
            "Lateef-Regular.ttf",
            "Lateef-Bold.ttf",
            "ScheherazadeNew-Regular.ttf",
            "NotoNaskhArabic-Medium.ttf",
        ]

        for fontFile in fontFiles {
            // Buat URL sementara dari String
            let tempURL = URL(fileURLWithPath: fontFile)

            // Ambil nama tanpa ekstensi dan ekstensinya
            let fileNameWithoutExtension = tempURL.deletingPathExtension().lastPathComponent
            let fileExtension = tempURL.pathExtension

            let fontURL = Bundle.main.url(forResource: fileNameWithoutExtension,
                                          withExtension: fileExtension,
                                          subdirectory: "Fonts")
                ?? Bundle.main.url(forResource: fileNameWithoutExtension,
                                   withExtension: fileExtension)

            guard let fontURL else {
                Logger.app.error("Font file tidak ditemukan: \(fontFile, privacy: .public)")
                continue
            }

            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, &error) {
                if let error = error?.takeRetainedValue() {
                    Logger.app.error("Error registering font \(fontFile, privacy: .public): \(String(describing: error), privacy: .public)")
                } else {
                    Logger.app.error("Error registering font: \(fontFile, privacy: .public)")
                }
            } else {
                Logger.app.debug("Font berhasil diregister: \(fontFile, privacy: .public)")
            }
        }
    }
}

#if os(iOS)
/// Bundled Hebrew faces (SIL Open Font License; licences ship beside the files).
/// They join the original Arabic faces and never replace one the reader chose.
enum HebrewFont: String, CaseIterable, Identifiable {
    /// The only bundled book face with both vowels and cantillation marks.
    case notoSerif = "Noto Serif Hebrew"
    /// Narrow and light: the classic face of commentary columns.
    case frankRuhl = "Frank Ruhl Libre"
    case david = "David Libre"
    case rashi = "Noto Rashi Hebrew"

    static let files = ["NotoSerifHebrew", "FrankRuhlLibre", "DavidLibre-Regular", "DavidLibre-Bold", "NotoRashiHebrew"]
    static let source = HebrewFont.notoSerif
    static let commentary = HebrewFont.frankRuhl

    var id: String { rawValue }

    static func title(for name: String, hebrew: Bool) -> String {
        guard hebrew, let font = HebrewFont(rawValue: name) else { return name }
        switch font {
        case .notoSerif: return "נוטו סריף (ניקוד וטעמים)"
        case .frankRuhl: return "פרנק ריהל"
        case .david: return "דוד"
        case .rashi: return "כתב רש״י"
        }
    }

    /// Any reader font by name. Letters the face lacks (Hebrew in an Arabic
    /// face, cantillation in a Hebrew one) come from the bundled source face
    /// instead of whichever system font happens to have them.
    static func font(named name: String, size: CGFloat, weight: CGFloat? = nil) -> UIFont {
        let key = "\(name)|\(size)|\(weight ?? 0)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let face = name == david.rawValue && (weight ?? 0) >= 600 ? "DavidLibre-Bold" : name
        let base = UIFont(name: face, size: size) ?? .systemFont(ofSize: size)
        var attributes: [UIFontDescriptor.AttributeName: Any] = [
            .cascadeList: [UIFontDescriptor(fontAttributes: [.family: source.rawValue])]
        ]
        // "wght": these three files are variable; David ships as separate faces.
        if let weight, let bundled = HebrewFont(rawValue: name), bundled != .david {
            attributes[UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)] = [0x7767_6874: weight]
        }
        let font = UIFont(descriptor: base.fontDescriptor.addingAttributes(attributes), size: size)
        cache.setObject(font, forKey: key)
        return font
    }

    nonisolated(unsafe) private static let cache = NSCache<NSString, UIFont>()
}
#endif
