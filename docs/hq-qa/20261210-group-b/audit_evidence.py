"""Read-only recovery audit of original Otzaria QA evidence. No compiler or product runtime."""
import argparse, ast, hashlib, json, re, subprocess, tarfile
from datetime import datetime, timezone
from pathlib import Path

def digest(data): return hashlib.sha256(data).hexdigest()
def main():
    p=argparse.ArgumentParser()
    p.add_argument("--repo",required=True)
    p.add_argument("--sha",required=True)
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    def blob(path):
        r=subprocess.run(["git","-C",a.repo,"show",a.sha+":"+path],capture_output=True,timeout=20)
        r.check_returncode()
        return r.stdout
    manifest_bytes=blob("Scripts/CI/runtime27-release-manifest.json")
    manifest=json.loads(manifest_bytes)
    native={}
    for c in manifest["configurations"]:
        native[c["id"]]={"device_size":c["device_size"],"data_profile":c["data_profile"],
          "configuration":c.get("configuration","Debug"),"ui_cases":c.get("required_ui_cases",[]),
          "oracle_cases":c.get("required_oracle_cases",[]),"status":"NOT_RUN_ON_CURRENT_CANDIDATE"}
        if "content_size" in c: native[c["id"]]["content_size"]=c["content_size"]
    bindings=[]
    for row in manifest["prepared_source_requirements"]:
        b=blob(row["path"])
        bindings.append({"path":row["path"],"declared":row["sha256"],
                         "actual":digest(b),"matches":digest(b)==row["sha256"]})
    gate=blob("Scripts/CI/study_layout_gate.py")
    gate_text=gate.decode()
    lists={}
    for kind,cls in [("PAD","StudyLayoutPadAcceptanceTests"),("PHONE","StudyLayoutPhoneAcceptanceTests")]:
        start=gate_text.index(kind+" = tuple")
        end=gate_text.index("\n))",start)
        lists[kind]=[cls+"/"+m for m in re.findall(r'"(test[^"]+)"',gate_text[start:end])]
    release_cases={v for c in native.values() for v in c["ui_cases"]}
    study_cases=lists["PAD"]+lists["PHONE"]
    darwin_dir=Path("/mnt/development/projects/evidence/otz-final01-storage-20261203")
    archive=darwin_dir/"sqlite-darwin-original-5500-20261203.tar.gz"
    expected="3ad241d8e3a47db8989f0bfea3bfa0e3879d8c0d5b2d36df2631693dc17deeee"
    raw=archive.read_bytes()
    payloads=[]
    with tarfile.open(archive) as tar:
        sealed=json.load(tar.extractfile("MANIFEST.json"))
        for row in sealed["files"]:
            data=tar.extractfile(row["archive_path"]).read()
            payloads.append({"path":row["archive_path"],"bytes":len(data),"sha256":digest(data),
                "matches":len(data)==row["bytes"] and digest(data)==row["sha256"]})
        summary_data=tar.extractfile("otz-final01-sqlite-20261203-r3/summary.json").read()
    summary=json.loads(summary_data)
    phase_keys=("status","returncode","timed_out","completed_read_actions","successful_rows",
                "expected_closed_refusals","close_actions")
    phases=[dict(identity=r["identity"],**{k:r[k] for k in phase_keys}) for r in summary["phases"]]
    darwin={"archive":str(archive),"bytes":len(raw),"sha256":digest(raw),"expected_sha256":expected,
       "archive_matches":digest(raw)==expected,"payloads":payloads,"phases":phases,
       "completed":sum(x["completed_read_actions"] for x in phases),
       "successful_rows":sum(x["successful_rows"] for x in phases),
       "expected_refusals":sum(x["expected_closed_refusals"] for x in phases),
       "close_actions":sum(x["close_actions"] for x in phases),
       "product_file_identity":summary["product_file_identity"],
       "summary_matches_loose_copy":summary_data==(darwin_dir/"summary.json").read_bytes(),
       "qualification":"ORIGINAL_DARWIN_CORE_COMPONENT_EVIDENCE_VERIFIED",
       "current_candidate_limit":"Connection/Error intake is owned by Data. Current Statement differs from original5500 tuple and has separate17-case fidelity evidence. No whole-app, full-corpus, physical or current-tuple runtime PASS is asserted."}
    ql=Path("/mnt/development/projects/evidence/otz-pro03-hanlin-ql23-intake-20261202-2252")
    qm=json.loads((ql/"MANIFEST.json").read_text())
    rows=[]
    for row in qm["members"]:
        path=ql/row["path"]
        data=path.read_bytes() if path.is_file() else None
        rows.append({"path":row["path"],"exists":data is not None,"expected_bytes":row["bytes"],
          "expected_sha256":row["sha256"],"actual_sha256":digest(data) if data is not None else None,
          "matches":data is not None and len(data)==row["bytes"] and digest(data)==row["sha256"]})
    ql23={"root":str(ql),"members":rows,"original_decision":json.loads((ql/"DECISION.json").read_text()),
      "status":"RETAINED_ORIGINAL_COMPONENT_RECORDS_PARTIALLY_AVAILABLE",
      "limit":"Original JVM/Lucene SeforimLibrary campaign cannot establish embedded Maktabah Rust/Tantivy or native UI acceptance. Missing original payloads remain missing; no fresh run was substituted."}
    soak_sources=[
      {"task":"1221095503518781","source":"0fb345999ded39a2d68e91e348d449bd06b2408c",
       "path":"/mnt/development/projects/itorah-quality-lab-runs/conv-0d48488488a7441f8294a511fec3448d/checkpoints/engine/accepted-24h-4.json",
       "sha256":"2ded0cdebda99d49b4bfcd6288408f8334e6642a329b60c949bf00692d42c9a3",
       "historical_report":"24h complete:23044 reader transitions,184352 query groups,517926 rows,5761 cycles",
       "limitation":"Historical dev lacked the lifetime fix; not current candidate/App proof."},
      {"task":"1221095598383535","source":"1e503013039fe96e21b122aa7930a1a5a7d0b1f5",
       "path":"/mnt/development/projects/itorah-quality-lab-runs/conv-0d48488488a7441f8294a511fec3448d/checkpoints/engine/accepted-24h-5.json",
       "sha256":"384236b71f15da697f41ced0349dfc29039b6bd0e25259b7fc37211a11a825b2",
       "historical_report":"24h complete:5761 updates,11522 cancellations,46088 pages",
       "limitation":"JVM/Lucene component source, not embedded native consumer."}]
    for x in soak_sources:
        f=Path(x["path"]);x["currently_available_at_original_path"]=f.is_file()
        x["status"]="HISTORICALLY_REPORTED_PASS_FRESH_RAW_RESTORE_PENDING" if not f.is_file() else "RAW_PRESENT_NOT_REEXECUTED"
    out={"schema":"otzaria.group-b.qa-recovery/1","observed_at":datetime.now(timezone.utc).isoformat(),
      "conversation_id":"conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
      "agent_id":"agent-c203ce69a5dc437dab70a5435352a8a2",
      "candidate":a.sha,"repo":a.repo,"new_native_runs":0,"new_soak_runs":0,
      "product_files_changed":0,"broad_acceptance":"OPEN",
      "release_manifest":{"path":"Scripts/CI/runtime27-release-manifest.json","sha256":digest(manifest_bytes),
       "configurations":native,"ui_execution_count":sum(len(v["ui_cases"]) for v in native.values()),
       "separate_oracle_execution_count":sum(len(v["oracle_cases"]) for v in native.values()),
       "prepared_source_bindings":bindings},
      "study":{"gate_sha256":digest(gate),"selectors":study_cases,"additional_to_release_matrix":sorted(set(study_cases)-release_cases),
        "observer":"StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle",
        "device_requirement":"13-inch iPadOS27 and iPhoneOS27; original provider corpus/oracles, actual URL/HID and VoiceOver transport; full source-bound native receipts"},
      "darwin5500":darwin,"ql23":ql23,"historical_soaks":soak_sources,
      "physical_device_status":"PENDING_PHYSICAL_DEVICE_ACCESS",
      "gates_still_open":["Native136 and2 prototype oracles","AdditionalStudy22+embeddedObserver",
         "Native116 current fullApp","full-current-corpus installation/recovery/search",
         "actual2/3/4OSwindows","current-app2h/8h/24h scope and raw receipt reconciliation",
         "Instruments CPU/memory/hitches/sanitizer gates","physicaliPad/iPhone"],
      "review_scope":"Authentic original evidence integrity and current source input inventory only; no assertion that static inventory is product acceptance."}
    a.output.write_text(json.dumps(out,ensure_ascii=False,indent=2)+"\n")
    print(json.dumps({"output":str(a.output),"sha256":digest(a.output.read_bytes()),
       "darwin_payloads":len(payloads),"darwin_matches":sum(x["matches"] for x in payloads),
       "ql23_members":len(rows),"ql23_matching":sum(x["matches"] for x in rows),
       "ql23_missing":[x["path"] for x in rows if not x["exists"]],
       "native_ui":out["release_manifest"]["ui_execution_count"],"study":len(study_cases),
       "additional_study":len(out["study"]["additional_to_release_matrix"]),
       "product_acceptance":"OPEN"},ensure_ascii=False))
if __name__=="__main__": main()
