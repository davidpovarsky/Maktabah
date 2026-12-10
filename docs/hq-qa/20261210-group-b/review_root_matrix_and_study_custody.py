#!/usr/bin/env python3
"""Review frozen task inventory and actual observed archival custody; no product tests."""
import datetime, hashlib, json, pathlib, subprocess, sys
ROOT=pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
REPO=ROOT/"reader"
QA=ROOT/"qa/docs/hq-qa/20261210-group-b"
REF="a3e6e89f7f8de386e1944ef0c8ad33ff9294ac9d"
BEFORE="71c31f4b49de07cadbafe2d5bec2723be4a9fb13"
MATRIX="docs/hq-integration/20261210-core-reader-study/TASK-MATRIX.json"
HANDOFF="docs/hq-integration/20261210-core-reader-study/HANDOFF.md"
def require(value,label):
    if not value: raise RuntimeError(label)
def identity(data):
    return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
def git(path,ref=REF):
    return subprocess.check_output(["git","-C",str(REPO),"show",ref+":"+path],timeout=20)
def save(name,value):
    data=(json.dumps(value,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
    (QA/name).write_bytes(data)
    print(json.dumps({"path":str(QA/name),**identity(data),"status":value.get("status")}))
matrix_bytes=git(MATRIX);matrix=json.loads(matrix_bytes)
prior=json.loads(git(MATRIX,BEFORE))
handoff=git(HANDOFF).decode()
rows=matrix["rows"];by_id={r["gid"]:r for r in rows}
require(len(rows)==len(by_id)==73,"73 unique rows")
expected_user_ids=set("""1219682272017128 1220539610434045 1219613714507780 1221097401313307 1219613714504405 1219613651433098 1219613602997169
1219674938327411 1219603004720303 1219602829298459 1219602829324347 1219602829324283 1219602987688812 1220539465608963 1220539645638524
1219614315863536 1219614472017979 1219614268854015
1220992695126280 1220996275793778 1220997612378852 1220997612372794 1220996275816832 1220996275816768 1220992695308985 1220997612376235 1220992695308913 1220976317117303 1220992695303228
1220036734107652 1220036884173010 1220103384037482 1220546245946205 1220539630830553 1220120627071765 1220120889353811 1219702107643331 1219602987688876
1219850124442105 1219850068707719 1219849919983208 1219873565492748 1219848601160933
1221095503518781 1221095598383535""".split())
require(len(expected_user_ids)==45 and expected_user_ids<=set(by_id),"All 45 explicit user task IDs")
batch=set("1219850124442105 1219850068707719 1219849919983208 1219873565492748 1219848601160933".split())
build_children=set("1220539610434045 1220539465608963 1220539645638524".split())
direct={r["gid"] for r in rows if r["planMembership"]=="DIRECT_GROUP_B"}
require(direct==expected_user_ids-batch-build_children and len(direct)==37,"Direct 37 against user task membership")
require({r["gid"] for r in rows if r["planMembership"]=="USER_BATCH_B"}==batch,"BATCH membership")
edges=[]
for row in rows:
    for child in row["subtasks"]:
        require(child in by_id,"Missing listed descendant "+child)
        require(by_id[child].get("parent")==row["gid"],"Parent/child disagreement "+child)
        edges.append([row["gid"],child])
visited=set()
def visit(gid,ancestors):
    require(gid not in ancestors,"Task cycle")
    visited.add(gid)
    for child in by_id[gid]["subtasks"]: visit(child,ancestors|{gid})
for gid in expected_user_ids:visit(gid,set())
require(visited==set(by_id),"Unmapped or missing recursive record")
completed={r["gid"] for r in rows if r["completed"]}
old_completed=set("1220036734132868 1220103384074402 1220976317117367 1221000454108441".split())
require(completed==old_completed|{"1221097401313307"},"Unexpected task closure")
require(matrix["counts"]=={"unique":73,"directGroupB":37,"userBatchB":5,"open":68,"completedBeforeRun":4,"closedThisRun":1},"Declared counts")
require(matrix["counts"]==prior["counts"],"Review changed acceptance counts")
require(all(r["newWholeTaskPass"] is False for r in rows),"New broad whole-task PASS")
require(all(r["acceptanceState"].startswith("OPEN") for r in rows if not r["completed"]),"Open row acceptance state")
require(all(by_id[g]["acceptanceState"]=="PREVIOUSLY_COMPLETED_RETAINED" for g in old_completed),"Old completion attribution")
require(by_id["1221097401313307"]["acceptanceState"]=="RESOLVED_ORIGINAL_LIFETIME_DEFECT_ONLY","Narrow lifetime scope")
own_snapshot=(QA/"TASK-INVENTORY.json").read_bytes();own=json.loads(own_snapshot)
def ids(values):
    return {x["gid"] if isinstance(x,dict) else x for x in values}
joins=[]
for rec in own:
    current=by_id[rec["gid"]]
    parent=rec.get("parent")
    if isinstance(parent,dict):parent=parent.get("gid")
    require(rec["name"]==current["name"] and rec["completed"]==current["completed"],"Independent original QA snapshot status/name mismatch")
    require(parent==current.get("parent"),"Independent QA parent mismatch")
    require(ids(rec["subtasks"])==ids(current["subtasks"]),"Independent QA descendants mismatch")
    joins.append({"gid":rec["gid"],"original_completed":rec["completed"],"current_completed":current["completed"],
        "name_parent_children_match":True})
require(len(joins)==21,"Independent snapshot coverage")
for gid in ["1220037028795002","1220107239748221"]:
    require(not by_id[gid]["completed"],"Original UX native/physical child incorrectly closed")
for gid in ["1220994933148545","1220976317117239"]:
    require(by_id[gid]["owner"]=="PRO-01 release" and not by_id[gid]["completed"],"PRO01 gate ownership")
for gid in batch|{"1219613651433098"}:
    require("product implementation" in by_id[gid]["productOwner"],"Product owner missing")
    require(by_id[gid]["independentEvidenceReviewer"]=="PRO-02 independent QA","Independent reviewer missing")
native_bytes=(QA/"NATIVE-ACCEPTANCE-MATRIX.json").read_bytes();native=json.loads(native_bytes)
required=matrix["unclosedNativeRequirements"]
require(required["originalManifestCount"]==136 and required["originalStudySelectors"]==22,"Original gate count")
require(required["nameOverlapsNotAutomaticReuse"]==16 and required["overlappingIPadStudySelectorsPreviouslyOn11Inch"]==13,"Device-specific overlap")
require(required["additionalOriginalOracles"]==2,"Original release prototype oracles")
require(required["separateStudyEmbeddedObserver"]==native["exact_gate_source"]["study"]["observer"],"Separate embedded oracle")
require(required["fullOriginalRequirementMatrix"]=="docs/hq-qa/20261210-group-b/NATIVE-ACCEPTANCE-MATRIX.json","Full original requirements link")
require(required["voiceOverAndHID"] and required["physicalDevice"].startswith("PENDING") and required["noFullApplicationPassClaim"],"UI/physical limitations")
require(set(required["userVisualAxes"])==set(["iPad and iPhone","Hebrew and English","RTL and LTR","Light and Dark","Dynamic Type","Multiple windows","Split View"]),"User visual axes")
release=git(native["exact_gate_source"]["release_manifest"]["path"])
require(identity(release)["sha256"]==native["exact_gate_source"]["release_manifest"]["sha256"],"Original native manifest changed")
source_joins=[]
for rec in native["exact_gate_source"]["release_manifest"]["prepared_source_bindings"]:
    data=git(rec["path"])
    require(identity(data)["sha256"]==rec["actual"],"Original native fixture source changed "+rec["path"])
    source_joins.append({"path":rec["path"],**identity(data)})
changes=subprocess.check_output(["git","-C",str(REPO),"diff","--name-only",
    "fb8e280c7dc06e341b3e81e180441bb2bfef84c1",REF,"--","Maktabah-iOSUITests",
    "Scripts/CI/runtime27-release-manifest.json"],text=True,timeout=20).splitlines()
require(not changes,"Native UI suite changed since recovered source")
component=matrix["currentEvidence"]["readerStudy"]
require(component["relationships"]==[100,503,2039] and component["anchoredRows"]==[104,567,2218],"Current corpus values")
require(component["uniqueSourceAndTargetLines"]==2616 and component["sourceProductFiles"]==21
    and component["explicitUnusedTestBoundaryFiles"]==1 and component["currentCoreFiles"]==14,"Current component input/scope")
require(component["executedHead"]=="990ffdbc876e5d811296e1da946aff0b0379fa95"
    and component["currentCorePin"]=="fc4b0aca347e6ad9f9172231b3f06d0fba184fea","Exact current component source")
require("Linux component only" in component["scope"],"Component scope boundary")
require("One approved, bounded original Bootstrap18 component pair on Mac1" in handoff
    and "No full-app, simulator or release build was allocated by this lane." in handoff,"Mac allocation precision")
require("not UIKit/SwiftUI rendering" in handoff and "not replaced by either prototype oracle" in handoff,"Handoff native boundaries")
resolved=[
    {"finding":"Separate Study embedded observer omitted from summary count","resolution":"Explicit observer and authoritative native matrix link, VoiceOver/HID retained"},
    {"finding":"Blanket no Mac allocation wording","resolution":"Original approved Bootstrap18 micro-slot acknowledged; full-app/simulator/release remain unallocated"},
    {"finding":"BATCH-B and render product owner conflated with independent QA","resolution":"Product implementation and independent evidence reviewer now explicit"}]
save("ROOT-TASK-MATRIX-INDEPENDENT-REVIEW.json",{
    "schema":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "status":"PASS_FROZEN_INVENTORY_AND_ACCEPTANCE_SCOPE_NO_PRODUCT_GATE_CLOSURE",
    "reviewed_root":REF,"initial_reviewed_root":BEFORE,"matrix":{"path":MATRIX,**identity(matrix_bytes)},
    "initial_matrix":{"path":MATRIX,**identity(git(MATRIX,BEFORE))},"handoff":{"path":HANDOFF,**identity(handoff.encode())},
    "counts":matrix["counts"],"explicit_user_task_ids_verified":sorted(expected_user_ids),
    "all_listed_descendants_reachable":True,"listed_parent_child_edges":edges,
    "independent_original_qa_snapshot":{**identity(own_snapshot),"records":joins},
    "previous_completions_retained":sorted(old_completed),"only_new_task_closure":"1221097401313307",
    "new_closure_scope":"Original deinit lifetime defect; root original completion observation retained, no new Asana read in this audit",
    "root_precision_findings_resolved":resolved,"native_requirement_summary":required,
    "authoritative_native_matrix":identity(native_bytes),"native_prepared_source_joins":source_joins,
    "native_ui_source_changes_since_recovered_base":changes,"new_product_runs":0,
    "limits":["Frozen original task metadata; no full live Asana re-fetch and no claim all 73 records were independently refetched",
        "All 45 explicit user task IDs and transitive listed descendants covered; independent original metadata joined for 21 assigned QA records",
        "68 open records remain open; current component evidence does not qualify UI/device/performance/full-app acceptance",
        "Original 136 UI, 2 release prototype oracles, dedicated Study22 and separate embedded observer remain required",
        "13 overlapping Pad selector names require their original 13-inch route; no automatic 136+6 equivalence",
        "Physical devices, actual multiple OS windows, long soaks, accessibility and performance remain separately open"]})
observed=json.loads(sys.argv[1])
save("STUDY-MAC-CUSTODY-READBACK.json",observed)
base="docs/hq-integration/20261210-study-v42/closed01/"
custody_bytes=git(base+"ENCRYPTED-CUSTODY.json");custody=json.loads(custody_bytes)
require(custody["status"]=="PASS_ENCRYPTED_PUT_AND_DISTINCT_FRESH_RESTORE","Owner custody status")
require(observed["original_job"]["id"]=="job_cc52850f8160" and observed["original_job"]["status"]=="succeeded"
    and observed["original_job"]["exit_code"]==0,"Actual original archive job terminal")
require(observed["original_job"]["result"]==custody,"Actual terminal result differs from retained custody")
require(observed["distinct_inodes"] and len(observed["files"])==2,"Distinct actual readback files")
source,restore=observed["files"]
require(source["path"]==custody["source"] and restore["path"]==custody["restore"],"Original source/restore paths")
require(source["inode"]!=restore["inode"] and source["path"]!=restore["path"],"Distinct restore identity")
for rec in observed["files"]:
    require(rec["bytes"]==custody["bytes"]==2863232 and rec["sha256"]==custody["sha256"]
        =="3007babc26aa9b3552732134d7e8160b5ac9aaa44d342a5cec87586fd2a4fc00","Actual source/restore digest")
receipt_joins=[]
for rec in observed["original_receipts"]:
    retained_name="ENCRYPTED-CUSTODY.json" if rec["name"]=="CUSTODY.json" else "archive-"+rec["name"]
    data=git(base+retained_name)
    require(identity(data)=={k:rec[k] for k in ["bytes","sha256"]},"Mac original receipt differs from retained Git copy")
    receipt_joins.append({"actual_original_path":rec["path"],"retained_path":base+retained_name,**identity(data)})
require(len(receipt_joins)==5,"Five original custody files")
put=json.loads(git(base+"archive-put.stdout.log"));get=json.loads(git(base+"archive-get.stdout.log"))
require(put["status"]=="VERIFIED_OFFLOAD_OK" and get["status"]=="VERIFIED_RESTORE_OK","Helper native status")
require(put["local_deleted"] is False and put["remote"]==get["remote"]==custody["remote"],"Remote/no deletion")
require([x["exit"] for x in custody["commands"]]==[0,0],"Helper exits")
require(datetime.datetime.fromisoformat(observed["observed_at"])>datetime.datetime.fromisoformat(custody["finished"]),"Readback observation chronology")
closed=(QA/"STUDY-CLOSED-ARCHIVE-INDEPENDENT-REVIEW.json").read_bytes()
require(identity(closed)["sha256"]=="2673344e2ee0bc07d2369f2b18d098d6eeccb1df437bcc4ca65fc4c2d79050d0","Earlier complete local payload audit")
save("STUDY-ENCRYPTED-CUSTODY-INDEPENDENT-REVIEW.json",{
    "schema":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "status":"PASS_ORIGINAL_ENCRYPTED_OFFLOAD_AND_DISTINCT_RESTORE_INDEPENDENTLY_READ_BACK",
    "reviewed_root":REF,"owner_receipt":{"path":base+"ENCRYPTED-CUSTODY.json",**identity(custody_bytes)},
    "original_executor":observed["original_job"],"independent_actual_readback":observed["files"],
    "readback_observed_at":observed["observed_at"],"five_original_custody_files_equal":receipt_joins,
    "archive":{"remote":custody["remote"],"bytes":custody["bytes"],"sha256":custody["sha256"],
        "source_and_restore_distinct":True,"no_local_deletion":True},
    "prior_complete_local_payload_check":{**identity(closed),"payloads_per_container":204,
        "includes":"Original native01–04, sources, binaries, raw text/graph observations and independent SQL/Zstd witnesses"},
    "helper_put_exit":0,"helper_get_exit":0,"readback_helper_reexecution_by_qa":False,
    "new_native_tests":0,"limitations":["Custody verification only; original component/runtime and UI scope unchanged",
        "Original helper stderr notices retained verbatim; no trust/account/configuration change",
        "No generic archival acceptance for unrelated older QL packets inferred"]})
