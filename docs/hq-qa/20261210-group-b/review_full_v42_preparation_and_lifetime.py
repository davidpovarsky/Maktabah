#!/usr/bin/env python3
"""Read-only independent source review; no product compile, copy or test execution."""
import ast, datetime, hashlib, json, pathlib, re, subprocess
ROOT = pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
REPO = ROOT / "data-library"
QA = ROOT / "qa/docs/hq-qa/20261210-group-b"
PREP = "0b429b086d55f106ff1348c9efd746b958af4194"
OLD = "81d186eb7c18049437d81f4cb8c80d8d4830a77f"
CURRENT_INPUT = "b36d167d21886b74acc04193365962b35b9dc7dc"
def require(value, label):
    if not value:
        raise RuntimeError(label)
def identity(data):
    return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
def git(ref,path):
    return subprocess.check_output(["git","-C",str(REPO),"show",ref+":"+path],timeout=20)
def save(name,value):
    data=(json.dumps(value,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
    (QA/name).write_bytes(data)
    print(json.dumps({"path":str(QA/name),**identity(data),"status":value["status"]}))
old_dir="docs/hq-integration/20261205-library-full-v40"
new_dir="Tests/HQ/library/full-production"
files={}
for name in ["FullV40PublicationAcceptance.swift","FullV40ComponentBoundary.swift"]:
    before=git(OLD,old_dir+"/original-gate/"+name)
    retained=git(PREP,new_dir+"/original/"+name)
    require(before==retained,"Original retained gate/boundary differs: "+name)
    files[name]={"original_commit":OLD,"original_path":old_dir+"/original-gate/"+name,
        "retained_commit":PREP,**identity(retained),"identical":True}
old_inputs=git(OLD,old_dir+"/INPUTS.json")
retained_inputs=git(PREP,new_dir+"/original/INPUTS.json")
require(json.loads(old_inputs)==json.loads(retained_inputs),"Original INPUTS content differs")
files["INPUTS.json"]={"original":identity(old_inputs),"retained":identity(retained_inputs),"identical_bytes":old_inputs==retained_inputs,"identical_json_value":True,"serialization_note":"Retained copy sorts JSON keys; original immutable Git object is separately identified. Initial strict byte audit rejected this harmless serialization difference; no product test ran."}
old=git(OLD,old_dir+"/original-gate/FullV40PublicationAcceptance.swift").decode()
new=git(PREP,new_dir+"/FullProductionPublicationAcceptance.swift.in").decode()
release_block = '''    static func release(source: URL) throws -> OtzariaLibraryRelease {
        let releaseURL = source.appendingPathComponent("release.json")
        try require(try ZayitSearchArtifactValidation.digest(releaseURL) == "__RELEASE_JSON_SHA256__",
                    "Selected official release fixture changed")
        let value = try OtzariaLibraryReleaseClient.parseLatestRelease(
            data: Data(contentsOf: releaseURL), expectedReleaseID: 470805587,
            multipartManifestData: Data(contentsOf: source.appendingPathComponent("corpus-manifest.json")))
        try require(value.tag == "v42-20261206004418", "Wrong current production release")
        _ = try value.validatedMultipart()
        return value
    }

'''
expected,count=re.subn(r"    static func release\(\) throws -> OtzariaLibraryRelease \{.*?(?=    static func readDatabase)",release_block,old,flags=re.S)
require(count==1,"Unexpected original release helper count")
replacements={
    "FullV40PublicationAcceptance":"FullProductionPublicationAcceptance",
    "full-v40":"full-v42","Full-v40":"Full-v42",
    "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01":"a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9",
    "ab51577bad2f457e24ab5f28082ba830597951ab5738a39652dec821e1dff2e3":"b15251eb4bd7b3a23a92748a836393bca6385072030326ca73b483f923df1caa",
    "577176375f735af240d8a1e84f0a1ad23bf18018ae4c0f716e8acb142d8d8691":"__INDEX_MANIFEST_SHA256__",
    "39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587":"bb7d91b337237a7d52dc67ee14d83ddcf4ac16259df9a5bd21aa4591d0733115",
    "/Users/m1/validation/otz-final01-library-":"/Users/m1/builds/otz-core-data-04cf8e1a/full-v42-",
    "4_355_063_808":"4_623_663_104","count == [8_259]":"count == [8_300]",
    "release()":"release(source: source)",
}
for a,b in replacements.items():
    require(a in expected,"Allowlist replacement absent: "+a)
    expected=expected.replace(a,b)
require(expected==new,"Unapproved full-fixture changes outside explicit metadata/release-parser adaptation")
def function_text(text,name):
    match=re.search(r"^    static func "+re.escape(name)+r"\(",text,re.M)
    require(match is not None,"Missing function "+name)
    next_match=re.search(r"^    static func ",text[match.end():],re.M)
    end=match.end()+next_match.start() if next_match else len(text)
    return text[match.start():end]
unchanged={}
for name in ["pair","childFence","verify"]:
    a=function_text(old,name).encode()
    b=function_text(new,name).encode()
    require(a==b,"Original control changed: "+name)
    unchanged[name]={**identity(a),"identical":True}
preparer=git(PREP,new_dir+"/prepare-full-v42.py")
tree=ast.parse(preparer.decode())
constants={}
for stmt in tree.body:
    if isinstance(stmt,ast.Assign) and len(stmt.targets)==1 and isinstance(stmt.targets[0],ast.Name):
        try: constants[stmt.targets[0].id]=ast.literal_eval(stmt.value)
        except (ValueError,TypeError): pass
require(constants["ORIGINAL_GATE_SHA256"]==files["FullV40PublicationAcceptance.swift"]["sha256"],"Preparer original gate pin")
require(constants["ORIGINAL_BOUNDARY_SHA256"]==files["FullV40ComponentBoundary.swift"]["sha256"],"Preparer original boundary pin")
original=json.loads(old_inputs)
source_names=original["source_files"]+[original["background_source"]]
joins=[]
for name in source_names:
    data=git(CURRENT_INPUT,name)
    sha=identity(data)["sha256"]
    earlier=original["inputs"][name]
    require(isinstance(earlier,dict),"Original source input shape")
    joins.append({"path":name,**identity(data),"original_sha256":earlier["sha256"],
        "identical":sha==earlier["sha256"]})
extra="Source/Otzaria/Bootstrap/OtzariaLibraryReleaseClient.swift"
extra_identity=identity(git(CURRENT_INPUT,extra))
save("FULL-V42-PREPARATION-INDEPENDENT-REVIEW.json",{
    "schema":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "status":"PASS_SOURCE_ONLY_CONTROL_PRESERVATION_PREPARED_NOT_EXECUTED",
    "preparation_commit":PREP,"original_gate_evidence_commit":OLD,
    "original_executed_source_from_input_receipt":original.get("base_sha"),
    "retained_original_inputs":files,"new_fixture":identity(new.encode()),
    "whole_fixture_equals_exact_allowlisted_transform":True,
    "allowed_changes":["v42 identity/hash/byte/book count constants","isolated run namespace",
        "fixture type/output label","retain exact release API fixture digest and call complete original release parser"],
    "verbatim_control_functions":unchanged,
    "preparer":{**identity(preparer),"python_ast_parses":True,"executed":False,
        "reviewed_admissions":["full immutable explicit current source SHA","independent Search manifest SHA",
            "exact production release/manifest identity","v42 database binding","nonempty package metadata",
            "fresh isolated output only; no overwrite","record source and fixture hashes",
            "PREPARED_NOT_COMPILED_OR_RUN; Darwin required; no COW size assumption"]},
    "source_join":{"current_source":CURRENT_INPUT,"prior_input_count":len(joins),
        "prior_identical":sum(x["identical"] for x in joins),"records":joins,
        "added_whole_original_file":{"path":extra,**extra_identity},
        "source_changes_require_actual_future_execution":True},
    "runtime_work_performed_by_this_review":[],
    "limitations":["No compile, corpus copy, extraction, publication, rollback or cold-open executed",
        "No complete current Search manifest or payload admitted by this review",
        "Future actual current integration source must be explicitly selected and hashed",
        "Original gate same-generation full-pair rollback is not cross-version user-data migration or arbitrary power-loss acceptance",
        "Actual Darwin process locking and coordinated original Mac storage allocation remain required",
        "No native engine, integrated UI, physical-device or release gate credit"]})
snapshot_path=ROOT/"data-task-snapshots/1221097401313307.json"
snapshot_bytes=snapshot_path.read_bytes()
snapshot=json.loads(snapshot_bytes)
require(identity(snapshot_bytes)["sha256"]=="3627f378b404da4c50938d88e2c678ab4cfd0464343abe66e7b5c29801fd6cbb","Task snapshot changed")
notes=snapshot["notes"]
require("Linux core scope only" in notes and "Fix gate:" in notes and "INDEPENDENT POST-FIX VERIFIED" in notes,"Original task DoD absent")
refs=["1706a3cd25feb0d47abe7afd8c32544b3fccff15","7ae0460850744de668104ce1116e38974fd490d3"]
accepted={
    "Source/Otzaria/Core/OtzariaSQLiteConnection.swift":("f67d8f32eed70daeaa16c68c7eb60d718e10a9a4","2f15ef14ba6ce1b71176b241db097bf47ec5c713069568a0fc0e5e72377e0978"),
    "Source/Otzaria/Core/OtzariaSQLiteError.swift":("f67d8f32eed70daeaa16c68c7eb60d718e10a9a4","4efcd109c42e95d78710ae031cc2ee750186691c596660542f81752807232dad"),
    "Source/Otzaria/Core/OtzariaSQLiteStatement.swift":("0ad8867cf79416d2c8fcf84a55506adc03d296e3","20ba3b7900f3118f3986436d00b75b2a6d09b3439f6f0ef94f63638075d9746d")}
records=[]
for ref in refs:
    for name,(accepted_ref,sha) in accepted.items():
        current=git(ref,name); original_source=git(accepted_ref,name)
        require(current==original_source and identity(current)["sha256"]==sha,"Current lifetime input differs")
        records.append({"source":ref,"path":name,"accepted_source":accepted_ref,
            **identity(current),"identical":True})
audit=QA/"EVIDENCE-AUDIT.json"
save("LIFETIME-NARROW-CLOSURE-INDEPENDENT-REVIEW.json",{
    "schema":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "status":"SUPPORT_NARROW_ORIGINAL_LIFETIME_RESOLUTION_AFTER_PUBLISHED_SOURCE_INTAKE",
    "task":"1221097401313307","task_snapshot":{"path":str(snapshot_path),**identity(snapshot_bytes),
        "completed_at_snapshot":snapshot["completed"],"original_scope":"Linux core lifetime self-queue synchronous wait in deinit"},
    "source_records":records,"whole_current_tuple_identical_to_original_5500":False,
    "statement_delta_review":"Only accepted later text binding/column text/BLOB fidelity; no connection queue ownership or deinit changes",
    "prior_independent_evidence_audit":{"path":str(audit),**identity(audit.read_bytes()),
        "published_qa_commit":"0e0db273f8c4b94e0b43489966d539d3738a2057"},
    "original_controls":{"linux":"Original f67 five-phase 5500 actual outcomes; failed lifetime plus affected close/read only",
        "darwin":"Original separately attributed 5500 packet; all 102 payload hashes/modes verified in earlier QA audit",
        "original_failure":"Original f14 SIGILL 3/3 retained",
        "statement":"Later original 17-case fidelity qualification remains separate"},
    "decision_basis":"Original narrow defect Fix gate and recorded integration/native decision are satisfied at this exact lifetime source; root owns completion action after published intake",
    "new_product_runs":0,"completed_task_in_this_review":False,
    "separate_open_gates":["QL-03 and QL-23 parents and broad acceptance","integrated signed app and UI",
        "full current corpus concurrency and long soaks","actual OS multiwindow",
        "visual/accessibility/performance requirements","physical device","release acceptance"]})
