#!/usr/bin/env python3
"""Review the fresh v42 original schema/model component and metadata joins."""
from pathlib import Path
import gzip
import hashlib
import io
import json
import subprocess
import tarfile
from datetime import datetime, timezone

ROOT = Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a/data-library")
SOURCE = "8bed18765232659243ca5702e4396b17653b85b6"
RECEIPTS = "736e206ecd9037bc7abf4b017c991530c8fc2f26"
SEARCH = Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a/search-actions")
SEARCH_REF = "c47a4611b652967ad4bf706e7076e770daea32cb"
DOC = "docs/hq-integration/20261210-data-intake/"
NATIVE = DOC + "v42-native/"

def sha(b): return hashlib.sha256(b).hexdigest()
def git(root, ref, path):
    return subprocess.check_output(["git", "-C", str(root), "show", ref + ":" + path])
def data(path): return git(ROOT, RECEIPTS, path)

def main():
    archive = data(NATIVE + "RAW-NATIVE.tar.gz")
    meta = json.loads(data(NATIVE + "RAW-ARCHIVE.json"))
    index_bytes = data(NATIVE + "RAW-NATIVE-INVENTORY.json")
    index = json.loads(index_bytes)
    assert len(archive) == meta["bytes"] and sha(archive) == meta["sha256"]
    indexed = {e["path"]: e for e in index["files"]}
    assert "RAW-NATIVE-INVENTORY.json" not in indexed
    indexed["RAW-NATIVE-INVENTORY.json"] = {"bytes": len(index_bytes), "sha256": sha(index_bytes)}
    raw = {}
    with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as t:
        members = t.getmembers()
        assert len(members) == len(indexed)
        assert set(indexed) == {m.name for m in members}
        for m in members:
            e = indexed[m.name]
            assert m.isfile()
            b = t.extractfile(m).read()
            assert len(b) == e["bytes"] and sha(b) == e["sha256"]
            raw[m.name] = b
    result_bytes = data(NATIVE + "RESULT.json")
    assert result_bytes == raw["RESULT.json"]
    report = json.loads(result_bytes)
    assert report["source_ref"] == SOURCE and report["status"] == "PASS"
    assert len(report["source_inputs"]) == 9
    for path, entry in report["source_inputs"].items():
        original = git(ROOT, SOURCE, path)
        assert original == git(ROOT, RECEIPTS, path)
        assert original == raw["inputs/" + Path(path).name]
        assert len(original) == entry["bytes"] and sha(original) == entry["sha256"]
    assert report["compile_command"] == report["compile"]["command"]
    assert report["compile"]["returncode"] == report["runtime"]["returncode"] == 0
    assert not report["compile"]["owned_group_after"] and not report["runtime"]["owned_group_after"]
    assert not raw["compile.stdout.log"] and not raw["compile.stderr.log"] and not raw["runtime.stderr.log"]
    assert json.loads(raw["runtime.stdout.log"]) == report["native_result"]
    assert sha(raw["ProductionDataAdmission"]) == report["binary_sha256"]
    assert report["unchanged_db_stat"] and report["no_database_sidecars"]
    api_bytes = gzip.decompress(git(SEARCH, SEARCH_REF, "docs/hq-search/20261210-v42-source-binding/Otzaria-SeforimLibrary-releases.json.gz"))
    releases = json.loads(api_bytes)
    binding = json.loads(raw["PLAN-SOURCE-BINDING.json"])
    assert sha(api_bytes) == binding["source_release_api_sha256"]
    plans = []
    for entry in binding["plans"]:
        tag = entry["tag"]
        release = next(r for r in releases if r["id"] == entry["release_id"] and r["tag_name"] == tag)
        manifest_bytes = raw[tag + "-manifest.json"]
        plan_bytes = raw[tag + "-plan.json"]
        assert sha(manifest_bytes) == entry["manifest_sha256"] and sha(plan_bytes) == entry["plan_sha256"]
        manifest, plan = json.loads(manifest_bytes), json.loads(plan_bytes)
        assert plan["id"] == release["id"] and plan["tag"] == tag
        assets = {a["id"]: a for a in release["assets"]}
        assert plan["asset"] == plan["multipart"]["manifest"]
        for mapped in [plan["asset"]] + plan["multipart"]["parts"]:
            actual = assets[mapped["id"]]
            assert mapped["name"] == actual["name"]
            assert mapped["downloadURL"] == actual["browser_download_url"]
            assert mapped["compressedSize"] == actual["size"]
            assert mapped["digest"] == actual["digest"]
        assert plan["asset"]["digest"] == "sha256:" + sha(manifest_bytes)
        assert plan["asset"]["compressedSize"] == len(manifest_bytes)
        assert plan["multipart"]["archiveName"] == manifest["archive"]
        assert plan["multipart"]["compressedSize"] == manifest["size"]
        assert plan["multipart"]["digest"] == "sha256:" + manifest["sha256"]
        assert len(plan["multipart"]["parts"]) == len(manifest["parts"]) == 2
        for mapped, actual in zip(plan["multipart"]["parts"], manifest["parts"]):
            assert mapped["name"] == actual["name"]
            assert mapped["compressedSize"] == actual["size"]
            assert mapped["digest"] == "sha256:" + actual["sha256"]
        plans.append({"release_id": release["id"], "tag": tag,
                      "raw_api_asset_and_multipart_manifest_values_exact": True,
                      "plan_sha256": sha(plan_bytes), "manifest_sha256": sha(manifest_bytes)})
    acquisition_bytes = data(DOC + "v42-readonly/ACQUISITION.json")
    acquisition = json.loads(acquisition_bytes)
    assert acquisition["database_sha256"] == report["database_sha256_reused_from_acquisition"]
    assert acquisition["database_path"] == report["runtime"]["command"][1]
    qualification_bytes = data(DOC + "V42-DATA-QUALIFICATION.json")
    qualification = json.loads(qualification_bytes)
    initial_bytes = data(DOC + "v42-readonly/RESULT.json")
    followup_bytes = data(DOC + "v42-readonly/RESULT-followup.json")
    assert sha(initial_bytes) == qualification["original_result_sha256"]
    assert sha(followup_bytes) == qualification["followup_result_sha256"]
    assert sha(result_bytes) == qualification["native_result_sha256"]
    return {
        "schema": "otz.qa.independent-v42-schema-model.v1",
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "reviewer": "agent-c203ce69a5dc437dab70a5435352a8a2",
        "conversation_id": "conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
        "source": SOURCE, "receipts": RECEIPTS,
        "status": "QUALIFIED_ORIGINAL_LINUX_SCHEMA_PROFILE_AND_UPDATE_MODEL_COMPONENT",
        "new_product_test_runs": 0, "new_native_compiles": 0, "full_database_rehashes": 0,
        "archive": {"bytes": len(archive), "sha256": sha(archive), "members_verified": len(raw),
                    "all_hashes_and_sizes_exact": True, "encrypted_custody_at_this_frozen_receipt": meta["encrypted_archive_status"]},
        "result_sha256": sha(result_bytes), "source_inputs": report["source_inputs"],
        "all8_full_production_files_and_driver_exact": True,
        "actual_commands_numeric_exits_owned_groups_and_stdout_joined": True,
        "compiler": {"version": report["compiler_version"], "sha256": report["compiler_sha256"],
                     "language_mode": "Swift5", "target": "Linux x86_64", "actual_command": report["compile_command"]},
        "runtime_result": report["native_result"],
        "raw_official_release_api_sha256": sha(api_bytes), "independent_plan_joins": plans,
        "corpus": {"release": acquisition["release_tag"], "bytes": acquisition["database_bytes"],
                   "sha256_reused_from_original_acquisition": acquisition["database_sha256"],
                   "acquisition_receipt_sha256": sha(acquisition_bytes),
                   "no_qa_rehash_or_query_reexecution": True},
        "bounded_sql_invariant_receipts": {
            "qualification_sha256": sha(qualification_bytes),
            "initial_status": json.loads(initial_bytes)["status"],
            "initial_sha256": sha(initial_bytes),
            "followup_status": json.loads(followup_bytes)["status"],
            "followup_sha256": sha(followup_bytes),
            "all_foreign_keys_checked": qualification["all_foreign_keys_checked"],
            "initial_partial_error_preserved": True,
        },
        "source_review": [
            "The driver invokes the original read-only connection, named schema validator and capabilities, original production profile, release DTO validation and update policy.",
            "Original model checks admit current v40 to v42, reject downgrade/same-release update and wrong test profile, and preserve current installation manifest identity through actual Codable roundtrip.",
            "Metadata input is independently mapped from actual retained release/API assets and multipart manifest; all IDs, names, URLs, bytes and digests join exactly.",
            "The Linux localization initializer is an explicit unused fail-on-call UI boundary; no original model declaration is substituted.",
        ],
        "acceptance_limits": [
            "This is Linux original-component execution with Swift5 language mode, not a full Apple application or Swift6 strict-concurrency qualification.",
            "Installation manifests are in memory; original release-client parser/network, full downloader, physical installation, recovery, migrations and UI are not executed.",
            "The native driver reuses the original acquired full-v42 database identity and checks schema/profile/model admission. It does not rerun full quick_check or certify all relational constraints.",
            "The retained initial SQL aggregate ERROR and successful bounded follow-up remain separate; neither is rewritten into a fictitious first-attempt pass.",
            "No current engine package, native product, performance SLA, multiple-window, 2/8/24-hour soak or physical-device gate is closed.",
        ],
        "tasks_closed": False,
    }

if __name__ == "__main__":
    import sys
    out = Path(sys.argv[1])
    if out.exists(): raise RuntimeError("Preserve prior independent review")
    report = main()
    out.write_text(json.dumps(report, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"path": str(out), "sha256": sha(out.read_bytes()),
                      "archive_members_verified": report["archive"]["members_verified"],
                      "status": report["status"], "new_test_runs": 0}))
