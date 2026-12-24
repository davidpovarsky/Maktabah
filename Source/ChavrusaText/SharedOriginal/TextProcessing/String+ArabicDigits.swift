// Original digit conversion, shared by annotation persistence and reader text.
import Foundation

extension String {
    /// The original library is Arabic, so it wrote every number in Arabic digits. This one is Hebrew and
    /// English too: there the source's own digits stay ("ט, 10" had become "ט, ١٠").
    func convertToArabicDigits(isMultilingual: Bool = false) -> String {
        if isMultilingual { return convertToArabicDigitsMultilingual() }
        return takesArabicDigits() ? convertToArabicDigitsDirect() : self
    }

    /// A search word follows the text it is looked for in, or "10" would not be found beside "١٠".
    func convertToArabicDigits(asIn text: String, isMultilingual: Bool = false) -> String {
        if isMultilingual { return convertToArabicDigitsMultilingual() }
        return text.takesArabicDigits() ? convertToArabicDigitsDirect() : self
    }

    /// Mostly Arabic letters, outside tags. A number alone, such as a page, follows the app's language.
    func takesArabicDigits(appLanguage: String? = Bundle.main.preferredLocalizations.first) -> Bool {
        var arabic = 0, others = 0, insideTag = false
        for scalar in unicodeScalars {
            switch scalar.value {
            case 0x3C: insideTag = true
            case 0x3E: insideTag = false
            case 0x0600 ... 0x06FF, 0x0750 ... 0x077F, 0x08A0 ... 0x08FF, 0xFB50 ... 0xFDFF, 0xFE70 ... 0xFEFF:
                if !insideTag, scalar.properties.isAlphabetic { arabic += 1 }
            default:
                if !insideTag, scalar.properties.isAlphabetic { others += 1 }
            }
        }
        if arabic + others == 0 { return appLanguage?.hasPrefix("ar") ?? false }
        return arabic > others
    }

    private func convertToArabicDigitsDirect() -> String {
        var newScalars = String.UnicodeScalarView()
        newScalars.reserveCapacity(unicodeScalars.count)
        for scalar in unicodeScalars {
            newScalars.append(scalar.toArabicDigit())
        }
        return String(newScalars)
    }

    private func convertToArabicDigitsMultilingual() -> String {
        var newScalars = String.UnicodeScalarView()
        newScalars.reserveCapacity(unicodeScalars.count)

        var currentParagraphScalars = [UnicodeScalar]()
        currentParagraphScalars.reserveCapacity(512)

        var hasSeenLetter = false
        var isArabicParagraph = false

        func flushParagraph() {
            if isArabicParagraph {
                for scalar in currentParagraphScalars {
                    newScalars.append(scalar.toArabicDigit())
                }
            } else {
                newScalars.append(contentsOf: currentParagraphScalars)
            }
            currentParagraphScalars.removeAll(keepingCapacity: true)
            hasSeenLetter = false
            isArabicParagraph = false
        }

        for scalar in unicodeScalars {
            currentParagraphScalars.append(scalar)

            if scalar.value == 0x0A || scalar.value == 0x0D {
                flushParagraph()
            } else if !hasSeenLetter, Character(scalar).isLetter {
                hasSeenLetter = true
                isArabicParagraph = (0x0600 ... 0x06FF).contains(scalar.value) ||
                    (0x0750 ... 0x077F).contains(scalar.value) ||
                    (0x08A0 ... 0x08FF).contains(scalar.value)
            }
        }

        if !currentParagraphScalars.isEmpty {
            flushParagraph()
        }

        return String(newScalars)
    }

}

extension UnicodeScalar {
    private static let arabicDigits: [UnicodeScalar] = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]

    func toArabicDigit() -> UnicodeScalar {
        if value >= 48, value <= 57 {
            return Self.arabicDigits[Int(value - 48)]
        }
        return self
    }
}
