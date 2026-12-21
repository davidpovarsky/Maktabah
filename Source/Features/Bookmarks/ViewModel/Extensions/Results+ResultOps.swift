//
//  Results+ResultOps.swift
//  Maktabah
//

import Foundation

extension ResultsViewModel {
    // MARK: - Result Operations

    /// Memperbarui nama result berdasarkan id (bukan name)
    func updateResultQueryName(id resultId: Int64, newName: String) throws {
        guard let node = resultById[resultId] else { return }
        let folderId = node.parentId

        // update DB by id if possible; fallback using existing DB API
        try db.updateResultQueryName(
            folderId: folderId,
            oldName: node.name,
            newName: newName
        )

        // in-memory update
        node.name = newName

        // keep folderResults sorted
        if var arr = folderResults[folderId] {
            if let i = arr.firstIndex(where: { $0.id == resultId }) {
                let oldIndex = i
                arr[i] = node
                arr.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                folderResults[folderId] = arr

                let newIndex = arr.firstIndex(where: { $0.id == resultId }) ?? oldIndex
                if oldIndex != newIndex {
                    notifyChange(.moveResult(result: node, oldParentId: folderId, oldIndex: oldIndex, newParentId: folderId, newIndex: newIndex))
                } else {
                    notifyChange(.updateResult(result: node))
                }
            }
        }

        // update index
        resultById[resultId] = node
    }

    func deleteResult(_ parentFolderId: Int64?, name: String) {
        db.deleteResult(parentFolderId, name: name)

        guard var results = folderResults[parentFolderId] else { return }

        // Kumpulkan index yang akan dihapus
        let deletedIndices: [(ResultNode, Int)] = results.enumerated().compactMap { i, r in
            r.name == name ? (r, i) : nil
        }

        // Hapus satu per satu dari belakang, notify setiap kali.
        // Ini menjaga agar index tetap valid karena penghapusan dari
        // belakang tidak menggeser posisi elemen sebelumnya.
        for (r, i) in deletedIndices.reversed() {
            results.remove(at: i)
            folderResults[parentFolderId] = results.isEmpty ? nil : results
            resultById.removeValue(forKey: r.id)
            notifyChange(.removeResult(result: r, parentId: parentFolderId, index: i))
        }

        if results.isEmpty {
            folderResults.removeValue(forKey: parentFolderId)
        }
    }

    /// Rows of one name are read back as one set, so a second set must not join it.
    func hasSavedResult(named name: String, folderId: Int64?) throws -> Bool {
        let folder = folderId == nil ? "\(db.colFolderId) IS NULL" : "\(db.colFolderId) = ?"
        let parameters: [Any] = folderId.map { [name, $0] as [Any] } ?? [name]
        return try !db.fetchSyncResults(whereClause: "WHERE \(db.colName) = ? AND \(folder) LIMIT 1",
                                        parameters: parameters).isEmpty
    }

    func saveSearchResults(results: [SearchResultItem], query: String, searchMode: Int = 0, nearDistance: Int = 10, folderId: Int64?, name: String) throws {
        var groupedResults: [String: GroupedResult] = [:]
        var savedPassages: Set<String> = []
        var passagesPerBook: [String: Int] = [:]

        for (order, item) in results.enumerated() {
            if let passage = SavedSearchPassage(item, order: order), let token = passage.token {
                let work = "\(passage.locator.backend.rawValue)|\(passage.locator.workKey)"
                let edition = "\(passage.locator.persistenceKey)|\(passage.version ?? "")|\(passage.language ?? "")"
                guard savedPassages.insert(edition).inserted else { continue }
                // A long list in one book is split, to stay below CloudKit's 1 MB per record.
                let count = passagesPerBook[work, default: 0]
                passagesPerBook[work] = count + 1
                let rowKey = passage.rowKey(part: count / 200)
                groupedResults["passage_\(rowKey)", default: GroupedResult(archive: 0, bkId: rowKey)]
                    .contentIds.append(token)
                continue
            }
            let origTable = BookTableName.numericIdString(from: item.tableName)
            guard let arc = Int(item.archive),
                  let table = Int(origTable) else { continue }

            let bookId = String(item.bookId)
            let key = "\(arc)_\(table)"

            if var existingGroup = groupedResults[key] {
                if !existingGroup.contentIds.contains(bookId) {
                    existingGroup.contentIds.append(bookId)
                }
                groupedResults[key] = existingGroup
            } else {
                var newGroup = GroupedResult(archive: arc, bkId: table)
                newGroup.contentIds.append(bookId)
                groupedResults[key] = newGroup
            }
        }

        guard !groupedResults.isEmpty else { throw CocoaError(.fileWriteUnknown) }

        let options = ResultSaveOptions(
            folderId: folderId,
            query: query,
            name: name,
            searchMode: searchMode,
            nearDistance: nearDistance
        )
        try db.insertResults(
            groupedResults,
            options: options
        )
    }

    func moveResult(_ resultId: Int64, to newFolderId: Int64?) throws {
        guard let node = resultById[resultId] else { return }
        let oldFolderId = node.parentId
        try db.updateResultParent(
            newParentId: newFolderId,
            oldParent: oldFolderId,
            name: node.name
        )

        var oldIndex = -1

        // Update in-memory: remove from old list
        if var oldList = folderResults[oldFolderId] {
            oldIndex = oldList.firstIndex(of: node) ?? -1
            oldList.removeAll { $0.id == resultId }
            if oldList.isEmpty {
                folderResults.removeValue(forKey: oldFolderId)
            } else {
                folderResults[oldFolderId] = oldList
            }
        }

        // Change parentId on node
        node.parentId = newFolderId

        // Add to new folder
        folderResults[newFolderId, default: []].append(node)
        folderResults[newFolderId] = folderResults[newFolderId]?.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }

        let newIndex = folderResults[newFolderId]?.firstIndex(of: node) ?? -1

        // Update index
        resultById[resultId] = node

        if oldIndex != -1, newIndex != -1 {
            notifyChange(.moveResult(result: node, oldParentId: oldFolderId, oldIndex: oldIndex, newParentId: newFolderId, newIndex: newIndex))
        } else {
            notifyChange(.fullReload)
        }
    }
}
