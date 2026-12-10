#!/usr/bin/env python3
"""Inspect source-owner follow-up controls and retained executions, without reruns."""
from pathlib import Path
import ast
import hashlib
import io
import json
import subprocess
import tarfile
from datetime import datetime, timezone

ROOT = Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a/search-actions")
BASE = "5643f0bd93390b89beb3ea3aee50498c46265428"
CANDIDATE = "c47a4611b652967ad4bf706e7076e770daea32cb"
DOC = "docs/hq-search/20261210-install-source-identity/"
OLD = "docs/hq-search/20261210-external-database-identity/"
DISTRIBUTION = "Source/ZayitSearch/ZayitSearchDistribution.swift"
IDENTITY = "Source/Otzaria/Bootstrap/OtzariaCorpusGenerationInstaller.swift"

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
    archive = git(CANDIDATE, DOC + meta["file"])
    assert len(archive) == meta["bytes"] and sha(archive) == meta["sha256"]
    indexed = {e["path"]: e for e in meta["members"]}
    assert len(indexed) == len(meta["members"]) == 163
    raw = {}
    with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as t:
        entries = t.getmembers()
        assert len(entries) == len(indexed)
        assert {m.name for m in entries} == set(indexed)
        for m in entries:
            e = indexed[m.name]
            assert m.isfile()
            b = t.extractfile(m).read()
            assert len(b) == e["bytes"] and sha(b) == e["sha256"] and oct(m.mode) == e["mode"]
            raw[m.name] = b
    phases = []
    for run in evidence["runs"]:
        external = "external_database" in run["folder"]
        is_base = "baseline" in run["folder"]
        ref = BASE if is_base else CANDIDATE
        prefix = run["folder"] + "/"
        fixture_name = "ZayitExternalDatabaseIdentityFixtures.swift" if external else "ZayitInstallSourceIdentityFixtures.swift"
        runner_name = "run_zayit_external_database_identity.py" if external else "run_zayit_install_source_identity.py"
        fixture_path = "Tests/HQ/search/" + fixture_name
        runner_path = "Tests/HQ/search/" + runner_name
        distribution, identity = git(ref, DISTRIBUTION), git(ref, IDENTITY)
        fixture, runner = git(CANDIDATE, fixture_path), git(CANDIDATE, runner_path)
        assert raw[prefix + "distribution-source.swift"] == distribution
        assert raw[prefix + "file-identity-source.swift"] == identity
        assert raw[prefix + "fixture-source.swift"] == fixture
        assert raw[prefix + "runner-source.py"] == runner
        ast.parse(runner.decode())
        binding = json.loads(raw[prefix + "source-binding.json"])
        assert binding == run["binding"]
        source_map = {DISTRIBUTION: distribution, IDENTITY: identity, fixture_path: fixture}
        assert len(binding["sources"]) == len(source_map)
        for e in binding["sources"]:
            b = source_map[e["path"]]
            assert len(b) == e["bytes"] and sha(b) == e["sha256"]
        assert sha(runner) == binding["runner_sha256"]
        assert raw[prefix + "compiler-version.log"].decode().strip() == binding["compiler"]["version"]
        assert binding["compiler"]["sha256"] == "af1677fded5375ea13562c192426a847958228870ba4a26648d7f79086da835e"
        manifest = extract(distribution.decode(), "struct ZayitSearchArtifactManifest:", "enum ZayitSearchPackageState:")
        identity_part = extract(identity.decode(), "struct OtzariaCorpusFileIdentity:", "/// Composition of the ORIGINAL")
        assert sha(identity_part.encode()) == binding["identity_sha256"]
        if external:
            method = extract(distribution.decode(), "    func validateCompatibility(", "    func validateLexicalDatabase(")
            assert fixture.decode().count("    // PRODUCTION_METHOD") == 1
            projected_fixture = fixture.decode().replace("    // PRODUCTION_METHOD", method.rstrip())
            assert sha(method.encode()) == binding["method_sha256"]
            unit_name = "OriginalValidation.swift"
        else:
            perform = extract(distribution.decode(), "    private func performInstall(", "    /// Uses the SAME release resolver")
            promote = extract(distribution.decode(), "    func promote(", "    func digest(")
            assert fixture.decode().count("    // PRODUCTION_PERFORM") == fixture.decode().count("    // PRODUCTION_PROMOTE") == 1
            projected_fixture = fixture.decode().replace("    // PRODUCTION_PERFORM", perform.rstrip()).replace("    // PRODUCTION_PROMOTE", promote.rstrip())
            assert sha(perform.encode()) == binding["perform_sha256"]
            assert sha(promote.encode()) == binding["promote_sha256"]
            unit_name = "OriginalInstall.swift"
        projected = ("import Foundation\n" + manifest + "\n" + identity_part + "\n" + projected_fixture).encode()
        assert projected == raw[prefix + unit_name]
        assert sha(projected) == binding["projection_sha256"]
        compile_args = binding["compile_command"]
        assert compile_args[0] == binding["compiler"]["path"]
        assert compile_args[1:5] == ["-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library"]
        assert compile_args[5].endswith(prefix + unit_name) and compile_args[6] == "-o" and compile_args[7].endswith(prefix + "fixture")
        assert binding["runtime_command"][0] == compile_args[7]
        report_bytes = raw[prefix + "RESULT.json"]
        report = json.loads(report_bytes)
        expected = (14, 3) if external and is_base else (17, 0) if external else (4, 11) if is_base else (15, 0)
        assert (report["passed"], report["failed"]) == expected
        assert report["passed"] == run["passed"] and report["failed"] == run["failed"] and report["total"] == run["total"]
        assert len(report["checks"]) == report["total"]
        for row in report["checks"]:
            if external:
                passed = row["actual_allowed"] == row["expected_allowed"] and (not row["name"].startswith("managed_") or row["digest_calls"] == 0)
            else:
                passed = (row["actual_success"] == row["expected_publish"]
                          and row["publish_calls"] == (1 if row["expected_publish"] else 0)
                          and row["ready_calls"] == (1 if row["expected_publish"] else 0)
                          and (row["expected_publish"] or not row["staging_present"]))
            assert (row["status"] == "PASS") == passed
        assert sum(x["status"] == "PASS" for x in report["checks"]) == report["passed"]
        stdout = "".join(x["status"] + " " + x["name"] + "\n" for x in report["checks"]).encode()
        assert raw[prefix + "runtime.stdout.log"] == stdout
        assert not raw[prefix + "compile.stdout.log"] and not raw[prefix + "compile.stderr.log"] and not raw[prefix + "runtime.stderr.log"]
        phases.append({"folder": run["folder"], "ref": ref, "passed": report["passed"], "failed": report["failed"],
                       "result_sha256": sha(report_bytes), "source_binding_sha256": sha(raw[prefix + "source-binding.json"]),
                       "projection_sha256": sha(projected), "binary_sha256": sha(raw[prefix + "fixture"]),
                       "all_sources_and_complete_compiled_projection_exact": True,
                       "original_runner_fixture_compiler_observation_and_argv_retained": True,
                       "raw_stdout_assertions_and_diagnostics_joined": True,
                       "checks": report["checks"]})
    supplement_bytes = git(CANDIDATE, OLD + "CUSTODY_SUPPLEMENT.json")
    supplement = json.loads(supplement_bytes)
    for key in ["run_zayit_external_database_identity.py", "ZayitExternalDatabaseIdentityFixtures.swift"]:
        item = supplement[key]
        b = git(CANDIDATE, OLD + item["file"])
        assert b == git(BASE, "Tests/HQ/search/" + key)
        assert len(b) == item["bytes"] and sha(b) == item["sha256"]
    assert git(CANDIDATE, OLD + "original-executions.tar.gz") == git(BASE, OLD + "original-executions.tar.gz")
    return {
        "schema": "otz.qa.independent-search-install-source.v1",
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "reviewer": "agent-c203ce69a5dc437dab70a5435352a8a2",
        "conversation_id": "conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
        "baseline": BASE, "candidate": CANDIDATE,
        "status": "QUALIFIED_ORIGINAL_ADMISSION_ORCHESTRATION_COMPONENT_SCOPE",
        "new_product_test_runs": 0, "new_native_compiles": 0,
        "evidence_sha256": sha(evidence_bytes),
        "archive": {"path": DOC + meta["file"], "bytes": len(archive), "sha256": sha(archive),
                    "members_verified": len(raw), "all_hash_size_and_mode_exact": True},
        "phases": phases,
        "independent_findings_resolved": [
            "Initial external selected URL must equal the supplied database URL and its source must be an external bookmark before canonical hashing.",
            "The original install actor captures selected database and both database/lexical file identities before resolution and checks them after resolver suspension.",
            "The same request and cancellation checks run inside the existing mutation lock immediately before original package publication, covering a source change during stage or lock acquisition.",
            "The unchanged-source control publishes once and emits readiness once; rejected controls never publish or emit readiness and remove their fixture staging.",
        ],
        "original14_custody_supplement": {
            "sha256": sha(supplement_bytes), "old_archive_unchanged": True,
            "old_runner_and_fixture_equal_frozen_original": True,
            "outer_invocations_reported_from_original_executor": True,
            "inner_commands_explicitly_reconstructed": True,
            "original_precompile_compiler_hash_not_recorded": True,
        },
        "acceptance_limits": [
            "Real source projections and files execute with explicit resolver, profile/selection, stage, lock and publication ports. Actual original network transfers, source authority, mutation locks and atomic publisher are not exercised.",
            "The fixture schedules changes at defined await/lock boundaries; it is not a cross-process concurrency or actual multiple-OS-window qualification.",
            "A source recheck under the existing publication lock is not by itself proof that every independent filesystem/selection writer shares that lock.",
            "No current full corpus hash performance, CryptoKit path, original Rust/Tantivy engine, complete app/UI, full download/installation, crash/recovery, soak or physical gate is closed.",
            "Evidence qualifies admission and orchestration boundaries at this exact source; package-generation/publication, latest v42 engine compatibility and PRO01 acceptance remain separate.",
        ],
        "tasks_closed": False,
    }

if __name__ == "__main__":
    import sys
    out = Path(sys.argv[1])
    if out.exists(): raise RuntimeError("Preserve prior independent review")
    report = main()
    out.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"path": str(out), "sha256": sha(out.read_bytes()),
                      "archive_members_verified": report["archive"]["members_verified"],
                      "status": report["status"], "new_test_runs": 0}))
