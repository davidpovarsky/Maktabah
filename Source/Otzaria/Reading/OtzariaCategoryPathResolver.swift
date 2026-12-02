import Foundation

struct OtzariaCategoryPathResolver {
    private let categoriesById: [Int: OtzariaLibraryCategory]

    init(libraryCategoriesByID: [Int: OtzariaLibraryCategory]) {
        categoriesById = libraryCategoriesByID
    }

    #if !OTZARIA_SHARED_CORPUS
    init(categoriesById: [Int: CategoryData]) {
        self.categoriesById = categoriesById.mapValues {
            OtzariaLibraryCategory(id: $0.id, parentId: $0.parentId, title: $0.name,
                                  level: $0.level, orderIndex: $0.order)
        }
    }
    #endif

    func path(for categoryId: Int?) -> [String] {
        guard let categoryId else { return [] }

        var result: [String] = []
        var currentId: Int? = categoryId
        var visited = Set<Int>()

        while let id = currentId,
              let category = categoriesById[id],
              visited.insert(id).inserted {
            result.append(category.title)
            currentId = category.parentId
        }

        return result.reversed()
    }
}
