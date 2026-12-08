#!/usr/bin/env python3
"""Require the additive same-run Study22/observer evidence before signing.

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
STUDY_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-study-release-20261130'}
STUDY_RUNNER = 'otzaria-study-release-20261130-m1'
BUILD_JOB = 'Release build and prototype'


def api(path):
    return json.loads(subprocess.check_output(["gh", "api", path], cwd=ROOT, timeout=120))


def study_runner_route(jobs, run, head, *, active=False, event=None, environment=None):
    """Bind the optional Study route to authenticated API jobs, never a receipt.

    REST run metadata does not expose dispatch inputs. The committed workflow
    selects these requested labels only for study-release AND mode=release.
    The producer additionally checks GitHub's original event delivery. Group
    identity is observed from the build job, not invented before registration.
    Distinct ephemeral registrations may have distinct positive runner IDs.
    """
    def labels(job):
        raw = job.get('labels', [])
        return {v.casefold() for v in raw if isinstance(v, str)} if isinstance(raw, list) else set()

    selected = [job for job in jobs if job.get('name') in {BUILD_JOB, gate.FEATURE_JOB}]
    requested = event.get('inputs', {}).get('runner_route') if isinstance(event, dict) else None
    is_study = requested == 'study-release' or any('otzaria-study-release-20261130' in labels(job) for job in selected)
    if not is_study:
        return None  # Existing standard/final-completion acceptance remains unchanged.
    builds = [job for job in selected if job.get('name') == BUILD_JOB]
    studies = [job for job in selected if job.get('name') == gate.FEATURE_JOB]
    gate.require(len(builds) == len(studies) == 1, 'Dedicated Study route needs its unique original build and Study job')
    build, study = builds[0], studies[0]
    gate.require(type(run.get('id')) is int and run['id'] > 0
                 and type(run.get('run_attempt')) is int and run['run_attempt'] > 0
                 and run.get('head_sha') == head and run.get('event') == 'workflow_dispatch'
                 and run.get('path') == gate.WORKFLOW
                 and run.get('repository', {}).get('full_name') == gate.REPOSITORY
                 and run.get('head_repository', {}).get('full_name') == gate.REPOSITORY,
                 'Dedicated Study route has a foreign authenticated workflow/source')
    rows = {}
    for name, job in (('build', build), ('study', study)):
        gate.require(isinstance(job.get('labels'), list) and len(job['labels']) == len(STUDY_LABELS)
                     and all(isinstance(value, str) for value in job['labels']) and labels(job) == STUDY_LABELS
                     and type(job.get('id')) is int and job['id'] > 0
                     and job.get('run_id') == run['id'] and job.get('run_attempt') == run['run_attempt']
                     and job.get('head_sha') == head and type(job.get('runner_id')) is int and job['runner_id'] > 0
                     and job.get('runner_name') == STUDY_RUNNER
                     and type(job.get('runner_group_id')) is int and job['runner_group_id'] > 0
                     and isinstance(job.get('runner_group_name'), str) and bool(job['runner_group_name'].strip())
                     and job['runner_group_name'] != 'GitHub Actions',
                     'Dedicated Study route has a foreign label/worker/job identity')
        current = active and name == 'study'
        gate.require(job.get('status') == ('in_progress' if current else 'completed')
                     and job.get('conclusion') == (None if current else 'success'),
                     'Dedicated Study route has an incomplete/failed actual predecessor or job')
        rows[name] = {key: job[key] for key in ('id', 'runner_id', 'runner_name', 'runner_group_id', 'runner_group_name')}
        rows[name]['requested_labels'] = sorted(labels(job))
    gate.require(build['id'] != study['id']
                 and build['runner_group_id'] == study['runner_group_id']
                 and build['runner_group_name'] == study['runner_group_name'],
                 'Study runner group differs from its authenticated original build')
    if active:
        inputs = event.get('inputs', {}) if isinstance(event, dict) else {}
        env = environment or {}
        gate.require(inputs.get('runner_route') == 'study-release' and inputs.get('runtime27_mode') == 'release'
                     and inputs.get('hq_stage2_expected_sha') == head
                     and env.get('GITHUB_JOB') == 'study-layout-native' and env.get('RUNNER_NAME') == STUDY_RUNNER
                     and env.get('GITHUB_RUN_ID') == str(run['id'])
                     and env.get('GITHUB_RUN_ATTEMPT') == str(run['run_attempt']) and env.get('GITHUB_SHA') == head,
                     'Original Study dispatch inputs/environment disagree with authenticated API jobs')
    return {'route': 'study-release', 'runtime27_mode': 'release', 'checkout_sha': head,
            'run_id': run['id'], 'run_attempt': run['run_attempt'], 'jobs': rows}


def observe_active_study_runner(environment, head):
    event = json.loads(Path(environment['GITHUB_EVENT_PATH']).read_text(encoding='utf-8'))
    if event.get('inputs', {}).get('runner_route') != 'study-release':
        return None
    run = api(f"repos/{gate.REPOSITORY}/actions/runs/{environment['GITHUB_RUN_ID']}")
    page = api(f"repos/{gate.REPOSITORY}/actions/runs/{run['id']}/attempts/{run['run_attempt']}/jobs?per_page=100")
    jobs = page.get('jobs', [])
    gate.require(page.get('total_count') == len(jobs), 'Incomplete authenticated Study runner job inventory')
    return study_runner_route(jobs, run, head, active=True, event=event, environment=environment)


def verify_runner_observation(result, observed):
    gate.require(result.get('runner_route_observation') == observed,
                 'Retained Study runner observation differs from authenticated same-run API jobs')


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
    feature_jobs = [job for job in jobs if job.get("name") == gate.FEATURE_JOB]
    gate.require(len(feature_jobs) == 1, "Missing/ambiguous genuine Study producer job")
    producer = feature_jobs[0]
    gate.require(producer.get("status") == "completed" and producer.get("conclusion") == "success"
                 and producer.get("run_id") == run["id"] and producer.get("run_attempt") == run["run_attempt"]
                 and producer.get("head_sha") == args.expected_sha, "Study producer job did not succeed for this exact attempt")
    runner_route = study_runner_route(jobs, run, args.expected_sha)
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
        verify_runner_observation(gate.read(retained, "RESULT.json"), runner_route)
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


def verify_local(args):
    """Consume the original local full Release and the same complete Study gate."""
    provenance = gate.local_owned(ROOT, args.local_provenance)
    gate.require(provenance.name == "RESULT.json" and provenance.parent.name == "evidence",
                 "Local Study requires its original in-place producer result")
    gate.local_study_base(ROOT, provenance.parent, "evidence")
    gate.require(gate.digest(provenance) == args.local_provenance_sha256,
                 "Pin the exact completed local Study result")
    result = gate.read(provenance.parent, "RESULT.json")
    producer = result.get("local_producer", {})
    record = producer["parent_provenance"]
    parent = gate.local_release_parent(ROOT, record["path"], record["sha256"])
    gate.require(parent["provenance"] == record and parent["source"]["checkout_sha"] == args.expected_sha,
                 "Study parent belongs to another exact Release candidate")
    previous = json.loads(args.original_gate.read_bytes())
    gate.require(previous == {"distribution_started": False, **parent["verified"]},
                 "The original complete local Release gate must pass first for this exact parent")
    verified = gate.verify_evidence(provenance.parent, parent["source"], None, local_parent=parent)
    return {**verified, "local_provenance": gate.local_record(ROOT, provenance),
            "parent_provenance": parent["provenance"],
            "original_release_gate_sha256": gate.digest(args.original_gate)}


def main():
    parser = argparse.ArgumentParser(__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--run", type=int)
    mode.add_argument("--local-provenance", type=Path)
    parser.add_argument("--local-provenance-sha256")
    parser.add_argument("--expected-sha", required=True)
    parser.add_argument("--original-gate", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    if args.local_provenance:
        if not args.local_provenance_sha256 or not gate.re.fullmatch(r"[a-f0-9]{64}", args.local_provenance_sha256):
            parser.error("Pin the actual local Study result digest")
        if args.out.exists() or args.out.is_symlink():
            parser.error("Preserve the previous local Study gate receipt")
        original = gate.local_api(ROOT, "verify-runtime27-release-gate.py")
        sealed = [ROOT / base for base in original["LOCAL_EVIDENCE_ROOTS"] + original["LOCAL_PRODUCT_ROOTS"]]
        sealed.append((ROOT / args.local_provenance).resolve().parent.parent)
        if any(args.out.resolve().is_relative_to(path.resolve()) for path in sealed):
            parser.error("Keep gate outputs outside both sealed local evidence/product owners")
    elif args.local_provenance_sha256:
        parser.error("Local result digest requires the explicit local route")
    report = {"status": "FAIL", "scope": "ADDITIONAL_STUDY22_AND_ORIGINAL_EMBEDDED_OBSERVER",
              "original_release114_replaced": False}
    try:
        if args.local_provenance:
            report.update(verify_local(args))
        else:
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
