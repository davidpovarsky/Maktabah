import Foundation
import Observation
@MainActor @Observable final class FixtureSelectionManager {
    struct ReaderTab: Identifiable, Equatable {
        let id: UUID
        let book: BooksData
        var initialContentId: Int?
        var viewModel: ReaderViewModel

        static func == (lhs: ReaderTab, rhs: ReaderTab) -> Bool {
            lhs.id == rhs.id
        }
    }

    @ObservationIgnored let nativeModePresentationPublication = NativeComponentSourcePublication()

    @ObservationIgnored let readerSelectionReadPublication = NativeComponentSourcePublication()
    var openTabs: [ReaderTab] = [] {
        willSet {
            readerSelectionReadPublication.invalidateRetainedSources()
            StudyWorkspaceNavigationAdapter.nativeMappingTabsWillChange(self, to: newValue)
        }
        didSet { StudyWorkspaceNavigationAdapter.nativeMappingDidChange(self) }
    }
    var activeTabId: UUID? {
        willSet {
            readerSelectionReadPublication.invalidateRetainedSources()
            StudyWorkspaceNavigationAdapter.nativeMappingSelectionWillChange(self, to: newValue)
        }
        didSet { StudyWorkspaceNavigationAdapter.nativeMappingDidChange(self) }
    }

}
