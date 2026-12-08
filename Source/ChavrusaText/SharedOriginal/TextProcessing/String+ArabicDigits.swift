// Original digit conversion, shared by annotation persistence and reader text.
import Foundation

extension String {
    func convertToArabicDigits(isMultilingual: Bool = false) -> String {
        isMultilingual ? convertToArabicDigitsMultilingual() : convertToArabicDigitsDirect()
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
