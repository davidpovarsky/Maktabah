#if os(iOS)
import SwiftUI

/// Sefaria's own category colours (Sefaria-Project, static/css/color-palette.css
/// and static/js/sefaria/palette.js), used for the drawn book covers.
struct MaayanotCoverPalette: Hashable {
    let base: UInt32

    private var channels: [Double] { [base >> 16 & 255, base >> 8 & 255, base & 255].map { Double($0) / 255 } }
    private var isLight: Bool { zip(channels, [0.299, 0.587, 0.114]).reduce(0) { $0 + $1.0 * $1.1 } > 0.52 }

    private func tone(_ factor: Double) -> Color {
        Color(red: channels[0] * factor, green: channels[1] * factor, blue: channels[2] * factor)
    }

    var colors: [Color] { isLight ? [tone(1), tone(0.80)] : [tone(1.08), tone(0.62)] }
    /// Title and tooling: gilt on dark leather, dark ink on light.
    var ink: Color { isLight ? Color(red: 0.23, green: 0.16, blue: 0.08) : Color(red: 0.96, green: 0.85, blue: 0.61) }
    /// The category colour as text on a library card ("המשך קריאה"). The hue
    /// stays; the shade is darkened in light mode and lightened in dark mode
    /// until it reads at 4.5:1 on the card actually drawn there (the card colour
    /// with the category's 20% wash). A fixed shade was dark teal on a nearly
    /// black card in dark mode.
    var text: Color {
        Color(uiColor: UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            let card = Self.rgb(UIColor.appCellBackground.resolvedColor(with: traits))
            // The wash fades from 20% to nothing across the card: both ends count.
            let surfaces = [card, Self.mix(card, channels, amount: Self.cardWash)]
            let start = channels.map { $0 * (dark ? 0.92 : 0.55) }
            return Self.color(Self.readable(start, on: surfaces, dark: dark))
        })
    }

    /// The share of the category colour in the card's leading wash.
    static let cardWash = 0.20
    /// WCAG AA for normal text.
    static let minimumContrast = 4.5

    /// The hue moved toward black (light mode) or white (dark mode), in small
    /// steps, until it reaches the minimum contrast on the surface.
    static func readable(_ hue: [Double], on surfaces: [[Double]], dark: Bool) -> [Double] {
        let target: [Double] = dark ? [1, 1, 1] : [0, 0, 0]
        var amount = 0.0
        var result = hue
        while surfaces.contains(where: { contrast(result, $0) < minimumContrast }) && amount < 1 {
            amount = min(1, amount + 0.05)
            result = mix(hue, target, amount: amount)
        }
        return result
    }

    static func contrast(_ a: [Double], _ b: [Double]) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func luminance(_ c: [Double]) -> Double {
        let linear = c.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    static func mix(_ a: [Double], _ b: [Double], amount: Double) -> [Double] {
        zip(a, b).map { $0 + ($1 - $0) * amount }
    }

    static func rgb(_ color: UIColor) -> [Double] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        return [Double(r), Double(g), Double(b)].map { min(1, max(0, $0)) }
    }

    private static func color(_ c: [Double]) -> UIColor {
        UIColor(red: c[0], green: c[1], blue: c[2], alpha: 1)
    }

    /// The category colour as plain channels, for checks.
    var rgbChannels: [Double] { channels }

    static let named: [(words: [String], palette: Self)] = [
        (["תנ\"ך", "תנך", "תנ״ך", "Tanakh"], .init(base: 0x004E5F)),
        (["הלכה", "Halakhah"], .init(base: 0x802F3E)),
        (["משנה", "Mishnah"], .init(base: 0x5A99B7)),
        (["תלמוד", "Talmud"], .init(base: 0xCCB479)),
        (["מדרש", "Midrash"], .init(base: 0x5D956F)),
        (["קבלה", "זוהר", "Kabbalah"], .init(base: 0x594176)),
        (["תפיל", "סידור", "Liturgy"], .init(base: 0xAB4E66)),
        (["חסידות", "Chasidut"], .init(base: 0x97B386)),
        (["תוספתא", "Tosefta"], .init(base: 0x00827F)),
        (["מחשב", "Thought"], .init(base: 0x7F85A9)),
        (["מוסר", "Musar"], .init(base: 0x7C406F)),
        (["שו\"ת", "שו״ת", "Responsa"], .init(base: 0xCB6158)),
        (["בית שני", "Second Temple"], .init(base: 0xC6A7B4)),
        (["מילונ", "יעץ", "Reference"], .init(base: 0xD4896C)),
        (["תרגום", "Targum"], .init(base: 0x3B5849)),
        (["מפרשים", "Commentary"], .init(base: 0x4B71B7))
    ]

    /// Unlisted categories still keep one colour across launches.
    static func forCategory(_ name: String) -> Self {
        if let match = named.first(where: { $0.words.contains(where: name.contains) }) { return match.palette }
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return named[sum % named.count].palette
    }
}

/// A bound volume drawn in code: leather, spine, gilt frame and title. The
/// library has no cover images, so nothing here imitates a real edition.
struct MaayanotBookCover: View {
    let title: String
    let palette: MaayanotCoverPalette
    /// Thumbnails drop the frame and title and keep the binding.
    var isThumbnail = false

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
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: width * 0.34))
                        .foregroundStyle(palette.ink.opacity(0.9))
                        .offset(x: spineOnRight ? -spine / 2 : spine / 2)
                } else {
                    face
                        .padding(9)
                        .padding(spineOnRight ? .trailing : .leading, spine)
                }
            }
            // Drawn in physical coordinates; the title keeps its own direction.
            .environment(\.layoutDirection, .leftToRight)
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.7) }
        .shadow(color: .black.opacity(isThumbnail ? 0.18 : 0.28), radius: isThumbnail ? 2 : 6, x: 0, y: isThumbnail ? 1 : 5)
        .accessibilityHidden(true)
    }

    private var shape: UnevenRoundedRectangle {
        let outer: CGFloat = isThumbnail ? 5 : 11, inner: CGFloat = isThumbnail ? 2 : 4
        // Corner names follow the reading direction; the spine is at the start
        // for Hebrew in a Hebrew interface and is only slightly rounded.
        return UnevenRoundedRectangle(topLeadingRadius: inner, bottomLeadingRadius: inner,
                                      bottomTrailingRadius: outer, topTrailingRadius: outer, style: .continuous)
    }

    private var face: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(palette.ink.opacity(0.75), lineWidth: 1)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(palette.ink.opacity(0.35), lineWidth: 0.6)
                .padding(3.5)
            VStack(spacing: 8) {
                ornament
                Text(title)
                    .font(title.containsArabicCharacters ? ReaderViewModel.kfgqpcList : .system(.headline, design: .serif).weight(.bold))
                    .foregroundStyle(palette.ink)
                                        .multilineTextAlignment(.center)
                    .lineLimit(5)
                    .minimumScaleFactor(0.6)
                ornament
            }
            .padding(10)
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
