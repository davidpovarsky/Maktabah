import AppKit
import Foundation
@MainActor final class SearchViewModelBoundary {
    var query = ""
    var searchMode: SearchMode = .phrase
    var nearDistance = 10
}
enum CellIViewIdentifier: String { case resultAndOutlineChild }
@MainActor final class OptionSearchVC: NSViewController {
    let tableView = NSTableView()
    let viewModel = SearchViewModelBoundary()
    var results: [SearchResultItem] = []
    private final class CellTaskBox {
        let task: Task<Void, Never>

        init(_ task: Task<Void, Never>) {
            self.task = task
        }
    }

    func tableView(
        _ tableView: NSTableView,
        viewFor tableColumn: NSTableColumn?,
        row: Int
    ) -> NSView? {
        guard
            let cell = tableView.makeView(
                withIdentifier: NSUserInterfaceItemIdentifier(
                    CellIViewIdentifier.resultAndOutlineChild.rawValue
                ),
                owner: self
            ) as? NSTableCellView
        else {
            return nil
        }

        let item = results[row]

        guard let identifier = tableColumn?.identifier else { return nil }

        cell.textField?.allowsExpansionToolTips = true
        cell.textField?.lineBreakMode = .byTruncatingTail
        cell.textField?.usesSingleLineMode = true
        cell.textField?.maximumNumberOfLines = 1

        if identifier.rawValue == "Book" {
            cell.textField?.stringValue = item.bookTitle
            return cell
        } else if identifier.rawValue == "Content" {
            if let snippet = (item.hasResolvedSnippet ? item.attributedText : nil) ?? SearchHitResolver.shared.cachedSnippet(
                for: item,
                keywords: FtsQueryParser.extractKeywords(query: viewModel.query, mode: viewModel.searchMode),
                mode: viewModel.searchMode, nearDistance: viewModel.nearDistance
            ) {
                cell.textField?.attributedStringValue = snippet
            } else {
                scheduleSnippetResolution(for: cell, item: item)
            }
            return cell
        } else if identifier.rawValue == "Page" {
            cell.textField?.stringValue = "\(item.page)"
            return cell
        } else if identifier.rawValue == "Part" {
            cell.textField?.stringValue = "\(item.part)"
            return cell
        }

        return nil
    }

    @inline(__always)
    private func scheduleSnippetResolution(for cell: NSTableCellView, item: SearchResultItem) {
        cell.textField?.stringValue = "..."
        let keywords = FtsQueryParser.extractKeywords(query: viewModel.query, mode: viewModel.searchMode)
        let mode = viewModel.searchMode
        let nearDistance = viewModel.nearDistance
        let requestID = SearchHitResolver.shared.requestID(
            for: item, keywords: keywords, mode: mode, nearDistance: nearDistance
        )

        cellTasks.object(forKey: cell)?.task.cancel()

        let loadTask = Task { @MainActor [weak self, weak cell] in
            do {
                try await Task.sleep(for: .seconds(0.05))
            } catch {
                return
            }

            guard let self, let cell, !Task.isCancelled else { return }
            let currentRow = tableView.row(for: cell)
            guard currentRow >= 0, currentRow < results.count,
                  SearchHitResolver.shared.requestID(
                    for: results[currentRow],
                    keywords: FtsQueryParser.extractKeywords(query: viewModel.query, mode: viewModel.searchMode),
                    mode: viewModel.searchMode, nearDistance: viewModel.nearDistance
                  ) == requestID else { return }
            if let resolved = await SearchHitResolver.shared.resolveSnippet(
                for: item,
                keywords: keywords,
                mode: mode,
                nearDistance: nearDistance
            ) {
                guard !Task.isCancelled else { return }
                let finalRow = tableView.row(for: cell)
                if finalRow >= 0, finalRow < results.count,
                   SearchHitResolver.shared.requestID(
                    for: results[finalRow],
                    keywords: FtsQueryParser.extractKeywords(query: viewModel.query, mode: viewModel.searchMode),
                    mode: viewModel.searchMode, nearDistance: viewModel.nearDistance
                   ) == requestID {
                    cell.textField?.attributedStringValue = resolved
                }
            }
        }
        cellTasks.setObject(CellTaskBox(loadTask), forKey: cell)
    }
    private let cellTasks = NSMapTable<NSTableCellView, CellTaskBox>.weakToStrongObjects()
}
