import Foundation
import Testing
@testable import Maktabah_Debug

/// Event-order regressions for the actual original Inspector dismissal join.
/// These do not claim native containment or whole-app acceptance; those require
/// the actual Sheet and original chat child on the parent's admitted device run.
struct OtzariaHanlinInspectorLifecycleTests {
    @Test func outerDismissalWaitsForActualChildRemoval() {
        var lifetime = OtzariaHanlinInspectorDismissalState()
        lifetime.attachChild()
        lifetime.requestClose(requiresOuter: true)
        lifetime.observeOuterDismissal()
        #expect(lifetime.takeCompletion() == nil)
        lifetime.detachChild()
        #expect(lifetime.takeCompletion() == true)
    }

    @Test func actualChildRemovalWaitsForOriginalSheetDismissal() {
        var lifetime = OtzariaHanlinInspectorDismissalState()
        lifetime.attachChild()
        lifetime.requestClose(requiresOuter: true)
        lifetime.detachChild()
        #expect(lifetime.takeCompletion() == nil)
        lifetime.observeOuterDismissal()
        #expect(lifetime.takeCompletion() == true)
    }

    @Test func tabRetirementFinishesWithoutAContinuationOrOuterClaim() {
        var lifetime = OtzariaHanlinInspectorDismissalState()
        lifetime.attachChild()
        lifetime.requestClose(requiresOuter: false)
        #expect(lifetime.takeCompletion() == nil)
        lifetime.detachChild()
        #expect(lifetime.takeCompletion() == false)
        #expect(!lifetime.outerDismissed)
    }

    @Test func lateTabRetirementCannotDowngradeRequestedOuterDismissal() {
        var lifetime = OtzariaHanlinInspectorDismissalState()
        lifetime.attachChild()
        lifetime.requestClose(requiresOuter: true)
        lifetime.requestClose(requiresOuter: false)
        lifetime.detachChild()
        #expect(lifetime.takeCompletion() == nil)
        lifetime.observeOuterDismissal()
        #expect(lifetime.takeCompletion() == true)
    }

    @Test func repeatedNativeCallbacksCompleteAnOriginalOwnerOnlyOnce() {
        var lifetime = OtzariaHanlinInspectorDismissalState()
        lifetime.attachChild()
        lifetime.requestClose(requiresOuter: true)
        lifetime.observeOuterDismissal()
        lifetime.detachChild()
        #expect(lifetime.takeCompletion() == true)
        lifetime.observeOuterDismissal()
        lifetime.detachChild()
        lifetime.requestClose(requiresOuter: true)
        #expect(lifetime.takeCompletion() == nil)

        var successor = OtzariaHanlinInspectorDismissalState()
        successor.attachChild()
        #expect(successor.takeCompletion() == nil)
    }
}
