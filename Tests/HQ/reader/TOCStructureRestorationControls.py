#!/usr/bin/env python3
"""Source-bound original TOC durable restoration; matched host component pair."""
from pathlib import Path
import argparse, ast, datetime, hashlib, json, os, subprocess, time, uuid

BASE = "7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f"
MODEL = "Source/Features/Reader/ViewModel/BookTOCViewModel.swift"
CONTENT = "Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift"
OWNER = "Source/Features/Reader/ViewModel/ReaderViewModel.swift"
STATE = "Source/Features/Reader/Models/ReaderState.swift"
SESSION = "Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift"
MANAGER = "Source/UI/iOS/Managers/iOSReaderSessionManager.swift"
NAV = "Source/UI/iOS/Managers/iOSNavigationManager.swift"
COORD = "Source/LibraryBackend/BackendCoordinator.swift"
ADAPTER = "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift"
WORKSPACE = "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceModels.swift"
HOST = "Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift"
MAC = "Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift"
PRODUCT = [MODEL, CONTENT, OWNER, STATE, SESSION, MANAGER, NAV, COORD, ADAPTER, WORKSPACE, HOST, MAC]
BOUNDARY = "Tests/HQ/reader/TOCStructureRestorationBoundary.swift"
FIXTURE = "Tests/HQ/reader/TOCStructureRestorationTests.swift"
DRIVER = "Tests/HQ/reader/TOCStructureRestorationControls.py"
OLD_DRIVER = "Tests/HQ/reader/TOCErrorRecoveryControls.py"
EXTRA = [
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift",
    "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift",
    "Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift",
    "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
    "Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift",
    "Source/ChavrusaText/Navigation/ReaderSessionRestoreCoordinator.swift",
    "Source/ChavrusaText/Navigation/SerializedSessionWriter.swift",
    "Source/Features/Reader/Models/BookContent.swift",
    "Source/Core/AppCoordinator/AppMode.swift",
    "Source/Core/SearchEngine/SearchMode.swift",
    "Source/ChavrusaText/StudyWorkspace/StudyWorkspacePersistence.swift",
    "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceMappingOwnership.swift",
    "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceStore.swift",
    STATE, SESSION, MANAGER, WORKSPACE, CONTENT,
]
NAVIGATION = "Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift"
IOS = "Source/Features/Reader/ViewModel/Extensions/Reader+iOS.swift"
VMSTATE = "Source/Core/ViewModels/Protocols/ViewModelProtocols.swift"
RESOLVER = "Source/ChavrusaText/Navigation/TargetBackendBookResolver.swift"
SCOPE = ("Complete original TOC/content/request/SQLite identity/codec/session-writer/Store/persistence sources; "
         "verbatim original reader and session/workspace restore/capture declarations with explicit carrier/"
         "transport/catalog/unused search-type boundaries. Only the original selected-setter iOS conditional "
         "arm is projected for host execution; no original product flags or code are altered. No live provider, "
         "mounted UI, full app, cold app relaunch, Study22 or release acceptance.")
def sha(b): return hashlib.sha256(b).hexdigest()
def witness(b): return {"bytes":len(b),"sha256":sha(b)}
def gitblob(b): return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
def require(v,m):
    if not v: raise RuntimeError(m)
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write_json(p,v):
    p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(json.dumps(v,ensure_ascii=False,indent=2,sort_keys=True)+"\n")
def member(s,marker):
    require(s.count(marker)==1,"Original declaration not unique: "+marker)
    a=s.index(marker); opening=s.index("{",a); depth=0
    for i in range(opening,len(s)):
        if s[i]=="{":depth+=1
        elif s[i]=="}":
            depth-=1
            if depth==0:return s[a:i+1]
    raise RuntimeError("Unclosed original declaration "+marker)
def between(s,a,b):
    require(s.count(a)==s.count(b)==1,"Original source boundaries not unique: "+a+" / "+b)
    start,end=s.index(a),s.index(b)
    require(end>start,"Original declaration order")
    return s[start:end]
def constants(raw):
    wanted={}
    for node in ast.parse(raw).body:
        if isinstance(node,ast.Assign):
            for target in node.targets:
                if isinstance(target,ast.Name) and target.id in ("SOURCE_PATHS","REGISTRY_INSPECTION"):
                    wanted[target.id]=ast.literal_eval(node.value)
    require(set(wanted)=={"SOURCE_PATHS","REGISTRY_INSPECTION"},"Original fixture helper constants absent")
    return wanted
def prepare(args):
    root,out=args.repo.resolve(),args.output.resolve()
    require(not out.exists(),"Preparation must be new")
    def git(*a):return subprocess.check_output(["git","-C",str(root),*a])
    head=git("rev-parse","HEAD").decode().strip()
    require(not git("status","--porcelain").strip(),"Exact preparation needs clean source")
    helper=git("show",head+":"+OLD_DRIVER)
    old=constants(helper)
    paths=list(dict.fromkeys(old["SOURCE_PATHS"]+EXTRA+PRODUCT+[NAVIGATION,IOS,VMSTATE,RESOLVER,BOUNDARY,FIXTURE,DRIVER,OLD_DRIVER]))
    raw={}; bound={}
    out.mkdir(parents=True);inputs=out/"inputs";inputs.mkdir()
    for path in paths:
        data=git("show",head+":"+path)
        blob=git("rev-parse",head+":"+path).decode().strip()
        require(gitblob(data)==blob,"Committed blob mismatch "+path)
        raw[path]=data;bound[path]={**witness(data),"gitBlob":blob}
        p=inputs/"source"/path;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data)
    generated_manifest={};declarations={}
    for variant in ("baseline","candidate"):
        src=dict(raw)
        if variant=="baseline":
            for path in PRODUCT:src[path]=git("show",BASE+":"+path)
        generated=inputs/variant;generated.mkdir();manifest={}
        def emit(name,text,source_paths,kind):
            data=text.encode();(generated/name).write_bytes(data)
            manifest[name]={**witness(data),"scope":kind,"sources":{p:witness(src[p]) for p in source_paths}}
        originals=list(dict.fromkeys(old["SOURCE_PATHS"]+EXTRA))
        for i,path in enumerate(originals):
            source=src[path].decode();kind="complete original source"
            if path.endswith("/LegacyIdentityRegistry.swift"):
                before="static let shared = LegacyIdentityRegistry()"
                after='static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: RegressionStorage.suite)!)'
                require(source.count(before)==1,"Original registry singleton")
                candidate=source.replace(before,after)+old["REGISTRY_INSPECTION"]
                require(candidate.removesuffix(old["REGISTRY_INSPECTION"]).replace(after,before)==source,"Reversible owned registry namespace")
                source=candidate;kind="complete original; reversible owned suite and original read-only drain appendix"
            elif path.endswith("/String+TextCleaning.swift"):
                source="import Foundation\nextension String {\n"+member(source,"    func removingHarakat()")+"\n}\n"
                kind="verbatim original removingHarakat member; unrelated UI utilities excluded"
            elif path==MANAGER:
                before="let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]"
                after='let appSupport = URL(fileURLWithPath: ProcessInfo.processInfo.environment["OTZ_TOC_RESTORE_ROOT"]!)'
                require(source.count(before)==1,"Original session filesystem root")
                candidate=source.replace(before,after)
                require(candidate.replace(after,before)==source,"Reversible session namespace only")
                source=candidate;kind="complete original manager; only filesystem root redirected to exact owned fixture"
            emit(f"{i:02d}-{Path(path).name}",source,[path],kind)
        owner=src[OWNER].decode();nav=src[NAV].decode();adapter=src[ADAPTER].decode();mac=src[MAC].decode()
        restore=""
        if "    private(set) var selectedTOCStructure:" in owner:
            restore=between(owner,"    private(set) var selectedTOCStructure:","    var backendRenderModel:")
            before="#if os(iOS)";after="#if os(iOS) || OTZ_IOS_RESTORE_PROJECTION"
            require(restore.count(before)==1,"Only selected setter iOS arm is projected")
            projected=restore.replace(before,after)
            require(projected.replace(after,before)==restore,"Reversible selected-setter conditional projection")
        else:projected=""
        transition=member(nav,"    func prepareTransition(")
        staged_input=between(transition,"                    staged.append(PreparedBackendTransition.StagedTabSession(",
                             "\n                }\n                return staged")
        publication=member(nav,"    func publishTransition(")
        staged_restore=between(publication,"                let viewModel = ReaderViewModel(book: book)",
                               "\n                restoredTabs.append(ReaderTab(")
        group=member(adapter,"    private func publishOriginalGroupSelection(")
        group_load=between(group,"            if let locator = document.session.locator {",
                           "            if let reservation = owner {\n                do { try reservation.didLoadOriginal")
        group_toc=[line for line in group_load.splitlines() if "tab.viewModel.loadTOC(" in line]
        require(len(group_toc)==1,"Original group TOC load statement")
        fragments={
            "__ORIGINAL_BOOK__":member(owner,"    var currentBook:"),
            "__ORIGINAL_EDITION__":between(owner,"    // MARK: - Selected text edition","    enum PendingReaderScrollTarget:"),
            "__ORIGINAL_LOCATOR__":member(owner,"    var currentLocator:"),
            "__ORIGINAL_TOC__":between(owner,"    @ObservationIgnored\n    lazy var tocViewModel:",
                                             "    @ObservationIgnored\n    var bookConnection:"),
            "__ORIGINAL_RESTORE_SELECTION__":projected,
            "__ORIGINAL_MAC_STATE__":member(mac,"    func updateState(")+"\n"+member(mac,"    func restore(from state:"),
            "__ORIGINAL_SLIDER__":member(owner,"    func navigateToNavigationItem(at index:"),
            "__ORIGINAL_PUBLISHER__":member(owner,"    func updateContentState(with content:"),
            "__ORIGINAL_SESSION_CAPTURE__":member(nav,"    private func createTabSessions("),
            "__ORIGINAL_SESSION_RESTORE__":member(nav,"    private func restoreSessionFromData("),
            "__ORIGINAL_STAGED_INPUT__":staged_input,
            "__ORIGINAL_STAGED_RESTORE__":staged_restore,
            "__ORIGINAL_WORKSPACE_CAPTURE__":member(adapter,"    private func capture("),
            "__ORIGINAL_WORKSPACE_HYDRATE__":member(adapter,"    private func hydrate("),
            "__ORIGINAL_GROUP_LOAD__":group_load,
            "__ORIGINAL_GROUP_TOC_LOAD__":group_toc[0],
        }
        boundary=raw[BOUNDARY].decode()
        for marker,value in fragments.items():
            require(boundary.count(marker)==1,"Fixture carrier marker "+marker)
            boundary=boundary.replace(marker,value)
        require("__ORIGINAL_" not in boundary,"Unresolved original source declaration")
        emit("ReaderRestorationBoundary.swift",boundary,[BOUNDARY,OWNER,MAC,NAV,ADAPTER],
             "verbatim original declarations in explicit MainActor carrier; selected iOS setter condition has reversible named projection")
        declarations[variant]={k:witness(v.encode()) for k,v in fragments.items()}
        declarations[variant]["originalUnprojectedSetter"]=witness(restore.encode())
        emit("OriginalPreparedTransition.swift","import Foundation\n"+member(src[COORD].decode(),"struct PreparedBackendTransition:")+"\n",
             [COORD],"complete original immutable staged transition declaration")
        emit("OriginalTargetIdentity.swift","import Foundation\n"+member(src[RESOLVER].decode(),"enum TargetBackendBookIdentity")+"\n",
             [RESOLVER],"complete original target-backend identity enum; catalog transport is explicit")
        nav_source=src[NAVIGATION].decode()
        emit("OriginalNavigation.swift",nav_source[:nav_source.index("    // MARK: - Navigation Limits")]+"}\n",
             [NAVIGATION],"verbatim original paging/navigation prefix; unrelated legacy async limits excluded")
        emit("OriginalTOCSelection.swift","import Foundation\nextension ReaderViewModel {\n"
             +member(src[IOS].decode(),"    func didSelectTOCNode(_ node:")+"\n}\n",
             [IOS],"verbatim original TOC node action")
        emit("OriginalViewModelState.swift","import Foundation\n"+member(src[VMSTATE].decode(),"public enum ViewModelState:")+"\n",
             [VMSTATE],"complete original ViewModelState enum")
        emit("Controls.swift",raw[FIXTURE].decode(),[FIXTURE],"identical preregistered independent restoration assertions")
        generated_manifest[variant]=manifest
        for path in PRODUCT:
            p=inputs/variant/"source"/path;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(src[path])
    host=raw[HOST].decode()
    observer='            .onChange(of: manager.activeReaderViewModel?.readerState.selectedTOCStructure) { _, _ in workspace.scheduleCheckpoint(manager) }'
    require(host.count(observer)==1,"Original checkpoint observer forwards exact selected-state key")
    base_host=git("show",BASE+":"+HOST).decode()
    require(host.replace(observer+"\n","")==base_host,"Checkpoint observer is the only host change")
    prep={"preparedAt":now(),"sourceHead":head,"baseline":BASE,"scope":SCOPE,"boundInputs":bound,
          "generated":generated_manifest,"declarations":declarations,
          "checkpointObserver":{"line":observer,"soleHostDeltaVerified":True,"nativeSwiftUIExecuted":False},
          "nativeExecuted":False,"unaffectedPriorSuitesRerun":False}
    prep["packetFiles"]={str(p.relative_to(out)):witness(p.read_bytes()) for p in out.rglob("*") if p.is_file()}
    write_json(out/"PREPARATION.json",prep)
    print(json.dumps({"head":head,"preparationSHA256":sha((out/"PREPARATION.json").read_bytes()),"inputs":len(bound),
                      "generatedFiles":{k:len(v) for k,v in generated_manifest.items()},"nativeExecuted":False}))
def command(argv,folder,name,env,timeout):
    start=time.monotonic()
    try:
        p=subprocess.run(argv,env=env,capture_output=True,timeout=timeout);code,out,err=p.returncode,p.stdout,p.stderr
    except subprocess.TimeoutExpired as e:
        code,out,err=None,e.stdout or b"",(e.stderr or b"")+b"\nTIMEOUT\n"
    (folder/(name+".stdout")).write_bytes(out);(folder/(name+".stderr")).write_bytes(err)
    return {"argv":argv,"exitCode":code,"seconds":time.monotonic()-start,"stdout":witness(out),"stderr":witness(err)}
def execute(args):
    packet,out=args.packet.resolve(),args.output.resolve()
    require(not out.exists(),"Native evidence must be a new attempt")
    raw=(packet/"PREPARATION.json").read_bytes()
    require(sha(raw)==args.preparation_sha256,"Preparation binding changed")
    prep=json.loads(raw)
    def verify():
        for path,expected in prep["packetFiles"].items():
            require(witness((packet/path).read_bytes())==expected,"Frozen source changed: "+path)
    verify();out.mkdir(parents=True);(out/"PREPARATION.json").write_bytes(raw)
    env=os.environ.copy();env.pop("SDKROOT",None)
    env["SDKROOT"]=subprocess.check_output(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],env=env,text=True).strip()
    toolchain={"xcode":subprocess.check_output(["/usr/bin/xcodebuild","-version"],env=env,text=True),
               "swift":subprocess.check_output(["/usr/bin/xcrun","swiftc","--version"],env=env,text=True),
               "SDKROOT":env["SDKROOT"],"DEVELOPER_DIR":env.get("DEVELOPER_DIR")}
    require("27.2" in toolchain["xcode"] and "27B52" in toolchain["xcode"] and "6.4.2" in toolchain["swift"]
            and "MacOSX27.2.sdk" in env["SDKROOT"],"Required exact original host toolchain")
    result={"startedAt":now(),"status":"NOT_RUN","sourceHead":prep["sourceHead"],"scope":SCOPE,
            "preparationSHA256":args.preparation_sha256,"variants":{},"toolchain":toolchain,
            "nativeUIExecuted":False,"unaffectedPriorSuitesRerun":False}
    try:
        names=flags=None
        for variant in ("baseline","candidate"):
            folder=out/variant;folder.mkdir();executable=folder/"toc-restoration-controls"
            argv=["/usr/bin/xcrun","swiftc","-j","1","-swift-version","6","-strict-concurrency=complete",
                  "-warnings-as-errors","-parse-as-library","-D","OTZ_IOS_RESTORE_PROJECTION",
                  "-module-cache-path",str(out/"module-cache"),
                  *map(str,sorted((packet/"inputs"/variant).glob("*.swift"))),"-o",str(executable)]
            item={"compile":command(argv,folder,"compile",env,160)};result["variants"][variant]=item
            require(item["compile"]["exitCode"]==0,variant+" native compilation failed")
            item["binary"]=witness(executable.read_bytes())
            fixture=folder/"fixture";fixture.mkdir()
            suite="org.otzaria.component.toc.restore."+uuid.uuid4().hex
            run_env=dict(env,OTZ_TOC_RESTORE_SUITE=suite,OTZ_TOC_RESTORE_ROOT=str(fixture))
            observation=folder/"OBSERVATION.json"
            item["run"]=command([str(executable),str(observation),str(fixture)],folder,"runtime",run_env,70)
            item["registrySuite"]=suite
            require(observation.is_file(),"Original controls retained no observation")
            report_raw=observation.read_bytes();report=json.loads(report_raw);checks=report["checks"]
            item["observation"]=witness(report_raw)
            item["checks"]={"total":len(checks),"passed":sum(c["passed"] for c in checks),"failed":sum(not c["passed"] for c in checks)}
            require(not report["setupErrors"] and report["pendingStructures"]==report["pendingNavigation"]==0,
                    "Original setup/continuation failure: "+repr(report["setupErrors"]))
            current_names=[(c["group"],c["name"]) for c in checks];current_flags=[c["expectedBaselineFailure"] for c in checks]
            require(len(current_names)==len(set(current_names)) and len(current_names)>180,"Missing/duplicate preregistered original controls")
            failed={current_names[i] for i,c in enumerate(checks) if not c["passed"]}
            expected={current_names[i] for i,c in enumerate(checks) if c["expectedBaselineFailure"]}
            if variant=="baseline":
                require(item["run"]["exitCode"]==1 and expected and failed==expected,
                        "Original baseline differs from preregistered oracle: "+repr({"unexpected":sorted(failed-expected),"missing":sorted(expected-failed)}))
                names,flags=current_names,current_flags;result["expectedBaselineFailures"]=sorted(expected)
            else:
                require(current_names==names and current_flags==flags,"Candidate original assertions differ")
                require(item["run"]["exitCode"]==0 and not failed,"Candidate original restoration checks failed: "+repr(sorted(failed)))
        verify();result["status"]="PASS"
    except Exception as e:
        result["status"]="FAIL";result["error"]=str(e)
    result["finishedAt"]=now();write_json(out/"RESULT.json",result)
    print(json.dumps({"status":result["status"],"error":result.get("error"),"variants":{
        k:{"compile":v.get("compile",{}).get("exitCode"),"checks":v.get("checks")} for k,v in result["variants"].items()}}))
    return 0 if result["status"]=="PASS" else 1
def main():
    parser=argparse.ArgumentParser(description=__doc__);sub=parser.add_subparsers(dest="action",required=True)
    p=sub.add_parser("prepare");p.add_argument("--repo",type=Path,required=True);p.add_argument("--output",type=Path,required=True)
    e=sub.add_parser("execute");e.add_argument("--packet",type=Path,required=True);e.add_argument("--output",type=Path,required=True);e.add_argument("--preparation-sha256",required=True)
    args=parser.parse_args()
    if args.action=="prepare":prepare(args);return 0
    return execute(args)
if __name__=="__main__":raise SystemExit(main())
