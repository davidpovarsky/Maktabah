//
//  Reader+Citation.swift
//  Maktabah
//

import Foundation

@MainActor
extension ReaderViewModel {
    // MARK: - Shared: Copy References

    /// Helper for copy functionality. The range names the verse the words came from.
    func getCopyReference(for selectedText: String, at range: NSRange? = nil) -> String {
        buildReference(for: selectedText, at: range)
    }

    /// Helper for share functionality
    func getShareReference(for selectedText: String) -> String {
        buildReference(for: selectedText)
    }

    func getCopyBookAndPage() -> String {
        if let sectionReference { return sectionReference }
        let bookName = currentBook?.shownTitle ?? ""
        let pageInfo = getCopyPageInfo()
        var parts: [String] = []
        if !bookName.isEmpty {
            parts.append(bookName)
        }
        if !pageInfo.isEmpty {
            parts.append(pageInfo)
        }
        let result = parts.joined(separator: " - ")
        return result.isEmpty ? "" : result
    }

    func getCopyBabPath() -> String {
        guard let path = tocViewModel.deepestPath(forContentId: currentContentId),
              !path.isEmpty
        else {
            return ""
        }
        let result = path.map(\.bab).joined(separator: " -- ")
        return result.isEmpty ? "" : result
    }

    /// "בראשית א׳" for a source that has references instead of printed pages.
    private var sectionReference: String? {
        guard currentBook?.backendLocator != nil, let section = backendSection else { return nil }
        let names = LibraryPresentationPolicy.prefersHebrew() ? [section.heRef, section.displayRef] : [section.displayRef, section.heRef]
        return names.compactMap { $0 }.first { !$0.isEmpty }
    }

    func getCopyPageInfo() -> String {
        var pageParts: [String] = []
        if let page = currentPage {
            pageParts.append("\(String(localized: "Page")) \(LibraryPresentationPolicy.localizedNumber(page))")
        }
        if let part = currentPart, part != -1 {
            pageParts.append("\(String(localized: "Part")) \(LibraryPresentationPolicy.localizedNumber(part))")
        }
        return pageParts.joined(separator: " - ")
    }

    func getCopyCitation(at range: NSRange? = nil) -> String {
        let chosen = range.flatMap {
            backendRenderModel?.sourceName(of: $0, hebrew: LibraryPresentationPolicy.prefersHebrew())
        }
        if let sectionReference = chosen ?? sectionReference {
            let book = currentBook?.book ?? ""
            return "— " + (sectionReference.hasPrefix(book) || book.isEmpty ? sectionReference : "\(book), \(sectionReference)")
        }
        let bookName = currentBook?.book ?? ""
        let pageInfo = getCopyPageInfo()

        let rawBabPath: String = if let path = tocViewModel.deepestPath(forContentId: currentContentId), !path.isEmpty {
            path.map(\.bab).joined(separator: " -- ")
        } else {
            ""
        }

        var citationParts: [String] = []

        var bookAndPage = ""
        if !bookName.isEmpty {
            if !pageInfo.isEmpty {
                bookAndPage = "\(bookName) (\(pageInfo))"
            } else {
                bookAndPage = bookName
            }
        } else if !pageInfo.isEmpty {
            bookAndPage = pageInfo
        }

        if !bookAndPage.isEmpty {
            citationParts.append(bookAndPage)
        }

        if !rawBabPath.isEmpty {
            citationParts.append(rawBabPath)
        }

        let citation = citationParts.joined(separator: " ، ")
        return citation.isEmpty ? "" : "— " + citation
    }

    private func buildReference(for selectedText: String, at range: NSRange? = nil) -> String {
        let trimmedText = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return "" }

        let citation = getCopyCitation(at: range)
        if citation.isEmpty {
            return "\(trimmedText)"
        } else {
            return "\(trimmedText)\n\n\(citation)"
        }
    }
}
