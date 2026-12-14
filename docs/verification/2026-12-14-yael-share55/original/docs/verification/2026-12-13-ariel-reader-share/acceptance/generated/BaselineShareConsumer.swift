import Foundation
import CoreGraphics
@MainActor final class BaselineShareConsumer {
    var beforeRectangle: (() -> Void)?
    var observedDisplayRange: NSRange?
    func dispatch(content: String, view: UITextView, range: NSRange,
                  presenter: UIViewController, source: OtzariaReaderStudyViewWitness) {
        presentShareSheet(content: content, from: view, selectedRange: range)
    }
    private func selectionRect(in view: UITextView, range: NSRange) -> CGRect {
        observedDisplayRange = range
        beforeRectangle?()
        return CGRect(x: 1, y: 2, width: 3, height: 4)
    }
        private func presentShareSheet(
            content: String,
            from textView: UITextView,
            selectedRange: NSRange
        ) {
            guard let topVC = ReusableFunc.getTopViewController() else { return }

            let activityVC = UIActivityViewController(
                activityItems: [content],
                applicationActivities: nil
            )

            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = textView
                popover.sourceRect = selectionRect(in: textView, range: selectedRange)
                popover.permittedArrowDirections = [.up, .down]
            }

            topVC.present(activityVC, animated: true)
        }
}
