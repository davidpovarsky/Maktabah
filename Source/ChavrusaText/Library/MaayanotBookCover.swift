#if os(iOS)
import SwiftUI

/// A bound volume drawn in code: leather, spine, gilt frame and title. The
/// library has no cover images, so nothing here imitates a real edition.
struct MaayanotBookCover: View {
    let title: String
    let palette: MaayanotCoverPalette
    /// Thumbnails drop the frame and title and keep the binding.
    var isThumbnail = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Hebrew books open from the right, so that is where the spine sits.
    private var spineOnRight: Bool { LibraryPresentationPolicy.interfaceDirection(presentedText: title) == .rightToLeft }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let spine = max(5, width * 0.09)
            ZStack {
                LinearGradient(colors: palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [.white.opacity(0.20), .clear], center: .init(x: 0.35, y: 0.12),
                               startRadius: 0, endRadius: width * 1.05)
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(0.34), .white.opacity(0.10), .black.opacity(0.26)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: spine)
                    Rectangle().fill(.black.opacity(0.22)).frame(width: 1)
                    Spacer(minLength: 0)
                }
                .scaleEffect(x: spineOnRight ? -1 : 1)

                if isThumbnail {
                    Image(icon: .bookFilled)
                        .font(.system(size: width * 0.34))
                        .foregroundStyle(palette.ink.opacity(0.9))
                        .offset(x: spineOnRight ? -spine / 2 : spine / 2)
                } else {
                    face(titleScale: MaayanotCoverTitle.keptScale(title, width: width - spine - 2 * (Self.faceInset + Self.titleInset),
                                                                  size: typeSize))
                        .padding(Self.faceInset)
                        .padding(spineOnRight ? .trailing : .leading, spine)
                }
            }
            // Drawn in physical coordinates; the title keeps its own direction.
            .environment(\.layoutDirection, .leftToRight)
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.7) }
        // The shadow of a plain shape. Taken from the finished cover it was blurred
        // from all its layers again on every frame of a scroll.
        .background {
            shape.fill(palette.colors[1].shadow(.drop(color: .black.opacity(isThumbnail ? 0.18 : 0.28),
                                                      radius: isThumbnail ? 2 : 6, x: 0, y: isThumbnail ? 1 : 5)))
        }
        .accessibilityHidden(true)
    }

    private var shape: UnevenRoundedRectangle {
        let outer: CGFloat = isThumbnail ? 5 : 11, inner: CGFloat = isThumbnail ? 2 : 4
        // Corner names follow the reading direction; the spine is at the start
        // for Hebrew in a Hebrew interface and is only slightly rounded.
        return UnevenRoundedRectangle(topLeadingRadius: inner, bottomLeadingRadius: inner,
                                      bottomTrailingRadius: outer, topTrailingRadius: outer, style: .continuous)
    }

    private static let faceInset: CGFloat = 9
    private static let titleInset: CGFloat = 10

    private func titleFont(scale: CGFloat) -> Font {
        if title.containsArabicCharacters { return ReaderViewModel.kfgqpcList }
        guard scale < 1 else { return .system(.headline, design: .serif).weight(.bold) }
        return Font(MaayanotCoverTitle.keptFont(for: typeSize)).scaled(by: scale)
    }

    private func face(titleScale: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(palette.ink.opacity(0.75), lineWidth: 1)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(palette.ink.opacity(0.35), lineWidth: 0.6)
                .padding(3.5)
            VStack(spacing: 8) {
                ornament
                Text(title)
                    .font(titleFont(scale: titleScale))
                    .foregroundStyle(palette.ink)
                                        .multilineTextAlignment(.center)
                    .lineLimit(5)
                    .minimumScaleFactor(0.6)
                ornament
            }
            .padding(Self.titleInset)
        }
    }

    private var ornament: some View {
        HStack(spacing: 4) {
            Capsule().frame(width: 14, height: 0.8)
            Rectangle().frame(width: 4, height: 4).rotationEffect(.degrees(45))
            Capsule().frame(width: 14, height: 0.8)
        }
        .foregroundStyle(palette.ink.opacity(0.75))
    }
}

/// Keeps the words of a title whole on a cover: a word wider than the face was
/// broken ("Mish-nah", "בראש / ית"), because wrapping comes before shrinking.
/// Arabic titles have a font of their own and are left as they are.
enum MaayanotCoverTitle {
    static func scale(_ title: String, width: CGFloat, font: UIFont) -> CGFloat {
        guard width > 0, !title.unicodeScalars.contains(where: { (0x0600...0x08FF).contains($0.value) }) else { return 1 }
        let words = title.split(whereSeparator: \.isWhitespace).map { String($0) as NSString }
        func widest(_ font: UIFont) -> CGFloat {
            words.map { $0.size(withAttributes: [.font: font]).width }.max() ?? 0
        }
        // One point to spare for rounding.
        let full = widest(font)
        guard full + 1 > width else { return 1 }
        var scale = width / (full + 1)
        // The serif font is relatively wider when small, so the width is measured again at the size it gets.
        // There is no smallest size: a small whole word was preferred to a broken one.
        for _ in 0..<4 {
            let actual = widest(font.withSize(font.pointSize * scale))
            guard actual > width else { break }
            scale *= max(1, width - 1) / actual
        }
        return scale
    }

    private struct Measured: Hashable {
        let title: String
        let width: CGFloat
        let size: DynamicTypeSize
    }
    @MainActor private static var scales: [Measured: CGFloat] = [:]
    @MainActor private static var fonts: [DynamicTypeSize: UIFont] = [:]

    /// Measured once for each title: covers are made anew whenever they scroll in.
    @MainActor static func keptScale(_ title: String, width: CGFloat, size: DynamicTypeSize) -> CGFloat {
        let key = Measured(title: title, width: width, size: size)
        if let kept = scales[key] { return kept }
        if scales.count > 20_000 { scales.removeAll() }
        let scale = scale(title, width: width, font: keptFont(for: size))
        scales[key] = scale
        return scale
    }

    @MainActor static func keptFont(for size: DynamicTypeSize) -> UIFont {
        if let kept = fonts[size] { return kept }
        let font = font(for: size)
        fonts[size] = font
        return font
    }

    /// The cover's own headline, serif and bold, for measuring.
    static func font(for size: DynamicTypeSize) -> UIFont {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        let base = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .headline, compatibleWith: traits)
        let serif = base.withDesign(.serif) ?? base
        return UIFont(descriptor: serif.withSymbolicTraits(.traitBold) ?? serif, size: base.pointSize)
    }
}

/// The ledge under each row of books.
struct MaayanotShelfLedge: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(LinearGradient(colors: [Color(.iosTint).opacity(0.55), Color(.iosTint).opacity(0.30)],
                                 startPoint: .top, endPoint: .bottom))
            .frame(height: 7)
            .overlay(alignment: .top) { Rectangle().fill(.white.opacity(colorScheme == .dark ? 0.12 : 0.45)).frame(height: 0.8) }
            .shadow(color: .black.opacity(0.16), radius: 5, y: 4)
            .accessibilityHidden(true)
    }
}

struct MaayanotCoverPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// Long-press preview. Everything shown comes from the active library source;
/// a field the source does not have is left out.
struct MaayanotBookPreview: View {
    let book: BooksData
    let palette: MaayanotCoverPalette
    let categoryName: String?
    @Environment(\.locale) private var locale
    @State private var metadata: LibraryWorkMetadata?
    @State private var isLoading = true

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var description: String? {
        let value = metadata?.description ?? (book.backendLocator == nil ? (book.bithoqoh.isEmpty ? book.info : book.bithoqoh) : nil)
        return value.map(Self.plain).flatMap { $0.isEmpty ? nil : $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                MaayanotBookCover(title: book.book, palette: palette).frame(width: 84, height: 118)
                VStack(alignment: .leading, spacing: 6) {
                    Text(book.book).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.7)
                    if let authors = metadata?.authors, !authors.isEmpty {
                        Text(authors.joined(separator: ", ")).font(.headline).foregroundStyle(.secondary).lineLimit(2)
                    }
                    if let categoryName {
                        Text(categoryName).font(.subheadline.weight(.medium))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(palette.colors[0].opacity(0.16), in: .capsule)
                    }
                    ForEach((metadata?.factualFields ?? []).filter { $0.value.count <= 60 }.prefix(3)) { field in
                        Text(verbatim: "\(field.label): \(field.value)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            if let description {
                Text(description).font(.callout).lineSpacing(2).lineLimit(7)
            }
            if isLoading {
                ProgressView().frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        // The system fixes a preview's size when it opens and crops a larger one.
        .frame(width: 320, height: 330)
        .background(Color.appBackground)
        .themeTint()
        .task(id: book.id) { await load() }
    }

    private func load() async {
        let coordinator = BackendCoordinator.shared
        let backend = coordinator.activeBackendID, generation = coordinator.generation
        func isCurrent() -> Bool {
            !Task.isCancelled && coordinator.activeBackendID == backend && coordinator.generation == generation
        }
        let found = try? await coordinator.workMetadata(for: book.backendLocator?.workKey ?? "book:\(book.id)")
        guard isCurrent() else { return }
        metadata = found
        isLoading = false
    }

    static func plain(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>|&[a-zA-Z]+;", with: " ", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// "ג׳" or "ב׳ ע״א" (in English "3", "2a") for a saved reading position, when the source counts so.
enum MaayanotReadingPlace {
    static func label(for locator: TextLocator?) -> String? {
        guard let locator, case .canonicalRef(let ref) = locator.position, ref.hasPrefix(locator.workKey + " ") else { return nil }
        let place = ref.dropFirst(locator.workKey.count + 1).split(separator: ":").first.map(String.init) ?? ""
        guard LibraryPresentationPolicy.prefersHebrew() else { return place.isEmpty ? nil : place }
        func hebrew(_ digits: some StringProtocol) -> String? {
            Int(digits).map(TalmudHebrewAddressFormatter.hebrewDafNumeral)
        }
        if let side = place.last, side == "a" || side == "b" {
            return hebrew(place.dropLast()).map { "דף \($0) \(side == "a" ? "ע״א" : "ע״ב")" }
        }
        return hebrew(place)
    }
}
#endif
