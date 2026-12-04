import Foundation

extension String {
    func removingHarakat() -> String {
        String(unicodeScalars.filter { !$0.isArabicHarakat })
    }
}
