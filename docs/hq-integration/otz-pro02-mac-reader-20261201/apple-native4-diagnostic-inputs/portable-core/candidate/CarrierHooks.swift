import Foundation
@MainActor final class IbarotTextVC: LibraryDelegate, OptionSearchDelegate {
    let viewModel: ReaderViewModel
    var textView: NativeSinkBoundary!
    var textDelegate: NativeSinkBoundary?
    var pendingRestoreTask: Task<Void, Never>?
    var pendingBackendInvocation: ReaderInitialContentRequest?
    var pendingBackendSelection: NSRange?
    var pendingBackendScrollPosition: CGPoint?
    var splitVC: SplitBoundary?
    func didChangeBook(book: BooksData) { viewModel.currentBook = book }
    var currentBook: BooksData? { viewModel.currentBook }
    init(_ reader: ReaderViewModel) {
        viewModel=reader
        let sink=NativeSinkBoundary();textView=sink;textDelegate=sink
    }
    // UI/archive preparation is outside this small negative-control carrier.
    // Tests use a same-work loaded Reader, so this branch does not execute.
    func displayBook(_ book: BooksData, loadContent: Bool = true) async throws {
        preconditionFailure("Unexpected unrelated-book display crossed the held boundary")
    }
}
@MainActor final class OptionSearchVC {
    let viewModel=SearchBoundary()
    var results: [SearchResultItem]=[]
    var delegate: LibraryDelegate?
    var itemDelegate: OptionSearchDelegate?
    var searchText="query"
    let searchField=FieldBoundary()
    var nearDistanceField: FieldBoundary?
    var onCleanUp: (() -> Void)?
    var onSelectedItem: ((Int,String,SearchMode,String)->Void)?
}

@MainActor final class SplitBoundary {
    var currentMode: AppMode = .search
    var optionSearchVC: OptionSearchVC?
    init(_ search: OptionSearchVC) { optionSearchVC=search }
}
