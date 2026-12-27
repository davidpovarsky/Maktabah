#if os(iOS)
import Foundation
import TorahPDFKit

/// The words that more than one PDF screen uses.
extension StudyWorkspaceText {
    var pdfBooks: String { self("PDF Books", "ספרי PDF") }
    var addPDF: String { self("Add PDF", "הוספת PDF") }

    /// `label` is the number printed in the book, which may differ from the count.
    func pdfPage(_ label: String) -> String { self("Page \(label)", "עמוד \(label)") }
    func pdfPage(_ label: String, of count: Int) -> String {
        self("Page \(label) of \(count)", "עמוד \(label) מתוך \(count)")
    }

    func pdfProblem(_ problem: MaayanotPDFShelfModel.Problem) -> String {
        switch problem {
        case .storage:
            self("The PDF books could not be opened. Your files were not changed.",
                 "לא ניתן לפתוח את ספרי ה-PDF. הקבצים שלך לא השתנו.")
        case .notChanged:
            self("The change was not saved.", "השינוי לא נשמר.")
        case let .notAdded(names, reason):
            names.joined(separator: "\n") + "\n\n" + pdfImportReason(reason)
        }
    }

    private func pdfImportReason(_ reason: PDFImportError?) -> String {
        switch reason {
        case .notPDF: self("This is not a PDF file.", "זה לא קובץ PDF.")
        case .damaged: self("The file is damaged.", "הקובץ פגום.")
        case .noSpace: self("There is not enough free space on the device.", "אין מספיק מקום פנוי במכשיר.")
        case .unreadable, nil: self("The file could not be read.", "לא ניתן לקרוא את הקובץ.")
        }
    }
}
#endif
