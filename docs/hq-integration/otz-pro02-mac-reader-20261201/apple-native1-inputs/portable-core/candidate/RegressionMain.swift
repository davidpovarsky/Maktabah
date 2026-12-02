import Foundation
struct Check: Codable { let name:String; let passed:Bool }
@main struct RegressionMain {
    @MainActor static func main() async {
        var checks:[Check]=[]
        func check(_ name:String,_ ok:Bool){checks.append(Check(name:name,passed:ok))}
        let work=TextLocator(backend:.sefaria,workKey:"Genesis",position:.canonicalRef("Genesis"))
        let section=TextLocator(backend:.sefaria,workKey:"Genesis",position:.canonicalRef("Genesis 1"))
        let focus=TextLocator(backend:.sefaria,workKey:"Genesis",position:.canonicalRef("Genesis 1:3"))
        let book=BooksData(id:7,locator:work)
        LibraryDataManager.shared.books=[book]
        let a=LibraryTextVersionSelection(title:"Edition A",language:"en")
        let b=LibraryTextVersionSelection(title:"Edition B",language:"en")
        let reader=ReaderViewModel(book:book)
        reader.applyTextVersion(.exact(a))
        reader.loadBackendContent(LibraryReaderDestination(sectionLocator:section,focusLocator:focus))
        await reader.backendLoadTask?.value
        check("control: original backend publisher retains edition A",reader.selectedTextVersion==a && reader.hasCurrentBackendContent)
        var captured=ReaderState()
        reader.updateState(&captured)
        check("control: existing mac state captures optional edition",captured.selectedTextVersion==a)
        check("mac snapshot preserves exact focus locator",captured.currentLocator==focus)
        func item(_ version:LibraryTextVersionSelection?)->SearchResultItem {
            SearchResultItem(archive:"Sefaria",tableName:"qualified:7",bookId:reader.currentContentId,bookTitle:"Genesis",page:0,part:0,attributedText:NSAttributedString(string:"query"),backendLocator:focus,versionTitle:version?.title,resultLanguage:version?.language)
        }
        let vc=IbarotTextVC(reader)
        let search=OptionSearchVC();search.delegate=vc;search.itemDelegate=vc
        search.results=[item(b)]
        await search.didSelectItem(0)
        await reader.backendLoadTask?.value
        check("same-ID AppKit result applies exact B",reader.selectedTextVersion==b)
        search.results=[item(nil)]
        await search.didSelectItem(0)
        await reader.backendLoadTask?.value
        check("same-ID unqualified AppKit result returns to provider default",reader.selectedTextVersion==nil)
        let restored=ReaderViewModel(book:book)
        let defaultBody=BookContent(id:reader.currentContentId,nash:"DEFAULT RAW",page:1,part:1,backendLocator:section)
        restored.bookConnection.content=defaultBody
        var snapshot=ReaderState();snapshot.currentBook=book;snapshot.currentID=defaultBody.id
        snapshot.currentLocator=focus;snapshot.selectedTextVersion=a
        #if MAC_READER_CANDIDATE
        if let load=restored.beginMacBackendRestore(from:snapshot) {
            _=await restored.completeMacBackendContent(load)
        }
        #else
        _=restored.restore(from:snapshot)
        #endif
        check("backend restoration applies saved exact edition",restored.selectedTextVersion==a)
        check("backend restoration avoids unqualified archive row",restored.contentText != "DEFAULT RAW" && restored.bookConnection.reads==0)
        reader.applyTextVersion(.exact(a))
        reader.loadBackendContent(LibraryReaderDestination(sectionLocator:section,focusLocator:focus))
        await reader.backendLoadTask?.value
        let exact=reader.contentText
        reader.bookConnection.content=defaultBody
        reader.refreshCurrentPage()
        check("backend font/harakat redraw retains owning exact body",reader.contentPayload.text==exact && reader.bookConnection.reads==0)
        let legacyBook=BooksData(id:99,backendLocator:nil)
        let legacy=ReaderViewModel(book:legacyBook)
        let legacyBody=BookContent(id:42,nash:"LEGACY ROW",page:2,part:1)
        legacy.bookConnection.content=legacyBody
        var legacyState=ReaderState();legacyState.currentBook=legacyBook;legacyState.currentID=42
        let immediate=legacy.restore(from:legacyState)
        check("control: legacy restore still publishes and returns synchronously",immediate?.nash=="LEGACY ROW" && legacy.contentText=="LEGACY ROW" && legacy.backendLoadTask==nil)

        #if MAC_READER_CANDIDATE
        let provider=BackendCoordinator.shared.boundary
        await provider.reset()
        let race=ReaderViewModel(book:book)
        await provider.holdNext(.section,name:"late-a")
        let first=race.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))!
        let firstWait=Task { @MainActor in await race.completeMacBackendContent(first) }
        await provider.wait("late-a")
        race.applyTextVersion(.exact(b))
        race.applyTextVersion(.exact(a))
        let latest=race.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))!
        let latestPublication=await race.completeMacBackendContent(latest)
        let latestText=race.contentText
        await provider.release("late-a")
        let obsoletePublication=await firstWait.value
        check("A→B→A returns only the latest original invocation publication",obsoletePublication==nil && latestPublication != nil && race.contentText==latestText)
        check("latest receipt retains its actual issued token",latestPublication?.token==latest.invocation.issuedToken && latestPublication?.token==race.loadedBackendContentToken)
        check("old invocation cannot cancel a completed replacement", {
            first.cancel(in:race)
            return latestPublication?.isCurrent(in:race)==true
        }())

        await provider.reset()
        await provider.holdNext(.section,name:"cancel-a")
        let cancelled=race.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))!
        let cancelledWait=Task { @MainActor in await race.completeMacBackendContent(cancelled) }
        await provider.wait("cancel-a")
        await provider.holdNext(.section,name:"held-b")
        let replacement=race.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(b))!
        let replacementWait=Task { @MainActor in await race.completeMacBackendContent(replacement) }
        await provider.wait("held-b")
        cancelledWait.cancel()
        await provider.release("cancel-a")
        let cancelledResult=await cancelledWait.value
        check("late cancellation of A preserves B's original issued request",cancelledResult==nil && replacement.isCurrent(in:race) && replacement.invocation.issuedToken != nil)
        await provider.release("held-b")
        let replacementPublication=await replacementWait.value
        check("replacement B finishes after unrelated cancelled cleanup",replacementPublication?.version==b && replacementPublication?.isCurrent(in:race)==true)

        await provider.reset()
        await provider.holdNext(.section,name:"own-cancel")
        let ownCancel=race.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))!
        let ownWait=Task { @MainActor in await race.completeMacBackendContent(ownCancel) }
        await provider.wait("own-cancel")
        ownWait.cancel()
        await provider.release("own-cancel")
        let ownResult=await ownWait.value
        check("cancelled awaited invocation cannot return native presentation authority",ownResult==nil && !ownCancel.invocation.isCurrent && !race.hasCurrentBackendContent)

        await provider.reset()
        let unavailable=LibraryTextVersionSelection(title:"UNAVAILABLE",language:"en")
        let failed=race.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(unavailable))!
        let failedPublication=await race.completeMacBackendContent(failed)
        let hasFailure:Bool
        if case .error = race.state { hasFailure=true } else { hasFailure=false }
        check("failed exact edition produces no native publication or silent default",failedPublication==nil && hasFailure && !race.hasCurrentBackendContent && race.selectedTextVersion==unavailable)

        await provider.reset()
        let oldSnapshotReader=ReaderViewModel(book:book)
        var oldSnapshot=ReaderState()
        oldSnapshot.currentBook=book
        oldSnapshot.currentID=LegacyIdentityRegistry.shared.id(for:focus)
        oldSnapshot.selectedTextVersion=a
        let initial=oldSnapshotReader.beginMacBackendRestore(from:oldSnapshot)!
        let initialPublication=await oldSnapshotReader.completeMacBackendContent(initial)
        check("old numeric snapshot completes the original resolver-to-section task handoff",initialPublication != nil && initial.invocation.state?.phase == .completed && oldSnapshotReader.hasCurrentBackendContent)
        check("numeric snapshot retains exact registered segment focus",initialPublication?.focusLocator==focus)
        let initialCalls=await provider.requests
        check("original initial handoff requests one real selected-edition section",initialCalls.count==1 && initialCalls.first?.version==a)

        await provider.reset()
        await provider.useSameBody(true)
        let equalReader=ReaderViewModel(book:book)
        let equalA=equalReader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))!
        let equalAPublication=await equalReader.completeMacBackendContent(equalA)!
        let aBody=equalReader.contentText
        let equalB=equalReader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(b))!
        let equalBPublication=await equalReader.completeMacBackendContent(equalB)!
        check("equal bytes do not revive previous edition's native receipt",equalReader.contentText==aBody && !equalAPublication.isCurrent(in:equalReader) && equalBPublication.isCurrent(in:equalReader))
        let plain=equalReader.beginMacBackendContent(book:book,locator:focus,versionIntent:.providerDefault)!
        let plainPublication=await equalReader.completeMacBackendContent(plain)!
        check("equal-text exact→default has its own retained publication",plainPublication.version==nil && plainPublication.token != equalBPublication.token && !equalBPublication.isCurrent(in:equalReader))
        let separate=ReaderViewModel(book:book)
        check("a publication cannot authorize a second reader with identical source",!plainPublication.isCurrent(in:separate))

        await provider.reset()
        let settleReader=ReaderViewModel(book:book),settleVC: IbarotTextVC
        settleVC=IbarotTextVC(settleReader);settleVC.regressionBindPayload()
        let loadingSearch=OptionSearchVC();loadingSearch.viewModel.state = .loading
        settleVC.splitVC=SplitBoundary(loadingSearch)
        await provider.holdNext(.section,name:"cancel-during-layout")
        let settleResult=SearchResultItem(archive:"Sefaria",tableName:"qualified:7",bookId:LegacyIdentityRegistry.shared.id(for:section),bookTitle:"Genesis",page:0,part:0,attributedText:NSAttributedString(string:"query"),backendLocator:focus,versionTitle:a.title,resultLanguage:a.language)
        let selecting=Task { @MainActor in
            await settleVC.didSelectBackendResult(settleResult,book:book,query:"query",mode:.phrase,nearDistance:10)
        }
        await provider.wait("cancel-during-layout")
        let issuedTask=settleReader.backendLoadTask!
        selecting.cancel()
        await selecting.value
        check("cancellation during original layout-settle cancels retained section Task",issuedTask.isCancelled && !settleReader.hasCurrentBackendContent)
        await provider.release("cancel-during-layout");await issuedTask.value
        let observedCancellation=await provider.cancellationObserved
        check("held provider observes cancellation before publication",observedCancellation.contains("cancel-during-layout") && settleVC.textView.string.isEmpty && settleVC.textView.highlights.isEmpty)

        await provider.holdNext(.section,name:"cancel-old-layout")
        let oldSelect=Task { @MainActor in
            await settleVC.didSelectBackendResult(settleResult,book:book,query:"old",mode:.phrase,nearDistance:10)
        }
        await provider.wait("cancel-old-layout")
        loadingSearch.viewModel.state = .loaded
        let bResult=SearchResultItem(archive:"Sefaria",tableName:"qualified:7",bookId:settleResult.bookId,bookTitle:"Genesis",page:0,part:0,attributedText:NSAttributedString(string:"query"),backendLocator:focus,versionTitle:b.title,resultLanguage:b.language)
        await settleVC.didSelectBackendResult(bResult,book:book,query:"new",mode:.phrase,nearDistance:10)
        oldSelect.cancel()
        await provider.release("cancel-old-layout");await oldSelect.value
        check("late old layout caller cancellation preserves newer B native route",settleReader.selectedTextVersion==b && settleReader.hasCurrentBackendContent && settleVC.textView.highlights==["new"])
        #endif

        let data=try! JSONEncoder().encode(checks)
        print(String(data:data,encoding:.utf8)!)
        print("SUMMARY \(checks.filter(\.passed).count)/\(checks.count)")
        exit(checks.allSatisfy(\.passed) ? 0:1)
    }
}
