import Foundation

enum OtzariaLibraryDataAdapter {
    static var isEnabled: Bool {
        #if os(iOS)
        OtzariaBackendActivation.isActive
        #else
        false
        #endif
    }

    static func buildCategoryHierarchy(from allCategories: [CategoryData]) -> (
        rootCats: [CategoryData], categoryMap: [Int: CategoryData]
    ) {
        var localCategoryMap: [Int: CategoryData] = [:]
        var localRootCats: [CategoryData] = []
        // Otzaria marks a category that belongs after the numbered ones with a
        // negative number; read plainly it would come first.
        func place(_ category: CategoryData) -> Int { category.order >= 0 ? category.order : 1_000 - category.order }
        let sortedCategories = allCategories.sorted {
            if place($0) != place($1) { return place($0) < place($1) }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }

        for category in sortedCategories {
            category.children.removeAll()
            localCategoryMap[category.id] = category
        }

        for category in sortedCategories {
            if let parentId = category.parentId,
               let parent = localCategoryMap[parentId],
               parent.id != category.id {
                parent.children.append(category)
            } else {
                localRootCats.append(category)
            }
        }

        return (localRootCats, localCategoryMap)
    }

    /// A shelf opens with its base texts and not with the folder of their
    /// commentaries (the library's own rule, Otzaria/otzaria#7438). A folder is
    /// moved only when the catalogue gave it no number of its own.
    static func putBaseTextsFirst(in categories: [CategoryData]) {
        #if os(iOS)
        guard isEnabled, let pairs = try? OtzariaMaayanotBridge.shared.fetchBaseTextPairs(), !pairs.isEmpty else { return }
        enum Child: Hashable { case book(Int), category(Int) }
        struct Folder: Hashable { let shelf: Int; let id: Int }
        let byID = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var shelfOfBook: [Int: Int] = [:]
        for category in categories {
            for case let book as BooksData in category.children where shelfOfBook[book.id] == nil { shelfOfBook[book.id] = category.id }
        }
        var paths: [Int: [Int]] = [:]
        func path(_ category: Int) -> [Int] {
            if let known = paths[category] { return known }
            var result: [Int] = [], current: Int? = category
            while let id = current, !result.contains(id) { result.append(id); current = byID[id]?.parentId }
            paths[category] = result.reversed()
            return result.reversed()
        }
        var commentaries: [Folder: Set<Int>] = [:], bases: [Folder: Set<Child>] = [:]
        for pair in pairs {
            guard let own = shelfOfBook[pair.book], let other = shelfOfBook[pair.base] else { continue }
            let bookPath = path(own), basePath = path(other)
            let shared = zip(bookPath, basePath).prefix { $0 == $1 }.count
            // Different top shelves, or a commentary beside its text in one folder.
            guard shared > 0, shared < bookPath.count else { continue }
            let folder = Folder(shelf: bookPath[shared - 1], id: bookPath[shared])
            commentaries[folder, default: []].insert(pair.book)
            bases[folder, default: []].insert(shared < basePath.count ? .category(basePath[shared]) : .book(pair.base))
        }
        var leading: [Int: Set<Child>] = [:], following: [Int: Set<Child>] = [:]
        for (folder, books) in commentaries {
            // One stray commentary does not make a folder of commentaries.
            guard let category = byID[folder.id], books.count * 2 > category.totalBookCount else { continue }
            leading[folder.shelf, default: []].formUnion(bases[folder] ?? [])
            following[folder.shelf, default: []].insert(.category(folder.id))
        }
        for (shelf, texts) in leading {
            guard let category = byID[shelf] else { continue }
            let first = texts.subtracting(following[shelf] ?? [])
            func leads(_ child: Any) -> Bool {
                if let book = child as? BooksData { return first.contains(.book(book.id)) }
                guard let folder = child as? CategoryData else { return false }
                return folder.order == 999 && first.contains(.category(folder.id))
            }
            category.children = category.children.filter(leads) + category.children.filter { !leads($0) }
        }
        #endif
    }

    static func sortedBooksForCategory(_ books: [BooksData]) -> [BooksData] {
        books.sorted {
            switch ($0.orderIndex, $1.orderIndex) {
            case let (lhs?, rhs?) where lhs != rhs:
                return lhs < rhs
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                return $0.book.localizedStandardCompare($1.book) == .orderedAscending
            }
        }
    }

    static func emptyArchiveStateIfEnabled() -> (archives: [Int: ArchiveInfo], builtFromFullData: Bool)? {
        guard isEnabled else { return nil }
        return ([:], true)
    }

    static func performSearchIfEnabled(
        tableToScan: Set<String>,
        query: String,
        mode: SearchMode,
        nearDistance: Int,
        onInitialize: @escaping @MainActor (Int) -> Void,
        onTableProgress: @escaping @MainActor (Int) -> Void,
        onRowProgress: @escaping @MainActor (String, String, Int, Int) -> Void,
        completion: @escaping @MainActor (SearchResultItem) -> Void,
        onFailure: @escaping @MainActor (String) -> Void = { _ in },
        onComplete: @escaping @MainActor () -> Void
    ) async -> Bool {
        guard isEnabled else { return false }

        #if os(iOS)
        let selectedIds: Set<Int>? = tableToScan.isEmpty
            ? nil
            : Set(tableToScan.compactMap { tableName in
                if tableName.hasPrefix("otzaria:") {
                    return Int(tableName.dropFirst("otzaria:".count))
                }
                if tableName.hasPrefix("b") {
                    return Int(tableName.dropFirst())
                }
                return Int(tableName)
            })

        let results: [SearchResultItem]
        if let selectedIds, selectedIds.count == 1, let bookID = selectedIds.first {
            // One book needs no search index, and a failure is not "no results".
            do {
                results = try OtzariaMaayanotBridge.shared.searchLines(
                    ofBook: bookID, query: query, mode: mode, nearDistance: nearDistance)
            } catch {
                if !(error is CancellationError) { await onFailure(error.localizedDescription) }
                await onComplete()
                return true
            }
        } else {
            results = OtzariaMaayanotBridge.shared.search(
                query: query,
                selectedBookIds: selectedIds,
                limit: nil,
                mode: mode,
                nearDistance: nearDistance
            )
        }

        await MainActor.run {
            onInitialize(max(results.count, 1))
            for (index, item) in results.enumerated() {
                onTableProgress(index + 1)
                onRowProgress("Otzaria", item.tableName, index + 1, results.count)
                completion(item)
            }
            onComplete()
        }
        return true
        #else
        return false
        #endif
    }

    static func buildAuthorHierarchyIfEnabled(
        authors: [(id: Int, muallif: Muallif)],
        allBooks: [BooksData]
    ) -> [CategoryData]? {
        guard isEnabled else { return nil }

        var booksByAuthor: [Int: [BooksData]] = [:]
        var booksWithNoAuthor: [BooksData] = []

        for book in allBooks {
            if book.muallif == 0 {
                booksWithNoAuthor.append(book)
            } else {
                booksByAuthor[book.muallif, default: []].append(book)
            }
        }

        var authorCategories: [CategoryData] = authors.compactMap { author in
            guard let books = booksByAuthor[author.id], !books.isEmpty else { return nil }
            let category = CategoryData(id: author.id, name: author.muallif.nama, level: 0, order: author.id)
            category.children = books.sorted { $0.book.localizedStandardCompare($1.book) == .orderedAscending }
            return category
        }

        if !booksWithNoAuthor.isEmpty {
            let noAuthorCategory = CategoryData(id: 0, name: "---", level: 0, order: Int.max)
            noAuthorCategory.children = booksWithNoAuthor.sorted { $0.book.localizedStandardCompare($1.book) == .orderedAscending }
            authorCategories.append(noAuthorCategory)
        }

        return authorCategories.sorted {
            if $0.order != $1.order { return $0.order < $1.order }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    static func filterNotIntegratedIfEnabled() -> [CategoryData]? {
        guard isEnabled else { return nil }
        return []
    }

    static func filterIntegratedIfEnabled(base rootCats: [CategoryData]) -> [CategoryData]? {
        guard isEnabled else { return nil }
        return rootCats
    }
}
