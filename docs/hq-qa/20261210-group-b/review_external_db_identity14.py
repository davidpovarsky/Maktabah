#!/usr/bin/env python3
"""Independent source/receipt inspection; never executes the fixture or compiler."""
from pathlib import Path
import hashlib
import io
import json
import subprocess
import tarfile
from datetime import datetime, timezone

ROOT = Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a/search-actions")
BASE = "fd0a51372122d6f0cca06f78289330b1923a5a86"
CANDIDATE = "5643f0bd93390b89beb3ea3aee50498c46265428"
DOC = "docs/hq-search/20261210-external-database-identity/"
DISTRIBUTION = "Source/ZayitSearch/ZayitSearchDistribution.swift"
IDENTITY = "Source/Otzaria/Bootstrap/OtzariaCorpusGenerationInstaller.swift"
FIXTURE = "Tests/HQ/search/ZayitExternalDatabaseIdentityFixtures.swift"
RUNNER = "Tests/HQ/search/run_zayit_external_database_identity.py"

def sha(b):
    return hashlib.sha256(b).hexdigest()

def git(ref, path):
    return subprocess.check_output(["git", "-C", str(ROOT), "show", ref + ":" + path])

def extract(text, start, end):
    return text[text.index(start):text.index(end, text.index(start))].rstrip() + "\n"

def main():
    evidence_bytes = git(CANDIDATE, DOC + "EVIDENCE.json")
    evidence = json.loads(evidence_bytes)
    meta = evidence["archive"]
    archive = git(CANDIDATE, DOC + meta["path"])
    assert sha(archive) == meta["sha256"] and len(archive) == meta["bytes"]
    raw = {}
    with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as t:
        entries = t.getmembers()
        assert len(entries) == len(meta["files"]) == 52
        indexed = {e["path"]: e for e in meta["files"]}
        assert len(indexed) == len(entries)
        assert set(indexed) == {m.name for m in entries}
        for m in entries:
            assert m.isfile(), m.name
            e = indexed[m.name]
            b = t.extractfile(m).read()
            assert len(b) == e["bytes"] and sha(b) == e["sha256"]
            assert oct(m.mode) == e["mode"]
            raw[m.name] = b
    fixture = git(CANDIDATE, FIXTURE)
    phases = []
    for label, ref, expected in [("baseline", BASE, (7, 7)), ("candidate", CANDIDATE, (14, 0))]:
        prefix = "zayit-external-identity-" + label + "-01/"
        distribution = git(ref, DISTRIBUTION)
        identity = git(ref, IDENTITY)
        assert distribution == raw[prefix + "distribution-source.swift"]
        assert identity == raw[prefix + "file-identity-source.swift"]
        binding = json.loads(raw[prefix + "source-binding.json"])
        expected_inputs = {DISTRIBUTION: distribution, IDENTITY: identity, FIXTURE: fixture}
        assert len(binding["sources"]) == len(expected_inputs)
        for e in binding["sources"]:
            b = expected_inputs[e["path"]]
            assert len(b) == e["bytes"] and sha(b) == e["sha256"]
        manifest = extract(distribution.decode(), "struct ZayitSearchArtifactManifest:", "enum ZayitSearchPackageState:")
        method = extract(distribution.decode(), "    func validateCompatibility(", "    func validateLexicalDatabase(")
        file_identity = extract(identity.decode(), "struct OtzariaCorpusFileIdentity:", "/// Composition of the ORIGINAL")
        assert fixture.decode().count("    // PRODUCTION_METHOD") == 1
        projected = "import Foundation\n" + manifest + "\n" + file_identity + "\n" + fixture.decode().replace("    // PRODUCTION_METHOD", method.rstrip())
        assert projected.encode() == raw[prefix + "OriginalValidation.swift"]
        assert sha(method.encode()) == binding["method_sha256"]
        assert sha(file_identity.encode()) == binding["identity_sha256"]
        assert sha(projected.encode()) == binding["projection_sha256"]
        report_bytes = raw[prefix + "RESULT.json"]
        report = json.loads(report_bytes)
        assert (report["passed"], report["failed"]) == expected
        assert len(report["checks"]) == report["total"] == 14
        assert sum(r["status"] == "PASS" for r in report["checks"]) == report["passed"]
        for r in report["checks"]:
            passed = (r["actual_allowed"] == r["expected_allowed"]
                      and (not r["name"].startswith("managed_") or r["digest_calls"] == 0))
            assert (r["status"] == "PASS") == passed
        expected_stdout = "".join(r["status"] + " " + r["name"] + "\n" for r in report["checks"]).encode()
        assert raw[prefix + "runtime.stdout.log"] == expected_stdout
        assert not raw[prefix + "compile.stdout.log"]
        assert not raw[prefix + "compile.stderr.log"]
        assert not raw[prefix + "runtime.stderr.log"]
        phases.append({
            "label": label, "ref": ref, "source_binding_sha256": sha(raw[prefix + "source-binding.json"]),
            "result_sha256": sha(report_bytes), "passed": report["passed"], "failed": report["failed"],
            "whole_original_sources_and_fixture_match": True,
            "complete_actual_projection_reconstructed_exactly": True,
            "projection_sha256": sha(projected.encode()), "binary_sha256": sha(raw[prefix + "fixture"]),
            "raw_stdout_and_assertions_match": True, "compiler_and_runtime_diagnostics_empty": True,
            "checks": report["checks"],
        })
    assert sha(git(CANDIDATE, DISTRIBUTION)) == evidence["production_sha256"]
    # Read-only AST syntax validation of retained driver; no module import or invocation.
    import ast
    ast.parse(git(CANDIDATE, RUNNER).decode())
    return {
        "schema": "otz.qa.independent-external-db-identity14.v1",
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "reviewer": "agent-c203ce69a5dc437dab70a5435352a8a2",
        "conversation_id": "conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
        "baseline": BASE, "candidate": CANDIDATE,
        "status": "QUALIFIED_CANONICAL_HASH_COMPONENT_SCOPE_WITH_OPEN_INSTALL_ADMISSION_GAPS",
        "new_product_test_runs": 0, "new_native_compiles": 0,
        "evidence_sha256": sha(evidence_bytes),
        "archive": {"path": DOC + meta["path"], "bytes": len(archive), "sha256": sha(archive),
                    "members_verified": len(raw), "all_hash_size_and_mode_exact": True},
        "runner_in_git_sha256": sha(git(CANDIDATE, RUNNER)),
        "phases": phases,
        "source_review": [
            "External same-size databases now require the package canonical hash, file-identity stability, captured selection stability, profile stability, and cancellation checks.",
            "The product reuses its original streamed CryptoKit digest helper; this fixture executes real sha256sum through an explicit transport port rather than that helper.",
            "Managed installation-manifest admission and its no-external-hash fast path are preserved.",
            "The new14 checks do not execute actual asynchronous package stage/promote, original selected database authority, original generation admission, or full actor lifecycle.",
        ],
        "additional_independent_findings": [
            {"boundary": "initial selected URL", "finding": "The captured selection can already disagree with databaseURL before digest. Before/after selection equality alone does not establish initial URL ownership. Actual validateCorpusReadAdmission returns without a generation record and does not close this gap.", "owner": "search_actions", "status": "SUCCESSOR_REQUESTED"},
            {"boundary": "stage to promotion", "finding": "performInstall validates before asynchronous artifact staging but does not recheck the original selected URL/profile/file immediately after transfer before promotion. The UI progress/publication guard is not a service promotion guard.", "owner": "search_actions", "status": "SUCCESSOR_REQUESTED"},
        ],
        "custody_limits": [
            "The original52-file container preserves raw sources, projections, binaries, files, logs and results but not the runner copy or compiler invocation/version/hash.",
            "Producer is preparing explicit original invocation and later observed toolchain provenance. Reconstructed or later observations must not be labelled original run logs.",
            "Compiler/runtime diagnostics are empty in the preserved container; numeric original exits are not inferred from those empty files alone.",
        ],
        "acceptance_limits": [
            "No Apple CryptoKit, application, Rust engine, real external-folder installation, navigation, UI or physical-device acceptance.",
            "Tiny4-byte file fixtures do not qualify full production corpus hashing latency, memory, energy, cancellation granularity, or UI responsiveness.",
            "Initial14 candidate is a bounded source fix; full current install handoff waits the owner's successor that addresses the two independent findings.",
            "No full QL03/QL23, current2/8/24-hour soak, full database workflow or release gate is closed.",
        ],
        "tasks_closed": False,
    }

if __name__ == "__main__":
    import sys
    out = Path(sys.argv[1])
    if out.exists():
        raise RuntimeError("Preserve prior independent review")
    report = main()
    out.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"path": str(out), "sha256": sha(out.read_bytes()),
                      "archive_members_verified": report["archive"]["members_verified"],
                      "status": report["status"], "new_test_runs": 0}))
