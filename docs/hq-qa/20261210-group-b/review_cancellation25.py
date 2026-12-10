#!/usr/bin/env python3
"""Audit retained cancellation-owner evidence and its current source join; no test execution."""
import datetime, hashlib, io, json, pathlib, subprocess, tarfile
ROOT=pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
REPO=ROOT/"data-library"
QA=ROOT/"qa/docs/hq-qa/20261210-group-b"
EVIDENCE="47f6e287b1e5ed423e1fd30ddc7cc5f0781a3f9a"
CURRENT="7ae0460850744de668104ce1116e38974fd490d3"
BASE="docs/hq-integration/20261206-library-cancellation-owner/"
INPUT="Tests/HQ/updates/cancellation-owner/source-inputs-capture02/"
def require(value,label):
    if not value: raise RuntimeError(label)
def identity(data):
    return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
def read(path,ref=EVIDENCE):
    return subprocess.check_output(["git","-C",str(REPO),"show",ref+":"+path],timeout=20)
def block(text,marker):
    start=text.index(marker);brace=text.index("{",start);depth=1;end=brace+1
    while depth:
        depth+=(text[end]=="{")-(text[end]=="}");end+=1
    return text[start:end].encode()
input_bytes=read(INPUT+"INPUTS.json")
input_manifest=json.loads(input_bytes)
packet=[]
for record in input_manifest["files"]:
    data=read(INPUT+record["path"])
    require(identity(data)=={k:record[k] for k in ["bytes","sha256"]},"Frozen input mismatch "+record["path"])
    packet.append({"path":record["path"],**identity(data)})
require(len(packet)==21,"Unexpected input count")
current_joins=[]
append={
"Source/UI/iOS/Managers/BootstrapManager.swift":"\n// Test-only read access; the complete original file above is unchanged.\n@MainActor extension iOSBootstrapManager {\n    var cancellationFixtureTask: Task<Void, Never>? { managedDownloadTask }\n}\n",
"Source/Otzaria/Features/Settings/OtzariaLibraryUpdateView.swift":"\n// Test-only read access; the complete original file above is unchanged.\n@MainActor extension OtzariaLibraryUpdateController {\n    var cancellationFixtureTask: Task<Void, Never>? { installTask }\n}\n"}
for path,accessor in append.items():
    source=read(path,CURRENT);compiled=read(INPUT+"candidate/"+path.rsplit("/",1)[1])
    require(compiled==source+accessor.encode(),"Complete current product input/accessor mismatch "+path)
    current_joins.append({"path":path,**identity(source),"whole_original_file_and_test_accessor_exact":True,
        "compiled_input":identity(compiled),"test_only_accessor":identity(accessor.encode())})
for name in ["OtzariaBootstrapAdapter.swift","OtzariaDatabaseDownloadModels.swift","OtzariaLibraryUpdatePolicy.swift"]:
    path="Source/Otzaria/Bootstrap/"+name
    source=read(path,CURRENT)
    require(source==read(INPUT+"common/"+name),"Current complete common source mismatch "+path)
    current_joins.append({"path":path,**identity(source),"whole_compiled_input_exact":True})
excerpt_paths=[r["source"] for r in input_manifest["excerpts"]]
texts=[read(p,CURRENT).decode() for p in excerpt_paths]
progress_marker="struct CoreDownloadErrorPresentation: Equatable {"
parts=texts[0].split(progress_marker,1)
require(len(parts)==2,"Progress state marker")
excerpts=[
    (progress_marker+parts[1]).encode(),
    block(texts[1],"enum BackendID:"),
    block(texts[2],"    func withExclusiveResourceUpdate<Result>("),
    block(texts[3],"    struct Preparation: Sendable {")]
excerpt_joins=[]
for rec,data in zip(input_manifest["excerpts"],excerpts):
    require(identity(data)=={k:rec[k] for k in ["bytes","sha256"]},"Current original excerpt mismatch "+rec["source"])
    excerpt_joins.append({"path":rec["source"],**identity(data),"original_excerpt_exact":True})
manifest_bytes=read(BASE+"NATIVE-RAW-MANIFEST.json")
manifest=json.loads(manifest_bytes)
archive_bytes=read(BASE+"NATIVE-RAW-EVIDENCE.tar.gz")
with tarfile.open(fileobj=io.BytesIO(archive_bytes),mode="r:gz") as tar:
    members=tar.getmembers()
    require(all(m.isfile() for m in members),"Unexpected nonregular member")
    require(len(members)==len(set(m.name for m in members)),"Duplicate archive member")
    indexed={m.name:m for m in members}
    def raw(name):
        return tar.extractfile(indexed[name]).read()
    require(raw("MANIFEST.json")==manifest_bytes,"Embedded raw manifest differs")
    require(set(indexed)=={"MANIFEST.json"}|{r["member"] for r in manifest["files"]},"Raw inventory set mismatch")
    for rec in manifest["files"]:
        data=raw(rec["member"]);member=indexed[rec["member"]]
        require(identity(data)=={k:rec[k] for k in ["bytes","sha256"]},"Raw payload bytes/hash mismatch")
        require(member.mode==rec["mode"],"Raw payload mode mismatch")
    result_bytes=read(BASE+"native02/native-attempt02/RESULT.json")
    require(raw("native02/evidence/native-attempt02/RESULT.json")==result_bytes,"Original result copy mismatch")
    require(raw("native02/source-inputs/INPUTS.json")==input_bytes,"Original executed input manifest mismatch")
    result=json.loads(result_bytes)
    require(result["status"]=="PASS" and result["SKIP"]==0 and result["NOT_RUN"]==0 and result["inputFilesUnchanged"],"Original terminal classification")
    require(result["inputManifestSHA256"]==identity(input_bytes)["sha256"],"Executed input binding")
    variants={}
    for variant,expected in [("baseline",(12,13)),("candidate",(25,0))]:
        v=result["variants"][variant]
        require(v["compileExit"]==0 and v["expectationsMatch"],"Original compiler/expectation classification")
        require((v["PASS"],v["FAIL"])==expected and len(v["cases"])==25 and v["assertions"]==203,"Original case/assertion counts")
        prefix="native02/evidence/native-attempt02/"+variant+"/"
        require(identity(raw(prefix+"CancellationOwnerControls"))["sha256"]==v["binarySHA256"],"Executed binary identity")
        require(raw(prefix+"compile.stderr")==b"","Original compile diagnostics")
        case_records=[]
        for case in v["cases"]:
            stdout=raw(prefix+case["case"]+".stdout")
            body=json.loads(stdout)
            require(all(case[k]==value for k,value in body.items()),"Original stdout/result divergence")
            require(raw(prefix+case["case"]+".stderr")==b"","Original runtime stderr")
            require(case["scopedTasksDrained"] and case["matchesExpectation"],"Original scoped drain/expectation")
            require(case["exit"]==(0 if case["status"]=="PASS" else 1),"Original case exit/status")
            case_records.append({"case":case["case"],"status":case["status"],"assertions":case["assertions"],
                "exit":case["exit"],"scoped_tasks_drained":True,"stdout":identity(stdout)})
        require(sum(c["assertions"] for c in case_records)==203,"Assertion total")
        variants[variant]={"PASS":v["PASS"],"FAIL":v["FAIL"],"assertions":203,"cases":case_records,
            "binary_sha256":v["binarySHA256"],"compile_exit":0}
    failure_bytes=read(BASE+"native01/native-attempt01/RESULT.json")
    require(raw("native01/evidence/native-attempt01/RESULT.json")==failure_bytes,"Original compile failure copy")
    failure=json.loads(failure_bytes)
    require(failure["status"]=="COMPILE_FAILED" and failure["NOT_RUN"]==50,"Original failed attempt retained")
    for rec in packet:
        require(raw("native02/source-inputs/"+rec["path"])==read(INPUT+rec["path"]),"Executed input file differs from retained copy")
report={
    "schema":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "status":"PASS_RETAINED_CANCELLATION25_EVIDENCE_AND_CURRENT_SOURCE_JOIN_NO_REPLAY",
    "evidence_commit":EVIDENCE,"current_source":CURRENT,
    "input_manifest":identity(input_bytes),"input_files_verified":packet,
    "whole_current_inputs":current_joins,"current_original_excerpts":excerpt_joins,
    "original_raw_archive":{**identity(archive_bytes),"members":len(members),"payloads_verified":len(manifest["files"]),
        "embedded_manifest":identity(manifest_bytes),"all_payload_hashes_sizes_modes_match":True},
    "original_actual_result":{**identity(result_bytes),"started_at":result["startedAt"],"ended_at":result["endedAt"],
        "toolchain":result["toolchain"],"variants":variants,"NOT_RUN":0,"SKIP":0},
    "initial_original_failure":{**identity(failure_bytes),"status":"COMPILE_FAILED","NOT_RUN":50,
        "source":manifest["raw7fbFailure"],"qualified_behavioral_baseline":manifest["baselineCompilerRepair"],
        "baseline_repair":"Original Task self ownership made explicit by one-line capture; initial raw source compile failure is retained and not relabeled"},
    "executed_boundary":input_manifest["scope"],
    "new_product_compiles":0,"new_product_runs":0,
    "limits":["Real Swift task/SwiftUI/Observation owner component; no iOS app launch or visual interaction",
        "Explicit network, storage, engine and remaining app-host ports",
        "No complete current corpus installation, real downloader/installer lifecycle or backend UI acceptance",
        "No original encrypted archive roundtrip revalidated by this audit; retained local packet only",
        "No full QL parent, multiwindow, physical-device or release gate closure"]}
out=(json.dumps(report,ensure_ascii=False,sort_keys=True,indent=2)+"\n").encode()
path=QA/"CANCELLATION25-INDEPENDENT-REVIEW.json"
path.write_bytes(out)
print(json.dumps({"path":str(path),**identity(out),"status":report["status"],"payloads":len(manifest["files"])}))
