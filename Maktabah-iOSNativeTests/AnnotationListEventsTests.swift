@testable import Maktabah
import Combine
import XCTest

/// A notes sync sends its changes and its new notes back to back. The open list must get all of them, in order:
/// the new ones were missing until a relaunch (build 19), because the list read the events in a loop that drops
/// what is sent while it is busy.
@MainActor
final class AnnotationListEventsTests: XCTestCase {
    func testTheOpenListGetsEveryEventOfASyncInOrder() async throws {
        let model = AnnotationViewModel()
        var got: [Int64?] = []
        let sent = (1...40).map { Int64(-$0) }
        let all = expectation(description: "every event")
        model.onIncrementalUpdate = { diff in
            guard let id = diff.annotationId, id < 0 else { return }
            got.append(id)
            if got.count == sent.count { all.fulfill() }
        }
        // The old loop began listening only after the first pause of the main thread.
        try await Task.sleep(for: .milliseconds(500))
        DispatchQueue(label: "tree").async {
            for id in sent { AnnotationTreeBuilder.shared.diffPublisher.send(.init(changeType: .updated, annotationId: id)) }
        }
        await fulfillment(of: [all], timeout: 10)
        XCTAssertEqual(got, sent)
    }

    /// A change that comes right after the screen is made counts too.
    func testAnEventSentAtOnceAfterTheListIsMadeArrives() async {
        let model = AnnotationViewModel()
        let came = expectation(description: "the event")
        model.onIncrementalUpdate = { if $0.annotationId == -77 { came.fulfill() } }
        AnnotationTreeBuilder.shared.diffPublisher.send(.init(changeType: .updated, annotationId: -77))
        await fulfillment(of: [came], timeout: 10)
    }
}
