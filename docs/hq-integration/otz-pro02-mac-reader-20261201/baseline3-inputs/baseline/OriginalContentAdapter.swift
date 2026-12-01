import Foundation
@MainActor extension MaktabahBackendAdapter {
    static func content(from section: LibraryTextSection, renderModel: LibraryReaderRenderModel) -> BookContent {
        let id = LegacyIdentityRegistry.shared.id(for: section.locator)
        let displayRef = renderModel.mode == .translation
            ? section.displayRef
            : (section.heRef ?? section.displayRef)
        return BookContent(id: id, nash: renderModel.text, page: 1, part: 1,
            heRef: displayRef, backendLocator: section.locator)
    }
}
