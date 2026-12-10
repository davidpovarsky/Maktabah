#!/usr/bin/env python3
"""Private, source-bound evidence transport for the additional R2–R5 gate.

Uses the original authenticated Publisher/Parts and original run/job identity.
No transport receipt grants native or release acceptance. Only the unchanged
native verifiers consume the restored records, outside public metadata staging.
"""
import argparse
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys
import uuid

import runtime27_release_handoff as original
import runtime27_release_private_handoff as transfer
import system_phase_evidence_packet as packet

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = "Scripts/CI/system_phase_private_evidence.py"
PACKET = "Scripts/CI/system_phase_evidence_packet.py"
RETENTION = "Scripts/CI/retain-runtime27-release-evidence.py"
POLICY = "Tests/HQ/system-integration/runtime/runtime_policy.py"
TARGETS = "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
PRIVATE_ROOT = "build/runtime27-private-system"
PUBLIC_ROOT = "build/runtime27-public-gate"
PUBLIC_POINTER = packet.POINTER
SCHEMA = "otzaria.private-system-evidence/1"
POINTER_SCHEMA = "otzaria.private-system-evidence-pointer/1"
MAX_INDEX_BYTES = 1024**2
PART_BYTES = 512 * 1024**2
# These are orchestration caps, not altered XCTest/production allowances.
# The producer reserves 1,920s of the existing 6,600s setup/artifact margin.
PUBLICATION_SECONDS = 1800
LOCAL_RECHECK_SECONDS = 120
CONSUMER_FETCH_SECONDS = 900
PRODUCER_MARGIN_SECONDS = 1920
PRODUCTION_JOB = "runtime27-release-production"
PRODUCTION_NAME = "Release production upgrade and final acceptance"
require = packet.require


def module(repo, name):
    return runpy.run_path(str(Path(repo) / name))


def policy(repo):
    return module(repo, POLICY)


def selected(repo):
    path = Path(repo) / TARGETS
    if not path.is_file():
        tracked = subprocess.run(["git", "-C", str(repo), "cat-file", "-e", "HEAD:" + TARGETS],
                                 capture_output=True, timeout=90)
        require(tracked.returncode != 0, "A tracked system target manifest is missing")
        return None
    return policy(repo)["plan"](repo)


def input_bindings(repo, source):
    repo = Path(repo).resolve(strict=True)
    api = policy(repo)
    paths = {*api["runtime_sources"](repo), TARGETS, SCRIPT, PACKET, RETENTION,
        "Scripts/CI/runtime27_release_private_handoff.py", "Scripts/CI/runtime27_release_handoff.py",
        "Scripts/CI/retain-current-miniapps-evidence.py", "Scripts/CI/runtime27-release-stages.py",
        "Scripts/CI/verify-runtime27-release-gate.py", "Scripts/CI/runtime27.py",
        "Scripts/CI/runtime27_interruption.py", original.WORKFLOW}
    result = {}
    for name in sorted(paths):
        path = repo / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                "Private phase execution input is missing or aliased")
        raw = path.read_bytes()
        frozen = subprocess.check_output(["git", "-C", str(repo), "show", source + ":" + name], timeout=90)
        require(raw == frozen, "Private phase input differs from the tested source: " + name)
        result[name] = {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}
    return result


def canonical_sha(value):
    return hashlib.sha256(packet.encoded(value)).hexdigest()


def tag_for(source, run_id, attempt, phase):
    require(re.fullmatch(r"[a-f0-9]{40}", source or "") and phase in {"R2", "R3", "R4", "R5", "R6"}
            and original.positive_integer(run_id) and original.positive_integer(attempt),
            "Incomplete private phase identity")
    return f"runtime27-private-system-{phase.lower()}-{source[:12]}-run{run_id}-a{attempt}"


def job_identity(job):
    result = {key: job[key] for key in ("id", "name", "run_id", "run_attempt", "head_sha", "started_at",
                                       "runner_id", "runner_name")}
    result["labels"] = sorted(job["labels"])
    return result


def observe(api, retention, source, run_id, attempt, *, completed):
    run, jobs = retention["observe"](api, {"GITHUB_RUN_ID": str(run_id), "GITHUB_RUN_ATTEMPT": str(attempt)})
    original.validate_workflow_run(run, {"run_id": run_id, "run_attempt": attempt, "checkout_sha": source})
    require(all(run.get(key, {}).get("id") == original.REPOSITORY_ID
                and run[key].get("full_name") == original.REPOSITORY for key in ("repository", "head_repository")),
            "Private phase evidence belongs to a different repository")
    matches = [job for job in jobs if job.get("name") == PRODUCTION_NAME]
    require(len(matches) == 1, "Missing or ambiguous actual production job")
    job = matches[0]
    require(original.positive_integer(job.get("id")) and original.positive_integer(job.get("runner_id"))
            and job.get("run_id") == run_id and job.get("run_attempt") == attempt and job.get("head_sha") == source
            and isinstance(job.get("started_at"), str) and bool(job.get("runner_name"))
            and {label.casefold() for label in job.get("labels", []) if isinstance(label, str)}
                == retention["SYSTEM_LABELS"], "Wrong actual private phase producer/worker")
    expected = ("completed", "success") if completed else ("in_progress", None)
    require((run.get("status"), run.get("conclusion")) == expected
            and (job.get("status"), job.get("conclusion")) == expected,
            "Private phase evidence requires its actual current or successful producer")
    return run, job, jobs


def asset_time(value, job, *, completed):
    if completed:
        transfer.within_job(value, job)
    else:
        times = [datetime.fromisoformat(item.replace("Z", "+00:00"))
                 for item in (job["started_at"], value["created_at"], value["updated_at"])]
        require(all(item.tzinfo is not None for item in times) and times == sorted(times),
                "Private phase upload predates its actual running producer")


def validate_pointer(value, source, phase, run_id, attempt):
    require(isinstance(value, dict) and set(value) == {
        "schema", "artifact_kind", "source_sha", "phase", "run_id", "run_attempt", "producer_job",
        "release_id", "tag_name", "index", "archive", "source_inputs_sha256", "plan_sha256", "acceptance"},
        "Unexpected private phase pointer fields")
    require(value["schema"] == POINTER_SCHEMA and value["artifact_kind"] == "private-release-asset"
            and value["source_sha"] == source and value["phase"] == phase and value["run_id"] == run_id
            and value["run_attempt"] == attempt and value["tag_name"] == tag_for(source, run_id, attempt, phase)
            and original.positive_integer(value["release_id"]) and value["acceptance"] == "NONE_TRANSPORT_ONLY",
            "Private phase pointer changed source/run/attempt/phase")
    asset = transfer.asset_record(value["index"])
    require(asset["name"] == value["tag_name"] + "-INDEX.json" and asset["size"] <= MAX_INDEX_BYTES,
            "Invalid private phase index identity")
    require(all(transfer.hex_sha(value[name]) for name in ("source_inputs_sha256", "plan_sha256")),
            "Unbound private phase execution inputs")
    archive = value["archive"]
    require(set(archive) == {"bytes", "sha256"} and original.positive_integer(archive["bytes"])
            and archive["bytes"] <= packet.MAX_TRANSFER_BYTES and transfer.hex_sha(archive["sha256"]),
            "Invalid private phase archive bound")
    return value


def validate_index(index, pointer, selected_plan, bindings):
    require(isinstance(index, dict) and set(index) == {
        "schema", "context", "phase", "plan", "source_inputs", "producer_job", "release_id", "tag_name",
        "producer_build_root", "archive", "parts", "files", "acceptance"}, "Unexpected private phase index fields")
    require(index["schema"] == SCHEMA and index["phase"] == pointer["phase"]
            and index["plan"] == selected_plan and index["source_inputs"] == bindings
            and canonical_sha(bindings) == pointer["source_inputs_sha256"]
            and canonical_sha(selected_plan) == pointer["plan_sha256"]
            and index["producer_job"] == pointer["producer_job"]
            and index["release_id"] == pointer["release_id"] and index["tag_name"] == pointer["tag_name"]
            and index["archive"] == pointer["archive"] and index["acceptance"] == "NONE_TRANSPORT_ONLY",
            "Private phase index changed source, selection, producer or bytes")
    context = index["context"]
    require(context.get("repository") == original.REPOSITORY and context.get("source_sha") == pointer["source_sha"]
            and context.get("run_id") == pointer["run_id"] and context.get("run_attempt") == pointer["run_attempt"]
            and context.get("job") == PRODUCTION_JOB and context.get("job_id") == pointer["producer_job"]["id"]
            and context.get("job_name") == PRODUCTION_NAME and context.get("stage") == "production"
            and context.get("runner_route") == "system-integration"
            and context.get("runner_id") == pointer["producer_job"]["runner_id"]
            and context.get("runner_name") == pointer["producer_job"]["runner_name"]
            and context.get("workflow_path") == original.WORKFLOW and context.get("event") == "workflow_dispatch"
            and context.get("runtime27_mode") == "release" and context.get("handoff_transport") == transfer.TRANSPORT,
            "Private phase original publication authority changed")
    packet.validate_inventory(index["files"])
    parts = index["parts"]
    require(isinstance(parts, list) and 0 < len(parts) <= packet.MAX_TRANSFER_BYTES // PART_BYTES,
            "Missing or excessive private phase archive parts")
    total, ids = 0, {pointer["index"]["id"]}
    for number, row in enumerate(parts, 1):
        require(set(row) == {"asset", "authenticated_readback"}, "Undeclared private part proof")
        asset = transfer.asset_record(row["asset"])
        require(asset["id"] not in ids and asset["name"] == pointer["tag_name"] + ".tar.gz.part%04d" % number
                and asset["size"] <= PART_BYTES and (number == len(parts) or asset["size"] == PART_BYTES)
                and row["authenticated_readback"] == {"bytes": asset["size"], "sha256": asset["digest"][7:]},
                "Private phase parts are aliased, reordered, truncated or unverified")
        ids.add(asset["id"]); total += asset["size"]
    require(total == index["archive"]["bytes"], "Private parts do not contain the complete phase packet")
    return index


def private_directory(repo, pointer, *, consumer=False):
    root = Path(repo).resolve(strict=True) / PRIVATE_ROOT
    name = pointer["tag_name"] + ("-consumer-" + uuid.uuid4().hex if consumer else "-producer")
    path = root / name
    require(not path.exists() and not path.is_symlink() and path.resolve() == path,
            "Private phase restore needs a fresh, unaliased owner directory")
    return path


def download(repo, pointer, directory, *, completed, api=None):
    repo, directory = Path(repo).resolve(strict=True), Path(directory)
    retention = module(repo, RETENTION)
    primitives = retention["load_transport"](repo)
    api = api or transfer.GitHub()
    source, phase = pointer["source_sha"], pointer["phase"]
    run_id, attempt = pointer["run_id"], pointer["run_attempt"]
    validate_pointer(pointer, source, phase, run_id, attempt)
    selected_plan, bindings = selected(repo), input_bindings(repo, source)
    require(selected_plan and selected_plan["phase"] == phase, "Private packet belongs to another shipping phase")
    _, job, _ = observe(api, retention, source, run_id, attempt, completed=completed)
    require(job_identity(job) == pointer["producer_job"], "Private phase producer was replaced")
    release_path = transfer.API_BASE + "/releases/" + str(pointer["release_id"])

    def observed_assets():
        primitives.release_guard(api.request(release_path), {"source_sha": source}, pointer["tag_name"], pointer["release_id"])
        return api.paged(release_path + "/assets")

    assets = observed_assets()
    index_asset = transfer.exact_asset(assets, pointer["index"])
    asset_time(index_asset, job, completed=completed)
    require(not directory.exists() and directory.resolve() == directory
            and directory.is_relative_to(repo / PRIVATE_ROOT), "Private download escaped its dedicated owner")
    directory.mkdir(parents=True)
    index_path = directory / "INDEX.json"
    api.download(pointer["index"], index_path)
    require(index_path.stat().st_size == pointer["index"]["size"]
            and packet.sha(index_path) == pointer["index"]["digest"][7:], "Downloaded private index changed")
    index = validate_index(packet.read_json(index_path), pointer, selected_plan, bindings)
    expected = [pointer["index"], *[row["asset"] for row in index["parts"]]]
    require(len(assets) == len(expected), "Private phase draft has undeclared assets")
    for row in expected:
        asset_time(transfer.exact_asset(assets, row), job, completed=completed)
    archive_path = directory / "evidence.tar.gz"
    with archive_path.open("xb") as archive:
        for number, row in enumerate(index["parts"], 1):
            path = directory / ("download-%04d.part" % number)
            api.download(row["asset"], path)
            with path.open("rb") as incoming:
                shutil.copyfileobj(incoming, archive, 1024**2)
            path.unlink()  # Only this authenticated closed transfer copy.
    evidence = directory / "evidence"
    packet.extract(archive_path, index["files"], evidence, index["archive"]["bytes"], index["archive"]["sha256"])
    actual = packet.inventory(evidence, source, index["producer_build_root"])
    require(set(actual) == set(index["files"]), "Private packet omitted or added a referenced system record")
    current_assets = observed_assets()
    require(len(current_assets) == len(expected), "Private phase asset inventory changed during download")
    for row in expected:
        asset_time(transfer.exact_asset(current_assets, row), job, completed=completed)
    _, after_job, _ = observe(api, retention, source, run_id, attempt, completed=completed)
    require(job_identity(after_job) == pointer["producer_job"] and input_bindings(repo, source) == bindings,
            "Private source or producer changed during download")
    transfer.write_new(directory / "RESTORED.json", {
        "schema": SCHEMA, "status": "AUTHENTICATED_PRIVATE_PHASE_FILES_NO_ACCEPTANCE",
        "pointer": pointer, "producer_completed": completed, "index_sha256": packet.sha(index_path),
        "files": len(index["files"]), "bytes": sum(row["bytes"] for row in index["files"].values()),
        "acceptance": "NONE_TRANSPORT_ONLY"})
    return evidence


def publish(repo, *, api=None):
    repo = Path(repo).resolve(strict=True)
    selected_plan = selected(repo)
    if selected_plan is None:
        return {"status": "NOT_APPLICABLE_MAIN_ONLY"}
    require(transfer.transport_selected() and os.environ.get("GITHUB_JOB") == PRODUCTION_JOB,
            "Private phase publication belongs to the original production job")
    retention = module(repo, RETENTION)
    primitives = retention["load_transport"](repo)
    api = api or transfer.GitHub()
    run, jobs = retention["observe"](api, os.environ)
    event = packet.read_json(Path(os.environ["GITHUB_EVENT_PATH"]).resolve(strict=True))
    context = retention["identity"](repo, os.environ, run, jobs, event)
    require(context["stage"] == "production" and context["runner_route"] == "system-integration",
            "Private phase evidence requires the declared dedicated worker")
    source, run_id, attempt = context["source_sha"], context["run_id"], context["run_attempt"]
    _, job, _ = observe(api, retention, source, run_id, attempt, completed=False)
    bindings = input_bindings(repo, source)
    gate = module(repo, "Scripts/CI/verify-runtime27-release-gate.py")
    hosted = module(repo, "Scripts/CI/verify-hosted-native-xctest.py")["verify"]
    policy(repo)["verify_result"](repo / "build", repo, source, gate["GUARD"]["verify"], hosted)
    entries = packet.inventory(repo / "build", source)
    tag = tag_for(source, run_id, attempt, selected_plan["phase"])
    directory = repo / PRIVATE_ROOT / (tag + "-publication")
    require(not directory.exists() and directory.resolve() == directory, "Private publication workspace already exists")
    directory.mkdir(parents=True)
    release_id = retention["create_draft"](api, context, tag, primitives)
    publisher = primitives.Publisher(api, context, tag, release_id)
    class BoundedParts(primitives.Parts):
        def write(self, data):
            require(self.position + len(data) <= packet.MAX_TRANSFER_BYTES,
                    "Private archive exceeded its admitted transfer size")
            return super().write(data)

    parts = BoundedParts(directory, tag, publisher, limit=PART_BYTES)
    primitives.archive(repo / "build", entries, parts)
    require(parts.position <= packet.MAX_TRANSFER_BYTES and packet.inventory(repo / "build", source) == entries,
            "Private evidence changed or exceeded its complete transfer bound")
    archive = {"bytes": parts.position, "sha256": parts.hash.hexdigest()}
    index = {"schema": SCHEMA, "context": context, "phase": selected_plan["phase"], "plan": selected_plan,
        "source_inputs": bindings, "producer_job": job_identity(job), "release_id": release_id, "tag_name": tag,
        "producer_build_root": str(repo / "build"), "archive": archive, "parts": parts.parts, "files": entries,
        "acceptance": "NONE_TRANSPORT_ONLY"}
    index_path = directory / (tag + "-INDEX.json")
    transfer.write_new(index_path, index)
    require(index_path.stat().st_size <= MAX_INDEX_BYTES, "Private phase index exceeds its metadata bound")
    index_asset = publisher.publish(index_path, index_path.name)["asset"]
    pointer = {"schema": POINTER_SCHEMA, "artifact_kind": "private-release-asset", "source_sha": source,
        "phase": selected_plan["phase"], "run_id": run_id, "run_attempt": attempt, "producer_job": job_identity(job),
        "release_id": release_id, "tag_name": tag, "index": index_asset, "archive": archive,
        "source_inputs_sha256": canonical_sha(bindings), "plan_sha256": canonical_sha(selected_plan),
        "acceptance": "NONE_TRANSPORT_ONLY"}
    validate_pointer(pointer, source, selected_plan["phase"], run_id, attempt)
    validate_index(index, pointer, selected_plan, bindings)
    restored = download(repo, pointer, private_directory(repo, pointer), completed=False, api=api)
    policy(repo)["verify_result"](restored, repo, source, gate["GUARD"]["verify"], hosted)
    final_run, final_jobs = retention["observe"](api, os.environ)
    require(retention["identity"](repo, os.environ, final_run, final_jobs, event) == context
            and input_bindings(repo, source) == bindings and packet.inventory(repo / "build", source) == entries,
            "Original phase output or authority changed during private publication")
    transfer.write_new(repo / "build" / packet.POINTER, pointer)
    return {"status": "PRIVATE_PHASE_PACKET_PUBLISHED_NO_ACCEPTANCE", "pointer": packet.POINTER,
            "phase": selected_plan["phase"], "publicationBudgetSeconds": PUBLICATION_SECONDS,
            "reservedOriginalJobMarginSeconds": PRODUCER_MARGIN_SECONDS, "acceptance": "NONE_TRANSPORT_ONLY"}


def cached_root(repo, pointer):
    """Same-job recheck of the authenticated producer download, without secrets."""
    repo = Path(repo).resolve(strict=True)
    plan = selected(repo)
    require(plan and os.environ.get("GITHUB_JOB") == PRODUCTION_JOB, "Private staging requires its producing job")
    source = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True, timeout=90).strip()
    validate_pointer(pointer, source, plan["phase"], int(os.environ["GITHUB_RUN_ID"]), int(os.environ["GITHUB_RUN_ATTEMPT"]))
    require(source == os.environ.get("EXPECTED_CHECKOUT_SHA") == os.environ.get("GITHUB_SHA"),
            "Private staging source changed")
    directory = repo / PRIVATE_ROOT / (pointer["tag_name"] + "-producer")
    receipt = packet.read_json(directory / "RESTORED.json")
    require(receipt.get("schema") == SCHEMA and receipt.get("status") == "AUTHENTICATED_PRIVATE_PHASE_FILES_NO_ACCEPTANCE"
            and receipt.get("pointer") == pointer and receipt.get("producer_completed") is False
            and receipt.get("acceptance") == "NONE_TRANSPORT_ONLY", "Missing exact same-job authenticated download")
    index_path = directory / "INDEX.json"
    require(packet.sha(index_path) == receipt["index_sha256"] == pointer["index"]["digest"][7:],
            "Private producer index changed")
    index = validate_index(packet.read_json(index_path), pointer, plan, input_bindings(repo, source))
    evidence = directory / "evidence"
    packet.verify_tree(evidence, index["files"])
    require(set(packet.inventory(evidence, source, index["producer_build_root"])) == set(index["files"]),
            "Private staging record closure changed")
    return evidence


def bounded_helper(repo, command, timeout, output):
    output = Path(output); output.mkdir(parents=True, exist_ok=True)
    runner = module(repo, "Scripts/CI/runtime27.py")["run_logged"]
    runner.__globals__["ROOT"], runner.__globals__["OUT"] = Path(repo), output
    require(runner(command, "private-phase-transport.log", timeout) == 0,
            "Bounded private phase transport failed; retained output grants no acceptance")


def stage_root(repo, public_metadata):
    """Return only a separate private root; public metadata remains text-only."""
    repo = Path(repo).resolve(strict=True)
    plan = selected(repo)
    if plan is None:
        return None
    pointer = packet.read_json(Path(public_metadata) / packet.POINTER)
    source = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True, timeout=90).strip()
    validate_pointer(pointer, source, plan["phase"], int(os.environ["GITHUB_RUN_ID"]), int(os.environ["GITHUB_RUN_ATTEMPT"]))
    require(pointer == packet.read_json(repo / "build" / packet.POINTER),
            "Public private-evidence pointer differs from the actual producer output")
    directory = repo / PRIVATE_ROOT / (pointer["tag_name"] + "-staging-" + uuid.uuid4().hex)
    require(directory.resolve() == directory, "Private staging supervisor is aliased")
    directory.mkdir(parents=True, exist_ok=False)
    bounded_helper(repo, [sys.executable, str(repo / SCRIPT), "check-producer-cache"], LOCAL_RECHECK_SECONDS, directory)
    return repo / PRIVATE_ROOT / (pointer["tag_name"] + "-producer") / "evidence"


def restore_for_gate(repo, public_metadata, run):
    """Owner/manual/TestFlight CLI share this historical-run authenticated fetch."""
    repo = Path(repo).resolve(strict=True)
    plan = selected(repo)
    if plan is None:
        return None
    pointer_path = Path(public_metadata) / packet.POINTER
    pointer = packet.read_json(pointer_path)
    source, run_id, attempt = run["head_sha"], run["id"], run["run_attempt"]
    validate_pointer(pointer, source, plan["phase"], run_id, attempt)
    require(run.get("status") == "completed" and run.get("conclusion") == "success",
            "Historical private phase producer run did not succeed")
    directory = private_directory(repo, pointer, consumer=True)
    supervisor = repo / PRIVATE_ROOT / (directory.name + "-supervisor")
    bounded_helper(repo, [sys.executable, str(repo / SCRIPT), "restore", "--pointer", str(pointer_path),
        "--source", source, "--run", str(run_id), "--attempt", str(attempt), "--destination", str(directory)],
        CONSUMER_FETCH_SECONDS, supervisor)
    receipt = packet.read_json(directory / "RESTORED.json")
    require(receipt.get("pointer") == pointer and receipt.get("producer_completed") is True
            and receipt.get("status") == "AUTHENTICATED_PRIVATE_PHASE_FILES_NO_ACCEPTANCE",
            "Historical private restoration did not complete")
    return directory / "evidence"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["publish", "check-producer-cache", "restore"])
    parser.add_argument("--pointer", type=Path)
    parser.add_argument("--source")
    parser.add_argument("--run", type=int)
    parser.add_argument("--attempt", type=int)
    parser.add_argument("--destination", type=Path)
    args = parser.parse_args()
    if args.mode == "publish":
        result = publish(ROOT)
    elif args.mode == "check-producer-cache":
        cached_root(ROOT, packet.read_json(ROOT / "build" / packet.POINTER))
        result = {"status": "EXACT_SAME_JOB_PRIVATE_CACHE_NO_ACCEPTANCE"}
    else:
        require(all(value is not None for value in (args.pointer, args.source, args.run, args.attempt, args.destination)),
                "Incomplete historical private restore input")
        pointer = packet.read_json(args.pointer)
        plan = selected(ROOT)
        require(plan is not None, "Main-only gate cannot fetch phase evidence")
        validate_pointer(pointer, args.source, plan["phase"], args.run, args.attempt)
        download(ROOT, pointer, args.destination, completed=True)
        result = {"status": "AUTHENTICATED_PRIVATE_PHASE_FILES_NO_ACCEPTANCE"}
    print(json.dumps(result))


if __name__ == "__main__":
    main()
