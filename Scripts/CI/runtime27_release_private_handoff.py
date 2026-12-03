"""Private transport for the unchanged original Release handoff protocol.

Draft release assets remain release assets. Original source, products, archive,
predecessor-job and final acceptance checks retain their original ownership.
"""
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import runpy
import selectors
import shutil
import subprocess
import time

import runtime27_release_handoff as original

TRANSPORT = "private-release-assets"
SCHEMA = "otzaria.private-runtime27-handoff/1"
PART_BYTES = 512 * 1024**2
MAX_INDEX_BYTES = 1024**2
MAX_RECEIPT_BYTES = 64 * 1024**2
ROOT = Path(__file__).resolve().parents[2]
REPO = original.REPOSITORY
API_BASE = "repos/" + REPO
ASSET_KEYS = ("id", "name", "size", "digest", "state")
JOB_IDS = {"build": "runtime27", "native": "runtime27-release-native"}
# Reuse only the already reviewed authenticated byte-transfer primitives.
# MiniApps' execution identity, inventory and acceptance are never called.
PRIMITIVES = runpy.run_path(str(Path(__file__).with_name("retain-current-miniapps-evidence.py")))
require = original.require


def write_new(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("x", encoding="utf-8") as stream:
        stream.write(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")


def hex_sha(value):
    return isinstance(value, str) and re.fullmatch(r"[a-f0-9]{64}", value) is not None


def transport_selected(environment=None):
    environment = os.environ if environment is None else environment
    value = environment.get("RUNTIME27_HANDOFF_TRANSPORT", "")
    require(value in ("", TRANSPORT), "Unknown explicit Release handoff transport")
    require(not (environment.get("ORIGINAL_EDITOR_HOSTED_ROUTES")
                 or environment.get("ORIGINAL_EDITOR_HOSTED_ADMISSION")) or value == TRANSPORT,
            "Private hosted SDK products require the explicit private handoff transport")
    return value == TRANSPORT


class GitHub(PRIMITIVES["GitHub"]):
    def download(self, asset, destination):
        require(original.positive_integer(asset.get("id")) and original.positive_integer(asset.get("size")),
                "Invalid private download identity")
        process = subprocess.Popen(
            ["gh", "api", API_BASE + "/releases/assets/" + str(asset["id"]),
             "-H", "Accept: application/octet-stream"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        selector = selectors.DefaultSelector()
        selector.register(process.stdout, selectors.EVENT_READ)
        size, value, deadline = 0, hashlib.sha256(), time.monotonic() + 1800
        try:
            with Path(destination).open("xb") as output:
                while True:
                    require(time.monotonic() < deadline, "Private handoff download timed out")
                    if not selector.select(timeout=min(15, max(0, deadline - time.monotonic()))):
                        continue
                    data = os.read(process.stdout.fileno(), 1024**2)
                    if not data:
                        break
                    size += len(data)
                    require(size <= asset["size"], "Private handoff download exceeds its real asset size")
                    output.write(data)
                    value.update(data)
            require(process.wait(timeout=30) == 0, "Authenticated private handoff download failed")
        finally:
            selector.close()
            process.stdout.close()
            if process.poll() is None:
                process.kill()
                process.wait(timeout=30)
        require(size == asset["size"] and "sha256:" + value.hexdigest() == asset["digest"],
                "Private handoff download bytes differ from the real asset")


def observe(api, context):
    run = api.request(API_BASE + "/actions/runs/" + str(context["run_id"]))
    original.validate_workflow_run(run, context)
    require(all(run.get(key, {}).get("id") == original.REPOSITORY_ID
                and run[key].get("full_name") == REPO for key in ("repository", "head_repository")),
            "Private handoff cannot borrow a fork or another repository")
    jobs = api.request(API_BASE + "/actions/runs/" + str(context["run_id"]) + "/attempts/"
                       + str(context["run_attempt"]) + "/jobs?per_page=100")
    require(jobs.get("total_count") == len(jobs.get("jobs", [])), "Incomplete original producer job inventory")
    return run, jobs["jobs"]


def tag_for(context, kind):
    require(kind in original.KINDS, "Unknown original handoff stage")
    return "runtime27-private-handoff-" + str(context["run_id"]) + "-" + str(context["run_attempt"]) + "-" + kind


def release_guard(value, context, kind, release_id):
    require(original.positive_integer(release_id) and value.get("id") == release_id
            and value.get("draft") is True and "published_at" in value and value["published_at"] is None
            and value.get("tag_name") == tag_for(context, kind)
            and value.get("target_commitish") == context["checkout_sha"],
            "Private handoff draft is published, replaced, or bound to another source")
    return value


def asset_record(value):
    row = {key: value.get(key) for key in ASSET_KEYS}
    require(original.positive_integer(row["id"]) and original.positive_integer(row["size"])
            and isinstance(row["name"], str) and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", row["name"])
            and row["state"] == "uploaded" and isinstance(row["digest"], str)
            and re.fullmatch(r"sha256:[a-f0-9]{64}", row["digest"]), "Invalid real private release asset")
    return row


def exact_asset(assets, expected):
    require(set(expected) == set(ASSET_KEYS), "Private asset identity has undeclared fields")
    expected = asset_record(expected)
    matches = [row for row in assets if row.get("id") == expected["id"] or row.get("name") == expected["name"]]
    require(len(matches) == 1 and asset_record(matches[0]) == expected,
            "Private asset was missing, duplicated or replaced")
    return matches[0]


def producer_identity(job):
    return {key: job[key] for key in ("id", "name", "run_id", "run_attempt", "head_sha", "started_at")}


def in_progress_producer(run, jobs, context, kind):
    original.validate_workflow_run(run, context)
    matches = [row for row in jobs if row.get("name") == original.KINDS[kind][1]]
    require(len(matches) == 1, "Ambiguous current private handoff producer")
    job = matches[0]
    require(original.positive_integer(job.get("id")) and job.get("status") == "in_progress"
            and job.get("conclusion") is None and job.get("run_id") == context["run_id"]
            and job.get("run_attempt") == context["run_attempt"] and job.get("head_sha") == context["checkout_sha"]
            and isinstance(job.get("started_at"), str), "Private publication is not in its actual original producer job")
    return job


def within_job(asset, producer):
    times = [datetime.fromisoformat(value.replace("Z", "+00:00")) for value in
             (producer["started_at"], asset["created_at"], asset["updated_at"], producer["completed_at"])]
    require(all(value.tzinfo is not None for value in times) and times == sorted(times),
            "Private asset upload/update is outside its successful original producer job")


def validate_index(index, context, kind, release_id, expected_archive_sha):
    require(set(index) == {"schema", "producer_kind", "artifact_kind", "protocol", "kind", "context",
                           "producer_job", "release_id", "draft", "published_at", "receipt", "archive",
                           "parts", "full_release_acceptance"}, "Unexpected private handoff index fields")
    require(index.get("schema") == SCHEMA and index.get("producer_kind") == "github-actions"
            and index.get("artifact_kind") == "private-release-asset"
            and index.get("protocol") == original.PROTOCOL and index.get("kind") == kind
            and index.get("context") == context and index.get("release_id") == release_id
            and index.get("draft") is True and index.get("published_at") is None
            and index.get("full_release_acceptance") is False,
            "Private handoff source, transport identity or partial acceptance differs")
    archive = index["archive"]
    require(set(archive) == {"name", "bytes", "sha256"} and archive["name"] == kind + ".tar.gz"
            and hex_sha(expected_archive_sha) and archive["sha256"] == expected_archive_sha
            and original.positive_integer(archive["bytes"]) and archive["bytes"] <= original.MAX_TRANSFER_BYTES,
            "Private index differs from the original exact archive output")
    receipt = asset_record(index["receipt"])
    require(receipt["name"] == kind + ".json" and receipt["size"] <= MAX_RECEIPT_BYTES,
            "Invalid original receipt asset")
    require(isinstance(index["parts"], list) and index["parts"]
            and len(index["parts"]) <= (original.MAX_TRANSFER_BYTES + PART_BYTES - 1) // PART_BYTES,
            "Missing or excessive private handoff parts")
    ids, total = {receipt["id"]}, 0
    for number, row in enumerate(index["parts"], 1):
        require(set(row) == {"sequence", "offset", "asset"} and type(row["sequence"]) is int
                and row["sequence"] == number and type(row["offset"]) is int and row["offset"] == total,
                "Private handoff parts are reordered or discontinuous")
        asset = asset_record(row["asset"])
        require(asset["name"] == kind + ".tar.gz.part%04d" % number and asset["size"] <= PART_BYTES
                and asset["id"] not in ids, "Aliased, wrong-name or oversized handoff part")
        if number < len(index["parts"]):
            require(asset["size"] == PART_BYTES, "Non-final handoff part has a different boundary")
        ids.add(asset["id"])
        total += asset["size"]
    require(total == archive["bytes"], "Private parts do not contain the complete original archive")
    return index


def publish(root, kind, *, api=None):
    root = Path(root).resolve(strict=True)
    require(transport_selected(), "Private publication requires its explicit transport selector")
    require(os.environ.get("GITHUB_JOB") == JOB_IDS[kind], "Wrong job for private handoff publication")
    context, api = original.context(root), api or GitHub()
    run, jobs = observe(api, context)
    producer = in_progress_producer(run, jobs, context, kind)
    source = root / "build/runtime27-handoff" / kind
    receipt_path, archive_path = source / (kind + ".json"), source / (kind + ".tar.gz")
    require(all(path.is_file() and not path.is_symlink() and path.resolve() == path
                for path in (receipt_path, archive_path)), "Original handoff packet is missing or aliased")
    receipt = original.read_json(receipt_path)
    original.validate_receipt(receipt, context, kind, original.digest(archive_path))
    require(archive_path.stat().st_size == receipt["archive"]["bytes"]
            and receipt_path.stat().st_size <= MAX_RECEIPT_BYTES, "Original packet size changed")
    if kind == "build":
        original.verify_products(root, receipt)
        original.original_xctestrun(root, receipt)
    source_receipt_sha = original.digest(receipt_path)
    destination = root / "build/runtime27-handoff" / ("private-" + kind)
    destination.mkdir(parents=True, exist_ok=False)
    tag = tag_for(context, kind)
    require(not any(row.get("tag_name") == tag for row in api.paged(API_BASE + "/releases")),
            "Private stage draft already exists; replacement is forbidden")
    require(api.request(API_BASE + "/commits/" + context["checkout_sha"]).get("sha") == context["checkout_sha"],
            "Exact original source is not published")
    release = api.request(API_BASE + "/releases", "POST", {
        "tag_name": tag, "target_commitish": context["checkout_sha"], "name": tag,
        "draft": True, "prerelease": False, "generate_release_notes": False,
        "body": "Private original R27 handoff bytes. This transport grants no native or full Release acceptance."})
    release_id = release.get("id")
    release_guard(release, context, kind, release_id)
    require(sum(row.get("tag_name") == tag for row in api.paged(API_BASE + "/releases")) == 1,
            "Concurrent private draft creation is ambiguous")
    write_new(destination / "draft.json", release)
    publisher = PRIMITIVES["Publisher"](api, {"source_sha": context["checkout_sha"]}, tag, release_id)
    receipt_asset = publisher.publish(receipt_path, kind + ".json")["asset"]
    parts, offset, complete = [], 0, hashlib.sha256()
    with archive_path.open("rb") as source_stream:
        while True:
            block = source_stream.read(min(1024**2, PART_BYTES))
            if not block:
                break
            number = len(parts) + 1
            path = destination / (kind + ".tar.gz.part%04d" % number)
            count = 0
            with path.open("xb") as stream:
                while block:
                    require(shutil.disk_usage(destination).free > len(block), "Insufficient capacity for owned transfer part")
                    stream.write(block)
                    complete.update(block)
                    count += len(block)
                    if count == PART_BYTES:
                        break
                    block = source_stream.read(min(1024**2, PART_BYTES - count))
            asset = publisher.publish(path, path.name)["asset"]
            parts.append({"sequence": number, "offset": offset, "asset": asset})
            write_new(destination / ("part-%04d.json" % number), parts[-1])
            offset += count
            path.unlink()  # Only this closed temporary copy, after authenticated readback.
    require(offset == receipt["archive"]["bytes"] and complete.hexdigest() == receipt["archive"]["sha256"]
            and original.digest(archive_path) == receipt["archive"]["sha256"]
            and original.digest(receipt_path) == source_receipt_sha, "Original packet changed during private publication")
    index = {"schema": SCHEMA, "producer_kind": "github-actions", "artifact_kind": "private-release-asset",
             "protocol": original.PROTOCOL, "kind": kind, "context": context,
             "producer_job": producer_identity(producer), "release_id": release_id,
             "draft": True, "published_at": None, "receipt": receipt_asset, "archive": receipt["archive"],
             "parts": parts, "full_release_acceptance": False}
    validate_index(index, context, kind, release_id, receipt["archive"]["sha256"])
    require(original.context(root) == context, "Original source/context changed during private publication")
    index_path = destination / (kind + ".private-index.json")
    write_new(index_path, index)
    index_asset = publisher.publish(index_path, index_path.name)["asset"]
    release_guard(publisher.current(), context, kind, release_id)
    result = {"status": "PRIVATE_ORIGINAL_HANDOFF_RETAINED_REQUIRES_SUCCESSFUL_PREDECESSOR_AND_IMPORT",
              "release_id": release_id, "index_asset_id": index_asset["id"],
              "index_sha256": original.digest(index_path), "archive_sha256": receipt["archive"]["sha256"],
              "artifact_kind": "private-release-asset", "full_release_acceptance": False}
    write_new(destination / "publication.json", result)
    return result


def fetch(root, kind, release_id, index_id, index_sha, archive_sha, consumer, *, api=None):
    root = Path(root).resolve(strict=True)
    require(transport_selected(), "Private import requires its explicit transport selector")
    require(kind in original.KINDS and consumer in ("native", "production")
            and original.positive_integer(release_id) and original.positive_integer(index_id)
            and hex_sha(index_sha) and hex_sha(archive_sha), "Incomplete private predecessor outputs")
    context, api = original.context(root), api or GitHub()
    run, jobs = observe(api, context)
    producer = original.validate_producer_job(run, jobs, context, kind)
    release_path = API_BASE + "/releases/" + str(release_id)
    release = release_guard(api.request(release_path), context, kind, release_id)
    assets = api.paged(release_path + "/assets")
    matches = [row for row in assets if row.get("id") == index_id or row.get("name") == kind + ".private-index.json"]
    require(len(matches) == 1, "Missing or ambiguous private closure index")
    index_asset = asset_record(matches[0])
    require(index_asset["id"] == index_id and index_asset["name"] == kind + ".private-index.json"
            and index_asset["digest"] == "sha256:" + index_sha and index_asset["size"] <= MAX_INDEX_BYTES,
            "Private index differs from the exact predecessor output")
    within_job(matches[0], producer)
    folder = root / "build/runtime27-handoff/downloads" / ("private-" + kind + "-" + str(release_id) + "-" + str(index_id))
    folder.mkdir(parents=True, exist_ok=False)
    index_path = folder / index_asset["name"]
    api.download(index_asset, index_path)
    index = validate_index(original.read_json(index_path), context, kind, release_id, archive_sha)
    require(index["producer_job"] == producer_identity(producer), "Private index has a different original producer job")
    expected = [index_asset, index["receipt"], *[row["asset"] for row in index["parts"]]]
    require(len({row["id"] for row in expected}) == len(expected)
            and len(assets) == len(expected), "Private stage has aliased or undeclared assets")
    for row in expected:
        within_job(exact_asset(assets, row), producer)
    receipt_path = folder / (kind + ".json")
    api.download(index["receipt"], receipt_path)
    receipt = original.read_json(receipt_path)
    original.validate_receipt(receipt, context, kind, archive_sha)
    require(receipt["archive"] == index["archive"], "Original receipt and private index describe different bytes")
    archive_path = folder / (kind + ".tar.gz")
    with archive_path.open("xb") as archive:
        for row in index["parts"]:
            part = folder / row["asset"]["name"]
            api.download(row["asset"], part)
            with part.open("rb") as source:
                shutil.copyfileobj(source, archive, 1024**2)
            part.unlink()  # Closed transport copy only; original remote bytes and assembled archive remain.
    require(archive_path.stat().st_size == index["archive"]["bytes"] and original.digest(archive_path) == archive_sha,
            "Reassembled private bytes differ from the original archive")
    release_guard(api.request(release_path), context, kind, release_id)
    current_assets = api.paged(release_path + "/assets")
    require(len(current_assets) == len(expected), "Private asset inventory changed during import")
    for row in expected:
        within_job(exact_asset(current_assets, row), producer)
    run, jobs = observe(api, context)
    require(original.validate_producer_job(run, jobs, context, kind) == producer,
            "Original successful producer changed during private import")
    require(original.context(root) == context, "Consumer source/context changed during private import")
    original.extract(root, archive_path, receipt, context, kind, archive_sha)
    if kind == "build":
        original.verify_products(root, receipt)
        original.original_xctestrun(root, receipt)
    original.write_json(root / ("build/runtime27-handoff/imported-" + kind + ".json"), receipt)
    proof = {"status": "AUTHENTICATED_PRIVATE_SAME_RUN_HANDOFF", "artifact_kind": "private-release-asset",
             "consumer": consumer, "release": release, "index_asset": index_asset,
             "producer_job": producer, "workflow": {key: run[key] for key in ("id", "head_sha", "run_attempt", "event", "path")},
             "archive_sha256": archive_sha, "receipt_sha256": original.digest(receipt_path),
             "full_release_acceptance": False}
    original.write_json(root / ("build/artifacts/runtime27/handoff-" + kind + "-import-" + consumer + ".json"), proof)
    return receipt


def stage_public_gate(root):
    """Copy only the actual text inputs consumed by the unchanged final gate."""
    root = Path(root).resolve(strict=True)
    require(transport_selected(), "Public metadata staging requires explicit private raw retention")
    api = runpy.run_path(str(root / "Scripts/CI/verify-runtime27-release-gate.py"))
    manifest_path = root / "Scripts/CI/runtime27-release-manifest.json"
    manifest = original.read_json(manifest_path)
    source = original.capture(root, "git", "rev-parse", "HEAD")
    require(source == os.environ.get("EXPECTED_CHECKOUT_SHA") == os.environ.get("GITHUB_SHA"),
            "Public gate metadata requires the exact current checkout")
    trees = {path: original.capture(root, "git", "rev-parse", "HEAD:" + path)
             for path in ("Source", "Vendor", "Maktabah.xcodeproj")}
    requirements = api["candidate_dependency_requirements"]()
    built = root / "build"
    api["verify_artifact_evidence"](built, source, manifest, original.digest(manifest_path), trees,
                                    required_inputs=requirements)
    result = original.read_json(built / "artifacts/runtime27/result.json")
    build = original.read_json(built / "hq-stage2/result.json")
    require(original.digest(built / "hq-stage2/resolved-Podfile.lock") == build["native_context"]["pod_lock_sha256"],
            "Original final gate Podfile.lock bytes differ from the accepted build")
    names = {"artifacts/runtime27/result.json", "hq-stage2/result.json", "hq-stage2/hanlin-sdk-inputs.json",
             "hq-stage2/hanlin-sdk-inputs-after.json", "hq-stage2/resolved-Podfile.lock"}
    for row in result["configurations"]:
        for field in ("summary_path", "tests_path", "log_path", "data_evidence_path"):
            path = row[field]
            require(isinstance(path, str) and path.startswith("artifacts/")
                    and Path(path).suffix in ({".log", ".txt"} if field == "log_path" else {".json"}),
                    "Original gate input is not an explicitly allowed text report")
            names.add(path)
    if os.environ.get("GITHUB_EVENT_NAME") == "push":
        names.update("artifacts/runtime27/final-push-production." + phase + ".json" for phase in ("before", "after"))
    private_phase = None
    if (root / "Source/ChavrusaText/SystemIntegration/Targets/targets.json").is_file():
        private_phase = runpy.run_path(str(root / "Scripts/CI/system_phase_private_evidence.py"))
        names.add(private_phase["PUBLIC_POINTER"])
    destination = root / "build/runtime27-public-gate"
    destination.mkdir(parents=True, exist_ok=False)
    records = {}
    for name in sorted(names):
        relative = PurePosixPath(name)
        require(not relative.is_absolute() and ".." not in relative.parts and "\\" not in name
                and relative.as_posix() == name and not any(part.endswith(".xcresult") for part in relative.parts),
                "Unsafe or raw-capture public gate input")
        path = built / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path
                and path.stat().st_size <= 256 * 1024**2, "Public gate input is missing, aliased or unbounded")
        raw = path.read_bytes()
        text = raw.decode("utf-8")
        require("\0" not in text, "Binary data cannot enter public gate metadata")
        if name.endswith(".json"):
            json.loads(text)
        target = destination / name
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("xb") as output:
            output.write(raw)
        require(path.read_bytes() == raw, "Original gate evidence changed while staging")
        records[name] = {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}
    private_system_root = private_phase["stage_root"](root, destination) if private_phase else None
    api["verify_artifact_evidence"](destination, source, manifest, original.digest(manifest_path), trees,
                                    required_inputs=requirements, private_system_evidence_root=private_system_root)
    require(original.capture(root, "git", "rev-parse", "HEAD") == source, "Source moved while staging gate metadata")
    report = {"status": "ORIGINAL_COMPLETE_RELEASE_GATE_METADATA_STAGED", "checkout_sha": source,
              "files": records, "raw_capture_or_product_files": 0, "original_release_gate_sha256":
              original.digest(root / "Scripts/CI/verify-runtime27-release-gate.py"),
              "public_artifact_name": "runtime27-evidence", "final_github_run_acceptance": "REQUIRES_ORIGINAL_GATE"}
    write_new(root / "build/runtime27-handoff/public-gate-staging.json", report)
    return report


# Debug raw retention is a separate protocol. It never changes Release KINDS,
# context, fixed selectors, publisher, or the strict Release index contract.
DEBUG_REQUEST_SCHEMA = "otzaria.original-debug-import-request/1"
DEBUG_ADMISSION_SCHEMA = "otzaria.original-debug-import-admission/1"
DEBUG_IMPORT_ROOT = "build/runtime27-handoff/debug-import"
DEBUG_OPERATIONS = {"import", "matrix", "miniapps", "miniapps-recovery"}
DEBUG_REQUEST_KEYS = {
    "schema", "repository", "source_sha", "source_tree", "workflow_path",
    "producer_run_id", "producer_run_attempt", "producer_job_id", "producer_job_name",
    "producer_branch", "release_id", "index_asset_id", "index_sha256",
    "compressed_bytes", "compressed_sha256", "capture_manifest_sha256",
    "debug_admission_path", "debug_admission_sha256", "consumer_capacity",
}


def debug_source(root, request):
    """Bind actual local Git/CI bytes before any remote or materialization action."""
    root = Path(root).resolve(strict=True)
    require(set(request) == DEBUG_REQUEST_KEYS and request.get("schema") == DEBUG_REQUEST_SCHEMA
            and request.get("repository") == REPO and request.get("workflow_path") == original.WORKFLOW,
            "Unexpected original Debug import request")
    for key in ("source_sha", "source_tree"):
        require(isinstance(request[key], str) and re.fullmatch("[a-f0-9]{40}", request[key]),
                "Invalid exact Debug source/tree")
    for key in ("producer_run_id", "producer_run_attempt", "producer_job_id", "release_id", "index_asset_id"):
        require(original.positive_integer(request[key]), "Invalid actual Debug producer/request ID")
    require(isinstance(request["producer_branch"], str) and request["producer_branch"].strip()
            and request["producer_job_name"] == "Original Debug App build only (no native acceptance)",
            "Wrong original Debug job/branch")
    require(request["debug_admission_path"] == "Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json",
            "Debug import cannot select another original SDK admission")
    for key in ("index_sha256", "compressed_sha256", "capture_manifest_sha256", "debug_admission_sha256"):
        require(hex_sha(request[key]), "Missing exact Debug artifact/input digest")
    require(original.positive_integer(request["compressed_bytes"])
            and request["compressed_bytes"] <= original.MAX_TRANSFER_BYTES, "Oversized Debug archive request")
    capacity = request["consumer_capacity"]
    require(isinstance(capacity, dict) and set(capacity) == {"owner", "observed_at", "peer_remaining_growth_bytes", "margin_bytes"}
            and isinstance(capacity["owner"], str) and capacity["owner"].strip()
            and type(capacity["peer_remaining_growth_bytes"]) is int
            and 0 <= capacity["peer_remaining_growth_bytes"] <= 2**63 - 1
            and type(capacity["margin_bytes"]) is int and 0 < capacity["margin_bytes"] <= 2**63 - 1,
            "Consumer capacity needs explicit reviewed owner/growth/margin; unknown is not zero")
    observed = datetime.fromisoformat(capacity["observed_at"].replace("Z", "+00:00"))
    require(observed.tzinfo is not None, "Consumer capacity observation lacks a timezone")
    require(original.capture(root, "git", "rev-parse", "HEAD") == request["source_sha"]
            and original.capture(root, "git", "rev-parse", "HEAD^{tree}") == request["source_tree"],
            "Imported Debug requires the identical producer source and CI commit")
    admission = root / request["debug_admission_path"]
    require(admission.is_file() and not admission.is_symlink() and admission.resolve() == admission
            and original.digest(admission) == request["debug_admission_sha256"],
            "Actual Debug admission input differs")
    return {"checkout_sha": request["source_sha"], "tree": request["source_tree"],
            "reviewed_driver_inputs": original.reviewed_driver_inputs(root),
            "debug_admission_sha256": original.digest(admission)}


def debug_producer(api, request):
    retainer = runpy.run_path(str(Path(__file__).with_name("retain-runtime27-release-evidence.py")))
    # These are request arguments to the original complete-pagination observer.
    # They are never installed in the real consumer process environment.
    run, jobs = retainer["observe"](api, {"GITHUB_RUN_ID": str(request["producer_run_id"]),
                                        "GITHUB_RUN_ATTEMPT": str(request["producer_run_attempt"])})
    require(run.get("id") == request["producer_run_id"]
            and run.get("run_attempt") == request["producer_run_attempt"]
            and run.get("head_sha") == request["source_sha"] and run.get("event") == "workflow_dispatch"
            and run.get("head_branch") == request["producer_branch"]
            and run.get("path") == original.WORKFLOW and run.get("status") == "completed"
            and isinstance(run.get("conclusion"), str),
            "Original Debug workflow source/attempt is not terminal")
    require(all(run.get(key, {}).get("id") == original.REPOSITORY_ID
                and run[key].get("full_name") == REPO for key in ("repository", "head_repository")),
            "Debug import cannot borrow a fork or another repository")
    matches = [row for row in jobs if row.get("name") == request["producer_job_name"]]
    require(len(matches) == 1, "Original Debug producer job is missing or ambiguous")
    job = matches[0]
    require(job.get("id") == request["producer_job_id"] and job.get("status") == "completed"
            and job.get("conclusion") == "success" and job.get("run_id") == request["producer_run_id"]
            and job.get("run_attempt") == request["producer_run_attempt"] and job.get("head_sha") == request["source_sha"]
            and original.positive_integer(job.get("runner_id")) and isinstance(job.get("runner_name"), str)
            and job["runner_name"].strip() and job.get("labels") == ["xcode-27"]
            and type(job.get("runner_group_id")) is int and job["runner_group_id"] == 0
            and job.get("runner_group_name") == "GitHub Actions", "No exact successful original Debug producer")
    start = datetime.fromisoformat(job["started_at"].replace("Z", "+00:00"))
    end = datetime.fromisoformat(job["completed_at"].replace("Z", "+00:00"))
    require(start.tzinfo is not None and end.tzinfo is not None and start <= end,
            "Invalid actual Debug producer interval")
    return run, jobs, job


def debug_tag(request):
    return ("otzaria-runtime27-debug-build-" + request["source_sha"][:12]
            + "-run" + str(request["producer_run_id"]) + "-a" + str(request["producer_run_attempt"]))


def debug_release(api, request):
    tag = debug_tag(request)
    release = api.request(API_BASE + "/releases/" + str(request["release_id"]))
    PRIMITIVES["release_guard"](release, {"source_sha": request["source_sha"]}, tag, request["release_id"])
    matches = [row for row in api.paged(API_BASE + "/releases")
               if row.get("tag_name") == tag or row.get("id") == request["release_id"]]
    require(len(matches) == 1 and matches[0].get("id") == request["release_id"],
            "Debug private draft is missing, duplicated or replaced")
    PRIMITIVES["release_guard"](matches[0], {"source_sha": request["source_sha"]}, tag, request["release_id"])
    assets = api.paged(API_BASE + "/releases/" + str(request["release_id"]) + "/assets")
    require(len({row.get("id") for row in assets}) == len(assets)
            and len({row.get("name") for row in assets}) == len(assets), "Repeated private Debug asset identity")
    name = tag + "-INDEX.json"
    candidates = [row for row in assets if row.get("id") == request["index_asset_id"] or row.get("name") == name]
    require(len(candidates) == 1, "Missing or ambiguous original Debug INDEX")
    index_asset = asset_record(candidates[0])
    require(index_asset["id"] == request["index_asset_id"] and index_asset["name"] == name
            and index_asset["digest"] == "sha256:" + request["index_sha256"]
            and index_asset["size"] <= MAX_RECEIPT_BYTES, "Original Debug INDEX differs from reviewed identity")
    return release, assets, index_asset


def debug_path(name):
    require(isinstance(name, str) and name and "\\" not in name
            and not PurePosixPath(name).is_absolute() and ".." not in PurePosixPath(name).parts
            and "." not in name.split("/") and PurePosixPath(name).as_posix() == name
            and not re.match(r"^[A-Za-z]:", name)
            and not PRIMITIVES["credential_name"](Path(name))
            and not any(part in {".xcode.env", ".xcode.env.local"} for part in PurePosixPath(name).parts),
            "Unsafe or credential-bearing original Debug member")
    return PurePosixPath(name)


def validate_debug_index(root, request, index, assets, index_asset, producer):
    require(index.get("schema") == "otzaria.private-runtime27-debug-build-evidence/1"
            and index.get("status") == "EXACT_OBSERVED_FILES_PRIVATELY_RETAINED"
            and index.get("producer_kind") == "github-actions" and index.get("artifact_kind") == "private-release-asset"
            and index.get("runtime27_mode") == "debug-build" and index.get("stage") == "debug-build"
            and index.get("job") == "runtime27-debug-build" and index.get("job_name") == request["producer_job_name"]
            and index.get("job_id") == producer["id"] and index.get("run_id") == request["producer_run_id"]
            and index.get("run_attempt") == request["producer_run_attempt"] and index.get("source_sha") == request["source_sha"]
            and index.get("repository") == REPO and index.get("head_branch") == request["producer_branch"]
            and index.get("workflow_path") == original.WORKFLOW
            and index.get("workflow_ref") == REPO + "/" + original.WORKFLOW + "@refs/heads/" + request["producer_branch"]
            and index.get("event") == "workflow_dispatch" and index.get("runner_route") == "standard"
            and index.get("runner_id") == producer["runner_id"] and index.get("runner_name") == producer["runner_name"]
            and index.get("runner_group_name") == "GitHub Actions"
            and index.get("execution_origin") == "AUTHENTICATED_GITHUB_ACTIONS_DEBUG_BUILD"
            and index.get("configuration") == "Debug" and index.get("platform") == "iphonesimulator"
            and index.get("handoff_transport") == TRANSPORT, "Raw Debug INDEX has a different original producer")
    require(index.get("release_id") == request["release_id"] and index.get("tag_name") == debug_tag(request)
            and index.get("target_commitish") == request["source_sha"] and index.get("draft") is True
            and index.get("published_at") is None and index.get("archive_format") == "tar.gz.split"
            and index.get("compressed_bytes") == request["compressed_bytes"]
            and index.get("compressed_sha256") == request["compressed_sha256"],
            "Original Debug private archive binding differs")
    for key in ("original_outcomes_modified", "native_acceptance_inferred", "full_release_acceptance_inferred",
                "testflight_acceptance_inferred", "successful_product_usability_inferred"):
        require(index.get(key) is False, "Raw Debug retention cannot confer acceptance")
    binding = index.get("original_input_capture", {})
    require(binding.get("status") == "EXACT_ORIGINAL_DEBUG_INPUT_CAPTURE_RESELECTED"
            and binding.get("capture", {}).get("sha256") == request["capture_manifest_sha256"]
            and all(binding.get(key) is False for key in
                    ("import_admission", "native_acceptance", "successful_product_usability_inferred"))
            and index.get("original_product_binding", {}).get("status") == "MATCHED_ORIGINAL_BUILD_PRODUCT_FINGERPRINT",
            "Raw failure or missing input capture cannot be imported")
    execution = index.get("execution_inputs", {})
    require(isinstance(execution, dict) and execution and request["debug_admission_path"] in execution,
            "Missing original Debug execution input closure")
    for name, record in execution.items():
        debug_path(name)
        require(name.startswith(("Scripts/CI/", ".github/workflows/"))
                and set(record) == {"bytes", "sha256"}, "Unexpected original Debug execution input")
        path = root / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path
                and path.stat().st_size == record["bytes"] and original.digest(path) == record["sha256"]
                and path.read_bytes() == subprocess.check_output(["git", "show", "HEAD:" + name], cwd=root, timeout=90),
                "Original Debug execution bytes differ from the identical checkout")
    parts = index.get("parts")
    require(isinstance(parts, list) and parts
            and len(parts) <= (original.MAX_TRANSFER_BYTES + PART_BYTES - 1) // PART_BYTES,
            "Missing or excessive original Debug transfer parts")
    expected, total = [index_asset], 0
    for sequence, row in enumerate(parts, 1):
        require(set(row) == {"asset", "authenticated_readback"}, "Unexpected original raw part proof")
        asset = asset_record(row["asset"])
        require(asset["name"] == debug_tag(request) + ".tar.gz.part%04d" % sequence
                and asset["size"] <= PART_BYTES
                and (sequence == len(parts) or asset["size"] == PART_BYTES)
                and row["authenticated_readback"] == {"bytes": asset["size"], "sha256": asset["digest"][7:]},
                "Original Debug part order, size or byte readback differs")
        expected.append(asset)
        total += asset["size"]
    require(total == request["compressed_bytes"] and len(assets) == len(expected)
            and len({row["id"] for row in expected}) == len(expected), "Incomplete or aliased original Debug asset closure")
    for row in expected:
        within_job(exact_asset(assets, row), producer)
    rows = index.get("files")
    require(isinstance(rows, dict) and rows and all(isinstance(row, dict) and row.get("path") == name for name, row in rows.items())
            and sum(row.get("bytes", 0) for row in rows.values()) == index.get("uncompressed_bytes")
            and 0 < index["uncompressed_bytes"] <= original.MAX_UNPACKED_BYTES
            and index.get("regular_files") == sum(row.get("kind") == "file" for row in rows.values()),
            "Incomplete original raw Debug member closure")
    for name in rows:
        debug_path(name)
    return expected


def debug_capacity(root, request, index, folder):
    budget = request["consumer_capacity"]
    metadata = MAX_RECEIPT_BYTES * 2 + 16 * 1024**2
    required = (request["compressed_bytes"] + index["uncompressed_bytes"] + PART_BYTES + metadata
                + budget["peer_remaining_growth_bytes"] + budget["margin_bytes"])
    require(required <= 2**63 - 1, "Consumer capacity arithmetic overflow")
    free = shutil.disk_usage(root).free
    observation = {"status": "CAPACITY_PASS" if free >= required else "REFUSED_INSUFFICIENT_CAPACITY",
                   "free_bytes": free, "required_bytes": required, "compressed_bytes": request["compressed_bytes"],
                   "extracted_bytes_upper_bound": index["uncompressed_bytes"], "one_transfer_part_bytes": PART_BYTES,
                   "metadata_and_preimages_bytes": metadata, "reviewed_budget": budget,
                   "observed_at": datetime.now().astimezone().isoformat(),
                   "source_or_native_authority_granted": False}
    write_new(folder / "CAPACITY.json", observation)
    require(free >= required, "Actual original Debug import capacity does not fit")
    return observation


# A serialized receipt is not this capability. The registry is per process and
# per normal module identity; runpy copies, caller dictionaries and new instances
# cannot authorize an original pre-UI target relocation.
import weakref
_DEBUG_ORIGINS = weakref.WeakKeyDictionary()


class AuthenticatedDebugImportOrigin:
    __slots__ = ("__weakref__",)

    def __new__(cls, *args, **kwargs):
        raise TypeError("Only the authenticated original Debug factory issues a live origin")

    def __reduce_ex__(self, protocol):
        raise TypeError("An authenticated Debug origin cannot be serialized")


def _debug_origin_state(origin, root):
    require(type(origin) is AuthenticatedDebugImportOrigin and origin in _DEBUG_ORIGINS,
            "Require the original authenticated live Debug import origin")
    state = _DEBUG_ORIGINS[origin]
    require(Path(root).resolve(strict=True) == Path(state["root"])
            and state["operation"] in DEBUG_OPERATIONS, "Imported Debug origin belongs to another root/operation")
    require(debug_source(Path(root), state["request"]) == state["source"],
            "Imported Debug source moved after authentication")
    for name, expected in state["bound_files"].items():
        path = Path(root) / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path
                and path.stat().st_size == expected["bytes"] and original.digest(path) == expected["sha256"],
                "Imported Debug producer/input receipt changed: " + name)
    return state


def debug_origin_snapshot(origin, root):
    state = _debug_origin_state(origin, root)
    return json.loads(state["snapshot_json"])


def recheck_debug_origin(origin, root):
    state = _debug_origin_state(origin, root)
    runtime = runpy.run_path(str(Path(root) / "Scripts/CI/runtime27-debug-consumer.py"))
    runtime["validate_imported_debug_local_inputs"](
        Path(root), state["request"], json.loads(state["payload_json"]))
    return {"status": "AUTHENTICATED_IMPORTED_DEBUG_INPUTS_UNCHANGED", "operation": state["operation"]}


def validate_debug_origin_embedding(origin, root, app, embedding):
    state = _debug_origin_state(origin, root)
    snapshot = json.loads(state["snapshot_json"])
    expected = Path(snapshot["producer_root"]) / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
    actual = Path(root) / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
    require(Path(app) == actual and Path(embedding.get("target", "")) == expected
            and embedding == original.read_json(Path(root) / "build/hq-stage2/original-editor/app-embedding.json"),
            "Authenticated Debug origin does not bind this original embedding/App")
    return True


def authenticate_debug_import_origin(root, request, evidence, *, operation, cached_packet=None, api=None):
    """Only this GET-only original path can issue an imported pre-UI origin."""
    root, evidence = Path(root).resolve(strict=True), Path(evidence)
    require(transport_selected() and operation in DEBUG_OPERATIONS, "Explicit private Debug import operation required")
    require(evidence.resolve() == evidence and evidence.is_relative_to(root / "build") and not evidence.exists(),
            "Retain the previous Debug authentication attempt")
    source = debug_source(root, request)
    evidence.mkdir(parents=True)
    api = api or GitHub()
    observation = {"operation": operation, "status": "AUTHENTICATION_STARTED", "request": request,
                   "source": source, "native_acceptance": False}
    try:
        run, jobs, producer = debug_producer(api, request)
        release, assets, index_asset = debug_release(api, request)
        observation.update(workflow=run, jobs=jobs, producer_job=producer, release=release, index_asset=index_asset,
                           private_metadata_before=json.loads(json.dumps({"release": release, "assets": assets})))
        folder = root / DEBUG_IMPORT_ROOT / (str(request["release_id"]) + "-" + str(request["index_asset_id"]))
        require(folder.resolve() == folder, "Aliased Debug import packet")
        if cached_packet is None:
            require(operation == "import", "Native use requires the separately admitted original import packet")
            folder.mkdir(parents=True, exist_ok=False)
            index_path = folder / index_asset["name"]
            api.download(index_asset, index_path)
        else:
            require(operation != "import" and cached_packet == folder.relative_to(root).as_posix(),
                    "Saved Debug admission points to a different original packet")
            index_path = folder / index_asset["name"]
        require(index_path.is_file() and not index_path.is_symlink() and index_path.resolve() == index_path
                and index_path.stat().st_size == index_asset["size"] and original.digest(index_path) == request["index_sha256"],
                "Original Debug INDEX bytes changed")
        index = original.read_json(index_path)
        expected = validate_debug_index(root, request, index, assets, index_asset, producer)
        archive = folder / "original-debug.tar.gz"
        if cached_packet is None:
            observation["capacity"] = debug_capacity(root, request, index, evidence)
            with archive.open("xb") as output:
                for row in index["parts"]:
                    part = folder / row["asset"]["name"]
                    api.download(row["asset"], part)
                    with part.open("rb") as stream:
                        shutil.copyfileobj(stream, output, 1024**2)
                    part.unlink()  # Closed verified transfer copy only, original remote parts remain.
        require(archive.is_file() and not archive.is_symlink() and archive.resolve() == archive
                and archive.stat().st_size == request["compressed_bytes"]
                and original.digest(archive) == request["compressed_sha256"], "Original Debug archive bytes changed")
        # Fresh metadata remains exact after byte retrieval and before exposure.
        after_release, after_assets, after_index = debug_release(api, request)
        after_run, after_jobs, after_producer = debug_producer(api, request)
        observation["private_metadata_after"] = {"release": after_release, "assets": after_assets}
        release_keys = ("id", "tag_name", "target_commitish", "draft", "published_at")
        require({key: after_release.get(key) for key in release_keys} ==
                {key: release.get(key) for key in release_keys}
                and after_index == index_asset and len(after_assets) == len(expected)
                and after_run == run and after_jobs == jobs and after_producer == producer
                and debug_source(root, request) == source, "Debug producer/assets/source changed during authentication")
        # Reapply the original exact immutable asset and successful-job window
        # guards. Own downloads may change download_count or complete-list order.
        for row in expected:
            within_job(exact_asset(after_assets, row), after_producer)
        runtime = runpy.run_path(str(root / "Scripts/CI/runtime27-debug-consumer.py"))
        with original.tarfile.open(archive, "r:gz") as packed:
            members, rows = original.verify_archive_members(
                packed, list(index["files"].values()), path_validator=debug_path, observed_mtime=True)
            payload = runtime["validate_imported_debug_payload"](root, request, index, packed)
            if cached_packet is None:
                projection = runpy.run_path(str(root / "Scripts/CI/original_editor_mac_projection.py"))
                require(all(rows[name]["kind"] == "file" and 0 < rows[name]["bytes"] <= MAX_RECEIPT_BYTES
                            for name in (projection["PROJECT"], projection["PRIVACY"])),
                        "Generated original projection bodies exceed their bounded metadata role")
                bodies = {name: packed.extractfile(name).read() for name in (projection["PROJECT"], projection["PRIVACY"])}
                projection["imported_debug_projection_plan"](root, payload["build"], payload["configuration"], bodies)
                # Original complete inventory restore; only the two independently
                # preimage-checked generated files use the original projection seam.
                original.restore_archive_members(root, packed, members, rows, path_validator=debug_path,
                                                 skip_paths=(projection["PROJECT"], projection["PRIVACY"]),
                                                 observed_metadata=True)
                observation["projection"] = projection["materialize_imported_debug_projection"](
                    root, payload["build"], payload["configuration"], bodies, evidence / "projection")
        local = runtime["validate_imported_debug_local_inputs"](root, request, payload)
        require(debug_source(root, request) == source, "Actual Debug source changed during materialization")
        bound = {name: {"bytes": row["bytes"], "sha256": row["sha256"]}
                 for name, row in payload["bound_receipts"].items()}
        origin = object.__new__(AuthenticatedDebugImportOrigin)
        _DEBUG_ORIGINS[origin] = {
            "root": str(root), "operation": operation, "request": json.loads(json.dumps(request)),
            "source": source, "bound_files": bound,
            "snapshot_json": json.dumps(payload["capture"]["snapshot"], sort_keys=True),
            "payload_json": json.dumps(payload, sort_keys=True),
        }
        observation.update(status="AUTHENTICATED_ORIGINAL_DEBUG_ORIGIN_ISSUED_NOT_NATIVE",
                           packet=folder.relative_to(root).as_posix(), actual_local_inputs=local,
                           producer_receipts_rewritten=False, aggregate_workflow_conclusion=run["conclusion"])
        return origin, observation
    except BaseException as error:
        observation.update(status="REFUSED", error={"type": type(error).__name__, "message": str(error)})
        raise
    finally:
        write_new(evidence / "AUTHENTICATION.json", observation)
