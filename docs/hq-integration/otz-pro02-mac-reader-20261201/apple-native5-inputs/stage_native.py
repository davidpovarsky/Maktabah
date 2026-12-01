#!/usr/bin/env python3
"""Freeze actual original AppKit queue/renderer methods with explicit provider/settings/catalog boundaries.
This is a component executable, not the product target, native UI acceptance, or a production content oracle.
"""
import argparse,hashlib,json,pathlib,subprocess,shutil
HERE=pathlib.Path(__file__).resolve().parent
ROOT=HERE.parents[2]
def digest(b): return hashlib.sha256(b).hexdigest()
def between(s,a,b):
 assert s.count(a)==1 and s.count(b)==1,(a,b)
 return s[s.index(a):s.index(b)]
def decl(s,a):
 assert s.count(a)==1,(a,s.count(a))
 start=s.index(a);depth=0
 for i in range(s.index("{",start),len(s)):
  if s[i]=="{":depth+=1
  elif s[i]=="}":
   depth-=1
   if depth==0:return s[start:i+1]+"\n"
 raise ValueError(a)
def main(out,manifest):
 out=pathlib.Path(out).resolve();out.mkdir(parents=True,exist_ok=False)
 source_manifest=json.loads(pathlib.Path(manifest).read_text())
 for e in source_manifest["files"]:
  assert digest((ROOT/e["path"]).read_bytes())==e["sha256"],e["path"]
 core=out/"portable-core"
 subprocess.run(["python3",str(HERE/"run.py"),"stage","--repo",str(ROOT),"--out",str(core),"--variant","candidate"],check=True)
 dest=out/"sources";dest.mkdir()
 entries=[]
 def adddata(name,data,source,note,full=None):
  if isinstance(data,str):data=data.encode()
  (dest/name).write_bytes(data)
  entries.append(dict(name=name,source=source,sha256=digest(data),bytes=len(data),full_source_sha256=full,scope=note))
 def source(path,name=None,extract=None,note="Full original source, unchanged"):
  raw=(ROOT/path).read_text();text=extract(raw)if extract else raw
  adddata(name or path.rsplit("/",1)[1],text,path,note,digest(raw.encode()))
 skip={"Boundaries.swift","CarrierHooks.swift","RegressionMain.swift","OriginalControllerHooks.swift","OriginalSearchHook.swift","OriginalPopoverBindings.swift","ReaderBoundaryMembers.txt"}
 cm=json.loads((core/"INPUTS.json").read_text())
 for e in cm["inputs"]:
  name=e["staged"].split("/")[-1]
  if name in skip:continue
  data=(core/e["staged"]).read_bytes()
  adddata(name,data,e["source"],e.get("extraction") or "Original component input",e.get("full_source_sha256"))
 # Explicit outer boundaries from the source-bound core carrier; no native renderer substitution.
 boundary=(HERE/"Boundaries.swift").read_text()
 boundary=boundary[:boundary.index("@MainActor protocol LibraryDelegate:")]
 for a in ["@MainActor final class TextViewState {","struct Annotation {","struct CleanedTextKey {","struct ProcessedArabicContent {"]:
  boundary=boundary.replace(decl(boundary,a),"")
 boundary=boundary.replace("extension String { func convertToArabicDigits() -> String { self } }\n","")
 boundary=boundary.replace("let mode = await TextViewState.shared.readerTextMode","let mode = TextViewState.shared.readerTextMode")
 # Multiple real typed segments make canonical non-first focus distinguishable from title fallback.
 old="""segments: [LibraryTextSegment(locator: segment, heRef: nil, primaryText: "source "+body, translation: "translation "+body)],"""
 new="""segments: [
                LibraryTextSegment(locator: TextLocator(backend: locator.backend, workKey: locator.workKey, position: .canonicalRef(ref + ":1")), heRef: nil, primaryText: "source before focus", translation: "translation before focus"),
                LibraryTextSegment(locator: segment, heRef: nil, primaryText: "source "+body, translation: "translation "+body),
                LibraryTextSegment(locator: TextLocator(backend: locator.backend, workKey: locator.workKey, position: .canonicalRef(ref + ":4")), heRef: nil, primaryText: "source after focus", translation: "translation after focus")
            ],"""
 assert boundary.count(old)==1;boundary=boundary.replace(old,new)
 boundary+="\nstruct OtzariaLineAnchor: Sendable { let lineIndex: Int; let range: NSRange }\n"
 boundary+="\n@MainActor extension ReaderViewModel { var currentAnnotations: [Annotation] { [] } }\n"
 adddata("NativeOuterBoundaries.swift",boundary,"Tests/HQ/otz-pro02-mac-reader-20261201/Boundaries.swift","Controlled provider/catalog/archive/logging. Actual AppKit types, body rendering, queue, text storage and presentation are not substituted.")
 # Original renderer and complete source-processing/search functions.
 for path in [
  "Source/Core/TextProcessing/ArabicTextRenderer.swift",
  "Source/Core/TextProcessing/String+Arabic.swift",
  "Source/Core/TextProcessing/String+Search.swift",
  "Source/Otzaria/Core/String+OtzariaText.swift",
  "Source/Core/SearchEngine/FtsQueryParser.swift",
  "Source/Core/TextProcessing/TextStorage.swift",
  "Source/Features/Reader/Models/ProcessedArabicContent.swift",
  "Source/Features/Reader/Models/CleanedTextKey.swift",
  "Source/Extensions/PlatformColor+Hex.swift",
  "Source/Features/Reader/Models/IbarotTextOptions.swift",
  "Source/Features/Reader/Protocols/TextViewRenderable.swift"]:
  source(path)
 source("Source/Core/TextProcessing/String+TextCleaning.swift",extract=lambda s:s[:s.index("    func replaceKutubCodes(")]+"}\n",note="Original text cleaning through cleanedText, unchanged; unrelated biography abbreviation methods excluded.")
 source("Source/Features/Annotations/Models/Annotation.swift",extract=lambda s:s[:s.index("// MARK: - Cross-Backend Title Resolution")],note="Complete original Annotation, AnnotationMode, ContentKey and displayTitle models; repository extension not used.")
 source("Source/UI/macOS/ScrollView/RTLScrollView.swift","OriginalNativeScroll.swift",lambda s:"import AppKit\n"+s[s.index("extension NSScrollView {"):],note="Entire original NSScrollView extension; window-specific scrollbar subclass excluded.")
 font=(ROOT/"Source/Core/Configuration/Typhography/ArabicFont.swift").read_text()
 fontenum=between(font,"enum ArabicFont:","    static func registerSingleFont(")+"}\n"
 source("Source/Core/Configuration/Typhography/ArabicFont.swift","OriginalFontNames.swift",lambda s:"import Foundation\n"+fontenum,note="Exact original font cases; process font-registration/logging owner not part of this component.")
 # Original computed AppKit typography, with deterministic isolated preferences instead of app defaults.
 statefile="Source/Core/TextProcessing/TextViewState.swift";state=(ROOT/statefile).read_text()
 statecode="""import Foundation
import AppKit
import CoreText
final class TextViewState: @unchecked Sendable {
    static let shared = TextViewState()
    var showHarakat = true
    var fontName = "Helvetica"
    var fontSize: CGFloat = 19
    var lineHeight: Double = 1
    var clickableAnnotation = true
    var enhancedUnderline = false
    var readerTextMode: LibraryReaderTextMode = .source
    func setReaderTextMode(_ value: LibraryReaderTextMode) { readerTextMode=value }
""" + between(state,"    var currentFont:","    // Default values") + "}\n"
 adddata("OriginalComputedTypography.swift",statecode,statefile,"Exact original computed native font/paragraph/attributes; preference storage/notifications are an explicit deterministic boundary.",digest(state.encode()))
 # Preserve original font-name default lookup used by original text cleaning.
 prefpath="Source/Core/Configuration/UserDefaults+Extensions.swift"
 matches=subprocess.check_output(["git","grep","-l","var textViewFontName:","--","Source"],cwd=ROOT,text=True).splitlines()
 assert len(matches)==1,matches
 prefpath=matches[0];prefs=(ROOT/prefpath).read_text()
 prefcode="import Foundation\nextension UserDefaults {\n"+decl(prefs,"    var textViewFontName:")+"    enum TextViewKeys { static let fontName = \"textViewFontName\" }\n}\n"
 adddata("OriginalFontPreference.swift",prefcode,prefpath,"Original getter/setter; only its exact fontName key is declared in this isolated executable domain.",digest(prefs.encode()))
 # These two original generated color symbols are host/asset boundaries. Never claim app-symbol closure.
 adddata("NativeThemeBoundary.swift","""import AppKit
extension NSColor {
    static var header: NSColor { NSColor(named: "HeaderColor") ?? .textColor }
    static var highlightText: NSColor { NSColor(named: "HighlightText") ?? .systemYellow }
}
@MainActor enum ReusableFunc {
    static func showProgressWindow(_ view: NSView) {}
    static func closeProgressWindow(_ view: NSView) {}
}
""","test-native-theme/progress-boundary","Held asset loading/progress presentation. Original NSFont.withSize is NOT shimmed; any SDK failure must be retained.")
 # Exact native methods in a real NSTextView host. No fake NSTextStorage, queue or render completion.
 vf="Source/UI/macOS/TextView/IbarotTextView.swift";v=(ROOT/vf).read_text()
 klass=v[:v.index("class IbarotTextView: NSTextView {")]+"class IbarotTextView: NSTextView {\n"
 klass+=between(v,"    let state =","    var onAddAnnotation:")
 klass+=decl(v,"    var annotations:")
 klass+=between(v,"    private(set) var currentRenderResult:","    private var annotationClickSetting:")
 klass+=between(v,"    private let taskQueue =","    override var string:")
 for a in ["    override var string:","    var bkId:","    var contentId:","    func displayedRange(for annotation:","    private func displayedRange(forStoredRange","    private func sourceRange(forDisplayedRange"]:
  klass+=decl(v,a)
 klass+="}\n"+between(v,"extension IbarotTextView: TextViewRenderable {","extension IbarotTextView {\n    // MARK: - buildHighlightGroup")
 klass+="""\nextension IbarotTextView {
    func regressionAwaitQueuedRender() async { await queuedBackendRender?.task.value }
    func regressionDrainQueue() async { await taskQueue.enqueue {}.value }
    func regressionEnqueue(_ operation: @escaping @Sendable () async -> Void) -> Task<Void,Never> { taskQueue.enqueue(operation: operation) }
    func regressionCaptureActionOwner() -> (@MainActor () -> Bool)? {
        guard let owner = captureAnnotationActionOwner() else { return nil }
        return { [weak self] in self?.annotationActionIsCurrent(owner) == true }
    }
}
"""
 adddata("OriginalNativeReaderMethods.swift",klass,vf,"Exact source fields/native renderer/apply/queue-await/presentation/scroll methods in real NSTextView; unrelated menu/editor/window wiring excluded. Four read-only test queue/owner hooks appended.",digest(v.encode()))
 vcfile="Source/Features/Reader/macOS/IbarotTextVC.swift";vc=(ROOT/vcfile).read_text()
 presenter="""import AppKit
@MainActor final class NativePresenter {
    let viewModel: ReaderViewModel
    let textView: IbarotTextView
    var textDelegate: IbarotTextView? { textView }
    init(reader: ReaderViewModel, view: IbarotTextView) {
        viewModel=reader;textView=view;view.viewModel=reader;bindContentPayload()
    }
"""+decl(vc,"    private func bindContentPayload(")+"}\n"
 adddata("OriginalPayloadBinding.swift",presenter,vcfile,"Exact original payload callback, wired to real NSTextView in a host shell; full controller/window graph is not compiled.",digest(vc.encode()))
 for name in ["NativeQueueMain.swift","native_run.py"]:
  data=(HERE/name).read_bytes();(out/name).write_bytes(data)
  entries.append(dict(name=name,source="Tests/HQ/otz-pro02-mac-reader-20261201/"+name,sha256=digest(data),bytes=len(data),test=True))
 manifest_out={"base":source_manifest["base"],"source_manifest_sha256":digest(pathlib.Path(manifest).read_bytes()),"scope":"Actual original AppKit renderer, SerialTaskQueue, payload binding, native apply and presentation methods with real NSTextView/NSScrollView/TextKit. Controlled section/catalog/archive, typography preferences, asset/progress boundaries. Not full app typecheck, production data, keyboard/VoiceOver or native UI acceptance.","entries":entries}
 (out/"INPUTS.json").write_text(json.dumps(manifest_out,indent=2)+"\n")
 shutil.copyfile(__file__,out/"stage_native.py")
 print(json.dumps({"path":str(out),"manifest_sha256":digest((out/"INPUTS.json").read_bytes()),"sources":len(list(dest.glob("*.swift")))}))
if __name__=="__main__":
 p=argparse.ArgumentParser();p.add_argument("--out",required=True);p.add_argument("--manifest",required=True)
 a=p.parse_args();main(a.out,a.manifest)
