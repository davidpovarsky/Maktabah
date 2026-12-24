import Foundation

/// Coordinator for defensive reader session restoration in ChavrusaText.
/// Fixes SESSION-01 by ensuring `activeTabId` is only selected if it actually exists in
/// the restored open tabs list, falling back safely without force-unwrapping to the first valid restored tab.
public final class ReaderSessionRestoreCoordinator {
    public struct RestoredSessionState<Tab: Identifiable> {
        public let validTabs: [Tab]
        public let activeTab: Tab?
        public let activeTabId: Tab.ID?
        public let wasStaleIdNormalized: Bool

        public init(
            validTabs: [Tab],
            activeTab: Tab?,
            activeTabId: Tab.ID?,
            wasStaleIdNormalized: Bool
        ) {
            self.validTabs = validTabs
            self.activeTab = activeTab
            self.activeTabId = activeTabId
            self.wasStaleIdNormalized = wasStaleIdNormalized
        }
    }

    public init() {}

    /// The tab on screen asks for its text first; the reading engine serves the
    /// requests in order, so the hidden tabs must not stand before it.
    public static func loadOrder<ID: Equatable>(of ids: [ID], active: ID?) -> [Int] {
        guard let first = ids.firstIndex(where: { $0 == active }) else { return Array(ids.indices) }
        return [first] + ids.indices.filter { $0 != first }
    }

    /// Resolves restored active tab defensively against the list of restored tabs.
    /// Never force-unwraps and requires only `Identifiable` conformance from Tab.
    public func resolveActiveTab<Tab: Identifiable>(
        savedActiveId: Tab.ID?,
        restoredTabs: [Tab]
    ) -> RestoredSessionState<Tab> where Tab.ID: Equatable {
        guard !restoredTabs.isEmpty else {
            return RestoredSessionState(
                validTabs: [],
                activeTab: nil,
                activeTabId: nil,
                wasStaleIdNormalized: false
            )
        }

        if let savedId = savedActiveId, let match = restoredTabs.first(where: { $0.id == savedId }) {
            return RestoredSessionState(
                validTabs: restoredTabs,
                activeTab: match,
                activeTabId: match.id,
                wasStaleIdNormalized: false
            )
        }

        // Safe fallback without force unwrap
        guard let fallback = restoredTabs.first else {
            return RestoredSessionState(
                validTabs: [],
                activeTab: nil,
                activeTabId: nil,
                wasStaleIdNormalized: false
            )
        }

        return RestoredSessionState(
            validTabs: restoredTabs,
            activeTab: fallback,
            activeTabId: fallback.id,
            wasStaleIdNormalized: savedActiveId != nil
        )
    }
}

extension ReaderSessionRestoreCoordinator.RestoredSessionState: Equatable where Tab: Equatable, Tab.ID: Equatable {
    public static func == (
        lhs: ReaderSessionRestoreCoordinator.RestoredSessionState<Tab>,
        rhs: ReaderSessionRestoreCoordinator.RestoredSessionState<Tab>
    ) -> Bool {
        lhs.validTabs == rhs.validTabs &&
        lhs.activeTab == rhs.activeTab &&
        lhs.activeTabId == rhs.activeTabId &&
        lhs.wasStaleIdNormalized == rhs.wasStaleIdNormalized
    }
}
