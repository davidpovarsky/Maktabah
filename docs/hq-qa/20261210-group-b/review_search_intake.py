#!/usr/bin/env python3
"""Read-only independent evidence/source review; does not execute product tests."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tarfile
from datetime import datetime, timezone

BASE = "fb8e280c7dc06e341b3e81e180441bb2bfef84c1"
SEARCH = "fd0a51372122d6f0cca06f78289330b1923a5a86"
ORIGINAL = "230408f654bbb4df1600e93986b553a953d0ba17"
QUAL = "docs/hq-integration/20261209-search-result-actions/qualification/"
PATHS = [
    "Source/Features/Search/iOS/SearchModeView.swift",
    "Source/ZayitSearch/UnifiedSearchSessionController.swift",
    "Tests/HQ/search-result-action-ownership/SearchResultActionOwnerControls.swift",
    "Tests/HQ/search-result-action-ownership/search_result_action_owner_controls.py",
]

def digest(b):
    return hashlib.sha256(b).hexdigest()

def review_search(repo):
    def git(*args):
        return subprocess.check_output(["git", "-C", str(repo), *args])
    def blob(ref, path):
        return git("show", ref + ":" + path)
    archive = blob(SEARCH, QUAL + "SEARCH-RESULT-ACTIONS-RAW.tar.gz")
    import io
    inv = json.loads(blob(SEARCH, QUAL + "RAW-INVENTORY.json"))
    with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as t:
        members = t.getmembers()
        assert len(members) == len(inv) == 54
        assert len({m.name for m in members}) == len(members)
        assert all(m.isfile() for m in members)
        by_name = {m.name: m for m in members}
        raw = {}
        matches = []
        for item in inv:
            m = by_name[item["path"]]
            b = t.extractfile(m).read()
            checks = {
                "bytes": len(b) == item["bytes"],
                "sha256": digest(b) == item["sha256"],
                "mode": m.mode == item["mode"],
            }
            assert all(checks.values()), item["path"]
            raw[item["path"]] = b
            matches.append({"path": item["path"], **checks})
    assert len(archive) == 144680
    assert digest(archive) == "df18b6b1f0a95604937db0867321eccb14baf861acc3c33a147f5c81241271db"
    joins = []
    for p in PATHS:
        actual = raw["evidence/candidate01/inputs/" + Path(p).name]
        current = blob(SEARCH, p)
        original = blob(ORIGINAL, p)
        assert current == actual == original, p
        joins.append({"path": p, "bytes": len(actual), "sha256": digest(actual),
                      "current_equals_original_actual_input": True})
    assert blob(BASE, PATHS[0]) == raw["evidence/baseline01/inputs/SearchModeView.swift"]
    assert blob(BASE, PATHS[1]) == blob(SEARCH, PATHS[1])
    product_paths = git("diff", "--name-only", BASE, SEARCH, "--", "Source").decode().splitlines()
    assert product_paths == [PATHS[0]]
    source_stat = git("diff", "--numstat", BASE, SEARCH, "--", "Source").decode().strip()
    assert source_stat == "4\t0\t" + PATHS[0]
    diff_check = subprocess.run(
        ["git", "-C", str(repo), "diff", "--check", BASE, SEARCH, "--", "Source", "Tests"],
        capture_output=True, text=True, check=False)
    assert diff_check.returncode == 0
    phases = {}
    for phase in ["baseline", "candidate"]:
        prefix = "evidence/" + phase + "01/"
        result_bytes = raw[prefix + "RESULT.json"]
        result = json.loads(result_bytes)
        assert blob(SEARCH, QUAL + phase + "-RESULT.json") == result_bytes
        runtime = json.loads(raw[prefix + "runtime.stdout.log"])
        assert all(result[k] == v for k, v in runtime.items())
        assert sum(c["assertions"] for c in result["cases"]) == result["assertions"] == 234
        assert len(result["cases"]) == result["total"] == 27
        assert raw[prefix + "compile.stderr.log"] == raw[prefix + "runtime.stderr.log"] == b""
        assert digest(raw[prefix + "SearchResultActionOwnerChecks"]) == result["executable_sha256"]
        fixture = raw[prefix + "inputs/SearchResultActionOwnerControls.swift"].decode()
        mount = raw[prefix + "inputs/SearchModeView.swift"].decode()
        controller = raw[prefix + "inputs/UnifiedSearchSessionController.swift"].decode()
        start = "    private func searchResultsView(session: UnifiedSearchSessionController) -> some View {"
        end = "    @ViewBuilder\n    private func ftsMigrationBanner()"
        assert mount.count(start) == mount.count(end) == 1
        method = mount[mount.index(start):mount.index(end)]
        getter = "    var nativeContinuationGeneration: Int { searchGeneration }"
        assert controller.count(getter) == 1
        assert fixture.count("/*__ORIGINAL_RESULTS_MOUNT__*/") == 1
        assert fixture.count("/*__ORIGINAL_GENERATION_GETTER__*/") == 1
        projection = fixture.replace("/*__ORIGINAL_RESULTS_MOUNT__*/", method).replace(
            "/*__ORIGINAL_GENERATION_GETTER__*/", getter).encode()
        assert projection == raw[prefix + "OriginalResultActionControls.swift"]
        phases[phase] = {
            "result_sha256": digest(result_bytes),
            "status": result["status"], "passed": result["passed"],
            "failed": result["failed"], "total": result["total"],
            "assertions": result["assertions"],
            "compile_returncode": result["compile_returncode"],
            "runtime_returncode": result["runtime_returncode"],
            "projection_reconstructed_exact": True,
            "raw_stdout_equals_reported_fields": True,
            "executable_sha256_verified": True,
            "cases": result["cases"],
        }
    assert (phases["baseline"]["passed"], phases["baseline"]["failed"]) == (15, 12)
    assert (phases["candidate"]["passed"], phases["candidate"]["failed"]) == (27, 0)
    assert phases["candidate"]["result_sha256"] == "5b5269b5de46598cf77266f92e656937d242d7167779aa47c8d092d0c8830f19"
    return {
        "schema": "otz.qa.independent-search-intake.v1",
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "reviewer": "agent-c203ce69a5dc437dab70a5435352a8a2",
        "conversation_id": "conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
        "base": BASE, "candidate": SEARCH, "original_product": ORIGINAL,
        "status": "QUALIFIED_COMPONENT_EVIDENCE_REUSE",
        "new_test_executions": 0, "new_native_compiles": 0,
        "raw_archive": {"bytes": len(archive), "sha256": digest(archive),
                        "members": len(matches), "all_size_hash_mode_matches": True},
        "source_joins": joins, "product_paths": product_paths,
        "product_delta": {"added_lines": 4, "deleted_lines": 0},
        "source_and_test_diff_check": "PASS",
        "baseline_mount_equals_current_base": True,
        "full_controller_unchanged": True,
        "phases": phases,
        "source_review": [
            "Captures the existing search generation at the original results publication, before constructing callbacks.",
            "All three old callbacks refuse dispatch after a generation replacement; current publication callbacks still use the original controller/navigation routes.",
            "No engine, result identity, SQL, lifecycle, shared API or Reader implementation is replaced.",
            "The unchanged fixture genuinely rejects the baseline and includes positive controls against an unconditional refusal.",
            "Original compiler version diagnostics retain their trailing whitespace; immutable raw evidence is not normalized.",
        ],
        "limits": [
            "Real SwiftUI View construction is component evidence, not rendered UI.",
            "Publication/session, rows, engine entry and Reader navigation are explicitly declared fixture ports.",
            "The fixture does not execute actual original search engine code or native full-corpus search.",
            "Local filtering test retains the old publication; it does not qualify automatic paging after a fresh filtered remount.",
            "Same-generation view/window destruction, configuration changes without replacement, and actual multiwindow isolation require original product acceptance.",
            "Full native, physical, Archive and release gates remain open; changed shared composition hook needs PRO-01 release intake.",
        ],
        "tasks_closed": False,
    }

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--repo", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    a = p.parse_args()
    if a.output.exists():
        raise RuntimeError("Fresh output required; preserve prior review")
    result = review_search(a.repo)
    a.output.write_text(json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"path": str(a.output), "sha256": digest(a.output.read_bytes()),
                      "status": result["status"], "raw_members_verified": 54,
                      "candidate_inputs_verified": 4, "new_test_executions": 0}))
if __name__ == "__main__":
    main()
