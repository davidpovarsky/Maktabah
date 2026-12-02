import AppKit
import Foundation

struct Check: Codable { let name: String; let passed: Bool }
struct EqualEditionWitness: Codable {
    let bodyEquality: Bool
    let oldOwnerFalse: Bool
    let staleRestoreFalse: Bool
    let defaultVersionIsNil: Bool
    let ownerWasCaptured: Bool
    let ownerAtCapture: Bool?
    let ownerAfterDefault: Bool?
    let aBody: String
    let defaultBody: String
    let aUnicodeScalars: [UInt32]
    let defaultUnicodeScalars: [UInt32]
    let nativeASource: String?
    let nativeABody: String
    let nativeDefaultSource: String?
    let nativeDefaultBody: String
    let aVersion: LibraryTextVersionSelection?
    let defaultVersion: LibraryTextVersionSelection?
    let aToken: String
    let aGeneration: UInt64
    let defaultToken: String
    let defaultGeneration: UInt64
    let loadedToken: String?
    let selectedVersion: LibraryTextVersionSelection?
    let loadedVersion: LibraryTextVersionSelection?
    let hasCurrentBackendContent: Bool
}
@MainActor final class TraceTextView: IbarotTextView {
    struct Event: Codable { let kind: String; let location: Int; let length: Int; let source: String?; let displayed: String }
    var events: [Event] = []
    var onSelection: (@MainActor () -> Void)?
    private func record(_ kind: String, _ range: NSRange = NSRange(location: 0,length: 0)) {
        events.append(.init(kind:kind,location:range.location,length:range.length,
            source:currentRenderResult?.sourceText,displayed:textStorage?.string ?? ""))
    }
    override func setSelectedRange(_ charRange: NSRange) {
        super.setSelectedRange(charRange)
        record("selection",charRange)
        onSelection?()
    }
    override func scrollRangeToVisible(_ range: NSRange) {
        record("scroll",range);super.scrollRangeToVisible(range)
    }
    override func showFindIndicator(for charRange: NSRange) {
        record("find",charRange);super.showFindIndicator(for:charRange)
    }
    override func scrollToBeginningOfDocument(_ sender: Any?) {
        record("begin");super.scrollToBeginningOfDocument(sender)
    }
}
actor QueueGate {
    private var held: CheckedContinuation<Void,Never>?
    private var arrival: CheckedContinuation<Void,Never>?
    func hold() async {
        await withCheckedContinuation { c in held=c;arrival?.resume();arrival=nil }
    }
    func wait() async {
        if held != nil { return }
        await withCheckedContinuation { arrival=$0 }
    }
    func release() { held?.resume();held=nil }
}
@main struct NativeQueueMain {
    @MainActor static func main() async {
        _ = NSApplication.shared
        var checks:[Check]=[]
        func check(_ name:String,_ value:Bool) { checks.append(.init(name:name,passed:value)) }
        let provider=BackendCoordinator.shared.boundary
        let work=TextLocator(backend:.sefaria,workKey:"Genesis",position:.canonicalRef("Genesis"))
        let focus=TextLocator(backend:.sefaria,workKey:"Genesis",position:.canonicalRef("Genesis 1:3"))
        let book=BooksData(id:7,locator:work)
        let a=LibraryTextVersionSelection(title:"Edition A",language:"en")
        let b=LibraryTextVersionSelection(title:"Edition B",language:"en")
        LibraryDataManager.shared.books=[book]
        func surface(_ reader:ReaderViewModel)->(NativePresenter,TraceTextView,NSScrollView) {
            let view=TraceTextView(usingTextLayoutManager:true)
            view.frame=NSRect(x:0,y:0,width:560,height:800)
            view.isHorizontallyResizable=false;view.isVerticallyResizable=true
            view.textContainer?.widthTracksTextView=true
            let scroll=NSScrollView(frame:NSRect(x:0,y:0,width:580,height:400))
            scroll.hasVerticalScroller=true;scroll.documentView=view
            let presenter=NativePresenter(reader:reader,view:view)
            return (presenter,view,scroll)
        }
        let reader=ReaderViewModel(book:book)
        let (presenter,view,scroll)=surface(reader)
        let loadA=reader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))!
        let pubA=await reader.completeMacBackendContent(loadA)!
        await view.regressionAwaitQueuedRender()
        check("original queued renderer applies real attributed NSTextStorage before receipt",view.currentRenderResult?.sourceText==pubA.content.nash && view.textStorage?.string==view.currentRenderResult?.attributedString.string && !(view.textStorage?.string.isEmpty ?? true))
        let captureA=view.regressionCaptureActionOwner()
        check("actual completed native publication authorizes its owner",captureA?()==true)

        view.events=[]
        let restored=await view.restoreBackendPresentation(pubA,selection:NSRange(location:1,length:3),query:"source",mode:.contains,nearDistance:10,scrollPosition:nil,tocTitle:"localized alternate title absent from body")
        let mappedFocus=reader.backendRenderModel!.renderedSegment(for:focus)!.visualRange
        let displayFocus=view.currentRenderResult!.displayedRange(forSourceRange:mappedFocus)
        let finds=view.events.filter{$0.kind=="find"}
        check("saved selection/highlight runs after actual original TextKit publication",restored && !view.events.isEmpty && view.events.allSatisfy{$0.source==pubA.content.nash && !$0.displayed.isEmpty})
        check("non-first canonical focus survives absent alternate TOC title",displayFocus.location>0 && finds.last.map{NSIntersectionRange(NSRange(location:$0.location,length:$0.length),displayFocus).length>0}==true && !view.events.contains{$0.kind=="begin"})

        let beforeRedraw=view.currentRenderResult?.sourceText
        reader.refreshCurrentPage(keepScrollPosition:true)
        await view.regressionAwaitQueuedRender()
        check("original redraw keeps owning exact body and retires older rendered selection owner",view.currentRenderResult?.sourceText==beforeRedraw && captureA?()==false && view.regressionCaptureActionOwner()?()==true)

        // Hold the original queue, enqueue actual original helper calls, then invalidate
        // their captured publication before they can mutate NSTextStorage/layout.
        let gate=QueueGate()
        let barrier=view.regressionEnqueue{await gate.hold()}
        await gate.wait()
        view.events=[]
        await view.highlightAndScrollToText("source",mode:.contains,nearDistance:10)
        await view.scrollToTOC(title:"missing")
        let ann=Annotation(id:1,bkId:book.id,contentId:pubA.content.id,range:NSRange(location:1,length:2),rangeDiacritics:NSRange(location:1,length:2),colorHex:"#FF9300",type:.highlight,note:nil,createdAt:0,context:"source",page:1,part:1)
        await view.highlightAndScrollToAnns(ann)
        reader.applyTextVersion(.exact(b))
        await gate.release();await barrier.value;await view.regressionDrainQueue()
        check("original queued query/TOC/annotation helpers reject captured obsolete owner inside native mutations",view.events.isEmpty)

        let loadB=reader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(b))!
        let pubB=await reader.completeMacBackendContent(loadB)!
        await view.regressionAwaitQueuedRender()
        view.events=[]
        let stale=await view.restoreBackendPresentation(pubA,selection:NSRange(location:1,length:3),query:"source",mode:.contains,nearDistance:10,scrollPosition:CGPoint(x:0,y:100))
        check("old A native receipt cannot select/highlight/scroll current B",!stale && view.events.isEmpty && view.currentRenderResult?.sourceText==pubB.content.nash)

        // Real NSTextView selection callback starts a replacement original load.
        // The old queued presentation must stop before highlight/scroll/find.
        await provider.holdNext(.section,name:"native-reentrant")
        var replacement:MacReaderContentLoad?
        view.events=[]
        view.onSelection={
            view.onSelection=nil
            replacement=reader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))
        }
        let reentrant=await view.restoreBackendPresentation(pubB,selection:NSRange(location:1,length:3),query:"source",mode:.contains,nearDistance:10,scrollPosition:CGPoint(x:0,y:100))
        check("reentrant original selection callback revokes remaining native presentation",!reentrant && !view.events.contains{$0.kind=="find" || $0.kind=="scroll"} && view.string.isEmpty)
        await provider.wait("native-reentrant")
        await provider.release("native-reentrant")
        if let replacement { _=await reader.completeMacBackendContent(replacement) }
        await view.regressionAwaitQueuedRender()

        var alerts=0;reader.onError={_ in alerts += 1}
        let unavailable=LibraryTextVersionSelection(title:"UNAVAILABLE",language:"en")
        let failed=reader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(unavailable))!
        let failedPublication=await reader.completeMacBackendContent(failed)
        await view.regressionDrainQueue()
        check("failed exact edition clears real old NSTextStorage and cannot return native authority",failedPublication==nil && alerts==1 && view.string.isEmpty && view.currentRenderResult==nil)

        let cancelledReader=ReaderViewModel(book:book)
        let (cancelPresenter,cancelView,cancelScroll)=surface(cancelledReader)
        await provider.holdNext(.section,name:"native-cancel")
        let cancelLoad=cancelledReader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))!
        let cancelWait=Task{@MainActor in await cancelledReader.completeMacBackendContent(cancelLoad)}
        await provider.wait("native-cancel");cancelWait.cancel()
        await provider.release("native-cancel")
        let cancelPublication=await cancelWait.value
        await cancelView.regressionDrainQueue()
        check("cancelled original provider cannot publish real native text",cancelPublication==nil && cancelView.string.isEmpty && cancelView.currentRenderResult==nil)

        // Invalidate after the original payload has enqueued actual rendering,
        // before MainActor can apply that queued result. No second render cancels it.
        let staleReader=ReaderViewModel(book:book)
        let (stalePresenter,staleView,staleScroll)=surface(staleReader)
        let originalPayload=staleReader.onPayloadChanged!
        staleReader.onPayloadChanged={payload in
            originalPayload(payload)
            if payload.content != nil { staleReader.applyTextVersion(.exact(b)) }
        }
        let staleLoad=staleReader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(a))!
        let noPublication=await staleReader.completeMacBackendContent(staleLoad)
        await staleView.regressionAwaitQueuedRender()
        check("queued original render revalidates captured publication before native apply",noPublication==nil && staleView.string.isEmpty && staleView.currentRenderResult==nil)

        await provider.useSameBody(true)
        let equalReader=ReaderViewModel(book:book)
        let (equalPresenter,equalView,equalScroll)=surface(equalReader)
        // This case requires equal rendered bytes, including original bidi controls.
        // Match the held provider's default "he" source metadata while preserving
        // explicit selection versus nil/default request and distinct original tokens.
        let equalVersion=LibraryTextVersionSelection(title:"Edition A",language:"he")
        let equalA=equalReader.beginMacBackendContent(book:book,locator:focus,versionIntent:.exact(equalVersion))!
        let equalPubA=await equalReader.completeMacBackendContent(equalA)!
        await equalView.regressionAwaitQueuedRender()
        let equalOwner=equalView.regressionCaptureActionOwner()
        let nativeASource=equalView.currentRenderResult?.sourceText
        let nativeABody=equalView.string
        let ownerAtCapture=equalOwner?()
        let equalDefault=equalReader.beginMacBackendContent(book:book,locator:focus,versionIntent:.providerDefault)!
        let defaultPub=await equalReader.completeMacBackendContent(equalDefault)!
        await equalView.regressionAwaitQueuedRender()
        let equalStale=await equalView.restoreBackendPresentation(equalPubA,selection:nil,query:"source",mode:.contains,nearDistance:10,scrollPosition:nil)
        let ownerAfterDefault=equalOwner?()
        let equalWitness=EqualEditionWitness(
            bodyEquality:equalPubA.content.nash==defaultPub.content.nash,
            oldOwnerFalse:ownerAfterDefault==false,
            staleRestoreFalse:!equalStale,
            defaultVersionIsNil:defaultPub.version==nil,
            ownerWasCaptured:equalOwner != nil, ownerAtCapture:ownerAtCapture,
            ownerAfterDefault:ownerAfterDefault,
            aBody:equalPubA.content.nash,defaultBody:defaultPub.content.nash,
            aUnicodeScalars:equalPubA.content.nash.unicodeScalars.map(\.value),
            defaultUnicodeScalars:defaultPub.content.nash.unicodeScalars.map(\.value),
            nativeASource:nativeASource,nativeABody:nativeABody,
            nativeDefaultSource:equalView.currentRenderResult?.sourceText,nativeDefaultBody:equalView.string,
            aVersion:equalPubA.version,defaultVersion:defaultPub.version,
            aToken:equalPubA.token.id.uuidString,aGeneration:equalPubA.token.generation,
            defaultToken:defaultPub.token.id.uuidString,defaultGeneration:defaultPub.token.generation,
            loadedToken:equalReader.loadedBackendContentToken?.id.uuidString,
            selectedVersion:equalReader.selectedTextVersion,loadedVersion:equalReader.loadedBackendTextVersion,
            hasCurrentBackendContent:equalReader.hasCurrentBackendContent)
        print("EQUAL_EDITION_DIAGNOSTIC "+String(data:try! JSONEncoder().encode(equalWitness),encoding:.utf8)!)
        check("equal-byte exact→default preserves body but cannot revive old original token or native owner",equalPubA.content.nash==defaultPub.content.nash && equalOwner?()==false && !equalStale && defaultPub.version==nil)

        let legacyBook=BooksData(id:99,backendLocator:nil),legacy=ReaderViewModel(book:BooksData(id:99,backendLocator:nil))
        let (legacyPresenter,legacyView,legacyScroll)=surface(legacy)
        let legacyBody=BookContent(id:42,nash:"LEGACY original body",page:1,part:1)
        legacy.bookConnection.content=legacyBody
        var snapshot=ReaderState();snapshot.currentBook=legacyBook;snapshot.currentID=42
        let immediate=legacy.restore(from:snapshot)
        await legacyView.regressionDrainQueue()
        legacyView.events=[]
        await legacyView.highlightAndScrollToText("LEGACY",mode:.contains,nearDistance:10)
        await legacyView.regressionDrainQueue()
        check("legacy synchronous restore and original queued native highlight remain functional",immediate?.id==42 && legacy.contentText==legacyBody.nash && legacyView.currentRenderResult?.sourceText==legacyBody.nash && legacyView.events.contains{$0.kind=="find"})

        // Retain host surfaces until all native callbacks have completed.
        withExtendedLifetime((presenter,scroll,cancelPresenter,cancelScroll,stalePresenter,staleScroll,equalPresenter,equalScroll,legacyPresenter,legacyScroll)) {}
        print("CHECKS "+String(data:try! JSONEncoder().encode(checks),encoding:.utf8)!)
        print("TRACE "+String(data:try! JSONEncoder().encode(finds),encoding:.utf8)!)
        print("SUMMARY \(checks.filter(\.passed).count)/\(checks.count)")
        exit(checks.allSatisfy(\.passed) ? 0:1)
    }
}
