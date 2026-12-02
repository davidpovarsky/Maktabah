import Foundation
struct Check: Codable { let name:String; let passed:Bool }
@main struct RegressionReview2 {
    @MainActor static func main() async {
        var checks:[Check]=[]
        func check(_ name:String,_ ok:Bool){checks.append(Check(name:name,passed:ok))}
        let provider=BackendCoordinator.shared.boundary
        let work=TextLocator(backend:.sefaria,workKey:"Genesis",position:.canonicalRef("Genesis"))
        let section=TextLocator(backend:.sefaria,workKey:"Genesis",position:.canonicalRef("Genesis 1"))
        let focus=TextLocator(backend:.sefaria,workKey:"Genesis",position:.canonicalRef("Genesis 1:3"))
        let book=BooksData(id:7,locator:work)
        let a=LibraryTextVersionSelection(title:"Edition A",language:"en")
        let b=LibraryTextVersionSelection(title:"Edition B",language:"en")
        let unavailable=LibraryTextVersionSelection(title:"UNAVAILABLE",language:"en")
        LibraryDataManager.shared.books=[book]
        func load(_ reader: ReaderViewModel,_ version: LibraryTextVersionSelection?) {
            reader.applyTextVersion(.init(selection:version))
            reader.loadBackendContent(LibraryReaderDestination(sectionLocator:section,focusLocator:focus))
        }
        let reader=ReaderViewModel(book:book), vc: IbarotTextVC
        vc=IbarotTextVC(reader);vc.regressionBindPayload()
        load(reader,a);await reader.backendLoadTask?.value
        check("control: original native payload binding receives loaded A body",vc.textView.string==reader.contentText && !vc.textView.string.isEmpty)

        var errors:[String]=[]
        reader.onError={ errors.append($0.localizedDescription) }
        await provider.holdNext(.section,name:"failed-exact")
        load(reader,unavailable)
        let failureTask=reader.backendLoadTask
        await provider.wait("failed-exact")
        check("new edition clears predecessor native body before suspension",vc.textView.string.isEmpty && vc.textView.clearCount>0)
        await provider.release("failed-exact");await failureTask?.value
        check("actual exact-edition catch calls existing Mac error callback once",errors.count==1)
        check("failed edition leaves no predecessor native body",vc.textView.string.isEmpty && !reader.hasCurrentBackendContent && reader.selectedTextVersion==unavailable)

        load(reader,a);await reader.backendLoadTask?.value
        let beforeCancellation=errors.count
        await provider.holdNext(.section,name:"cancelled-exact")
        load(reader,b);let cancelled=reader.backendLoadTask
        await provider.wait("cancelled-exact");cancelled?.cancel()
        await provider.release("cancelled-exact");await cancelled?.value
        check("cancelled publication leaves empty native body and no error alert",vc.textView.string.isEmpty && errors.count==beforeCancellation && !reader.hasCurrentBackendContent)

        let initialReader=ReaderViewModel(book:book), initialVC: IbarotTextVC
        initialVC=IbarotTextVC(initialReader);initialVC.regressionBindPayload()
        initialVC.textView.string="PREVIOUS NATIVE BODY"
        var initialErrors=0;initialReader.onError={ _ in initialErrors += 1 }
        await provider.holdNext(.navigation,name:"resolver-error",fails:true)
        initialReader.loadInitialContent();let initialTask=initialReader.backendLoadTask
        await provider.wait("resolver-error")
        check("original pre-token resolver also retires native predecessor",initialVC.textView.string.isEmpty)
        await provider.release("resolver-error");await initialTask?.value
        check("actual initial resolver error reaches existing Mac error callback",initialErrors==1 && initialVC.textView.string.isEmpty)

        let errorReader=ReaderViewModel(book:book), errorVC: IbarotTextVC
        errorVC=IbarotTextVC(errorReader);errorVC.regressionBindPayload()
        var staleAlerts=0;errorReader.onError={ _ in staleAlerts += 1 }
        await provider.holdNext(.section,name:"late-error",fails:true)
        load(errorReader,a);let old=errorReader.backendLoadTask
        await provider.wait("late-error")
        load(errorReader,b);await errorReader.backendLoadTask?.value
        let replacementText=errorVC.textView.string
        await provider.release("late-error");await old?.value
        check("stale original error cannot alert or clear replacement B",staleAlerts==0 && errorVC.textView.string==replacementText && errorReader.hasCurrentBackendContent)

        let callbackReader=ReaderViewModel(book:book), callbackVC: IbarotTextVC
        callbackVC=IbarotTextVC(callbackReader);callbackVC.regressionBindPayload()
        var callbackCount=0
        callbackReader.onError={ _ in callbackCount += 1; load(callbackReader,b) }
        load(callbackReader,unavailable);let failedTask=callbackReader.backendLoadTask
        await failedTask?.value
        await callbackReader.backendLoadTask?.value
        check("error callback replacement retains its own task/publication",callbackCount==1 && callbackReader.selectedTextVersion==b && callbackReader.hasCurrentBackendContent && callbackVC.textView.string==callbackReader.contentText)

        load(reader,a);await reader.backendLoadTask?.value
        let search=OptionSearchVC(),button=ButtonBoundary(),pop=PopoverBoundary()
        var closeCallback=0
        OptionSearchPopover.regressionBind(vc:search,delegate:vc,sender:button,pop:pop,onCleanUp:{closeCallback += 1})
        func item(_ version:LibraryTextVersionSelection?)->SearchResultItem {
            SearchResultItem(archive:"Sefaria",tableName:"qualified:7",bookId:reader.currentContentId,bookTitle:"Genesis",page:0,part:0,attributedText:NSAttributedString(string:"query"),backendLocator:focus,versionTitle:version?.title,resultLanguage:version?.language)
        }
        let beforePopup=vc.textView.highlights.count
        search.results=[item(b)]
        await search.didSelectItem(0);await vc.textView.waitForHighlights(beforePopup+1)
        await reader.backendLoadTask?.value
        check("within-book original popover delivers same-ID exact edition B",reader.selectedTextVersion==b && reader.hasCurrentBackendContent)
        check("Reader popover uses one original route without numeric redispatch",search.itemDelegate === vc && search.onSelectedItem==nil && vc.textView.highlights.count==beforePopup+1)
        search.results=[item(nil)]
        await search.didSelectItem(0);await vc.textView.waitForHighlights(beforePopup+2)
        await reader.backendLoadTask?.value
        check("within-book unqualified result returns to default edition",reader.selectedTextVersion==nil && reader.hasCurrentBackendContent)
        search.onCleanUp?()
        check("original popover cleanup closes and notifies once",pop.closeCount==1 && closeCallback==1)

        let legacyBook=BooksData(id:99,backendLocator:nil)
        LibraryDataManager.shared.books=[legacyBook]
        let legacy=ReaderViewModel(book:legacyBook);legacy.currentContentId=42
        let legacyVC=IbarotTextVC(legacy),legacySearch=OptionSearchVC()
        OptionSearchPopover.regressionBind(vc:legacySearch,delegate:legacyVC,sender:button,pop:pop)
        legacySearch.results=[SearchResultItem(archive:"1",tableName:"b99",bookId:42,bookTitle:"Legacy",page:1,part:1,attributedText:NSAttributedString(string:"query"))]
        await legacySearch.didSelectItem(0);await legacyVC.textView.waitForHighlights(1)
        check("legacy popover preserves original numeric selection once",legacyVC.textView.highlights==["query"] && legacy.bookConnection.reads==0)

        let other=NumericDelegateBoundary()
        OptionSearchPopover.regressionBind(vc:search,delegate:other,sender:button,pop:pop)
        search.results=legacySearch.results
        search.searchField.stringValue="raw query"
        await search.didSelectItem(0);await other.waitForDelivery()
        check("reused popover preserves other delegate raw numeric callback",search.itemDelegate==nil && other.received.count==1 && other.received[0].0==42 && other.received[0].1=="raw query" && other.received[0].3==10)

        print(String(data:try! JSONEncoder().encode(checks),encoding:.utf8)!)
        print("SUMMARY \(checks.filter(\.passed).count)/\(checks.count)")
        exit(checks.allSatisfy(\.passed) ? 0:1)
    }
}
