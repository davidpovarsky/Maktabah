import Foundation
import CoreGraphics
import Darwin

@main @MainActor struct ViewWitnessFixture {
    typealias Witness = OtzariaReaderStudyViewWitness
    static var passed = 0
    static var failed = 0
    static var baselineUnsafeEffects = 0
    nonisolated static let work = "fixture/corpus/תורה.txt"
    nonisolated static func locator(_ index: Int) -> TextLocator {
        .init(backend: .otzaria, workKey: work, position: .legacyLine(index))
    }

    static func reader() -> ReaderViewModel {
        CaptureFixtureProbe.shared.reset()
        TextViewState.shared.readerTextMode = .source
        TextViewState.shared.showHarakat = true
        OtzariaMaktabahBridge.shared.currentReadingUnitMode = .paragraph
        let section = LibraryTextSection(locator: locator(11), displayRef: "fixture 11", heRef: nil,
            segments: [.init(locator: locator(11), heRef: nil,
                primaryText: "<p>שָׁלוֹם 😀 café</p>", translation: "Translation")],
            previous: nil, next: nil, versions: [], links: [], origin: .offline)
        BackendCoordinator.shared.reset(section: section)
        let reader = ReaderViewModel()
        reader.fixturePublish(book: BooksData(id: 42, title: "Original book", backendLocator: locator(0)),
            section: section, destination: .init(sectionLocator: locator(0), focusLocator: locator(0)),
            tokenLocator: section.locator)
        return reader
    }

    static func plainReader(_ backend: BackendID?, text: String = "טקסט 😀") -> ReaderViewModel {
        let result = reader()
        let bookLocator = backend.map { TextLocator(backend: $0, workKey: "plain", position: .canonicalRef("ref")) }
        result.currentBook = BooksData(id: 7, title: "Plain original", backendLocator: bookLocator)
        result.currentContentId = 7; result.contentText = text; result.state = .loaded
        result.contentLoadCoordinator.invalidate()
        result.loadedBackendContentToken = nil
        BackendCoordinator.shared.activeBackendID = backend ?? .otzaria
        return result
    }

    static func check(_ name: String, _ body: @MainActor () async throws -> Bool) async {
        do {
            if try await body() { passed += 1; print("PASS " + name) }
            else { failed += 1; print("FAIL " + name) }
        } catch {
            failed += 1; print("FAIL " + name + " threw " + String(describing: error))
        }
    }

    static func expectedRetirement(_ error: Error) -> Bool {
        if error is Witness.WitnessError || error is OtzariaReaderStudyCapture.CaptureError { return true }
        if error is CancellationError { return true }
        if let error = error as? AnnotationLocalEditorError { return error == .retired }
        if let error = error as? UIRouteError { return error.code == .staleState }
        return false // Timeouts, preparation and fixture errors are never rejection PASS.
    }
    static func rejected(_ operation: () throws -> Void) -> Bool {
        do { try operation(); return false } catch { return expectedRetirement(error) }
    }
    static func rejectedAsync(_ operation: @MainActor () async throws -> Void) async -> Bool {
        do { try await operation(); return false } catch { return expectedRetirement(error) }
    }

    static func sourceRace(_ mutate: (ReaderViewModel) throws -> Void) throws -> Bool {
        let original = reader(); let view = FixturePresentation()
        let handle = try view.capture(original)
        guard try handle.read({ true }) else { return false }
        try mutate(original)
        var effects = 0
        return rejected { try handle.perform { effects += 1 } } && effects == 0
    }

    static func awaitRace(_ step: String, mutate: (ReaderViewModel, FixturePresentation) throws -> Void,
                          cancel: Bool = false, retainedCapture: Bool = false) async throws -> Bool {
        let original = reader(); let view = FixturePresentation()
        let handle = try view.capture(original)
        if retainedCapture { _ = try await handle.revalidatedStudySnapshot() }
        let probe = CaptureFixtureProbe.shared
        probe.arm(step)
        let pending = Task { @MainActor in try await handle.revalidatedStudySnapshot() }
        do {
            try await probe.awaitEntry()
            try mutate(original, view)
            if cancel { pending.cancel() }
            probe.release()
            let result = await rejectedAsync { _ = try await pending.value }
            return result && rejected { _ = try handle.read { true } }
        } catch {
            probe.release(); _ = try? await pending.value
            throw error
        }
    }

    static func manager() -> (FixtureSelectionManager, FixtureSelectionManager.ReaderTab) {
        let reader = Self.reader()
        let tab = FixtureSelectionManager.ReaderTab(id: UUID(), book: reader.currentBook!,
            initialContentId: reader.currentContentId, viewModel: reader)
        let manager = FixtureSelectionManager()
        manager.openTabs = [tab]; manager.activeTabId = tab.id
        StudyWorkspaceNavigationAdapter.events = []
        StudyWorkspaceNavigationAdapter.beforeTabs = nil
        return (manager, tab)
    }

    static func main() async {
        await check("stable original reader and citation read then one Share effect") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            let reference = try handle.read { original.getShareReference(for: "שָׁלוֹם") }
            var effects = 0
            try handle.perform { effects += 1 }
            return reference.contains("Original book") && reference.contains("Original chapter") && effects == 1
                && rejected { try handle.perform { effects += 1 } } && effects == 1
        }
        await check("legacy source without backend locator or content token keeps Share") {
            let original = plainReader(nil); let view = FixturePresentation(); let handle = try view.capture(original)
            let reference = try handle.read { original.getShareReference(for: original.contentText) }
            let presenter = UIViewController(); let consumer = CandidateShareConsumer()
            consumer.dispatch(content: reference, view: UITextView(), range: .init(location: 0, length: 2),
                presenter: presenter, source: handle)
            return presenter.presentations.count == 1 && CaptureFixtureProbe.shared.events().isEmpty
        }
        await check("Sefaria source keeps ordinary Share without Otzaria capture") {
            let original = plainReader(.sefaria); let view = FixturePresentation(); let handle = try view.capture(original)
            var effects = 0; try handle.perform { effects += 1 }
            return effects == 1 && CaptureFixtureProbe.shared.events().isEmpty
        }
        await check("embedded Sefaria source keeps ordinary Share without Otzaria capture") {
            let original = plainReader(.sefariaEmbedded); let view = FixturePresentation(); let handle = try view.capture(original)
            var effects = 0; try handle.perform { effects += 1 }
            return effects == 1 && CaptureFixtureProbe.shared.events().isEmpty
        }
        await check("canonical cache refresh can use distinct qualified book objects") {
            let tabBook = BooksData(id: 42, title: "Old metadata", backendLocator: locator(0))
            let currentBook = BooksData(id: 42, title: "Fresh metadata", backendLocator: locator(11))
            return tabBook !== currentBook && Witness.sameBookIdentity(tabBook, currentBook)
        }
        await check("same numeric book ID cannot cross backend or work identity") {
            let original = BooksData(id: 42, title: "Original", backendLocator: locator(0))
            let workCollision = BooksData(id: 42, title: "Other", backendLocator:
                .init(backend: .otzaria, workKey: "other", position: .legacyLine(0)))
            let backendCollision = BooksData(id: 42, title: "Other", backendLocator:
                .init(backend: .sefaria, workKey: work, position: .legacyLine(0)))
            return !Witness.sameBookIdentity(original, workCollision)
                && !Witness.sameBookIdentity(original, backendCollision)
        }
        await check("legacy nil qualification remains distinct from qualified book identity") {
            let legacy = BooksData(id: 42, title: "Legacy")
            let refreshed = BooksData(id: 42, title: "Legacy cache refresh")
            let qualified = BooksData(id: 42, title: "Qualified", backendLocator: locator(0))
            return Witness.sameBookIdentity(legacy, refreshed) && !Witness.sameBookIdentity(legacy, qualified)
                && !Witness.sameBookIdentity(legacy, BooksData(id: 43, title: "Other legacy"))
        }
        await check("book work keys require original UTF8 even when Unicode compares equal") {
            let composed = TextLocator(backend: .otzaria, workKey: "café", position: .legacyLine(0))
            let decomposed = TextLocator(backend: .otzaria, workKey: "cafe\u{301}", position: .legacyLine(0))
            return composed.workKey == decomposed.workKey
                && !Witness.sameBookIdentity(BooksData(id: 42, title: "A", backendLocator: composed),
                    BooksData(id: 42, title: "A", backendLocator: decomposed))
        }
        await check("original TOC citation dependency A to B to A stays retired") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            _ = try handle.read { original.getShareReference(for: "selection") }
            let old = original.tocViewModel.path
            original.tocViewModel.path = [.init(bab: "Replacement")]; original.tocViewModel.path = old
            return rejected { try handle.perform {} }
        }
        await check("Reader book object A to equal title B to A stays retired") {
            try sourceRace { original in
                let old = original.currentBook
                original.currentBook = BooksData(id: 42, title: "Original book", backendLocator: locator(0))
                original.currentBook = old
            }
        }
        await check("content bytes A to B to A stays retired") {
            try sourceRace { original in
                let old = original.contentText; original.contentText = "replacement"; original.contentText = old
            }
        }
        await check("page A to B to A retires saved reference") {
            try sourceRace { original in
                let old = original.currentPage; original.currentPage = 901; original.currentPage = old
            }
        }
        await check("render mode A to B to A retires original source") {
            try sourceRace { _ in
                let old = TextViewState.shared.readerTextMode
                TextViewState.shared.readerTextMode = .both; TextViewState.shared.readerTextMode = old
            }
        }
        await check("original backend publisher A to B to A stays retired") {
            try sourceRace { _ in
                let backend = BackendCoordinator.shared
                backend.objectWillChange.send(); backend.activeBackendID = .sefaria
                backend.objectWillChange.send(); backend.activeBackendID = .otzaria
            }
        }
        await check("pending original initial request before section token retires view") {
            try sourceRace { original in _ = try original.fixtureBeginPendingInitialRequest() }
        }
        await check("unloaded original Reader is unavailable before mapping") {
            let original = reader(); original.state = .loading
            return rejected { _ = try Witness.observePublishedReader(original) }
        }
        await check("Reader ABA during mapping is rejected before view factory binds") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.observeBeforeMapping(original)
            let old = original.currentPage; original.currentPage = 51; original.currentPage = old
            return rejected { try view.bind(handle, reader: original) } && view.validations == 0
        }
        await check("same-work original load token reissue retires view") {
            try sourceRace { original in
                _ = original.contentLoadCoordinator.beginRequest(backend: .otzaria, workKey: work, sectionLocator: locator(11))
            }
        }
        await check("original book locator changed without Observation is rejected") {
            try sourceRace { original in original.currentBook?.backendLocator = locator(99) }
        }
        await check("menu one-way retirement cannot be replaced by a fresh lifetime") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            view.menuLifetime.retire()
            let replacement = FixturePresentation()
            return rejected { try replacement.bind(handle, reader: original) } && rejected { try handle.perform {} }
        }
        await check("window event before range bind cannot be refreshed") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.observeBeforeMapping(original)
            view.retireWindow()
            return rejected { try view.bind(handle, reader: original) }
        }
        await check("different window notification does not retire original") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            NotificationCenter.default.post(name: view.notification, object: NSObject())
            var effects = 0; try handle.perform { effects += 1 }; return effects == 1
        }
        await check("window event then equal visible final state stays retired") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            view.retireWindow(); view.valid = false; view.valid = true
            return rejected { try handle.perform {} }
        }
        await check("canonically equivalent mapped-source UTF8 mismatch is rejected") {
            let original = plainReader(nil, text: "café"); let view = FixturePresentation()
            let handle = try view.observeBeforeMapping(original)
            return rejected { try view.bind(handle, reader: original, mappedSource: "cafe\u{301}") }
        }
        for (name, range) in [("empty", NSRange(location: 0, length: 0)),
                              ("negative", NSRange(location: -1, length: 1)),
                              ("not-found", NSRange(location: NSNotFound, length: 1)),
                              ("overflow", NSRange(location: 1, length: Int.max)),
                              ("surrogate-half", NSRange(location: 1, length: 1))] {
            await check("original source UTF16 rejects " + name) {
                let original = plainReader(nil, text: "a😀b"); let view = FixturePresentation()
                let handle = try view.observeBeforeMapping(original)
                return rejected { try view.bind(handle, reader: original, range: range) }
            }
        }
        await check("complete emoji source UTF16 accepted") {
            let original = plainReader(nil, text: "a😀b"); let view = FixturePresentation()
            let handle = try view.capture(original, range: .init(location: 1, length: 2))
            var effects = 0; try handle.perform { effects += 1 }; return effects == 1
        }
        await check("combining-mark exact source selection remains selectable") {
            let original = plainReader(nil, text: "a\u{301}b"); let view = FixturePresentation()
            let handle = try view.capture(original, range: .init(location: 1, length: 1))
            var effects = 0; try handle.perform { effects += 1 }; return effects == 1
        }
        await check("presentation callback Reader ABA rejects before original effect") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            view.onValidate = {
                let old = original.currentPage; original.currentPage = 10; original.currentPage = old
                view.onValidate = nil
            }
            var effects = 0
            return rejected { try handle.perform { effects += 1 } } && effects == 0
        }
        await check("reentrant callback read sees busy without stealing outer phase") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            var busy = false
            view.onValidate = {
                do { _ = try handle.read { true } }
                catch Witness.WitnessError.busy { busy = true }
            }
            let actual = try handle.read { 73 }
            view.onValidate = nil
            let stillCurrent = try handle.read { true }
            return actual == 73 && busy && stillCurrent
        }
        await check("reentrant perform callback cannot double-consume") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            var effects = 0; var busy = false
            view.onValidate = {
                do { try handle.perform { effects += 1 } }
                catch Witness.WitnessError.busy { busy = true }
            }
            try handle.perform { effects += 1 }
            return busy && effects == 1
        }
        await check("original presentation effect may retire menu and still succeed") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            var effects = 0
            try handle.perform { effects += 1; view.menuLifetime.retire(); view.retireWindow() }
            return effects == 1 && rejected { _ = try handle.read { true } }
        }
        await check("throwing original action is never replayed") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            var effects = 0; var originalError = false
            do { try handle.perform { effects += 1; throw FixtureError.boundaryFailure } }
            catch FixtureError.boundaryFailure { originalError = true }
            return originalError && effects == 1 && rejected { try handle.perform { effects += 1 } } && effects == 1
        }
        await check("original Capture returns mapped selection only after original view revalidation") {
            let original = reader(); let view = FixturePresentation()
            let range = (original.contentText as NSString).range(of: "😀")
            let handle = try view.capture(original, range: range)
            let selected = try await handle.revalidatedStudySnapshot()
            return selected.selection?.startUTF16 == range.location
                && selected.selection?.endUTF16 == range.location + 2
                && selected.selection?.quoteSHA256 == OtzariaReaderSourceAnchor.fingerprint("😀")
                && selected.anchor.locator == locator(0) && view.validations > 2
        }
        await check("menu retirement during original Capture await rejects") {
            try await awaitRace("observe", mutate: { _, view in view.menuLifetime.retire() })
        }
        await check("original window retirement during source revalidation await rejects") {
            try await awaitRace("require", mutate: { _, view in view.retireWindow() }, retainedCapture: true)
        }
        await check("cancellation during Capture await retires retained view") {
            try await awaitRace("observe", mutate: { _, _ in }, cancel: true)
        }
        await check("concurrent snapshot contender cannot steal live original operation") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            let probe = CaptureFixtureProbe.shared; probe.arm("observe")
            let pending = Task { @MainActor in try await handle.revalidatedStudySnapshot() }
            do {
                try await probe.awaitEntry()
                var busy = false
                do { _ = try await handle.revalidatedStudySnapshot() }
                catch Witness.WitnessError.busy { busy = true }
                probe.release()
                let value = try await pending.value
                let stillCurrent = try handle.read { true }
                return busy && value.selection != nil && stillCurrent
            } catch {
                probe.release(); _ = try? await pending.value; throw error
            }
        }
        await check("real original manager equal tabs write retires without an adapter") {
            let (manager, _) = Self.manager()
            let observer = NativeComponentSourceObservation(publications: [manager.readerSelectionReadPublication]) {}
            let same = manager.openTabs; manager.openTabs = same
            return rejected { try observer.validate() }
                && StudyWorkspaceNavigationAdapter.events == ["tabsWillChange", "didChange"]
        }
        await check("real original manager same-ID Reader replacement A to B to A retires") {
            let (manager, tab) = Self.manager()
            let observer = NativeComponentSourceObservation(publications: [manager.readerSelectionReadPublication]) {}
            let other = ReaderViewModel()
            let replacement = FixtureSelectionManager.ReaderTab(id: tab.id, book: tab.book,
                initialContentId: tab.initialContentId, viewModel: other)
            guard replacement == tab else { return false } // Original id-only equality is preserved.
            manager.openTabs = [replacement]; manager.openTabs = [tab]
            return rejected { try observer.validate() } && manager.openTabs[0].viewModel === tab.viewModel
        }
        await check("real original equal activeID write retires") {
            let (manager, tab) = Self.manager()
            let observer = NativeComponentSourceObservation(publications: [manager.readerSelectionReadPublication]) {}
            manager.activeTabId = tab.id
            return rejected { try observer.validate() }
                && StudyWorkspaceNavigationAdapter.events == ["selectionWillChange", "didChange"]
        }
        await check("manager invalidates before original mapping callback while setter still completes") {
            let (manager, tab) = Self.manager()
            let observer = NativeComponentSourceObservation(publications: [manager.readerSelectionReadPublication]) {}
            var retiredInCallback = false
            StudyWorkspaceNavigationAdapter.beforeTabs = { retiredInCallback = rejected { try observer.validate() } }
            manager.openTabs = [tab]
            StudyWorkspaceNavigationAdapter.beforeTabs = nil
            return retiredInCallback && manager.openTabs.count == 1
                && StudyWorkspaceNavigationAdapter.events == ["tabsWillChange", "didChange"]
        }
        await check("manager publisher bound before view getter keeps whole read retired") {
            let (manager, tab) = Self.manager(); let original = tab.viewModel
            let owner = MaktabahNativeComponentSourceObservation(publications: [manager.readerSelectionReadPublication]) {}
            let view = FixturePresentation(); let handle = try view.observeBeforeMapping(original)
            manager.activeTabId = tab.id
            return rejected {
                try handle.bindOriginalView(sourceText: original.contentText,
                    sourceRange: .init(location: 0, length: 1), menuLifetime: view.menuLifetime, retirements: []) {
                    { try owner.validate() }
                }
            }
        }
        await check("same-ID Reader ABA inside original observation getter cannot admit") {
            let (manager, tab) = Self.manager()
            let replacement = FixtureSelectionManager.ReaderTab(id: tab.id, book: tab.book,
                initialContentId: nil, viewModel: ReaderViewModel())
            let owner = MaktabahNativeComponentSourceObservation(publications: [manager.readerSelectionReadPublication]) {
                manager.openTabs = [replacement]; manager.openTabs = [tab]
            }
            return rejected { try owner.validate() } && manager.openTabs[0].viewModel === tab.viewModel
        }
        await check("same-ID Reader ABA inside presentation factory cannot renew original owner") {
            let (manager, tab) = Self.manager(); let original = tab.viewModel
            let owner = MaktabahNativeComponentSourceObservation(publications: [manager.readerSelectionReadPublication]) {}
            let view = FixturePresentation(); let handle = try view.observeBeforeMapping(original)
            let replacement = FixtureSelectionManager.ReaderTab(id: tab.id, book: tab.book,
                initialContentId: nil, viewModel: ReaderViewModel())
            return rejected {
                try handle.bindOriginalView(sourceText: original.contentText,
                    sourceRange: .init(location: 0, length: 1), menuLifetime: view.menuLifetime, retirements: []) {
                    manager.openTabs = [replacement]; manager.openTabs = [tab]
                    return { try owner.validate() }
                }
            }
        }
        await check("actual old Share method emits stale payload after menu retirement") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            let presenter = UIViewController(); ReusableFunc.globalTop = presenter
            view.menuLifetime.retire()
            BaselineShareConsumer().dispatch(content: "old payload", view: UITextView(), range: .init(location: 2, length: 1),
                presenter: presenter, source: handle)
            baselineUnsafeEffects += presenter.presentations.count
            return presenter.presentations.count == 1
        }
        await check("actual candidate Share method blocks stale payload") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            let presenter = UIViewController(); ReusableFunc.globalTop = presenter
            view.menuLifetime.retire()
            CandidateShareConsumer().dispatch(content: "old payload", view: UITextView(), range: .init(location: 2, length: 1),
                presenter: presenter, source: handle)
            return presenter.presentations.isEmpty
        }
        await check("actual old Share method misses retirement during rectangle preparation") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            let presenter = UIViewController(); ReusableFunc.globalTop = presenter
            let consumer = BaselineShareConsumer(); consumer.beforeRectangle = { view.menuLifetime.retire() }
            consumer.dispatch(content: "old payload", view: UITextView(), range: .init(location: 2, length: 1),
                presenter: presenter, source: handle)
            baselineUnsafeEffects += presenter.presentations.count
            return presenter.presentations.count == 1
        }
        await check("actual candidate gates again after rectangle preparation") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            let presenter = UIViewController(); let consumer = CandidateShareConsumer()
            consumer.beforeRectangle = { view.menuLifetime.retire() }
            consumer.dispatch(content: "payload", view: UITextView(), range: .init(location: 2, length: 1),
                presenter: presenter, source: handle)
            return presenter.presentations.isEmpty
        }
        await check("actual old Share method selects unrelated global presenter") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            let originalPresenter = UIViewController(); let foreign = UIViewController(); ReusableFunc.globalTop = foreign
            BaselineShareConsumer().dispatch(content: "payload", view: UITextView(), range: .init(location: 2, length: 1),
                presenter: originalPresenter, source: handle)
            baselineUnsafeEffects += foreign.presentations.count
            return originalPresenter.presentations.isEmpty && foreign.presentations.count == 1
        }
        await check("actual candidate uses captured presenter and original display popover range") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original,
                range: (original.contentText as NSString).range(of: "😀"))
            let presenter = UIViewController(); let foreign = UIViewController(); ReusableFunc.globalTop = foreign
            let consumer = CandidateShareConsumer(); let display = NSRange(location: 2, length: 1)
            consumer.dispatch(content: "payload", view: UITextView(), range: display, presenter: presenter, source: handle)
            return presenter.presentations.count == 1 && foreign.presentations.isEmpty
                && consumer.observedDisplayRange == display
        }
        await check("actual candidate is consumed before legitimate present retirement") {
            let original = reader(); let view = FixturePresentation(); let handle = try view.capture(original)
            let presenter = UIViewController(); let consumer = CandidateShareConsumer(); let text = UITextView()
            presenter.onPresent = { view.menuLifetime.retire(); view.retireWindow() }
            consumer.dispatch(content: "payload", view: text, range: .init(location: 0, length: 1),
                presenter: presenter, source: handle)
            consumer.dispatch(content: "payload", view: text, range: .init(location: 0, length: 1),
                presenter: presenter, source: handle)
            return presenter.presentations.count == 1
        }
        print("BASELINE_UNSAFE_EFFECTS \(baselineUnsafeEffects)")
        print("SUMMARY passed=\(passed) failed=\(failed)")
        if failed != 0 || baselineUnsafeEffects != 3 { exit(1) }
    }
}
