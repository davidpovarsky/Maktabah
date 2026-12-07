#!/usr/bin/env python3
"""Focused cold-catalog original-method checks. Explicit catalog/RPC/provider ports; no App/UI acceptance."""
import argparse, hashlib, json, pathlib, re, subprocess, sys, time
P=pathlib.Path
CONTROLLER="Source/ZayitSearch/UnifiedSearchSessionController.swift"
EXECUTION="Source/Features/Search/ViewModel/Extensions/Search+Execution.swift"
ADAPTER="Source/LibraryBackend/MaktabahBackendAdapter.swift"
PRESENTATION="Source/ChavrusaText/Search/UI/GlobalSearchSessionPresentation.swift"
COORDINATOR="Source/LibraryBackend/BackendCoordinator.swift"
VIEWMODEL="Source/Features/Search/ViewModel/SearchViewModel.swift"
REGISTRY="Source/LibraryBackend/LegacyIdentityRegistry.swift"
EMBEDDED="Source/SefariaEmbedded/Adapters/SefariaEmbeddedSearchAdapter.swift"
SOURCES=[
"Source/Features/Search/Models/SearchResultItem.swift",
"Source/Features/Library/Models/BooksData.swift",
"Source/LibraryBackend/LibraryBackendModels.swift",
"Source/LibraryBackend/LibraryBackendProtocols.swift",
"Source/Core/SearchEngine/SearchMode.swift",
"Source/ZayitSearch/UnifiedSearchScope.swift",
"Source/Otzaria/Search/OtzariaSearchMode.swift",
"Source/Otzaria/Search/OtzariaSearchModels.swift",
"Source/Otzaria/Compatibility/OtzariaSearchResultResolver.swift",
"Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
"Source/ChavrusaText/SearchContinuation/OriginalSearchPageLedger.swift",
]
def sha(x):return hashlib.sha256(x).hexdigest()
def main(args):
 repo=args.repo.resolve();out=args.output.resolve();out.mkdir(parents=True,exist_ok=False)
 stage=out/"sources";stage.mkdir();original=out/"original-inputs";original.mkdir()
 head=subprocess.check_output(["git","-C",str(repo),"rev-parse","HEAD"],text=True).strip()
 if head!=args.expected_head:raise RuntimeError("Unexpected source HEAD")
 manifest={"head":head,"inputs":[],"excerpts":[],"boundaries":["Controlled catalog readiness only; original LibraryDataManager loader not executed","Explicit provider captures query, returns fixture page","Explicit Embedded runtime/RPC ports; original adapter whole file","Original controller properties and methods; no SwiftUI/Combine observation wiring"],"appUIEngineOrSQLAcceptance":False}
 cache={}
 def source(path):
  if path not in cache:
   b=subprocess.check_output(["git","-C",str(repo),"show",head+":"+path])
   if (repo/path).is_file() and (repo/path).read_bytes()!=b:raise RuntimeError("Dirty source input: "+path)
   name=path.replace("/","__");(original/name).write_bytes(b)
   manifest["inputs"].append({"path":path,"bytes":len(b),"sha256":sha(b)})
   cache[path]=b
  return cache[path].decode()
 def excerpt(path,value,label):
  s=source(path)
  if s.count(value)!=1:raise RuntimeError("Nonunique excerpt "+label)
  manifest["excerpts"].append({"path":path,"label":label,"line":s[:s.index(value)].count("\n")+1,"bytes":len(value.encode()),"sha256":sha(value.encode()),"verbatim":True})
  return value
 def decl(path,prefix):
  s=source(path);matches=list(re.finditer(r"(?m)^    "+re.escape(prefix),s))
  if len(matches)!=1:raise RuntimeError("Nonunique declaration "+prefix)
  start=matches[0].start();end=s.index("\n    }",start)+6
  return excerpt(path,s[start:end],prefix)
 def decls(path,items):return "\n\n".join(decl(path,x) for x in items)
 book=source("Tests/HQ/search/GlobalSearchBookScopeFixtures.swift")
 life=source("Tests/HQ/search/GlobalSearchStartLifetimeFixtures.swift")
 parts=[book[:book.index("@MainActor final class BackendCoordinator")].replace("import Foundation","import Foundation\nimport Observation\nimport Synchronization",1)]
 parts.append(life[life.index("actor ControlledPrecheckEngine"):life.index("@MainActor final class BackendCoordinator")])
 c=life[life.index("@MainActor final class BackendCoordinator"):life.index("@MainActor final class FixtureNavigationOwner")]
 c=c[:c.index("    // Only successful publication")]+"}\n"
 c=c.replace("__ORIGINAL_COORDINATOR_METHODS__",decls(COORDINATOR,["func search(_ request: LibrarySearchRequest)","private func validate(_ requestGeneration: UInt64)","private func perform<T: Sendable>("]))
 parts.append(c)
 fixtures=(repo/"Tests/HQ/search/GlobalSearchColdCatalogFixtures.swift").read_text()
 parts.append(fixtures)
 parts.append(life[life.index("struct LibrarySearchParams"):life.index("@MainActor enum MaktabahBackendAdapter")])
 adapter=decls(ADAPTER,["nonisolated static var usesGenericModels: Bool","static func genericSearchScope(bookIDs: Set<Int>, in manager: LibraryDataManager)","static func searchItem(from hit: LibrarySearchHit)","static func resolveBook(for locator: TextLocator, in manager: LibraryDataManager)"])
 parts.append("@MainActor enum MaktabahBackendAdapter {\n"+adapter+"\n}\n")
 model=life[life.index("enum ViewModelState"):life.index("struct MatchBoundary")]
 model=model[:model.index("    func deliverOriginalBackendNotification")]+ "}\n"
 model=model.replace("__ORIGINAL_VIEWMODEL_METHODS__",decls(EXECUTION,["func effectiveBackendSearchOptions()","private func recordOriginalBackendPage(","func setSelectedBooks(_ bookIds: Set<Int>)","func startSearch() async","func stopSearch()","func clearResults()","func resolveTablesToScan()","func loadNextBackendPage()"])+"\n\n"+decls(VIEWMODEL,["nonisolated func cancelCompletionDismiss()","nonisolated func clearSearchWork()"]))
 parts.append(model)
 parts.append(life[life.index("struct MatchBoundary"):life.index("@MainActor final class UnifiedSearchSessionController")])
 parts.append("typealias OtzariaTextSearchViewModel = OtzariaBoundary\ntypealias ZayitSearchSessionController = ZayitSessionBoundary\nstruct AnyCancellable: Hashable {}\nstruct ZayitSearchHit {}\n")
 cs=source(CONTROLLER);state=cs[cs.index("    // MARK: - Search State"):cs.index("    init()")]
 excerpt(CONTROLLER,state,"Original controller state declarations including observers and weak model")
 methods=decls(CONTROLLER,["var isSefaria: Bool","var availableScopes: [UnifiedSearchScope]","func runSearch()","private func runSefariaSearch(query: String)","func cancelSearch()","func clearResults()","func clearFilter()","func handleBackendChanged()","private func stopEngineWork()","private var originalBackendIsBusy: Bool","private func nativeContinuationInputChanged()","private func observeSefariaState(generation: Int)","func searchInBook(_ item: SearchResultItem)","private func prepareCatalogSearchBook(_ item: SearchResultItem, backend: BackendID)","private func catalogSearchBook(from item: SearchResultItem, backend: BackendID)","func resolveBook(from item: SearchResultItem)","func configurationDidChange()"])
 methods+="\n"+decls(PRESENTATION,["var supportsSefariaOptions: Bool","var requestConfiguration: [String]","var resultsAreDirty: Bool","var optionsValidationMessage: String?"])
 accessors="""
    init(model: SearchViewModel) { searchViewModel = model }
    func fixtureSeal() { hasSubmitted = true; submittedConfiguration = requestConfiguration }
    func fixtureColdTask() -> Task<Void, Never>? { searchBookResolutionTask }
    func fixtureSearchTask() -> Task<Void, Never>? { sefariaSearchTask }
    func fixtureBusy() -> Bool { originalBackendIsBusy }
    func runOtzariaSearch(query: String) { preconditionFailure("Native engine outside fixture") }
    func runZayitSearch(query: String) { preconditionFailure("Zayit engine outside fixture") }
"""
 parts.append("@MainActor final class UnifiedSearchSessionController {\n"+state+methods+accessors+"}\n")
 registry=source(REGISTRY)
 old="    static let shared = LegacyIdentityRegistry()\n";new="    static let shared = LegacyIdentityRegistry(defaults: ScopeFixtureDefaults.make(), persistenceDelay: 3600)\n"
 if registry.count(old)!=1:raise RuntimeError("Registry wiring changed")
 staged_registry=registry.replace(old,new,1)
 assert staged_registry.replace(new,old,1)==registry
 (stage/"LegacyIdentityRegistry.swift").write_text(staged_registry)
 manifest["registryWiring"]={"onlyChange":"shared initializer injects owned UserDefaults","wholeFileInverse":True,"sha256":sha(staged_registry.encode())}
 for path in SOURCES:(stage/P(path).name).write_text(source(path))
 refs=source("Source/Sefaria/Domain/SefariaModels.swift")
 refs="import Foundation\n"+refs[refs.index("enum SefariaRef {"):]
 (stage/"OriginalSefariaRef.swift").write_text(refs)
 (stage/"SefariaEmbeddedSearchAdapter.swift").write_text(source(EMBEDDED))
 harness="\n\n".join(parts)
 if "__ORIGINAL_" in harness:raise RuntimeError("Unexpanded fixture insertion")
 (stage/"OriginalColdCatalog.swift").write_text(harness)
 controls=(repo/"Tests/HQ/search/GlobalSearchColdCatalogControls.swift").read_bytes()
 (stage/"GlobalSearchColdCatalogControls.swift").write_bytes(controls)
 manifest["fixtureSHA256"]=sha(fixtures.encode());manifest["controlsSHA256"]=sha(controls)
 manifest["composedHarnessSHA256"]=sha(harness.encode());manifest["driverSHA256"]=sha(P(__file__).read_bytes())
 (out/"INPUTS.json").write_text(json.dumps(manifest,indent=2)+"\n")
 swiftc="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
 ver=subprocess.check_output([swiftc,"--version"])
 (out/"swift-version.txt").write_bytes(ver)
 module=out.parent/"module-cache";module.mkdir(exist_ok=True)
 cmd=[swiftc,"-swift-version","6","-strict-concurrency=complete","-warnings-as-errors","-parse-as-library","-module-cache-path",str(module)]+[str(p) for p in sorted(stage.glob("*.swift"))]+["-o",str(out/"controls")]
 (out/"COMMAND.json").write_text(json.dumps(cmd,indent=2)+"\n")
 start=time.monotonic();c=subprocess.run(cmd,capture_output=True,timeout=180)
 (out/"compile.stdout").write_bytes(c.stdout);(out/"compile.stderr").write_bytes(c.stderr)
 result={"head":head,"compileExit":c.returncode,"PASS":0,"FAIL":0,"NOT_RUN":"all" if c.returncode else 0,"appUIEngineOrSQLAcceptance":False,"toolchain":ver.decode().strip()}
 rc=c.returncode
 if rc==0:
  q=subprocess.run([str(out/"controls")],capture_output=True,timeout=45)
  (out/"run.stdout").write_bytes(q.stdout);(out/"run.stderr").write_bytes(q.stderr)
  result["runExit"]=q.returncode;result["binarySHA256"]=sha((out/"controls").read_bytes())
  if q.returncode==0:
   report=json.loads(q.stdout);result.update(report);rc=1 if report["FAIL"] else 0
  else:rc=q.returncode
 result["elapsedSeconds"]=time.monotonic()-start;result["exitCode"]=rc
 (out/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
 print(json.dumps({k:v for k,v in result.items() if k!="cases"}));return rc
if __name__=="__main__":
 a=argparse.ArgumentParser(description=__doc__);a.add_argument("--repo",type=P,required=True);a.add_argument("--output",type=P,required=True);a.add_argument("--expected-head",required=True)
 sys.exit(main(a.parse_args()))
