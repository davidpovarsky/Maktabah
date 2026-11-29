import Foundation
import XCTest
import OtzariaActionCore
import OtzariaUIRouting
@testable import ChavrusaUIRoutingHost

@MainActor final class NativeLibraryQueryIntentServiceTests: XCTestCase, @unchecked Sendable {
    func testCanonicalCategoryTokenAndWindowArePreservedExactly() async throws {
        let fixture = LibraryQueryFixture()
        let selected = try fixture.category("scene.B")
        let sibling = try fixture.category("scene.B")
        fixture.categoryRecords = [selected, sibling]
        _ = try await fixture.service().apply(query: "text", categoryScopeIdentifier: selected.id,
            windowIdentifier: fixture.window("scene.B").id)
        XCTAssertEqual(fixture.requests.count, 1)
        XCTAssertEqual(fixture.requests.first?.scope, selected)
        XCTAssertNotEqual(selected.id, sibling.id)
    }
    func testForeignSceneAndRetiredCategoryCannotNavigate() async throws {
        for foreign in [true, false] {
            let fixture = LibraryQueryFixture()
            let selected = try fixture.category(foreign ? "scene.B" : "scene.A")
            fixture.categoryRecords = [selected]
            if !foreign {
                fixture.onScopes = {
                    if fixture.scopeReads > 1 { fixture.categoryRecords = [] }
                }
            }
            do {
                _ = try await fixture.service().apply(query: "text", categoryScopeIdentifier: selected.id,
                    windowIdentifier: fixture.window("scene.A").id)
                XCTFail("Foreign or retired canonical category accepted")
            } catch { XCTAssertEqual((error as? UIRouteError)?.status, .staleState) }
            XCTAssertTrue(fixture.requests.isEmpty)
        }
    }
    func testNilScopeRemainsExplicitForOriginalBaseRestoration() async throws {
        let fixture = LibraryQueryFixture()
        _ = try await fixture.service().apply(query: "", windowIdentifier: fixture.window("scene.A").id)
        XCTAssertNil(fixture.requests.first?.scope)
        XCTAssertEqual(fixture.scopeReads, 0)
    }
    func testExactPrivateTextAndChosenWindowReachOneOriginalRequest() async throws {
        let fixture = LibraryQueryFixture()
        let query = "  בְּרֵאשִׁית e\u{301}\n"
        let result = try await fixture.service().apply(query: query, windowIdentifier: fixture.window("scene.B").id)
        XCTAssertEqual(fixture.requests.count, 1)
        let request = try XCTUnwrap(fixture.requests.first)
        XCTAssertEqual(Array(request.query.utf8), Array(query.utf8))
        XCTAssertEqual(request.window.sceneID.rawValue, "scene.B")
        guard case .acknowledged(let receipt) = result else { return XCTFail("Original receipt required") }
        XCTAssertNil(receipt.route.state.privateState)
        XCTAssertNil(receipt.route.state.selectedItemID)
        let encoded = String(decoding: try JSONEncoder().encode(receipt.route), as: UTF8.self)
        XCTAssertFalse(encoded.contains("בְּרֵאשִׁית"))
        XCTAssertFalse(encoded.contains("privateQuery"))
    }
    func testEmptyQueryIsARealClearRequest() async throws {
        let fixture = LibraryQueryFixture()
        _ = try await fixture.service().apply(query: "", windowIdentifier: fixture.window("scene.A").id)
        XCTAssertEqual(fixture.requests.map(\.query), [""])
    }
    func testMalformedPresentCategoryIncludingEmptyCannotDispatch() async throws {
        for scope in ["", "cached-category-token"] {
            let fixture = LibraryQueryFixture()
            do {
                _ = try await fixture.service().apply(query: "text", categoryScopeIdentifier: scope,
                    windowIdentifier: fixture.window("scene.A").id)
                XCTFail("Category meaning was silently dropped")
            } catch {}
            XCTAssertTrue(fixture.requests.isEmpty)
        }
    }
    func testOversizedQueryCannotDispatch() async throws {
        let fixture = LibraryQueryFixture()
        do {
            _ = try await fixture.service().apply(query: String(repeating: "א", count: 1_001),
                windowIdentifier: fixture.window("scene.A").id)
            XCTFail("Oversized query accepted")
        } catch { XCTAssertEqual((error as? UIRouteError)?.code, "invalid_library_query") }
        XCTAssertTrue(fixture.requests.isEmpty)
    }
    func testMissingDuplicateAndWrongBackendWindowsDoNotSelectFirst() async throws {
        for kind in 0..<3 {
            let fixture = LibraryQueryFixture()
            let wanted = fixture.window("scene.B")
            if kind == 0 { fixture.overrideWindows = [fixture.window("scene.A")] }
            else if kind == 1 { fixture.overrideWindows = [wanted, wanted] }
            else {
                fixture.overrideWindows = [.init(backend: .sefaria, destination: wanted.destination,
                    title: wanted.title, sceneID: wanted.sceneID)]
            }
            do {
                _ = try await fixture.service().apply(query: "text", windowIdentifier: wanted.id)
                XCTFail("Unavailable/ambiguous window accepted")
            } catch {}
            XCTAssertTrue(fixture.requests.isEmpty)
        }
    }
    func testBackendChangeDuringWindowResolutionPreventsEffect() async throws {
        let fixture = LibraryQueryFixture()
        let window = fixture.window("scene.A")
        fixture.onWindows = { fixture.source = .init(backend: .otzaria, generation: 10) }
        do {
            _ = try await fixture.service().apply(query: "text", windowIdentifier: window.id)
            XCTFail("Stale backend accepted")
        } catch { XCTAssertEqual((error as? UIRouteError)?.status, .staleState) }
        XCTAssertTrue(fixture.requests.isEmpty)
    }
    func testPostEffectSourceChangePreservesAcknowledgementAsFailure() async throws {
        let fixture = LibraryQueryFixture()
        fixture.onNavigate = { request in
            let result = fixture.acknowledgement(request)
            fixture.source = .init(backend: .otzaria, generation: 10)
            return result
        }
        do {
            _ = try await fixture.service().apply(query: "text", windowIdentifier: fixture.window("scene.A").id)
            XCTFail("Stale completion accepted")
        } catch let error as NativeLibraryQueryIntentService.Failure {
            XCTAssertEqual(error.status, .staleState)
            guard case .acknowledged = error.acknowledgement else { return XCTFail("Actual effect lost") }
        }
    }
    func testMalformedReceiptsRetainActualEffectWithoutSuccess() async throws {
        for mutation in LibraryQueryFixture.Mutation.allCases {
            let fixture = LibraryQueryFixture()
            fixture.onNavigate = { fixture.acknowledgement($0, mutation: mutation) }
            do {
                _ = try await fixture.service().apply(query: "text", windowIdentifier: fixture.window("scene.A").id)
                XCTFail("Malformed receipt accepted: \(mutation)")
            } catch let error as NativeLibraryQueryIntentService.Failure {
                XCTAssertEqual(error.code, "native_effect_uncertain")
                guard case .acknowledged = error.acknowledgement else { return XCTFail("Actual effect discarded") }
            }
            XCTAssertEqual(fixture.requests.count, 1)
        }
    }
    func testFinalWindowGetterCannotReplaceInvalidatedCompletedOwner() async throws {
        let fixture = LibraryQueryFixture()
        fixture.onWindows = {
            if fixture.windowReads > 1 { fixture.completionValid = false }
        }
        do {
            _ = try await fixture.service().apply(query: "text", windowIdentifier: fixture.window("scene.A").id)
            XCTFail("Retired original completion was hidden by unchanged window metadata")
        } catch let error as NativeLibraryQueryIntentService.Failure {
            XCTAssertEqual(error.code, "original_query_completion_retired")
            guard case .acknowledged = error.acknowledgement else { return XCTFail("Original effect lost") }
        }
        XCTAssertEqual(fixture.completionChecks, 1)
    }
    func testForegroundRefusalRemainsRefusalWithoutManufacturedReceipt() async throws {
        let fixture = LibraryQueryFixture()
        fixture.onNavigate = { _ in .requiresForeground }
        let result = try await fixture.service().apply(query: "text", windowIdentifier: fixture.window("scene.A").id)
        guard case .requiresForeground = result else { return XCTFail("Refusal converted to success") }
    }
    func testCancellationBeforeDispatchDoesNotWrite() async throws {
        let fixture = LibraryQueryFixture()
        let task = Task { @MainActor in
            try Task.checkCancellation()
            return try await fixture.service().apply(query: "text", windowIdentifier: fixture.window("scene.A").id)
        }
        task.cancel()
        do { _ = try await task.value; XCTFail("Cancellation accepted") } catch is CancellationError {}
        XCTAssertTrue(fixture.requests.isEmpty)
    }
}

@MainActor private final class LibraryQueryFixture {
    enum Mutation: CaseIterable { case receiptRequest, routeRequest, backend, scene, routeScene, revision, applied, destination, sheet, selectedItem }
    var source = ActionBackendSnapshot(backend: .otzaria, generation: 9)
    var requests: [NativeLibraryQueryIntentService.OpenRequest] = []
    var windowReads = 0
    var completionChecks = 0
    var completionValid = true
    var categoryRecords: [NativeLibraryQueryIntentService.ScopeRecord] = []
    var scopeReads = 0
    var onScopes: (@MainActor () -> Void)?
    var overrideWindows: [NativeIntentService.Destination]?
    var onWindows: (@MainActor () -> Void)?
    var onNavigate: (@MainActor (NativeLibraryQueryIntentService.OpenRequest) async throws -> UISceneAcknowledgement)?
    func window(_ scene: String) -> NativeIntentService.Destination {
        .init(backend: source.backend, destination: UIDestinationID(rawValue: "native.library")!,
              title: "Library " + scene, sceneID: UIStableID(rawValue: scene)!)
    }
    func category(_ scene: String) throws -> NativeLibraryQueryIntentService.ScopeRecord {
        try .init(reference: .init(backend: source.backend, token: UUID()),
            title: "Canonical category", sceneID: UIStableID(rawValue: scene)!)
    }
    func service() -> NativeLibraryQueryIntentService {
        .init(snapshot: { [self] in source }, scopes: { [self] lookup in
            scopeReads += 1; onScopes?()
            let values: [NativeLibraryQueryIntentService.ScopeRecord]
            switch lookup {
            case .suggested: values = categoryRecords
            case .identifiers(let ids): values = categoryRecords.filter { ids.contains($0.id) }
            case .matching(let query): values = categoryRecords.filter { $0.title.localizedCaseInsensitiveContains(query) }
            }
            return .init(snapshot: source, records: values)
        }, windows: { [self] in
            windowReads += 1
            let values = overrideWindows ?? [window("scene.A"), window("scene.B")]
            onWindows?()
            return values
        }, navigate: { [self] request in
            requests.append(request)
            let result: UISceneAcknowledgement
            if let onNavigate { result = try await onNavigate(request) }
            else { result = acknowledgement(request) }
            return .init(request: request, acknowledgement: result, validateCompletion: { [self] in
                completionChecks += 1
                guard completionValid else { throw UIRouteError(.staleState, "original_query_completion_retired") }
            })
        })
    }
    func acknowledgement(_ request: NativeLibraryQueryIntentService.OpenRequest,
                         mutation: Mutation? = nil) -> UISceneAcknowledgement {
        let snapshot = request.expectedSnapshot
        let scene = request.window.sceneID
        let foreign = UIStableID(rawValue: "scene.foreign")!
        let route = RouteSpec(requestId: mutation == .routeRequest ? UUID() : request.requestID,
            destination: mutation == .destination ? UIDestinationID(rawValue: "native.library")! : NativeLibraryQueryIntentService.destination,
            backend: snapshot.backend,
            presentation: .init(kind: mutation == .sheet ? .sheet : .currentTab),
            state: .init(selectedItemID: mutation == .selectedItem ? UIStableID(rawValue: "row.foreign")! : nil),
            scene: .init(kind: .specific, sceneID: mutation == .routeScene ? foreign : scene,
                expectedRevision: mutation == .revision ? 2 : 1),
            expectedBackendSnapshot: snapshot)
        return .acknowledged(.init(requestId: mutation == .receiptRequest ? UUID() : request.requestID,
            route: route,
            backendSnapshot: mutation == .backend ? .init(backend: .sefaria, generation: 9) : snapshot,
            sceneID: mutation == .scene ? foreign : scene, basedOnSceneRevision: 1,
            appliedSceneRevision: mutation == .applied ? 1 : 2))
    }
}
