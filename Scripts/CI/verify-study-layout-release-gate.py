#!/usr/bin/env python3
"""Require the additive same-run Study16/observer evidence before signing.

This consumer runs after the original runtime27 release gate. It does not edit,
replace or relax any original acceptance, SDK, ownership or signing predicate.
"""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

import study_layout_gate as gate

ROOT = Path(__file__).resolve().parents[2]


def api(path):
    return json.loads(subprocess.check_output(["gh", "api", path], cwd=ROOT, timeout=120))


def verify(args):
    source = gate.source_identity(ROOT)
    gate.require(args.expected_sha == source["checkout_sha"], "Release checkout moved")
    previous = json.loads(args.original_gate.read_text(encoding="utf-8"))
    gate.require(previous.get("status") == "RELEASE_UI_GATE_PASS"
                 and previous.get("checkout_sha") == args.expected_sha
                 and str(previous.get("acceptance_run")) == str(args.run),
                 "The unchanged original full Release gate must pass first for the same run/candidate")
    run = api(f"repos/{gate.REPOSITORY}/actions/runs/{args.run}")
    gate.verify_run(run, args.expected_sha)
    jobs_page = api(f"repos/{gate.REPOSITORY}/actions/runs/{args.run}/attempts/{run['run_attempt']}/jobs?per_page=100")
    jobs = jobs_page.get("jobs", [])
    gate.require(jobs_page.get("total_count") == len(jobs), "Incomplete authentic producer job inventory")
    pages = api(f"repos/{gate.REPOSITORY}/actions/runs/{args.run}/artifacts?per_page=100")
    gate.require(pages.get("total_count", 0) <= 100, "Ambiguous/paginated artifact set; inspect actual run")
    artifacts = pages.get("artifacts", [])
    selected = {}
    for name in (gate.EVIDENCE_ARTIFACT, gate.RAW_ARTIFACT):
        rows = [v for v in artifacts if v.get("name") == name and not v.get("expired")]
        gate.require(len(rows) == 1, "Exactly one live " + name + " is required")
        gate.verify_artifact_metadata(rows[0], run, name)
        selected[name] = rows[0]
    feature_jobs = [job for job in jobs if job.get("name") == "Additional Study16 and original embedded observer"]
    gate.require(len(feature_jobs) == 1, "Missing/ambiguous genuine Study producer job")
    producer = feature_jobs[0]
    gate.require(producer.get("status") == "completed" and producer.get("conclusion") == "success"
                 and producer.get("run_id") == run["id"] and producer.get("run_attempt") == run["run_attempt"]
                 and producer.get("head_sha") == args.expected_sha, "Study producer job did not succeed for this exact attempt")
    for row in selected.values():
        gate.require(gate.timestamp(producer["started_at"]) <= gate.timestamp(row["created_at"])
                     <= gate.timestamp(producer["completed_at"]), "Study artifact upload is outside its unique successful producer")
    core = selected[gate.EVIDENCE_ARTIFACT]
    gate.require(core["size_in_bytes"] <= gate.MAX_CORE_ARCHIVE, "Oversized Study gate artifact")
    with tempfile.TemporaryDirectory(prefix="study-release-gate-") as temporary:
        archive = Path(temporary) / "evidence.zip"
        with archive.open("xb") as output:
            subprocess.run(["gh", "api", f"repos/{gate.REPOSITORY}/actions/artifacts/{core['id']}/zip"],
                           cwd=ROOT, stdout=output, check=True, timeout=300)
        actual = gate.digest(archive)
        gate.require(core["digest"] == "sha256:" + actual, "Study artifact archive digest changed")
        retained = Path(temporary) / "evidence"
        gate.extract_archive(archive, retained)
        proof = gate.read(retained, "build/handoff-import.json")
        if proof.get("status") == "AUTHENTICATED_PRIVATE_SAME_RUN_HANDOFF":
            release_path = f"repos/{gate.REPOSITORY}/releases/{proof['release']['id']}"
            release = api(release_path)
            asset_pages = json.loads(subprocess.check_output(["gh", "api", release_path + "/assets?per_page=100",
                "--paginate", "--slurp"], cwd=ROOT, timeout=120))
            imported = {"release": release, "assets": [asset for page in asset_pages for asset in page]}
        else:
            imported = {"artifact": api(f"repos/{gate.REPOSITORY}/actions/artifacts/{proof['artifact_metadata']['id']}")}
        # Authenticate the original input ZIP independently of the UI artifact.
        # The core's declared inventory alone cannot prove its source asset.
        source_proof = gate.read(retained, "source-asset.json")
        descriptor = gate.source_descriptor(source_proof.get("descriptor"))
        source_release_path = f"repos/{gate.REPOSITORY}/releases/{descriptor['release_id']}"
        source_release = api(source_release_path)
        source_pages = json.loads(subprocess.check_output(["gh", "api", source_release_path + "/assets?per_page=100",
            "--paginate", "--slurp"], cwd=ROOT, timeout=120))
        source_assets = [asset for page in source_pages for asset in page]
        gate.verify_source_asset_metadata(descriptor, source_release, source_assets)
        source_archive = Path(temporary) / "original-source.zip"
        with source_archive.open("xb") as output:
            subprocess.run(["gh", "api", f"repos/{gate.REPOSITORY}/releases/assets/{descriptor['asset_id']}",
                            "-H", "Accept: application/octet-stream"], cwd=ROOT, stdout=output, check=True, timeout=300)
        observed_source = {"release": source_release, "assets": source_assets,
            "archive": {"bytes": source_archive.stat().st_size, "sha256": gate.digest(source_archive)}}
        gate.require(observed_source["archive"] == {"bytes": descriptor["bytes"], "sha256": descriptor["sha256"]},
                     "Downloaded original source archive differs")
        source_folder = Path(temporary) / "original-source"
        gate.extract_archive(source_archive, source_folder, flat=True)
        observed_source["files"] = gate.inventory(source_folder, exclude=())
        verified = gate.verify_evidence(retained, source, run, raw_artifact=selected[gate.RAW_ARTIFACT],
                                        producer_jobs=jobs, imported_assets=imported, source_asset=observed_source)
        return {**verified, "core_artifact_id": core["id"], "core_artifact_zip_sha256": actual,
                "raw_artifact": {k: selected[gate.RAW_ARTIFACT][k] for k in ("id", "name", "digest")},
                "original_release_gate_sha256": gate.digest(args.original_gate)}


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--run", required=True, type=int)
    parser.add_argument("--expected-sha", required=True)
    parser.add_argument("--original-gate", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    report = {"status": "FAIL", "scope": "ADDITIONAL_STUDY16_AND_ORIGINAL_EMBEDDED_OBSERVER",
              "original_release114_replaced": False}
    try:
        gate.require(args.run > 0, "Missing actual acceptance run")
        report.update(verify(args))
        return 0
    except (ValueError, OSError, KeyError, TypeError, subprocess.SubprocessError) as error:
        report["error"] = type(error).__name__ + ": " + str(error)
        return 1
    finally:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(report, sort_keys=True, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    raise SystemExit(main())
