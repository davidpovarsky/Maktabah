import Foundation
import SwiftUI
struct SearchResultRow: View {
    let item: SearchResultItem
    var showsBookTitle: Bool = true
    var isExpanded: Bool = false
    var versionCount: Int = 1
    var selectedVersionIndex: Binding<Int>? = nil
    var versions: [SearchResultItem] = []
    var keywords: [String] = []
    var mode: SearchMode = .phrase
    var nearDistance: Int = 10
    @State private var resolvedSnippet: NSAttributedString?
    @State private var resolvedRequestID: SearchHitResolver.RequestID?

    private var isHebrewBackend: Bool {
        item.archive == "Otzaria" || item.archive == "Sefaria" || item.archive == "Zayit" || item.backendLocator != nil
    }

    static func locationText(for item: SearchResultItem) -> String {
        if let locationDisplayText = item.locationDisplayText, !locationDisplayText.isEmpty {
            return locationDisplayText
        }
        let isHebrew = item.archive == "Otzaria" || item.archive == "Sefaria" || item.archive == "Zayit" || item.backendLocator != nil
        if isHebrew {
            var parts: [String] = []
            if item.part > 0 {
                parts.append(String(format: NSLocalizedString("search.result.volume", value: "כרך %d", comment: ""), item.part))
            }
            if item.page > 0 {
                parts.append(String(format: NSLocalizedString("search.result.page", value: "עמ' %d", comment: ""), item.page))
            }
            return parts.joined(separator: " • ")
        } else {
            if item.page <= 0 && item.part <= 0 {
                return ""
            }
            return "ص: \(item.page)".convertToArabicDigits() +
                " -" + "ج: \(item.part)".convertToArabicDigits()
        }
    }

    private var locationText: String {
        Self.locationText(for: item)
    }

    var body: some View {
        let resolver = SearchHitResolver.shared
        let requestID = resolver.requestID(for: item, keywords: keywords, mode: mode, nearDistance: nearDistance)
        let currentSnippet = resolvedRequestID == requestID ? resolvedSnippet : nil
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if showsBookTitle {
                    Text(item.bookTitle)
                        .font(isHebrewBackend ? .headline : ReaderViewModel.kfgqpcTitle)
                        .foregroundColor(Color.accentColor)
                }

                if !locationText.isEmpty {
                    Text(locationText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                if let versionTitle = item.versionTitle, !versionTitle.isEmpty {
                    Text(versionTitle)
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.12))
                        .clipShape(Capsule())
                        .foregroundColor(.secondary)
                }

                Spacer()

                if versionCount > 1, let selectedVersionIndex, !versions.isEmpty {
                    Menu {
                        ForEach(Array(versions.enumerated()), id: \.offset) { idx, ver in
                            Button {
                                selectedVersionIndex.wrappedValue = idx
                            } label: {
                                HStack {
                                    Text(ver.versionTitle ?? ver.resultLanguage?.uppercased() ?? "v\(idx + 1)")
                                    if selectedVersionIndex.wrappedValue == idx {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                            .accessibilityIdentifier("search-result-version-\(ver.stableID)")
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(item.resultLanguage?.uppercased() ?? "\(versionCount)v")
                                .font(.caption2.bold())
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12))
                        .foregroundColor(Color.accentColor)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("search-result-versions-\(item.backendLocator?.persistenceKey ?? item.stableID)")
                    .accessibilityValue("\(versionCount)")
                }
            }

            if let snippet = (item.hasResolvedSnippet ? item.attributedText : nil) ?? currentSnippet ?? resolver.cachedSnippet(for: item, keywords: keywords, mode: mode, nearDistance: nearDistance) {
                if !isExpanded {
                    Text(AttributedString(snippet))
                        .font(isHebrewBackend || !snippet.string.containsArabicCharacters ? .body : ReaderViewModel.kfgqpc)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text("...")
                    .font(isHebrewBackend ? .body : ReaderViewModel.kfgqpc)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: requestID) {
            resolvedSnippet = nil
            resolvedRequestID = nil
            guard !item.hasResolvedSnippet, !keywords.isEmpty else { return }
            do {
                try await Task.sleep(for: .seconds(0.05))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            if let resolved = await resolver.resolveSnippet(
                for: item, keywords: keywords, mode: mode, nearDistance: nearDistance
            ) {
                guard !Task.isCancelled,
                      resolver.requestID(for: item, keywords: keywords, mode: mode, nearDistance: nearDistance) == requestID else { return }
                resolvedRequestID = requestID
                resolvedSnippet = resolved
            }
        }
    }
}


