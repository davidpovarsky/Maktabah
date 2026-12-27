#if os(iOS)
import QuickLookThumbnailing
import SwiftUI
import TorahPDFKit

/// The book's own first page. A locked book, or one whose page is not drawn yet, has the library's bound cover.
struct MaayanotPDFCover: View {
    let book: PDFBook
    @Environment(\.displayScale) private var displayScale
    @State private var page: UIImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let page {
                    Image(uiImage: page).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                        .background(.white)
                        .clipShape(shape)
                        .overlay { shape.strokeBorder(.black.opacity(0.12), lineWidth: 0.7) }
                        .background { shape.fill(.white.shadow(.drop(color: .black.opacity(0.28), radius: 6, y: 5))) }
                } else {
                    MaayanotBookCover(title: book.title, palette: .forCategory(book.title))
                }
            }
            .task(id: book.id) { await draw(size: geometry.size) }
        }
        .accessibilityHidden(true)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 6, style: .continuous) }

    private func draw(size: CGSize) async {
        guard !book.needsPassword, size.width > 0, size.height > 0 else { return }
        if let kept = MaayanotPDFCoverCache.shared.object(forKey: book.id as NSString) { page = kept; return }
        guard let store = try? MaayanotPDFLibrary.store(), let url = try? await store.fileURL(for: book.id) else { return }
        // Twice the shelf's width, so that the wider covers of the full page are sharp too.
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 180, height: 260),
                                                   scale: displayScale, representationTypes: .thumbnail)
        guard let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage,
              !Task.isCancelled else { return }
        MaayanotPDFCoverCache.shared.setObject(image, forKey: book.id as NSString)
        page = image
    }
}

@MainActor private enum MaayanotPDFCoverCache {
    static let shared: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 80
        return cache
    }()
}
#endif
