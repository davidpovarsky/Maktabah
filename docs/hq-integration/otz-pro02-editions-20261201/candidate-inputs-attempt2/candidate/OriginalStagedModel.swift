import Foundation
struct PreparedBackendTransition: Sendable, Equatable {
    let transitionToken: UInt64
    let outgoingBackend: BackendID
    let incomingBackend: BackendID
    let outgoingSnapshotData: Data?
    let incomingSnapshotData: Data?
    let isCleanDestination: Bool
    let stagedTabs: [StagedTabSession]
    let targetActiveTabId: UUID?
    let targetModeRaw: String?
    let createdAt: Date

    struct StagedTabSession: Sendable, Equatable {
        let id: UUID
        let bookId: Int
        let bookTitle: String
        let backendLocator: String?
        let contentId: Int?
        let locator: TextLocator?
        let page: Int?
        let part: Int?
        let scrollPosition: CGPoint?
        let selectedRange: NSRange?
        let expandedNodeIDs: [Int]?
        let sidebarScrollPosition: CGPoint?
        let isSidebarCollapsed: Bool?
        let searchText: String?
        let searchModeRaw: Int?
        let nearDistance: Int?
        let highlightTerms: [String]?
        let studyLayout: LibraryStudyLayoutPreferences?
        let selectedTextVersion: LibraryTextVersionSelection?
        let retainedBook: (any AnyObject & Sendable)?

        init(
            id: UUID,
            bookId: Int,
            bookTitle: String,
            backendLocator: String?,
            contentId: Int? = nil,
            locator: TextLocator? = nil,
            page: Int? = nil,
            part: Int? = nil,
            scrollPosition: CGPoint? = nil,
            selectedRange: NSRange? = nil,
            expandedNodeIDs: [Int]? = nil,
            sidebarScrollPosition: CGPoint? = nil,
            isSidebarCollapsed: Bool? = nil,
            searchText: String? = nil,
            searchModeRaw: Int? = nil,
            nearDistance: Int? = nil,
            highlightTerms: [String]? = nil,
            studyLayout: LibraryStudyLayoutPreferences? = nil,
            selectedTextVersion: LibraryTextVersionSelection? = nil,
            retainedBook: (any AnyObject & Sendable)? = nil
        ) {
            self.id = id
            self.bookId = bookId
            self.bookTitle = bookTitle
            self.backendLocator = backendLocator
            self.contentId = contentId
            self.locator = locator
            self.page = page
            self.part = part
            self.scrollPosition = scrollPosition
            self.selectedRange = selectedRange
            self.expandedNodeIDs = expandedNodeIDs
            self.sidebarScrollPosition = sidebarScrollPosition
            self.isSidebarCollapsed = isSidebarCollapsed
            self.searchText = searchText
            self.searchModeRaw = searchModeRaw
            self.nearDistance = nearDistance
            self.highlightTerms = highlightTerms
            self.studyLayout = studyLayout
            self.selectedTextVersion = selectedTextVersion
            self.retainedBook = retainedBook
        }

        static func == (lhs: StagedTabSession, rhs: StagedTabSession) -> Bool {
            lhs.id == rhs.id &&
            lhs.bookId == rhs.bookId &&
            lhs.bookTitle == rhs.bookTitle &&
            lhs.backendLocator == rhs.backendLocator &&
            lhs.contentId == rhs.contentId &&
            lhs.locator == rhs.locator &&
            lhs.page == rhs.page &&
            lhs.part == rhs.part &&
            lhs.scrollPosition == rhs.scrollPosition &&
            lhs.selectedRange == rhs.selectedRange &&
            lhs.expandedNodeIDs == rhs.expandedNodeIDs &&
            lhs.sidebarScrollPosition == rhs.sidebarScrollPosition &&
            lhs.isSidebarCollapsed == rhs.isSidebarCollapsed &&
            lhs.searchText == rhs.searchText &&
            lhs.searchModeRaw == rhs.searchModeRaw &&
            lhs.nearDistance == rhs.nearDistance &&
            lhs.highlightTerms == rhs.highlightTerms &&
            lhs.studyLayout == rhs.studyLayout &&
            lhs.selectedTextVersion == rhs.selectedTextVersion &&
            lhs.retainedBook === rhs.retainedBook
        }
    }

    init(
        transitionToken: UInt64,
        outgoingBackend: BackendID,
        incomingBackend: BackendID,
        outgoingSnapshotData: Data?,
        incomingSnapshotData: Data?,
        isCleanDestination: Bool,
        stagedTabs: [StagedTabSession],
        targetActiveTabId: UUID?,
        targetModeRaw: String? = nil,
        createdAt: Date = Date()
    ) {
        self.transitionToken = transitionToken
        self.outgoingBackend = outgoingBackend
        self.incomingBackend = incomingBackend
        self.outgoingSnapshotData = outgoingSnapshotData
        self.incomingSnapshotData = incomingSnapshotData
        self.isCleanDestination = isCleanDestination
        self.stagedTabs = stagedTabs
        self.targetActiveTabId = targetActiveTabId
        self.targetModeRaw = targetModeRaw
        self.createdAt = createdAt
    }
}
