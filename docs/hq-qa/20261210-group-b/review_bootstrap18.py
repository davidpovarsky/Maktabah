#!/usr/bin/env python3
"""Independent read-only Bootstrap18 source/evidence audit; no compiler or tests."""
from pathlib import Path
import hashlib
import json
import subprocess
import tarfile
import stat
from datetime import datetime, timezone

ROOT = Path("/Users/m1/builds/otz-core-data-04cf8e1a")
BASE = "fb8e280c7dc06e341b3e81e180441bb2bfef84c1"
FIXED = "07905c391e3947a75cea95f88c79cfb474bdf3b9"
DOWN = "Source/Otzaria/Bootstrap/OtzariaDatabaseDownloader.swift"
MODELS = "Source/Otzaria/Bootstrap/OtzariaDatabaseDownloadModels.swift"
POLICY = "Source/Otzaria/Bootstrap/OtzariaDownloadPolicy.swift"
FIXTURE = "Tests/HQ/bootstrap-sidecar-recovery/BootstrapSidecarRecoveryControls.swift"
RUNNER = "Tests/HQ/bootstrap-sidecar-recovery/bootstrap_sidecar_recovery_controls.py"

def sha(b):
    return hashlib.sha256(b).hexdigest()

def git(ref, path):
    return subprocess.check_output(["git", "-C", str(ROOT / "source"), "show", ref + ":" + path])

def between(txt, start, end):
    assert txt.count(start) == 1
    return txt[txt.index(start):txt.index(end, txt.index(start) + len(start))]

def main():
    inventory_bytes = (ROOT / "RAW-NATIVE-INVENTORY.json").read_bytes()
    inv = json.loads(inventory_bytes)
    assert inv["source"] == FIXED and inv["baseline"] == BASE
    assert len({e["path"] for e in inv["files"]}) == len(inv["files"])
    archive = ROOT / "bootstrap18-native-07905c39.tar.gz"
    archive_bytes = archive.read_bytes()
    assert len(archive_bytes) == 439211
    assert sha(archive_bytes) == "d7d26c1654f9b89489e952cb719a26d990f96ccf89164c4b25ef4977c2b883b9"
    import io
    with tarfile.open(fileobj=io.BytesIO(archive_bytes), mode="r:gz") as t:
        files = {m.name: m for m in t.getmembers() if m.isfile()}
        assert len(files) == len([m for m in t.getmembers() if m.isfile()])
        # The producer included the inventory separately after hashing payloads.
        assert set(files) == {e["path"] for e in inv["files"]} | {"RAW-NATIVE-INVENTORY.json"}
        for e in inv["files"]:
            b = (ROOT / e["path"]).read_bytes()
            assert len(b) == e["bytes"] and sha(b) == e["sha256"], e["path"]
            m = files[e["path"]]
            assert t.extractfile(m).read() == b, e["path"]
            assert m.mode == stat.S_IMODE((ROOT / e["path"]).stat().st_mode), e["path"]
        assert t.extractfile(files["RAW-NATIVE-INVENTORY.json"]).read() == inventory_bytes
    pair_bytes = (ROOT / "PAIR-RESULT.json").read_bytes()
    pair = json.loads(pair_bytes)
    assert len(pair["results"]) == 2
    assert pair["allocation"]["source"] == FIXED and pair["allocation"]["baseline"] == BASE
    reviews = []
    for index, (phase, ref, expected_pass, expected_fail, result_hash) in enumerate([
        ("baseline01", BASE, 9, 9, "76e93a96e15d5f8209f4f40fbb4a1035e3fff2e57931f3fd711a924aa196416b"),
        ("candidate01", FIXED, 18, 0, "0123841a252e8329b7020dc759d11624573da4e4344cb8f331848c9c463129d9"),
    ]):
        p = ROOT / phase
        result_bytes = (p / "RESULT.json").read_bytes()
        assert sha(result_bytes) == result_hash
        r = json.loads(result_bytes)
        raw_stdout = json.loads((p / "runtime.stdout.log").read_text())
        assert all(r[k] == v for k, v in raw_stdout.items())
        assert r["total"] == len(r["cases"]) == 18
        assert r["assertions"] == sum(c["assertions"] for c in r["cases"]) == 68
        assert (r["passed"], r["failed"]) == (expected_pass, expected_fail)
        assert r["compile_returncode"] == 0
        assert r["runtime_returncode"] == (1 if expected_fail else 0)
        assert r["http_requests"] == r["database_installs"] == 0
        assert r["rendered_ui"] is False
        assert (p / "compile.stderr.log").read_bytes() == (p / "runtime.stderr.log").read_bytes() == b""
        assert sha((p / "BootstrapSidecarRecoveryChecks").read_bytes()) == r["executable_sha256"]
        assert r["source"] == json.loads((p / "SOURCE.json").read_text())
        joins = []
        for path in [DOWN, MODELS, POLICY]:
            actual = (p / "inputs" / Path(path).name).read_bytes()
            assert actual == git(ref, path)
            assert r["source"]["sources"][path] == {"bytes": len(actual), "sha256": sha(actual)}
            joins.append({"path": path, "sha256": sha(actual), "bytes": len(actual)})
        for path in [FIXTURE, RUNNER]:
            assert (p / "inputs" / Path(path).name).read_bytes() == git(FIXED, path)
        assert (p / "OriginalDownloadModels.swift").read_bytes() == git(ref, MODELS)
        assert (p / "OriginalDownloadPolicy.swift").read_bytes() == git(ref, POLICY)
        original = git(ref, DOWN).decode()
        fragments = {
            "/*__ORIGINAL_CONSTANTS__*/": between(original, "    static let partFileName =", "    private let sessionConfiguration:"),
            "/*__ORIGINAL_CANCELLATION_FIELD__*/": "    private var cancellationRequested = false",
            "/*__ORIGINAL_EXISTING_PARTIAL_SIZE__*/": between(original, "    static func existingPartialSize(workspaceURL:", "    /// Read-only native observation"),
            "/*__ORIGINAL_RESUMABLE_RELEASE__*/": between(original, "    static func resumableProductionRelease(workspaceURL:", "\n}\n\nextension OtzariaDatabaseDownloader {"),
            "/*__ORIGINAL_HELPER_EXTENSION__*/": between(original, "\nextension OtzariaDatabaseDownloader {", "\nprivate enum OtzariaDownloadRoundOutcome {"),
            "/*__ORIGINAL_MULTIPART_PATH__*/": between(original, "    static func multipartPartWorkspace(_ workspaceURL:", "    func removeMultipartWorkspace(workspaceURL:"),
        }
        projection = git(FIXED, FIXTURE).decode()
        for marker, fragment in fragments.items():
            assert projection.count(marker) == 1
            projection = projection.replace(marker, fragment)
        assert projection.encode() == (p / "OriginalMetadataRecoveryControls.swift").read_bytes()
        assert sha(projection.encode()) == r["source"]["generated_sha256"]
        supervisor = json.loads((ROOT / (phase + "-SUPERVISOR.json")).read_text())
        assert supervisor == pair["results"][index]
        assert supervisor["group_after"] == []
        assert supervisor["result_sha256"] == result_hash
        assert supervisor["returncode"] == r["runtime_returncode"]
        reviews.append({"phase": phase, "source": ref, "result_sha256": result_hash,
                        "passed": r["passed"], "failed": r["failed"], "total": 18, "assertions": 68,
                        "source_joins": joins, "full_models_and_policy_exact": True,
                        "projected_compiled_unit_reconstructed_exact": True,
                        "raw_stdout_equals_result": True, "binary_digest_matches": True,
                        "supervisor_matches_pair_and_terminal": True,
                        "failed_cases": [c["case"] for c in r["cases"] if c["status"] == "FAIL"]})
    assert git(BASE, MODELS) == git(FIXED, MODELS)
    assert git(BASE, POLICY) == git(FIXED, POLICY)
    return {
        "schema": "otz.qa.independent-bootstrap18.v1",
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "reviewer": "agent-c203ce69a5dc437dab70a5435352a8a2",
        "conversation_id": "conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
        "review_route": "Read-only original Mac1 files and Git objects; no transfer, compiler, simulator or test execution",
        "original_root": str(ROOT), "source": FIXED, "baseline": BASE,
        "native_job": inv["native_job"],
        "status": "QUALIFIED_FOCUSED_NATIVE_COMPONENT",
        "qa_test_reexecutions": 0,
        "archive": {"bytes": len(archive_bytes), "sha256": sha(archive_bytes),
                    "payloads_verified": len(inv["files"]), "tar_files_verified": len(inv["files"]) + 1,
                    "hash_size_mode_and_loose_bytes_match": True,
                    "encrypted_upload": "PRODUCER_REPORTED_403_QUOTA_NOT_VERIFIED"},
        "inventory_sha256": sha(inventory_bytes), "pair_sha256": sha(pair_bytes),
        "phases": reviews,
        "fixture_sha256": sha(git(FIXED, FIXTURE)), "runner_sha256": sha(git(FIXED, RUNNER)),
        "source_review": [
            "Only JSON DecodingError is converted to absent resume identity; Data(contentsOf:) remains outside the catch.",
            "Original preparation policy invalidates only unidentifiable disposable download state, then writes the selected release identity.",
            "All release DTO matches, checksums, download policy and HTTP implementation remain unchanged.",
            "The fixture has real Foundation filesystem read/write errors and positive valid-resume preservation controls.",
            "The unused installation-manifest profile initializer is explicitly doubled and not exercised.",
        ],
        "limits": [
            "No HTTP request, downloaded real corpus, extraction, installed-library recovery, activation, migration or full app UI ran.",
            "Multipart identity inspection is covered; actual multipart network transfer, crash recovery and library switch remain separate native product gates.",
            "The current v42 production corpus and original native search-package compatibility are separate open joins.",
            "Native full-app, multiwindow, 2/8/24h soaks and physical-device acceptance remain open.",
            "Encrypted archive upload/fresh remote restoration is not qualified by local tar integrity.",
        ],
        "tasks_closed": False,
    }

if __name__ == "__main__":
    print(json.dumps(main(), ensure_ascii=False, sort_keys=True))
