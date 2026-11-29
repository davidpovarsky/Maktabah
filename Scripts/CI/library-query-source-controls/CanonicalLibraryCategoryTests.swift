import Foundation
import XCTest
import OtzariaUIRouting
import ChavrusaUIRoutingHost
@testable import CanonicalLibraryCategorySource

/// Actual original planner, category hooks, source catalog and restoration
/// declarations execute. UIKit, model loading and book text are boundaries.
@MainActor final class CanonicalLibraryCategoryTests: XCTestCase, @unchecked Sendable {
    private func category(_ id: Int, _ name: String = "Original category") -> CategoryData {
        CategoryData(id: id, name: name, level: 1, order: 0)
    }
    private func makeModel(_ roots: [CategoryData]) -> LibraryViewModel {
        BackendCoordinator.shared.activeBackendID = .otzaria
        BackendCoordinator.shared.generation = 9
        BackendCoordinator.shared.isTransitioning = false
        let value = LibraryViewModel()
        value.rootCategories = roots
        value.setBaseCategories(roots, reload: false)
        return value
    }

    func testScopeRetainsCompleteCanonicalCategoryInsteadOfFilteredCopy() async throws {
        let original = category(1)
        original.children = [BooksData(10, "Visible"), BooksData(11, "Hidden by current filter")]
        let filtered = original.copy()
        filtered.children = [original.children[0]]
        let model = makeModel([original])
        model.setBaseCategories([filtered], reload: false)
        model.displayedCategories = [filtered]
        let binding = MaktabahNativeLibraryQueryBinding(model: model)
        let record = try XCTUnwrap(binding.scopeCatalog(.suggested).first)
        let actual = try binding.retainedCategory(record)
        XCTAssertTrue(actual === original)
        XCTAssertFalse(actual === filtered)
        XCTAssertEqual(actual.allBooks.map(\.id), [10, 11])
    }

    func testDuplicateSiblingScopeUsesOriginalOccurrenceAfterDisplayPruning() async throws {
        let first = category(7, "Same title"), second = category(7, "Same title")
        first.children = [BooksData(10, "First book")]
        second.children = [BooksData(20, "Second book")]
        let displayCopy = second.copy(); displayCopy.children = second.children
        let model = makeModel([first, second]); model.displayedCategories = [displayCopy]
        let binding = MaktabahNativeLibraryQueryBinding(model: model)
        let records = try binding.scopeCatalog(.suggested)
        XCTAssertEqual(records.count, 2)
        XCTAssertNotEqual(records[0].id, records[1].id)
        XCTAssertTrue(try binding.retainedCategory(records[0]) === first)
        XCTAssertTrue(try binding.retainedCategory(records[1]) === second)
        XCTAssertEqual(try binding.retainedIdentity(records[1]).path.last?.siblingOccurrence, 1)
        let display = try iOSHierarchicalCollectionViewController.nativeRoutingCanonicalCategories([displayCopy])
        XCTAssertEqual(display.first?.identity.path.last?.siblingOccurrence, 0)
        XCTAssertTrue(records[1].title.hasSuffix("[2]"))
    }

    func testEqualAndABAChildPublicationsRetirePreviouslyIssuedScope() async throws {
        for aba in [false, true] {
            let root = category(1); root.children = [BooksData(10, "Book")]
            let model = makeModel([root]), binding = MaktabahNativeLibraryQueryBinding(model: model)
            let record = try XCTUnwrap(binding.scopeCatalog(.suggested).first)
            let original = root.children
            if aba { root.children = [] }
            root.children = original
            XCTAssertThrowsError(try binding.retainedCategory(record))
            XCTAssertTrue(try binding.scopeCatalog(.identifiers([record.id])).isEmpty)
            let next = try XCTUnwrap(binding.scopeCatalog(.suggested).first)
            XCTAssertNotEqual(record.id, next.id)
        }
    }

    func testChildWriteInProgressCannotBeCapturedAsStableCategory() async throws {
        let root = category(1), model = makeModel([])
        model.rootCategories = [root]
        let binding = MaktabahNativeLibraryQueryBinding(model: model)
        let before = try XCTUnwrap(binding.scopeCatalog(.suggested).first)
        root.nativeQueryChildrenRevision.willPublish()
        defer { if root.nativeQueryChildrenRevision.revision == nil { root.nativeQueryChildrenRevision.didPublish() } }
        XCTAssertNil(root.nativeQueryChildrenRevision.revision)
        XCTAssertThrowsError(try binding.retainedCategory(before))
        XCTAssertThrowsError(try binding.scopeCatalog(.suggested))
        root.nativeQueryChildrenRevision.didPublish()
        XCTAssertTrue(try binding.scopeCatalog(.identifiers([before.id])).isEmpty)
        XCTAssertFalse(try binding.scopeCatalog(.suggested).isEmpty)
    }

    func testOriginalRootBackendAndGroupingChangesCannotReuseScope() async throws {
        for mutation in 0..<5 {
            let root = category(1), model = makeModel([])
            model.rootCategories = [root]
            let binding = MaktabahNativeLibraryQueryBinding(model: model)
            let record = try XCTUnwrap(binding.scopeCatalog(.suggested).first)
            switch mutation {
            case 0: model.rootCategories = [root] // Equal original publication still invalidates.
            case 1: BackendCoordinator.shared.generation += 1
            case 2: model.viewMode = .author
            case 3: model.isFlatMode = true
            default: model.filterMode = .downloaded
            }
            XCTAssertThrowsError(try binding.retainedCategory(record))
        }
    }

    func testOriginalDataNotificationRetiresScopeWithoutChangingVisibleMetadata() async throws {
        let root = category(1), model = makeModel([])
        model.rootCategories = [root]
        let binding = MaktabahNativeLibraryQueryBinding(model: model)
        let record = try XCTUnwrap(binding.scopeCatalog(.suggested).first)
        NotificationCenter.default.post(name: .booksChanged, object: nil)
        XCTAssertThrowsError(try binding.retainedCategory(record))
        XCTAssertTrue(try binding.scopeCatalog(.identifiers([record.id])).isEmpty)
    }

    func testNilScopeRestoresOriginalBaseThroughOriginalSetter() async throws {
        let first = category(1), second = category(2), model = makeModel([])
        model.rootCategories = [first, second]
        let filtered = first.copy(); filtered.children = [BooksData(10, "Downloaded book")]
        model.setBaseCategories([filtered], reload: false)
        let unscoped = model.baseCategories
        model.setBaseCategories([second], reload: false)
        try model.nativeRoutingPublication.rememberOriginalQueryBase(unscoped)
        let restored = try XCTUnwrap(model.nativeRoutingPublication.originalUnscopedQueryBase())
        XCTAssertEqual(restored.count, 1)
        XCTAssertTrue(restored[0] === filtered)
        model.setBaseCategories(restored, reload: false)
        XCTAssertTrue(model.baseCategories[0] === filtered)
        XCTAssertNil(model.nativeRoutingPublication.originalUnscopedQueryBase())
        XCTAssertEqual(model.lookupRebuilds, 4)
    }

    func testForeignEqualBaseOrRootPublicationRetiresRestorationEvidence() async throws {
        for rootWrite in [false, true] {
            let first = category(1), second = category(2), model = makeModel([])
            model.rootCategories = [first, second]
            model.setBaseCategories([second], reload: false)
            try model.nativeRoutingPublication.rememberOriginalQueryBase([first, second])
            if rootWrite { model.rootCategories = [first, second] }
            else { model.setBaseCategories([second], reload: false) }
            XCTAssertNil(model.nativeRoutingPublication.originalUnscopedQueryBase())
        }
    }
}
