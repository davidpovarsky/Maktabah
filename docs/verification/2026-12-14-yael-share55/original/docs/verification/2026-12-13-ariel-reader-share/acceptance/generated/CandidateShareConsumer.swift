import Foundation
import CoreGraphics
@MainActor final class CandidateShareConsumer {
    var beforeRectangle: (() -> Void)?
    var observedDisplayRange: NSRange?
    func dispatch(content: String, view: UITextView, range: NSRange,
                  presenter: UIViewController, source: OtzariaReaderStudyViewWitness) {
        presentShareSheet(content: content, from: view, selectedRange: range, presenter: presenter, source: source)
    }
    private func selectionRect(in view: UITextView, range: NSRange) -> CGRect {
        observedDisplayRange = range
        beforeRectangle?()
        return CGRect(x: 1, y: 2, width: 3, height: 4)
    }
        private func presentShareSheet(
            content: String,
            from textView: UITextView,
            selectedRange: NSRange,
            presenter: UIViewController,
            source: OtzariaReaderStudyViewWitness
        ) {
            do {
                let activityVC = try source.read {
                    let activityVC = UIActivityViewController(activityItems: [content], applicationActivities: nil)
                    if let popover = activityVC.popoverPresentationController {
                        popover.sourceView = textView
                        popover.sourceRect = selectionRect(in: textView, range: selectedRange)
                        popover.permittedArrowDirections = [.up, .down]
                    }
                    return activityVC
                }
                try source.perform {
                    presenter.present(activityVC, animated: true)
                }
            } catch {
                // A retained menu cannot renew itself from the replacement
                // Reader or scene. The next original interaction may capture one.
                return
            }
        }
}
