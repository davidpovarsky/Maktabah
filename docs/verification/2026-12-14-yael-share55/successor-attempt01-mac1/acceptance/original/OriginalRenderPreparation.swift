import Foundation

@MainActor enum OriginalRenderPreparation {
    static func preparedRenderModel(from section: LibraryTextSection) async throws -> LibraryReaderRenderModel {
        while true {
            try Task.checkCancellation()
            let mode = TextViewState.shared.readerTextMode
            let model = try await LibraryReaderRenderModel.prepare(section: section, preferredMode: mode)
            if TextViewState.shared.readerTextMode == mode { return model }
        }
    }
}
