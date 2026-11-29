import Foundation
import XCTest
import OtzariaUIRouting
@testable import ChavrusaUIRoutingHost

/// Executes the actual publication state machine. The setter/search events are
/// deliberate boundary doubles; UIKit, debounce scheduling and app acceptance
/// are independently required by the original-native release tests.
@MainActor final class NativeLibraryQueryPublicationTests: XCTestCase, @unchecked Sendable {
    private func start(_ publication: NativeLibraryQueryPublication, original: String = "",
                       query: String = "בראשית") throws -> (NativeLibraryQueryPublication.Witness, UUID) {
        let witness = try publication.retain(original: original, requested: query, changed: {})
        let token = UUID()
        try publication.assign(witness) {
            publication.queryWillSet(query)
            publication.searchStarted(token)
            publication.queryDidSet(query)
        }
        return (witness, token)
    }
    private func finish(_ publication: NativeLibraryQueryPublication, token: UUID) {
        publication.searchWillApply(token)
        publication.categoriesWillPublish()
        publication.searchDidApply(token)
        publication.searchFinished(token)
    }

    func testScopedChangedQueryUsesExactBaseThenOriginalDebounce() throws {
        let publication = NativeLibraryQueryPublication(), category = NSObject()
        let base = [ObjectIdentifier(category)]
        let witness = try publication.retain(original: "", requested: "תורה", base: base, changed: {})
        let token = UUID()
        try publication.assign(witness) {
            publication.baseWillSet(base); publication.baseDidSet(base)
            publication.queryWillSet("תורה"); publication.searchStarted(token); publication.queryDidSet("תורה")
        }
        XCTAssertFalse(witness.isSettled)
        finish(publication, token: token)
        try witness.validate(actual: "תורה"); XCTAssertTrue(witness.isSettled)
    }
    func testEqualQueryWithScopeOrRestoredBaseStillRunsOriginalFilter() throws {
        let publication = NativeLibraryQueryPublication(), category = NSObject()
        let base = [ObjectIdentifier(category)]
        let witness = try publication.retain(original: "תורה", requested: "תורה", base: base, changed: {})
        try publication.assign(witness) {
            publication.baseWillSet(base); publication.baseDidSet(base)
            publication.queryWillSet("תורה"); publication.queryDidSet("תורה")
            XCTAssertFalse(witness.isSettled)
            publication.scopeWillApply(); publication.categoriesWillPublish(); publication.scopeDidApply()
        }
        XCTAssertTrue(witness.isSettled)
    }
    func testMissingWrongAndRepeatedBaseAssignmentNeverSettleScope() throws {
        for mode in 0..<3 {
            let publication = NativeLibraryQueryPublication(), category = NSObject(), foreign = NSObject()
            let base = [ObjectIdentifier(category)], other = [ObjectIdentifier(foreign)]
            let witness = try publication.retain(original: "", requested: "", base: base, changed: {})
            XCTAssertThrowsError(try publication.assign(witness) {
                if mode != 0 {
                    publication.baseWillSet(mode == 1 ? other : base)
                    publication.baseDidSet(mode == 1 ? other : base)
                }
                if mode == 2 { publication.baseWillSet(base); publication.baseDidSet(base) }
                publication.queryWillSet(""); publication.queryDidSet("")
                publication.scopeWillApply(); publication.categoriesWillPublish(); publication.scopeDidApply()
            })
            XCTAssertFalse(witness.isSettled)
        }
    }
    func testForeignBaseOrRootPublicationCannotReviveEqualFinalValues() throws {
        for root in [true, false] {
            let publication = NativeLibraryQueryPublication()
            let (witness, token) = try start(publication)
            if root { publication.rootsWillSet() }
            else { publication.baseWillSet([]); publication.baseDidSet([]) }
            finish(publication, token: token)
            XCTAssertThrowsError(try witness.validate(actual: "בראשית"))
        }
    }
    func testNestedChildWritersStayUnavailableUntilAllReturn() {
        let source = NativeLibraryCategoryRevision()
        source.willPublish(); source.willPublish()
        XCTAssertNil(source.revision)
        source.didPublish(); XCTAssertNil(source.revision)
        source.didPublish(); XCTAssertEqual(source.revision, 2)
        source.didPublish(); XCTAssertNil(source.revision)
        source.willPublish(); source.didPublish(); XCTAssertNil(source.revision)
    }
    func testCategoryChildRevisionTracksEqualWritesAndABA() {
        let source = NativeLibraryCategoryRevision()
        let initial = source.revision
        source.willPublish(); XCTAssertNil(source.revision); source.didPublish(); let first = source.revision
        source.willPublish(); XCTAssertNil(source.revision); source.didPublish(); let second = source.revision
        XCTAssertNotEqual(initial, first); XCTAssertNotEqual(first, second)
        XCTAssertEqual(second, 2)
    }
    func testOnlyCompletedOriginalSearchSettlesQuery() throws {
        let publication = NativeLibraryQueryPublication()
        let (witness, token) = try start(publication)
        try witness.validate(actual: "בראשית")
        XCTAssertFalse(witness.isSettled)
        publication.searchWillApply(token)
        publication.categoriesWillPublish()
        publication.searchDidApply(token)
        XCTAssertFalse(witness.isSettled)
        publication.searchFinished(token)
        try witness.validate(actual: "בראשית")
        XCTAssertTrue(witness.isSettled)
    }
    func testEmptyTextClearsThroughSameOriginalSearch() throws {
        let publication = NativeLibraryQueryPublication()
        let (witness, token) = try start(publication, original: "משנה", query: "")
        finish(publication, token: token)
        try witness.validate(actual: "")
        XCTAssertTrue(witness.isSettled)
    }
    func testEqualAndCanonicallyEqualSettersMatchOriginalDebounceGuard() throws {
        for (original, query) in [("", ""), ("בראשית", "בראשית"), ("é", "e\u{301}")] {
            let publication = NativeLibraryQueryPublication()
            let witness = try publication.retain(original: original, requested: query, changed: {})
            try publication.assign(witness) {
                publication.queryWillSet(query)
                publication.queryDidSet(query)
            }
            try witness.validate(actual: query)
            XCTAssertTrue(witness.isSettled)
        }
    }
    func testEqualForeignSetterBeforeOrAfterApplyPermanentlyRetires() throws {
        for before in [true, false] {
            let publication = NativeLibraryQueryPublication()
            let witness = try publication.retain(original: "", requested: "תורה", changed: {})
            if !before {
                try publication.assign(witness) {
                    publication.queryWillSet("תורה")
                    publication.searchStarted(UUID())
                    publication.queryDidSet("תורה")
                }
            }
            publication.queryWillSet(before ? "" : "תורה")
            publication.queryDidSet(before ? "" : "תורה")
            XCTAssertThrowsError(try witness.validate(actual: before ? "" : "תורה"))
            XCTAssertFalse(witness.isSettled)
        }
    }
    func testABAAndLateOldCompletionCannotRestoreProof() throws {
        let publication = NativeLibraryQueryPublication()
        let (witness, token) = try start(publication)
        publication.queryWillSet("other"); publication.queryDidSet("other")
        publication.queryWillSet("בראשית"); publication.queryDidSet("בראשית")
        finish(publication, token: token)
        XCTAssertThrowsError(try witness.validate(actual: "בראשית"))
        XCTAssertFalse(witness.isSettled)
    }
    func testCancelledOrWrongOriginalTaskCannotAcknowledge() throws {
        for wrongToken in [false, true] {
            let publication = NativeLibraryQueryPublication()
            let (witness, token) = try start(publication)
            if wrongToken { finish(publication, token: UUID()) }
            else { publication.searchFinished(token) }
            XCTAssertThrowsError(try witness.validate(actual: "בראשית"))
            XCTAssertFalse(witness.isSettled)
        }
    }
    func testForeignOrDuplicateCategoriesCannotBorrowOwnSearch() throws {
        for outside in [true, false] {
            let publication = NativeLibraryQueryPublication()
            let (witness, token) = try start(publication)
            if !outside { publication.searchWillApply(token); publication.categoriesWillPublish() }
            publication.categoriesWillPublish()
            publication.searchDidApply(token); publication.searchFinished(token)
            XCTAssertThrowsError(try witness.validate(actual: "בראשית"))
        }
    }
    func testMissingActualSetterAndMissingOriginalSearchFail() throws {
        for missingSetter in [true, false] {
            let publication = NativeLibraryQueryPublication()
            let witness = try publication.retain(original: "", requested: "תורה", changed: {})
            XCTAssertThrowsError(try publication.assign(witness) {
                if !missingSetter {
                    publication.queryWillSet("תורה")
                    publication.queryDidSet("תורה")
                }
            })
            XCTAssertFalse(witness.isSettled)
        }
    }
    func testNestedAssignmentPoisonsEvenWhenCallbackCatchesError() throws {
        let publication = NativeLibraryQueryPublication()
        let witness = try publication.retain(original: "", requested: "תורה", changed: {})
        var nestedWrites = 0
        XCTAssertThrowsError(try publication.assign(witness) {
            do { try publication.assign(witness) { nestedWrites += 1 } } catch {}
            publication.queryWillSet("תורה"); publication.searchStarted(UUID()); publication.queryDidSet("תורה")
        })
        XCTAssertEqual(nestedWrites, 0)
        XCTAssertThrowsError(try witness.validate(actual: "תורה"))
    }
    func testRepeatedApplyAndReplacementCannotReuseOldProof() throws {
        let publication = NativeLibraryQueryPublication()
        let (witness, token) = try start(publication)
        finish(publication, token: token)
        var writes = 0
        XCTAssertThrowsError(try publication.assign(witness) { writes += 1 })
        XCTAssertEqual(writes, 0)
        let next = try publication.retain(original: "בראשית", requested: "", changed: {})
        XCTAssertThrowsError(try witness.validate(actual: "בראשית"))
        try next.validate(actual: "בראשית")
    }
    func testByteDifferentActualQueryCannotUseEquivalentReceipt() throws {
        let publication = NativeLibraryQueryPublication()
        let witness = try publication.retain(original: "", requested: "e\u{301}", changed: {})
        let token = UUID()
        try publication.assign(witness) {
            publication.queryWillSet("e\u{301}"); publication.searchStarted(token); publication.queryDidSet("e\u{301}")
        }
        finish(publication, token: token)
        XCTAssertThrowsError(try witness.validate(actual: "é"))
        XCTAssertFalse(witness.isSettled)
    }
}
