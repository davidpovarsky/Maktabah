import Foundation
@MainActor enum OptionSearchPopover {
    static func regressionBind(vc: OptionSearchVC, delegate: OptionSearchDelegate?, sender: ButtonBoundary, pop: PopoverBoundary, onCleanUp: (@MainActor () -> Void)? = nil) {
        vc.onSelectedItem = { [weak delegate] id, query, mode, nearDistance in
            Task {
                await delegate?.didSelectResult(
                    for: id,
                    highlightText: query,
                    mode: mode,
                    nearDistance: Int(nearDistance) ?? 10
                )
            }
        }

        vc.onCleanUp = { [weak sender, weak pop] in
            if let sender {
                pop?.performClose(sender)
            } else {
                pop?.close()
            }
            onCleanUp?()
        }
    }
}
