import Foundation
@MainActor
extension MaktabahBackendAdapter {
    static func setReaderTextMode(_ mode: LibraryReaderTextMode, reader: ReaderViewModel) {
        TextViewState.shared.setReaderTextMode(mode)
        // The in-flight section load observes this preference before publishing.
        // Never replace its destination with the previously displayed section.
        if case .loading = reader.state { return }
        guard reader.hasCurrentBackendContent, let section = reader.backendSection else { return }
        let version = reader.loadedBackendTextVersion
        reader.backendLoadTask?.cancel()
        let token = reader.contentLoadCoordinator.beginRequest(
            backend: section.locator.backend, workKey: section.locator.workKey,
            sectionLocator: section.locator)
        reader.backendLoadTask = Task { @MainActor [weak reader] in
            guard let reader else { return }
            defer {
                if reader.contentLoadCoordinator.isTokenActive(token) { reader.backendLoadTask = nil }
            }
            do {
                let model = try await preparedRenderModel(from: section)
                try Task.checkCancellation()
                guard reader.contentLoadCoordinator.canApplyContent(
                    token: token, currentBookLocator: reader.currentBook?.backendLocator) else { return }
                reader.backendRenderModel = model
                reader.selectedSegmentLocator = nil
                let content = content(from: section, renderModel: model)
                guard reader.retainBackendContent(content, version: version, token: token) else { return }
                reader.updateContentState(with: content)
            } catch is CancellationError {
                return
            } catch {
                guard reader.contentLoadCoordinator.isTokenActive(token) else { return }
                reader.state = .error(error.localizedDescription)
            }
        }
    }
    static func content(from section: LibraryTextSection, renderModel: LibraryReaderRenderModel) -> BookContent {
        let id = LegacyIdentityRegistry.shared.id(for: section.locator)
        let displayRef = renderModel.mode == .translation
            ? section.displayRef
            : (section.heRef ?? section.displayRef)
        return BookContent(id: id, nash: renderModel.text, page: 1, part: 1,
            heRef: displayRef, backendLocator: section.locator)
    }
}
