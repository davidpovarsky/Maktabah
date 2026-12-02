import Foundation
@MainActor extension IbarotTextVC {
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
    func regressionBindPayload() { bindContentPayload() }
    func didSelectBook(for book: BooksData, loadContent: Bool) async {
        if loadContent { viewModel.recordHistory = true }
        if viewModel.currentBook?.id == book.id { return }
        try? await displayBook(book, loadContent: loadContent)
    }
    func didSelectResult(for id: Int, highlightText: String, mode: SearchMode?, nearDistance: Int) async {
        if viewModel.currentContentId != id { handleDelegate(id) }
        await textDelegate?.highlightAndScrollToText(highlightText, mode: mode, nearDistance: nearDistance)
    }
    func handleDelegate(_ contentId: Int, fromResults: Bool = false) {
        cancelPendingBackendPresentation()
        guard currentBook != nil else {
            Task { @MainActor in
                textView?.string = "Konten tidak ditemukan"
            }
            return
        }

        viewModel.fetchContentById(contentId)
    }
    func didSelectBackendResult(_ result: SearchResultItem, book: BooksData,
                                query: String, mode: SearchMode?, nearDistance: Int) async {
        guard let locator = result.backendLocator, let work = book.backendLocator,
              locator.backend == work.backend, locator.workKey == work.workKey else { return }
        cancelPendingBackendPresentation()
        didChangeBook(book: book)
        guard let load = viewModel.beginMacBackendContent(book: book, locator: locator,
            versionIntent: .init(searchBackend: locator.backend,
                title: result.versionTitle, language: result.resultLanguage)) else { return }
        let task = startBackendPresentation(load, selection: nil, query: query,
            mode: mode, nearDistance: nearDistance, scrollPosition: nil)
        // This rich-result route issues its section task directly. Retain that
        // exact task even if cancellation precedes the layout-settle await.
        let contentTask = load.isCurrent(in: viewModel) ? viewModel.backendLoadTask : nil
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            contentTask?.cancel()
            load.invocation.invalidate()
            task.cancel()
        }
    }
    private func cancelPendingBackendPresentation() {
        guard let request = pendingBackendInvocation else { return }
        let contentTask = request.isCurrent ? viewModel.backendLoadTask : nil
        pendingRestoreTask?.cancel()
        contentTask?.cancel()
        request.invalidate()
        pendingBackendInvocation = nil
        pendingBackendSelection = nil
        pendingBackendScrollPosition = nil
        pendingRestoreTask = nil
    }
    private func startBackendPresentation(_ load: MacReaderContentLoad,
                                          selection: NSRange?, query: String?, mode: SearchMode?,
                                          nearDistance: Int, scrollPosition: CGPoint?) -> Task<Void, Never> {
        pendingRestoreTask?.cancel()
        pendingBackendInvocation?.invalidate()
        pendingBackendInvocation = load.invocation
        pendingBackendSelection = selection
        pendingBackendScrollPosition = scrollPosition
        let task = Task { @MainActor [weak self] in
            guard let self else { load.invocation.invalidate(); return }
            defer {
                if Task.isCancelled { load.cancel(in: viewModel) }
                if pendingBackendInvocation === load.invocation {
                    pendingBackendInvocation = nil
                    pendingBackendSelection = nil
                    pendingBackendScrollPosition = nil
                    pendingRestoreTask = nil
                }
            }
            await waitForSearchLayoutSettle()
            guard !Task.isCancelled, pendingBackendInvocation === load.invocation,
                  let publication = await viewModel.completeMacBackendContent(load),
                  !Task.isCancelled, pendingBackendInvocation === load.invocation else { return }
            _ = await textView.restoreBackendPresentation(publication, selection: selection,
                query: query, mode: mode, nearDistance: nearDistance, scrollPosition: scrollPosition)
        }
        pendingRestoreTask = task
        return task
    }
}
