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
        let data=try! JSONEncoder().encode(checks)
        print(String(data:data,encoding:.utf8)!)
        print("SUMMARY \(checks.filter(\.passed).count)/\(checks.count)")
        exit(checks.allSatisfy(\.passed) ? 0:1)
    }
}
