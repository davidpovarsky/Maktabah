#!/usr/bin/env python3
"""Focused original R5 source identity composition on macOS.

The complete original BackgroundLibraryService and Action facade run with the
original SQLite/provider reading bodies. Only process admission/catalog plumbing
and the final annotation-factory entry are explicit test boundaries. This proves
source selection, not annotation persistence or native extension/UI acceptance.
"""
import argparse, ast, datetime, hashlib, json, os, pathlib, re, sqlite3, subprocess, sys, time
parser = argparse.ArgumentParser()
parser.add_argument("--output", type=pathlib.Path, required=True)
parser.add_argument("--core-receipt", type=pathlib.Path, required=True)
parser.add_argument("--source-ref", default="addc3826ea3087b3b31c01644bb746de52bb8baf")
parser.add_argument("--working", action="store_true")
args=parser.parse_args()
repo=pathlib.Path(__file__).resolve().parents[4]
out=args.output.resolve()
if out.exists(): raise SystemExit("Use a fresh evidence directory.")
out.mkdir(parents=True)
report={"started_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "source_ref":args.source_ref,"working_candidate":args.working,
 "original_inputs":{},"method_slices":{},"boundary_inputs":{},"commands":[],
 "whole_app_compiled":False,"native_extension_executed":False,"user_data_opened":False,
 "source_identity_only":True,"annotation_factory":"explicit entry-observation boundary; not persistence acceptance"}
def sha(data): return hashlib.sha256(data).hexdigest()
def git(*parts): return subprocess.check_output(["git","-C",str(repo),*parts],env=dict(os.environ,GIT_NO_LAZY_FETCH="1"))
def source(path):
    data=(repo/path).read_bytes() if args.working else git("show",args.source_ref+":"+path)
    report["original_inputs"][path]=sha(data)
    return data.decode()
def write(name,text):
    p=out/"inputs"/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(text)
    return p
def boundary(path):
    data=(repo/path).read_bytes();report["boundary_inputs"][path]=sha(data);return data.decode()
def run(name,cmd,timeout=90):
    started=time.monotonic()
    p=subprocess.run(list(map(str,cmd)),capture_output=True,text=True,cwd=repo,timeout=timeout)
    (out/(name+".stdout.log")).write_text(p.stdout);(out/(name+".stderr.log")).write_text(p.stderr)
    report["commands"].append({"name":name,"command":list(map(str,cmd)),"exit_code":p.returncode,
      "seconds":round(time.monotonic()-started,3),"stdout_sha256":sha(p.stdout.encode()),"stderr_sha256":sha(p.stderr.encode())})
    print(json.dumps({"name":name,"exit_code":p.returncode,"output":(p.stdout+p.stderr)[-14000:]},ensure_ascii=False),flush=True)
    return p

try:
    # Reuse the established source extraction functions verbatim; all product
    # bytes and every selected original method are retained with hashes.
    old_path="Tests/HQ/system-integration/spotlight-reading/verify_reading_consumers.py"
    old=source(old_path);tree=ast.parse(old)
    helpers=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ("method","selected_ios","declaration")]
    exec(compile(ast.Module(body=helpers,type_ignores=[]),old_path,"exec"),globals())
    full=next(ast.literal_eval(n.value) for n in ast.walk(tree) if isinstance(n,ast.Assign)
      and any(isinstance(t,ast.Name) and t.id=="full" for t in n.targets))
    receipt=json.loads(args.core_receipt.read_text())
    assert receipt["exit_code"]==0 and receipt["sources_unchanged"]
    for name,expected in receipt["source_sha256"].items():
        assert sha(source(name).encode())==expected,"Core source differs: "+name
    for name,expected in receipt["products"].items():
        assert sha((args.core_receipt.parent/name).read_bytes())==expected,"Core product changed: "+name
    build_root=args.core_receipt.parent/"build"
    module=next(p for p in build_root.rglob("OtzariaActionCore.swiftmodule") if "Products" in p.parts or p.parent.name=="Modules")
    module_dir=module.parent
    objects=[]
    for name in ("OtzariaActionCore","MaktabahBackgroundCore"):
        found=sorted(build_root.glob("**/"+name+"-t.build/Objects-normal/*/*.o"))
        if not found: found=sorted(build_root.glob("**/debug/"+name+".build/*.o"))
        assert found,"Missing original module objects: "+name
        objects+=found
    assert len(objects)>2
    report["reused_core"]={"receipt":str(args.core_receipt),"sha256":sha(args.core_receipt.read_bytes()),
      "objects":{str(p):sha(p.read_bytes()) for p in objects},"compiler":receipt["compiler"]}
    full += ["Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift"]
    files=[write(p,source(p)) for p in full]
    cleaning=source("Source/Core/TextProcessing/String+TextCleaning.swift")
    removing=method(cleaning,"func removingHarakat()")
    report["method_slices"]["func removingHarakat()"]={"original_slice_sha256":sha(removing.encode())}
    files.append(write("OriginalBookTextDependency.swift","import Foundation\nextension String {\n"+removing+"}\n"))
    service_path="Source/ChavrusaText/SystemIntegration/Background/Integration/MaktabahBackgroundLibraryService.swift"
    service=source(service_path);files.append(write(service_path,service))
    provider=source("Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift")
    pieces=selected_ios(provider,"func section(at ")+selected_ios(provider,"func tableOfContents(for ")
    for signature in ("func navigationItems(for ","func normalizedLocator("):
        piece=method(provider,signature);pieces+=piece
        report["method_slices"][signature]={"original_slice_sha256":sha(piece.encode())}
    files.append(write("OriginalProviderMethods.swift","import Foundation\nstruct OtzariaGenericBackendAdapter {\n"+pieces+"}\n"))
    identity=provider[provider.index("enum OtzariaSearchHitIdentity {"):]
    report["method_slices"]["OtzariaSearchHitIdentity"]={"original_slice_sha256":sha(identity.encode())}
    files.append(write("OriginalSearchIdentity.swift","import Foundation\n"+identity))
    mapper=source("Source/Otzaria/Reading/OtzariaInspectorRelationshipsProvider.swift")
    mapper=mapper[:mapper.index("struct OtzariaInspectorRelationshipsProvider:")]
    files.append(write("OriginalInspectorMapper.swift",mapper))
    report["method_slices"]["OtzariaInspectorDocumentMapper"]={"original_slice_sha256":sha(mapper.encode())}
    side=source("Source/Otzaria/Reading/OtzariaMaktabahBridge+LineAnchors.swift")
    side=side[:side.index("extension OtzariaMaktabahBridge {")]
    files.append(write("OriginalReadingUnitSideCache.swift",side))
    report["method_slices"]["OtzariaReadingUnitSideCache"]={"original_slice_sha256":sha(side.encode())}
    bridge=source("Source/Otzaria/App/OtzariaAppContainer.swift");pieces=[]
    for signature in ["func generationSnapshot()","func withDatabase<","func fetchAllBooks()","func fetchBook(byId ",
                      "func resolveBook(stableKey: ","func getTOCEntries(for ","func withReadingUnitService<","func withCachedReadingUnit("]:
        piece=next(line+"\n" for line in bridge.splitlines() if line.startswith("    "+signature)) if signature=="func generationSnapshot()" else method(bridge,signature)
        pieces.append(piece);report["method_slices"][signature]={"original_slice_sha256":sha(piece.encode())}
    reading=boundary("Tests/HQ/system-integration/spotlight-reading/ReadingSourceBoundary.swift")
    assert reading.count("    // ORIGINAL_BRIDGE_METHODS")==1
    files.append(write("ReadingSourceBoundary.swift",reading.replace("    // ORIGINAL_BRIDGE_METHODS","\n".join(pieces))))
    platform=source("Tests/HQ/system-integration/spotlight/BackgroundCatalogProviderBoundary.swift")
    a=platform.index("@MainActor final class BackendCoordinator {");b=platform.index("@MainActor enum BackendComposition",a)
    platform=platform[:a]+platform[b:]
    a=platform.index("final class OtzariaMaktabahBridge: Sendable {");b=platform.index("enum ITorahSharedContainer {",a)
    platform=platform[:a]+platform[b:]
    a=platform.index("@MainActor final class ActionBackendCoordinatorFacade:");b=platform.index("enum ITorahSharedContainer {",a)
    platform=platform[:a]+platform[b:]
    files.append(write("PlatformBoundary.swift",platform))
    files.append(write("ActualPublicIdentityFacade.swift",source("Source/Otzaria/Actions/Integration/ActionBackendCoordinatorFacade.swift")))
    live=source("Source/Otzaria/Actions/Integration/ActionLiveBackendBridge.swift")
    identity=declaration(live,"private enum ActionLiveOtzariaWorkIdentity")
    forwarded=method(live,"static func publicReference(for ")
    report["method_slices"]["ActionLiveOtzariaWorkIdentity"]={"original_slice_sha256":sha(identity.encode())}
    report["method_slices"]["ActionLiveBackendBridge.publicReference"]={"original_slice_sha256":sha(forwarded.encode())}
    composition=boundary("Tests/HQ/system-integration/spotlight-reading/ReadingActualFacadeComposition.swift")
    composition=composition.replace("// ORIGINAL_LIVE_IDENTITY",identity).replace("    // ORIGINAL_FOREGROUND_FORWARDER",forwarded)
    files.append(write("ReadingActualFacadeComposition.swift",composition))
    files.append(write("ReadingActionPublicationBoundary.swift",boundary("Tests/HQ/system-integration/spotlight-reading/ReadingActionPublicationBoundary.swift")))
    writes=source("Source/ChavrusaText/SystemIntegration/Writes/Integration/MaktabahBackgroundUserDataService.swift")
    prepare=method(writes,"func prepareNote(at ")
    report["method_slices"]["MaktabahBackgroundUserDataService.prepareNote"]={"original_slice_sha256":sha(prepare.encode())}
    files.append(write("OriginalNotePreparation.swift","import Foundation\nimport OtzariaActionCore\n@MainActor final class MaktabahBackgroundUserDataService {\nstatic let shared = MaktabahBackgroundUserDataService()\n"+prepare+"}\n"))
    error_path="Source/ChavrusaText/SystemIntegration/Writes/Integration/MaktabahUserDataWriteError.swift"
    files.append(write(error_path,source(error_path)))
    for name in ("NoteSourceIdentityBoundary.swift","NoteSourceIdentityAcceptance.swift"):
        files.append(write(name,boundary("Tests/HQ/system-integration/writes/"+name)))

    db_path=out/"source-fixture.sqlite"
    db=sqlite3.connect(db_path)
    db.executescript("""
CREATE TABLE book(id INTEGER PRIMARY KEY,title TEXT,categoryId INTEGER,orderIndex INTEGER,totalLines INTEGER,heShortDesc TEXT,filePath TEXT,fileType TEXT);
CREATE TABLE book_author(bookId INTEGER,authorId INTEGER);
CREATE TABLE line(id INTEGER PRIMARY KEY,bookId INTEGER,lineIndex INTEGER,content TEXT,heRef TEXT);
CREATE TABLE tocText(id INTEGER PRIMARY KEY,text TEXT);
CREATE TABLE tocEntry(id INTEGER PRIMARY KEY,parentId INTEGER,level INTEGER,textId INTEGER,lineId INTEGER,bookId INTEGER,lineIndex INTEGER);
CREATE TABLE line_toc(lineId INTEGER,tocEntryId INTEGER);
""")
    for book,path,lines in [(31,"תנ״ך/ספר.txt",[3,7,11]),(32,None,[0,4]),(35,"אחר/ספר.txt",[7])]:
        db.execute("INSERT INTO book VALUES(?,?,?,?,?,?,?,?)",(book,"ספר "+str(book),1,book,len(lines),"",path,"txt"))
        for line in lines: db.execute("INSERT INTO line VALUES(?,?,?,?,?)",(book*100+line,book,line,f"תוכן מקורי {book}:{line}",f"מקור {book}:{line}"))
    db.execute("INSERT INTO tocText VALUES(1,'פרק א')")
    db.execute("INSERT INTO tocEntry VALUES(1,NULL,1,1,3103,31,3)")
    for line in [3,7,11]: db.execute("INSERT INTO line_toc VALUES(?,1)",(3100+line,))
    db.commit();db.close()
    original_db_sha=sha(db_path.read_bytes());report["fixture_sha256"]=original_db_sha
    zstd=pathlib.Path("/opt/homebrew/include/zstd.h")
    assert zstd.is_file()
    report["zstd_header_sha256"]=sha(zstd.read_bytes())
    exe=out/"note-source-identity"
    command=["xcrun","swiftc","-swift-version","6","-parse-as-library","-D","MAKTABAH_EXTENSION",
             "-target","arm64-apple-macos15.0","-I",module_dir,"-module-cache-path",out/"ModuleCache",
             "-import-objc-header",zstd,"-L","/opt/homebrew/lib","-lzstd","-o",exe]+files+objects
    report["compiled_source_sha256"]={str(p):sha(p.read_bytes()) for p in files}
    result=run("compile",command)
    if result.returncode: report["exit_code"]=result.returncode;raise SystemExit(result.returncode)
    # Stage the real original SwiftPM resource bundle beside the executable.
    import shutil
    bundles=[p for p in module_dir.glob("OtzariaActionCore_OtzariaActionCore.*") if p.is_dir()]
    assert len(bundles)==1,"Missing or ambiguous original Core resource bundle"
    report["original_resource_bundle"]={str(p.relative_to(bundles[0])):sha(p.read_bytes()) for p in bundles[0].rglob("*") if p.is_file()}
    shutil.copytree(bundles[0],out/bundles[0].name)
    assert report["original_resource_bundle"]=={str(p.relative_to(out/bundles[0].name)):sha(p.read_bytes()) for p in (out/bundles[0].name).rglob("*") if p.is_file()}
    result=run("controls",[exe,db_path],30)
    report["result"]=json.loads(result.stdout)
    report["exit_code"]=result.returncode
    report["source_database_unchanged"]=sha(db_path.read_bytes())==original_db_sha
    assert report["source_database_unchanged"]
    raise SystemExit(result.returncode)
finally:
    report["finished_at"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
    report["runner_sha256"]=sha(pathlib.Path(__file__).read_bytes())
    (out/"RESULT.json").write_text(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+"\n")
