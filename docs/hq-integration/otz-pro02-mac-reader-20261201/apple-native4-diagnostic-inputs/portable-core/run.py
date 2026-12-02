#!/usr/bin/env python3
"""Source-bound macOS orchestration component proof. Linux carriers are not AppKit acceptance."""
import argparse, hashlib, json, pathlib, shutil, subprocess, sys
BASE="9ab9261f5f145eec7f1c510fa74e9076f766ca3d"
HERE=pathlib.Path(__file__).resolve().parent
OWNER="Source/Features/Reader/ViewModel/ReaderViewModel.swift"
READER="Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift"
MAC="Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift"
VC="Source/Features/Reader/macOS/IbarotTextVC.swift"
SEARCH="Source/Features/Search/macOS/OptionSearchVC.swift"
def digest(data): return hashlib.sha256(data).hexdigest()
def between(raw,start,end):
 assert raw.count(start)==1,start
 assert raw.count(end)==1,end
 a,b=raw.index(start),raw.index(end)
 assert b>a
 return raw[a:b]
def decl(raw,start):
 assert raw.count(start)==1,start
 a=raw.index(start);i=raw.index("{",a);depth=0
 for k in range(i,len(raw)):
  if raw[k]=="{":depth+=1
  elif raw[k]=="}":
   depth-=1
   if depth==0:return raw[a:k+1]+"\n"
 raise AssertionError(start)
def mac(raw):return raw.replace("#if os(macOS)","#if MAC_READER_BOUNDARY")
def stage(repo,out,variant,main):
 repo,out=pathlib.Path(repo).resolve(),pathlib.Path(out).resolve()
 out.mkdir(parents=True,exist_ok=False);destination=out/variant;destination.mkdir()
 manifest={"base":BASE,"variant":variant,"main":main,"scope":"Actual original Reader methods, edition owner, AppKit search handoff/legacy state methods, original coordinator/models/cache. Controlled provider, catalog, archive and native sink boundaries. macOS Foundation branches enabled as MAC_READER_BOUNDARY; not Apple SDK or production acceptance.","inputs":[]}
 def raw(path):return subprocess.check_output(["git","show",BASE+":"+path],cwd=repo).decode() if variant=="baseline" else (repo/path).read_text()
 def add(path,name,transform=None,note=None):
  original=raw(path);text=transform(original) if transform else original;data=text.encode()
  (destination/name).write_bytes(data)
  manifest["inputs"].append({"source":path,"staged":variant+"/"+name,"full_source_sha256":digest(original.encode()),"sha256":digest(data),"bytes":len(data),"extraction":note})
 add(READER,"OriginalReaderMethods.swift",lambda s:"import Foundation\nimport Observation\n"+mac(between(s,"extension ReaderViewModel {","    func loadTOC(book:"))+"}\n","Exact initial/typed/internal load methods; existing macOS conditional branches enabled by named test flag, imports and extension closure only.")
 members=(HERE/"ReaderBoundaryMembers.txt").read_text()
 def owner(s):
  book=decl(s,"    var currentBook:")
  edition=between(s,"    // MARK: - Selected text edition","    enum PendingReaderScrollTarget:")
  computed=between(s,"    var diacriticsText:","    // MARK: - Dependencies")
  core=decl(s,"    func updateContentState(with content:")
  return "import Foundation\nimport Observation\n@MainActor @Observable\nfinal class ReaderViewModel {\n"+mac(book+edition+members+computed+core+decl(s,"    var currentLocator:"))+"}\n"
 add(OWNER,"OriginalReaderOwner.swift",owner,"Exact original owner/edition/publication/getters/core publisher. Carrier fields are explicit; the old unguarded readerState getter is a documented platform prerequisite, not claimed Mac compiler acceptance.")
 add(MAC,"OriginalMacState.swift",lambda s:"import Foundation\n"+between(s,"struct ContentRenderPayload:","extension ReaderViewModel {")+"\nextension ReaderViewModel {\n"+decl(s,"    func updateState(_ state:")+"    @discardableResult\n"+decl(s,"    func restore(from state:")+decl(s,"    func refreshCurrentPage(")+(decl(s,"    func beginMacBackendContent(")+decl(s,"    func beginMacBackendRestore(")+decl(s,"    func completeMacBackendContent(") if "    func beginMacBackendContent(" in s else "")+"}\n","Exact payload declaration and original update/restore/redraw methods. No synchronous restore rewrite.")
 add("Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift","OriginalFetchByID.swift",lambda s:"import Foundation\nextension ReaderViewModel {\n"+decl(s,"    func fetchContentById(")+"}\n","Exact original registered destination navigation.")
 add(VC,"OriginalControllerHooks.swift",lambda s:"import Foundation\n@MainActor extension IbarotTextVC {\n"+decl(s,"    private func waitForSearchLayoutSettle(")+decl(s,"    private func bindContentPayload(")+"    func regressionBindPayload() { bindContentPayload() }\n"+decl(s,"    func didSelectBook(for book:")+decl(s,"    func didSelectResult(for id:")+decl(s,"    func handleDelegate(")+(decl(s,"    func didSelectBackendResult(")+decl(s,"    private func beginBackendSelection(")+decl(s,"    private func awaitBackendPresentation(")+decl(s,"    private func cancelPendingBackendPresentation(")+decl(s,"    private func startBackendPresentation(") if "    func didSelectBackendResult(" in s else "")+"}\n","Exact original library/result delegate and content selection methods; unused archive/display UI is held.")
 add(SEARCH,"OriginalSearchHook.swift",lambda s:"import Foundation\n@MainActor extension OptionSearchVC {\n"+decl(s,"    func didSelectItem(_ row:")+"}\n","Exact existing AppKit result selection handoff.")
 pop="Source/Features/Search/macOS/OptionSearchPopover.swift"
 def popover(s):
  start="        if let reader = delegate as? IbarotTextVC {" if "        if let reader = delegate as? IbarotTextVC {" in s else "        vc.onSelectedItem ="
  body=between(s,start,"        vc.onCleanUp =")+decl(s,"        vc.onCleanUp =")
  return "import Foundation\n@MainActor enum OptionSearchPopover {\n    static func regressionBind(vc: OptionSearchVC, delegate: OptionSearchDelegate?, sender: ButtonBoundary, pop: PopoverBoundary, onCleanUp: (@MainActor () -> Void)? = nil) {\n"+body+"    }\n}\n"
 add(pop,"OriginalPopoverBindings.swift",popover,"Exact original result and dismissal callback assignments. Native show/appearance/input controls are held, no AppKit claim.")
 add("Source/LibraryBackend/MaktabahBackendAdapter.swift","OriginalContentAdapter.swift",lambda s:"import Foundation\n@MainActor extension MaktabahBackendAdapter {\n"+decl(s,"    static func content(from section:")+"}\n","Exact original render-model to BookContent adapter.")
 for path in ["Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift","Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift","Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift","Source/LibraryBackend/LibraryBackendModels.swift","Source/LibraryBackend/LibraryBackendProtocols.swift","Source/Features/Search/Models/SearchResultItem.swift","Source/Core/SearchEngine/SearchMode.swift","Source/Features/Reader/Models/ReaderState.swift","Source/Features/Reader/Models/BookContent.swift","Source/Core/SearchEngine/SerialTaskQueue.swift"]:
  add(path,path.rsplit("/",1)[1])
 add("Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift","LibraryStudyLayoutPreferences.swift",lambda s:s[:s.index("/// A small bounded preference store")],"Exact snapshot field model; no preference-store writes.")
 add("Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift","ReaderScrollTarget.swift",lambda s:between(s,"enum ReaderScrollTarget:","enum ReaderBackendPagingCoordinator:"),"Exact original scroll enum.")
 add("Source/Sefaria/Domain/SefariaModels.swift","SefariaRef.swift",lambda s:"import Foundation\n"+s[s.index("enum SefariaRef {"):],"Exact original ref resolver.")
 def registry(s):
  s=s[:s.index("/// Canonical book IDs shared by backend-specific locators.")]
  old="static let shared = LegacyIdentityRegistry()";assert s.count(old)==1
  return s.replace(old,"static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: RegressionStorage.suite)!, persistenceDelay: 3600)")
 add("Source/LibraryBackend/LegacyIdentityRegistry.swift","LegacyIdentityRegistry.swift",registry,"Only shared initializer uses isolated test defaults; original registry logic preserved.")
 add("Source/Features/Reader/Cache/BookPageCache.swift","BookPageCache.swift",lambda s:s.replace("import OSLog\n",""),"Complete original raw/processed cache, unused OSLog import removed on Linux.")
 for name in ["Boundaries.swift","CarrierHooks.swift",main,"ReaderBoundaryMembers.txt"]:
  data=(HERE/name).read_bytes();(destination/name).write_bytes(data)
  manifest["inputs"].append({"source":"Tests/HQ/otz-pro02-mac-reader-20261201/"+name,"staged":variant+"/"+name,"sha256":digest(data),"bytes":len(data),"test_boundary":name not in ["RegressionMain.swift","RegressionReview2.swift"]})
 shutil.copyfile(__file__,out/"run.py");(out/"INPUTS.json").write_text(json.dumps(manifest,indent=2)+"\n")
 print(json.dumps({"variant":variant,"path":str(out),"manifest_sha256":digest((out/"INPUTS.json").read_bytes())}))
def run(inputs,output,compiler):
 inputs,output=pathlib.Path(inputs).resolve(),pathlib.Path(output).resolve();output.mkdir(parents=True,exist_ok=False)
 m=json.loads((inputs/"INPUTS.json").read_text());v=m["variant"]
 for entry in m["inputs"]:
  data=(inputs/entry["staged"]).read_bytes();assert len(data)==entry["bytes"] and digest(data)==entry["sha256"],entry
 result={"base":BASE,"variant":v,"scope":m["scope"],"manifest_sha256":digest((inputs/"INPUTS.json").read_bytes()),"runner_sha256":digest(pathlib.Path(__file__).read_bytes())}
 def invoke(argv,timeout):
  try:
   p=subprocess.run(argv,capture_output=True,text=True,timeout=timeout);return p.returncode,p.stdout,p.stderr,"completed"
  except subprocess.TimeoutExpired as e:
   decode=lambda x:x.decode(errors="replace") if isinstance(x,bytes) else (x or "")
   return None,decode(e.stdout),decode(e.stderr)+"\nTIMEOUT\n","timeout"
  except OSError as e:return None,"",str(e),"not_started"
 def save():(output/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
 code,out,err,status=invoke([compiler,"--version"],30);(output/"toolchain.txt").write_text(out+err)
 result.update(toolchain=out.strip(),toolchain_exit=code,toolchain_status=status);save()
 if code!=0:return 1
 argv=[compiler,"-j","1","-swift-version","6","-strict-concurrency=complete","-warnings-as-errors","-parse-as-library","-module-cache-path",str(output/"ModuleCache"),"-D","MAC_READER_BOUNDARY"]
 if v=="candidate":argv+=["-D","MAC_READER_CANDIDATE"]
 argv += [str(p) for p in sorted((inputs/v).glob("*.swift"))]+["-o",str(output/"regression")]
 code,out,err,status=invoke(argv,180);(output/"compile.stdout").write_text(out);(output/"compile.stderr").write_text(err)
 result.update(compile_argv=argv,compile_exit=code,compile_status=status);save()
 if code!=0:print(json.dumps({"variant":v,"compile_exit":code}));return 1
 code,out,err,status=invoke([str(output/"regression")],45);(output/"run.stdout").write_text(out);(output/"run.stderr").write_text(err)
 result.update(run_exit=code,run_status=status,binary_sha256=digest((output/"regression").read_bytes()))
 if "\nSUMMARY " in out:
  checks=json.loads(out.split("\nSUMMARY ",1)[0]);result.update(checks=checks,passed=sum(x["passed"] for x in checks),failed=sum(not x["passed"] for x in checks))
 save();print(json.dumps({k:result.get(k) for k in ["variant","compile_exit","run_exit","passed","failed"]}))
 return 0 if code==(1 if v=="baseline" else 0) else 1
p=argparse.ArgumentParser();sp=p.add_subparsers(dest="command",required=True)
s=sp.add_parser("stage");s.add_argument("--repo",required=True);s.add_argument("--out",required=True);s.add_argument("--variant",choices=["baseline","candidate"],required=True);s.add_argument("--main",choices=["RegressionMain.swift","RegressionReview2.swift"],default="RegressionMain.swift")
r=sp.add_parser("run");r.add_argument("--inputs",required=True);r.add_argument("--output",required=True);r.add_argument("--swiftc",required=True)
a=p.parse_args()
if a.command=="stage":stage(a.repo,a.out,a.variant,a.main)
else:sys.exit(run(a.inputs,a.output,a.swiftc))
