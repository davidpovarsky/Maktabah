import AppKit
@MainActor final class NativePresenter {
    let viewModel: ReaderViewModel
    let textView: IbarotTextView
    var textDelegate: IbarotTextView? { textView }
    init(reader: ReaderViewModel, view: IbarotTextView) {
        viewModel=reader;textView=view;view.viewModel=reader;bindContentPayload()
    }
    private func bindContentPayload() {
        viewModel.onPayloadChanged = { [weak self] payload in
            guard let self else { return }
            if payload.content == nil, viewModel.currentBook?.backendLocator != nil {
                textView.clearBackendPresentation()
                return
            }
            guard !payload.text.isEmpty else { return }
            let options = IbarotTextOptions(
                content: payload.content,
                color: NSColor.header,
                isMultiLanguage: viewModel.currentBook?.isMultiLanguage,
                isImported: viewModel.currentBook?.isImported ?? false,
                keepScrollPosition: payload.keepScrollPosition
            )
            textDelegate?.loadIbarotText(payload.text, options: options)
        }
    }
}
