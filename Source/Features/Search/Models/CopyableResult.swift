//
//  CopyableResult.swift
//  Maktabah
//
//  Created by MacBook on 25/04/26.
//

#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import Foundation

/// Format Results untuk disalin
protocol CopyableResult {
    var bookTitle: String { get }
    var chapterTitle: String? { get }
    var page: Int { get }
    var part: Int { get }
    var attributedText: NSAttributedString { get }
}

extension CopyableResult {
    func formatForClipboard() -> String {
        if let result = self as? SearchResultItem,
           result.backendLocator != nil || result.archive == "Otzaria" || result.archive == "Sefaria",
           let reference = result.locationDisplayText, !reference.isEmpty {
            return result.formatForClipboard()
        }
        let title = chapterTitle.map { "\(bookTitle) — \($0)" } ?? bookTitle
        let isArabic = bookTitle.range(of: "\\p{Arabic}", options: .regularExpression) != nil
        if isArabic {
            let pageArab = String(page).convertToArabicDigits()
            let partArab = String(part).convertToArabicDigits()
            if page != -1, part != -1 {
                return "\(title) — ج: \(partArab) • ص: \(pageArab)\n\(attributedText.string)\n\n"
            }
            return "\(title)\n\(attributedText.string)\n\n"
        }
        var locationParts: [String] = []
        let prefersHebrew = LibraryPresentationPolicy.prefersHebrew()
        let volLabel = prefersHebrew ? "כרך:" : "vol."
        let pageLabel = prefersHebrew ? "עמ':" : "p."
        if part > 0 { locationParts.append("\(volLabel) \(part)") }
        if page > 0 { locationParts.append("\(pageLabel) \(page)") }
        let location = locationParts.joined(separator: " • ")
        if !location.isEmpty {
            return "\(title) - \(location)\n\(attributedText.string)\n\n"
        }
        return "\(title)\n\(attributedText.string)\n\n"
    }
}

#if !MAKTABAH_EXTENSION
extension SearchResultItem {
    /// The item with whatever this query already resolved lazily for its row.
    @MainActor
    func resolvedForCopy(keywords: [String], mode: SearchMode, nearDistance: Int) -> SearchResultItem {
        guard let hit = SearchHitResolver.shared.cachedHit(
            for: self, keywords: keywords, mode: mode, nearDistance: nearDistance
        ) else { return self }
        return resolved(with: hit)
    }
}
#endif

private func writeToClipboard(_ text: String) {
    #if os(macOS)
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
    #elseif os(iOS)
    UIPasteboard.general.string = text
    #endif
}

extension CopyableResult {
    func copyToClipboard() {
        writeToClipboard(formatForClipboard())
    }
}

extension Sequence where Element: CopyableResult {
    func copyToClipboard() {
        let text = map { $0.formatForClipboard() }.joined()
        guard !text.isEmpty else { return }
        writeToClipboard(text)
    }
}

#if os(macOS)
extension Array where Element: CopyableResult {
    func copyToClipboard(at rows: IndexSet) {
        rows.compactMap { indices.contains($0) ? self[$0] : nil }
            .copyToClipboard()
    }
}

extension ReusableFunc {
    static func copyResults(
        _ items: [some CopyableResult],
        tableView: NSTableView
    ) {
        let clickedRow = tableView.clickedRow
        let selectedRows = tableView.selectedRowIndexes

        guard !selectedRows.isEmpty || clickedRow >= 0 else {
            ReusableFunc.showAlert(
                title: String(localized: "noSelection"),
                message: String(localized: "pleaseSelectARow")
            )
            return
        }

        if clickedRow >= 0, !selectedRows.contains(clickedRow) {
            items.copyToClipboard(at: IndexSet(integer: clickedRow))
            return
        }

        items.copyToClipboard(at: selectedRows)
    }
}
#endif
