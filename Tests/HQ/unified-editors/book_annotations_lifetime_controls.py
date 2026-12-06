#!/usr/bin/env python3
"""Mac Foundation regression: full original annotation list + original owner lifetime.
No SQLite, editor SDK, SwiftUI rendering or application acceptance is claimed.
"""
import argparse, datetime, hashlib, json, os, pathlib, subprocess, sys, time

PRODUCT="Source/Features/Reader/ViewModel/BookAnnotationsViewModel.swift"
MODELS="Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift"
REPOSITORY="Source/Features/Annotations/Database/AnnotationRepository.swift"
FIXTURE="Tests/HQ/unified-editors/BookAnnotationsLifetimeControls.swift"
CASES=[
"current-store","current-empty","tree-route","tree-miss-fallback",
"reverse-same","reverse-empty-new","reverse-empty-old","reverse-tree","reverse-different",
"cancel-before-entry","cancel-during","cancel-current-refresh-preserves",
"cancelled-new-does-not-revive-old","cancelled-entry-does-not-retire-live",
"book-change","book-aba","book-change-clears-old","same-book-assignment-preserves",
"owner-replaced","owner-retired","owner-disconnected","owner-same-path-reopened",
"disconnected-cached-tree","owner-new-current","filter-current-query","event-reload"]
def sha(b): return hashlib.sha256(b).hexdigest()
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(p,v): p.write_text(json.dumps(v,ensure_ascii=False,indent=2)+"\n")
def declaration(text,start):
    assert text.count(start)==1, "original declaration must be unique: "+start
    begin=text.index(start); brace=text.index("{",begin); level=0
    for end in range(brace,len(text)):
        if text[end]=="{":level+=1
        elif text[end]=="}":
            level-=1
            if level==0:return text[begin:end+1]
    raise AssertionError("unclosed original declaration")
def main():
    a=argparse.ArgumentParser();a.add_argument("--source",required=True);a.add_argument("--output",required=True);a.add_argument("--source-ref")
    args=a.parse_args();root=pathlib.Path(args.source).resolve();out=pathlib.Path(args.output)
    assert out.is_absolute() and not out.exists() and not out.is_symlink(), "new absolute output required"
    assert out.parent.is_dir() and out.parent.resolve()==out.parent, "physical output parent required"
    assert os.uname().sysname=="Darwin", "Mac-only runner"
    out.mkdir(); inputs=out/"inputs";inputs.mkdir()
    began=now(); started=time.monotonic()
    def original(p):
        if args.source_ref:return subprocess.check_output(["git","show",args.source_ref+":"+p],cwd=root)
        physical=root/p
        if physical.exists():return physical.read_bytes()
        return subprocess.check_output(["git","show","HEAD:"+p],cwd=root)
    raw={p:original(p) for p in [PRODUCT,MODELS,REPOSITORY]}
    for p,b in raw.items():(inputs/pathlib.Path(p).name).write_bytes(b)
    fixture=(root/FIXTURE).read_bytes()
    capture=declaration(raw[REPOSITORY].decode(),"func captureLocalEditorConnection() throws -> AnnotationLocalEditorConnection {")
    lifetime=declaration(raw[MODELS].decode(),"final class AnnotationLocalEditorLifetime: Sendable {")
    connection=declaration(raw[MODELS].decode(),"struct AnnotationLocalEditorConnection: Sendable {")
    assert fixture.decode().count("/* ORIGINAL_CAPTURE_CONNECTION */")==1
    compiled_fixture=fixture.decode().replace("/* ORIGINAL_CAPTURE_CONNECTION */",capture)
    (out/"ControlledBoundaries.swift").write_text(compiled_fixture)
    (out/"OriginalOwnerTypes.swift").write_text("import Foundation\nimport Synchronization\n\n"+lifetime+"\n\n"+connection+"\n")
    product=out/"OriginalBookAnnotationsViewModel.swift";product.write_bytes(raw[PRODUCT])
    closure={"source_head":subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip(),
             "source_ref":args.source_ref,"product_path":PRODUCT,"product_sha256":sha(raw[PRODUCT]),
             "original_inputs":[{"path":p,"bytes":len(b),"sha256":sha(b)} for p,b in raw.items()],
             "fixture_sha256":sha(fixture),"driver_sha256":sha(pathlib.Path(__file__).read_bytes()),
             "original_fragments":{"captureLocalEditorConnection":sha(capture.encode()),
                                   "AnnotationLocalEditorLifetime":sha(lifetime.encode()),
                                   "AnnotationLocalEditorConnection":sha(connection.encode())},
             "controlled_boundaries":"Annotation data, Store/tree reads, and SQLite installation; complete original list class, lifetime and capture method compiled verbatim.",
             "claims":{"sqlite":False,"editor_sdk":False,"app_ui":False}}
    write(out/"INPUTS.json",closure)
    compiler=subprocess.check_output(["xcrun","--find","swiftc"],text=True).strip()
    sdk=subprocess.check_output(["xcrun","--sdk","macosx","--show-sdk-path"],text=True).strip()
    version=subprocess.check_output([compiler,"--version"],text=True).strip()
    argv=[compiler,"-swift-version","6","-parse-as-library","-sdk",sdk,"-target","arm64-apple-macos15.0",
          "-module-cache-path",str(out/"module-cache"),str(out/"ControlledBoundaries.swift"),
          str(out/"OriginalOwnerTypes.swift"),str(product),"-o",str(out/"BookAnnotationsLifetimeControls")]
    write(out/"COMPILE-COMMAND.json",{"argv":argv,"cwd":str(root),"developer_dir":os.environ.get("DEVELOPER_DIR"),"swift":version})
    with (out/"compile.stdout").open("w") as stdout,(out/"compile.stderr").open("w") as stderr:
        compiled=subprocess.run(argv,cwd=root,stdout=stdout,stderr=stderr,timeout=150)
    result={**closure,"started":began,"compile_exit":compiled.returncode,"cases":[]}
    if compiled.returncode:
        result.update(status="COMPILE_FAILED",finished=now(),elapsed_seconds=time.monotonic()-started,tests_run=0)
        write(out/"RESULT.json",result);print(json.dumps(result));return 2
    binary=out/"BookAnnotationsLifetimeControls";result["binary_sha256"]=sha(binary.read_bytes())
    for case in CASES:
        command=[str(binary),case]
        p=subprocess.run(command,cwd=root,text=True,capture_output=True,timeout=15)
        (out/(case+".stdout")).write_text(p.stdout);(out/(case+".stderr")).write_text(p.stderr)
        try:
            row=json.loads(p.stdout);assert row["case"]==case
        except Exception:
            row={"case":case,"status":"FIXTURE_ERROR","fixture_error":"invalid case receipt","assertions":0,"failures":[]}
        row["exit_code"]=p.returncode
        if p.returncode not in [0,1,2] or (p.returncode==0)!=(row["status"]=="PASS"):
            row["status"]="FIXTURE_ERROR";row["fixture_error"]="status/exit mismatch"
        result["cases"].append(row)
    result["passed"]=sum(x["status"]=="PASS" for x in result["cases"])
    result["fixture_errors"]=sum(x["status"]=="FIXTURE_ERROR" for x in result["cases"])
    result["assertions"]=sum(x["assertions"] for x in result["cases"])
    result["failed"]=len(CASES)-result["passed"]
    result["status"]="PASS" if result["passed"]==len(CASES) else "FIXTURE_ERROR" if result["fixture_errors"] else "COMPONENT_FAILURE"
    result.update(finished=now(),elapsed_seconds=time.monotonic()-started,tests_run=len(CASES))
    write(out/"RESULT.json",result)
    print(json.dumps({k:result[k] for k in ["status","product_sha256","compile_exit","tests_run","passed","failed","fixture_errors","assertions","elapsed_seconds","finished"]}))
    return 0 if result["status"]=="PASS" else 2 if result["fixture_errors"] else 1
if __name__=="__main__":sys.exit(main())
