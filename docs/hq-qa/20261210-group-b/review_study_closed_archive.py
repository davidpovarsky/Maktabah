#!/usr/bin/env python3
"""Independently inspect both closed Study containers; no product execution."""
from pathlib import Path
import hashlib
import json
import subprocess
import tarfile
from datetime import datetime, timezone

BASE=Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
CLOSED=BASE/"reader/docs/hq-integration/20261210-study-v42/closed01"
def sha(b):return hashlib.sha256(b).hexdigest()
def file_hash(p):
    h=hashlib.sha256()
    with p.open("rb") as f:
        for b in iter(lambda:f.read(4*1024*1024),b""):h.update(b)
    return h.hexdigest()
def main():
    inventory_bytes=(CLOSED/"RAW-INVENTORY.json").read_bytes()
    inventory=json.loads(inventory_bytes)
    indexed={entry["path"]:entry for entry in inventory["included"]}
    assert len(indexed)==len(inventory["included"])==204
    records=[]
    payload_fingerprints=[]
    for filename in ["LOCAL-ARCHIVE.json","TRANSPORT-ARCHIVE.json"]:
        meta=json.loads((CLOSED/filename).read_bytes())
        archive=Path(meta["archivePath"])
        assert archive.stat().st_size==meta["bytes"] and file_hash(archive)==meta["sha256"]
        assert meta.get("inventorySHA256",meta.get("sameInventorySHA256"))==sha(inventory_bytes)
        fingerprints={}
        with tarfile.open(archive,"r:*") as t:
            members=t.getmembers()
            assert len(members)==len({m.name for m in members})==205
            extra={m.name for m in members}-set(indexed)
            assert len(extra)==1
            embedded=next(iter(extra))
            assert embedded.endswith("RAW-INVENTORY.json")
            assert t.extractfile(embedded).read()==inventory_bytes
            for member in members:
                assert member.isfile(), "No unexpected filesystem object"
                b=t.extractfile(member).read()
                fingerprints[member.name]={"bytes":len(b),"sha256":sha(b),"mode":member.mode,
                                           "uid":member.uid,"gid":member.gid,"uname":member.uname,"gname":member.gname,
                                           "mtime":member.mtime,"pax_headers":member.pax_headers}
                if member.name in indexed:
                    expected=indexed[member.name]
                    assert len(b)==expected["bytes"] and sha(b)==expected["sha256"],member.name
        payload_fingerprints.append(fingerprints)
        records.append({"receipt":filename,"archive_path":str(archive),"bytes":meta["bytes"],"sha256":meta["sha256"],
                        "payloads_verified":204,"total_members":205,
                        "embedded_inventory_sha256":sha(inventory_bytes),
                        "all_payload_hashes_and_sizes_exact":True,"remote_custody_in_frozen_receipt":meta["archiveRemote"]})
    assert payload_fingerprints[0]==payload_fingerprints[1], "Transport container changed payload or tar metadata"
    source_joins={}
    for path,entry in inventory["candidateCompiledInputJoin"].items():
        b=subprocess.check_output(["git","-C",str(BASE/"reader"),"show",inventory["candidateHead"]+":"+path],timeout=15)
        assert len(b)==entry["bytes"] and sha(b)==entry["sha256"]
        staged=BASE/"reader/docs/hq-integration/20261210-study-v42/native04/inputs"/Path(path).name
        assert b==staged.read_bytes()
        source_joins[path]=entry
    original_runs={}
    for run in inventory["originalRunsPreserved"]:
        name="reader/docs/hq-integration/20261210-study-v42/"+run+"/RESULT.json"
        assert name in indexed
        b=(BASE/name).read_bytes()
        assert sha(b)==indexed[name]["sha256"]
        result=json.loads(b)
        original_runs[run]={"sha256":sha(b),"head":result["head"],"status":result["status"],
                            "commands":[{"label":c["label"],"exit":c["exit"],"remainingOwnProcessGroup":c.get("remainingOwnProcessGroup")} for c in result["commands"]]}
    assert [original_runs[x]["status"] for x in ["native01","native02","native03"]]==["FAIL"]*3
    assert original_runs["native04"]["status"]=="PASS_CURRENT_ORIGINAL_COMPONENT_V42"
    oracle="qa/docs/hq-qa/20261210-group-b/study-v42-oracle01/RESULT.json"
    assert indexed[oracle]["sha256"]=="47bcf2cc5bdf1f16780075a9df0807ca152b9f8b03a2c8db40158117d299817d"
    return {"schema":"otz.qa.closed-current-study-custody.v1",
            "observed_at":datetime.now(timezone.utc).isoformat(),
            "reviewer":"agent-c203ce69a5dc437dab70a5435352a8a2",
            "conversation_id":"conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
            "status":"PASS_LOCAL_CLOSED_NATIVE_AND_INDEPENDENT_ORACLE_CONTAINERS",
            "candidate":inventory["candidateHead"],"executed":inventory["executedHead"],
            "new_native_or_product_executions":0,"archive_records":records,
            "both_container_payloads_and_tar_metadata_equal":True,
            "current_candidate_all21_product_inputs_and_explicit_boundary_match_execution":True,
            "current_Core_files":inventory["currentCoreFiles"],"source_input_join":source_joins,
            "original_failed_and_successful_runs":original_runs,
            "independent_qa_oracle_and_witnesses_included":True,
            "remote_archive_status":"Separate original-host verified encrypted roundtrip receipt still required at this observation",
            "limits":inventory["limits"],"tasks_closed":False}

if __name__=="__main__":
    import sys
    out=Path(sys.argv[1]);assert not out.exists()
    value=main()
    out.write_text(json.dumps(value,ensure_ascii=False,sort_keys=True,indent=2)+"\n")
    print(json.dumps({"path":str(out),"sha256":sha(out.read_bytes()),"status":value["status"],"payloads_per_container":204}))
