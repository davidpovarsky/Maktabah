#!/usr/bin/env python3
"""Capture a completed build, assemble, or verify a local Meetings candidate.

No build, dependency installation, service launch, deployment or deletion occurs.
Assembly requires a new explicit destination and a successful frozen build receipt.
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys

DEFAULT_ROOT = Path(__file__).resolve().parents[1]
MANIFEST_NAME = "candidate-manifest.json"
READY_NAME = "CANDIDATE_READY.json"
CONTROL_FILES = {MANIFEST_NAME, READY_NAME}
SHA256 = re.compile(r"[a-f0-9]{64}\Z")
BUILD_ID = re.compile(r"[A-Za-z0-9_-]{1,128}\Z")
ARTIFACT_ROOTS = {
    "standalone": "apps/meetings/.next/standalone",
    "static": "apps/meetings/.next/static",
    "public": "apps/meetings/public",
}
ARTIFACT_RECEIPT = "build-artifact.json"


class CandidateError(Exception):
    def __init__(self, code: str, path: str | None = None):
        self.code = code
        self.path = path
        super().__init__(code)


def require(condition: bool, code: str, path: str | None = None) -> None:
    if not condition:
        raise CandidateError(code, path)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def canonical(value: object) -> bytes:
    return (json.dumps(value, ensure_ascii=False, sort_keys=True,
                       separators=(",", ":")) + "\n").encode("utf-8")


def encoded(value: object) -> bytes:
    return (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode("utf-8")


def file_hash(path: Path) -> str:
    result = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def relative_name(value: str) -> PurePosixPath:
    path = PurePosixPath(value)
    require(bool(value) and not path.is_absolute() and
            all(part not in {"", ".", ".."} for part in path.parts) and
            "\\" not in value and "\x00" not in value,
            "unsafe_relative_path")
    return path


def reject_private_path(relative: str) -> None:
    path = PurePosixPath(relative)
    require(not any(part in {".git", ".runtime"} for part in path.parts),
            "private_runtime_or_repository_path", relative)
    require(not path.name.startswith(".env"), "environment_file_in_payload", relative)
    require(path.name not in {"id_rsa", "id_ed25519"} and
            path.suffix.lower() not in {".pem", ".key", ".p12", ".pfx", ".sqlite", ".sqlite3", ".db"} and
            not path.name.endswith(("-wal", "-shm")),
            "private_state_or_key_file_in_payload", relative)


def inspect_entry(path: Path, tree_root: Path) -> dict:
    relative = path.relative_to(tree_root).as_posix()
    relative_name(relative)
    reject_private_path(relative)
    info = path.lstat()
    if stat.S_ISLNK(info.st_mode):
        target = os.readlink(path)
        require(not os.path.isabs(target), "absolute_symlink_refused", relative)
        resolved = path.resolve(strict=True)
        require(resolved.is_relative_to(tree_root), "escaping_symlink_refused", relative)
        return {"path": relative, "type": "symlink", "target": target}
    require(stat.S_ISREG(info.st_mode) or stat.S_ISDIR(info.st_mode),
            "special_filesystem_entry_refused", relative)
    row = {"path": relative, "type": "directory" if stat.S_ISDIR(info.st_mode) else "file",
           "mode": stat.S_IMODE(info.st_mode)}
    forbidden_mode = stat.S_ISUID if row["type"] == "directory" else stat.S_ISUID | stat.S_ISGID
    require(not row["mode"] & forbidden_mode,
            "privileged_mode_refused", relative)
    if row["type"] == "file":
        row.update({"bytes": info.st_size, "sha256": file_hash(path)})
        after = path.lstat()
        require(stat.S_ISREG(after.st_mode) and info.st_size == after.st_size and
                info.st_mtime_ns == after.st_mtime_ns and info.st_ino == after.st_ino,
                "source_changed_during_read", relative)
    return row


def scan_tree(tree_root: Path, *, omit_controls: bool = False) -> list[dict]:
    require(tree_root.is_dir() and not tree_root.is_symlink(), "tree_root_invalid")
    tree_root = tree_root.resolve(strict=True)
    rows = []
    for current, directories, files in os.walk(tree_root, followlinks=False):
        directories.sort()
        files.sort()
        for name in directories + files:
            path = Path(current) / name
            relative = path.relative_to(tree_root).as_posix()
            if omit_controls and relative in CONTROL_FILES:
                require(path.is_file() and not path.is_symlink(), "invalid_control_file", relative)
                continue
            rows.append(inspect_entry(path, tree_root))
    return sorted(rows, key=lambda row: row["path"])


def read_json(path: Path, allowed_root: Path) -> tuple[dict, bytes]:
    require(path.is_file() and not path.is_symlink() and
            path.resolve(strict=True).is_relative_to(allowed_root.resolve(strict=True)),
            "evidence_path_invalid")
    raw = path.read_bytes()
    require(len(raw) <= 8 * 1024 * 1024, "evidence_too_large")
    value = json.loads(raw)
    require(isinstance(value, dict), "evidence_object_required")
    return value, raw


def source_snapshot(root: Path, evidence: Path) -> dict:
    before, before_raw = read_json(evidence / "build-source.json", root / "docs/evidence/build")
    after, after_raw = read_json(evidence / "build-source-after.json", root / "docs/evidence/build")
    result, result_raw = read_json(evidence / "next-build-result.json", root / "docs/evidence/build")
    require(result.get("returncode") == 0 and result.get("sourceUnchanged") is True and
            result.get("pristineUpstream") is True, "build_receipt_not_accepted")
    require(before == after, "build_source_snapshots_disagree")
    require(isinstance(after.get("source"), dict) and after["source"], "source_snapshot_missing")
    for relative, expected in after["source"].items():
        require(isinstance(expected, str) and SHA256.fullmatch(expected), "source_hash_invalid")
        if relative == "../.gitmodules":
            path = root.parent / ".gitmodules"
            require(path.is_file() and not path.is_symlink(), "gitmodules_source_invalid")
        else:
            relative_name(relative)
            path = root / relative
            require(path.is_file() and path.resolve(strict=True).is_relative_to(root),
                    "source_path_invalid", relative)
        require(file_hash(path) == expected, "source_differs_from_build_receipt", relative)
    for name, expected in after.get("dependencies", {}).items():
        require(re.fullmatch(r"(?:@[A-Za-z0-9_.-]+/)?[A-Za-z0-9_.-]+", name),
                "dependency_name_invalid")
        path = root / "node_modules" / name / "package.json"
        require(path.is_file() and path.resolve(strict=True).is_relative_to(root),
                "dependency_metadata_path_invalid")
        raw = path.read_bytes()
        data = json.loads(raw)
        require(digest(raw) == expected.get("metadataSHA256") and
                data.get("version") == expected.get("version"),
                "dependency_differs_from_build_receipt", name)
    require(after.get("upstream", {}).get("pristine") is True, "upstream_receipt_not_pristine")
    worker_hash = after.get("pdfWorkerSHA256")
    require(isinstance(worker_hash, str) and SHA256.fullmatch(worker_hash), "worker_hash_missing")
    return {"snapshot": after,
            "receiptHashes": {"build-source.json": digest(before_raw),
                              "build-source-after.json": digest(after_raw),
                              "next-build-result.json": digest(result_raw)}}


def guard_build(root: Path, expected: str) -> None:
    require(BUILD_ID.fullmatch(expected), "build_id_invalid")
    for relative in ("apps/meetings/.next/BUILD_ID",
                     "apps/meetings/.next/standalone/apps/meetings/.next/BUILD_ID"):
        path = root / relative
        require(path.is_file() and not path.is_symlink() and path.read_text().strip() == expected,
                "build_id_mismatch", relative)


def artifact_roots(root: Path) -> dict:
    result = {}
    for name, relative in ARTIFACT_ROOTS.items():
        path = root / relative
        present = path.exists() or path.is_symlink()
        require(present or name == "public", "required_artifact_root_missing", relative)
        if present:
            require(path.is_dir() and not path.is_symlink() and
                    path.resolve(strict=True).is_relative_to(root), "artifact_root_invalid", relative)
            mode = stat.S_IMODE(path.lstat().st_mode)
            require(not mode & stat.S_ISUID, "privileged_artifact_root_mode", relative)
            group_id = path.lstat().st_gid
            entries = scan_tree(path)
        else:
            mode, group_id, entries = None, None, []
        if name == "static":
            require(any(row["type"] == "file" for row in entries), "static_assets_empty")
        result[name] = {"sourcePath": relative, "present": present,
                        "rootKind": "directory" if present else "absent", "rootMode": mode, "rootGroupID": group_id,
                        "entries": entries, "inventorySHA256": digest(canonical(entries))}
    return result


def binding_core(receipt: dict) -> dict:
    return {key: receipt[key] for key in ("buildInvocation", "buildID", "buildReceiptHashes", "roots")}


def validate_binding_document(receipt: dict) -> None:
    require(receipt.get("schemaVersion") == 1 and
            receipt.get("kind") == "itorah-meetings-build-artifact", "artifact_receipt_schema_invalid")
    require(isinstance(receipt.get("buildID"), str) and BUILD_ID.fullmatch(receipt["buildID"]),
            "artifact_receipt_build_id_invalid")
    invocation = receipt.get("buildInvocation", {})
    require(type(invocation.get("pid")) is int and invocation["pid"] > 0,
            "artifact_receipt_build_pid_invalid")
    directory = relative_name(invocation.get("evidenceDirectory", ""))
    require(directory.name == "final" + str(invocation["pid"]) and
            directory.parent == PurePosixPath("docs/evidence/build"), "artifact_receipt_invocation_mismatch")
    require(set(receipt.get("roots", {})) == set(ARTIFACT_ROOTS), "artifact_receipt_roots_missing")
    for name, relative in ARTIFACT_ROOTS.items():
        row = receipt["roots"][name]
        require(row.get("sourcePath") == relative and type(row.get("present")) is bool and
                isinstance(row.get("entries"), list), "artifact_receipt_root_invalid")
        require(row.get("inventorySHA256") == digest(canonical(row["entries"])),
                "artifact_receipt_inventory_hash_invalid", relative)
        if row["present"]:
            require(row.get("rootKind") == "directory" and type(row.get("rootMode")) is int and
                    type(row.get("rootGroupID")) is int and row["rootGroupID"] >= 0,
                    "artifact_receipt_root_kind_invalid", relative)
        else:
            require(name == "public" and row.get("rootKind") == "absent" and
                    row.get("rootMode") is None and row.get("rootGroupID") is None and row["entries"] == [],
                    "artifact_receipt_absence_invalid", relative)
    hashes = receipt.get("buildReceiptHashes", {})
    require(set(hashes) == {"build-source.json", "build-source-after.json", "next-build-result.json"} and
            all(isinstance(value, str) and SHA256.fullmatch(value) for value in hashes.values()),
            "artifact_receipt_source_hashes_invalid")
    require(receipt.get("artifactBindingSHA256") == digest(canonical(binding_core(receipt))),
            "artifact_receipt_binding_hash_invalid")


def evidence_directory(root: Path, value: str) -> Path:
    evidence = Path(value)
    if not evidence.is_absolute():
        evidence = root / evidence
    require(evidence.is_dir() and not evidence.is_symlink() and
            evidence.resolve(strict=True).is_relative_to(root / "docs/evidence/build"),
            "build_evidence_directory_invalid")
    return evidence.resolve(strict=True)


def capture_build(args: argparse.Namespace) -> dict:
    """Run only by the build owner at the completed, frozen build boundary."""
    root = Path(args.root).resolve(strict=True)
    evidence = evidence_directory(root, args.build_evidence)
    require(args.build_pid > 0 and evidence.name == "final" + str(args.build_pid),
            "capture_build_pid_directory_mismatch")
    target = evidence / ARTIFACT_RECEIPT
    require(not target.exists() and not target.is_symlink(), "artifact_receipt_already_exists")
    guard_build(root, args.expected_build_id)
    before_source = source_snapshot(root, evidence)
    before_roots = artifact_roots(root)
    after_roots = artifact_roots(root)
    after_source = source_snapshot(root, evidence)
    guard_build(root, args.expected_build_id)
    require(before_roots == after_roots and before_source == after_source,
            "build_changed_during_owner_capture")
    receipt = {"schemaVersion": 1, "kind": "itorah-meetings-build-artifact",
        "capturedAtUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "buildInvocation": {"pid": args.build_pid, "evidenceDirectory": evidence.relative_to(root).as_posix()},
        "buildID": args.expected_build_id, "buildReceiptHashes": before_source["receiptHashes"],
        "roots": before_roots,
        "captureToolSHA256": file_hash(Path(__file__)),
        "captureValidation": {"sourceReceiptHashesStable": True, "artifactInventoriesStable": True,
                              "bothBuildIDsMatched": True},
        "scope": "Completed build-owner artifact capture. Inventory binding is not runtime acceptance or public authorization."}
    receipt["artifactBindingSHA256"] = digest(canonical(binding_core(receipt)))
    validate_binding_document(receipt)
    raw = encoded(receipt)
    write_new(target, raw)
    return {"status": "captured-frozen-build-artifact", "buildID": args.expected_build_id,
            "buildPID": args.build_pid, "receipt": target.relative_to(root).as_posix(),
            "receiptSHA256": digest(raw), "artifactBindingSHA256": receipt["artifactBindingSHA256"],
            "roots": {name: {key: row[key] for key in ("present", "rootKind", "inventorySHA256")}
                      for name, row in before_roots.items()}, "candidateAssembled": False,
            "publicDeploymentApproved": False}


def load_build_binding(root: Path, evidence: Path, expected: str, snapshot: dict) -> dict:
    receipt, raw = read_json(evidence / ARTIFACT_RECEIPT, root / "docs/evidence/build")
    validate_binding_document(receipt)
    require(receipt["buildID"] == expected and
            receipt["buildInvocation"]["evidenceDirectory"] == evidence.relative_to(root).as_posix(),
            "selected_receipt_does_not_bind_build")
    require(receipt["buildReceiptHashes"] == snapshot["receiptHashes"],
            "selected_receipt_does_not_bind_source_snapshots")
    require(artifact_roots(root) == receipt["roots"], "current_artifacts_differ_from_build_owner_capture")
    return {"receipt": receipt, "sha256": digest(raw)}


def add_plan(plans: list[dict], root: Path, source: Path, target: str, role: str) -> None:
    relative_name(target)
    require(source.exists() and not source.is_symlink() and
            source.resolve(strict=True).is_relative_to(root), "package_input_invalid")
    source = source.resolve(strict=True)
    if source.is_dir():
        rows = scan_tree(source)
        kind = "tree"
    else:
        row = inspect_entry(source, source.parent)
        require(row["type"] == "file", "package_input_not_regular")
        rows = [row]
        kind = "file"
    plans.append({"source": source, "sourcePath": source.relative_to(root).as_posix(),
                  "target": target, "role": role, "kind": kind, "entries": rows,
                  "rootMode": stat.S_IMODE(source.lstat().st_mode) if kind == "tree" else None,
                  "inventorySHA256": digest(canonical(rows))})


def ensure_parent(destination: Path, candidate: Path) -> None:
    require(destination.is_relative_to(candidate), "destination_outside_candidate")
    current = candidate
    for part in destination.relative_to(candidate).parts[:-1]:
        current = current / part
        if current.exists() or current.is_symlink():
            require(current.is_dir() and not current.is_symlink(), "destination_parent_not_real_directory")
        else:
            current.mkdir(mode=0o700)


def copy_row(source: Path, destination: Path, row: dict, candidate: Path) -> None:
    ensure_parent(destination, candidate)
    exists = destination.exists() or destination.is_symlink()
    if row["type"] == "directory":
        if exists:
            require(destination.is_dir() and not destination.is_symlink(), "copy_directory_collision")
        else:
            destination.mkdir(mode=0o700)
        return
    if exists:
        if row["type"] == "symlink":
            require(destination.is_symlink() and os.readlink(destination) == row["target"],
                    "copy_symlink_collision")
        else:
            require(destination.is_file() and not destination.is_symlink() and
                    destination.stat().st_size == row["bytes"] and
                    file_hash(destination) == row["sha256"], "copy_file_collision")
        return
    if row["type"] == "symlink":
        require(source.is_symlink() and os.readlink(source) == row["target"], "source_symlink_changed")
        os.symlink(row["target"], destination)
    else:
        require(source.is_file() and not source.is_symlink(), "source_file_kind_changed")
        shutil.copy2(source, destination, follow_symlinks=False)
        require(destination.is_file() and not destination.is_symlink() and
                destination.stat().st_size == row["bytes"] and
                file_hash(destination) == row["sha256"], "copied_file_hash_mismatch")


def apply_plan(plan: dict, candidate: Path) -> None:
    base = candidate / plan["target"]
    if plan["kind"] == "file":
        copy_row(plan["source"], base, plan["entries"][0], candidate)
        return
    ensure_parent(base, candidate)
    if base.exists() or base.is_symlink():
        require(base.is_dir() and not base.is_symlink(), "copy_tree_collision")
    else:
        base.mkdir(mode=0o700)
    order = {"directory": 0, "file": 1, "symlink": 2}
    for row in sorted(plan["entries"], key=lambda r: (order[r["type"]], len(PurePosixPath(r["path"]).parts), r["path"])):
        copy_row(plan["source"] / row["path"], base / row["path"], row, candidate)
    # Directory modes are applied after their contents exist. No source mode changes.
    for row in reversed(plan["entries"]):
        if row["type"] == "directory":
            os.chmod(base / row["path"], row["mode"])
    os.chmod(base, plan["rootMode"])


def verify_plans(plans: list[dict]) -> None:
    for plan in plans:
        current = scan_tree(plan["source"]) if plan["kind"] == "tree" else [inspect_entry(plan["source"], plan["source"].parent)]
        require(current == plan["entries"], "input_changed_during_assembly", plan["sourcePath"])
        if plan["kind"] == "tree":
            require(stat.S_IMODE(plan["source"].lstat().st_mode) == plan["rootMode"],
                    "input_root_mode_changed_during_assembly", plan["sourcePath"])


def write_new(path: Path, data: bytes) -> None:
    with path.open("xb") as handle:
        handle.write(data)
        handle.flush()
        os.fsync(handle.fileno())


def make_plans(root: Path, evidence: Path) -> tuple[list[dict], dict]:
    plans: list[dict] = []
    build = root / "apps/meetings/.next"
    add_plan(plans, root, build / "standalone", "web", "entire-unmodified-traced-standalone")
    add_plan(plans, root, build / "static", "web/apps/meetings/.next/static", "same-build-static-assets")
    require(any(r["type"] == "file" for r in plans[-1]["entries"]), "static_assets_empty")
    public = root / "apps/meetings/public"
    public_present = public.exists() or public.is_symlink()
    if public_present:
        add_plan(plans, root, public, "web/apps/meetings/public", "application-public-assets")
    add_plan(plans, root, root / "docs/THIRD_PARTY_NOTICES.txt", "THIRD_PARTY_NOTICES.txt", "retained-license-and-copyright-notices")
    add_plan(plans, root, root / "docs/license-notice-manifest.json", "provenance/licenses/license-notice-manifest.json", "frozen-license-manifest")
    add_plan(plans, root, root / "docs/license-notice-sources", "provenance/licenses/sources", "license-source-provenance-and-historical-evidence")
    for name in ("package.json", "pnpm-lock.yaml", "pnpm-workspace.yaml", "upstream.lock.json", "docs/dependency-inventory.json"):
        add_plan(plans, root, root / name, "provenance/source/" + name, "pinned-source-input")
    for name in ("build-source.json", "build-source-after.json", "next-build-result.json", ARTIFACT_RECEIPT):
        add_plan(plans, root, evidence / name, "provenance/build/" + name, "accepted-build-receipt")
    for current, directories, files in os.walk(build, followlinks=False):
        directories[:] = sorted(d for d in directories if d not in {"standalone", "cache"})
        for name in sorted(files):
            if name.endswith(".nft.json"):
                source = Path(current) / name
                add_plan(plans, root, source, "provenance/build/traces/" + source.relative_to(build).as_posix(), "build-trace-manifest")
    add_plan(plans, root, root / "deploy/package-candidate.py", "provenance/tools/package-candidate.py", "packager-source")
    notice, _ = read_json(root / "docs/license-notice-manifest.json", root / "docs")
    require(file_hash(root / "docs/THIRD_PARTY_NOTICES.txt") == notice.get("aggregate", {}).get("sha256"),
            "notice_aggregate_does_not_match_manifest")
    for relative, expected in notice.get("inputs", {}).items():
        relative_name(relative)
        source = root / relative
        require(source.is_file() and source.resolve(strict=True).is_relative_to(root) and file_hash(source) == expected,
                "notice_version_inputs_changed", relative)
    return plans, {"publicDirectoryPresent": public_present, "noticeManifest": notice}


def assemble(args: argparse.Namespace) -> dict:
    root = Path(args.root).resolve(strict=True)
    guard_build(root, args.expected_build_id)
    evidence = evidence_directory(root, args.build_evidence)
    snapshot = source_snapshot(root, evidence)
    binding = load_build_binding(root, evidence, args.expected_build_id, snapshot)
    plans, extra = make_plans(root, evidence)

    candidate = Path(args.candidate)
    require(candidate.is_absolute() and candidate.name not in {"", ".", ".."} and
            re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}", candidate.name), "candidate_path_invalid")
    parent = candidate.parent
    require(parent.is_dir() and not parent.is_symlink() and parent.resolve(strict=True) == parent,
            "candidate_parent_must_already_be_real_directory")
    require(not candidate.exists() and not candidate.is_symlink(), "candidate_already_exists")
    for plan in plans:
        require(not candidate.is_relative_to(plan["source"]) and not plan["source"].is_relative_to(candidate),
                "candidate_overlaps_input")
    required_bytes = sum(row.get("bytes", 0) for plan in plans for row in plan["entries"])
    require(shutil.disk_usage(parent).free >= required_bytes + 64 * 1024 * 1024, "insufficient_candidate_disk_space")
    head = subprocess.run(["git", "-C", str(root), "rev-parse", "HEAD"], check=True,
                          capture_output=True, text=True, timeout=10).stdout.strip()
    require(re.fullmatch(r"[a-f0-9]{40}", head), "git_head_unavailable")

    candidate.mkdir(mode=0o700)
    try:
        require(stat.S_IMODE(candidate.lstat().st_mode) & 0o077 == 0,
                "candidate_root_not_private")
        for plan in plans:
            apply_plan(plan, candidate)
        guard_build(root, args.expected_build_id)
        require(source_snapshot(root, evidence) == snapshot, "source_receipt_changed_during_assembly")
        verify_plans(plans)
        require(load_build_binding(root, evidence, args.expected_build_id, snapshot) == binding,
                "build_owner_artifact_binding_changed_during_assembly")
        payload = scan_tree(candidate)
        require((candidate / "web/apps/meetings/.next/BUILD_ID").read_text().strip() == args.expected_build_id,
                "copied_build_id_mismatch")
        worker = candidate / "web/node_modules/pdfjs-dist/build/pdf.worker.mjs"
        require(worker.is_file() and worker.resolve(strict=True).is_relative_to(candidate), "packaged_worker_missing")
        require(file_hash(worker) == snapshot["snapshot"]["pdfWorkerSHA256"], "packaged_worker_hash_mismatch")
        payload_paths = {row["path"] for row in payload}
        lookup = {row["key"]: row for row in extra["noticeManifest"].get("components", [])}
        review = []
        for item in extra["noticeManifest"].get("artifactReview", []):
            component = lookup[item["component"]]
            prefixes = ["web/" + instance["packagePath"] + "/" for instance in component["instances"]]
            present = any(any(path.startswith(prefix) for prefix in prefixes) for path in payload_paths)
            review.append({"component": item["component"], "includedInCandidate": present,
                           "status": "open-for-included-package" if present else "not-present-in-this-candidate",
                           "remainingGates": item["remainingGates"]})
        manifest = {"schemaVersion": 1, "kind": "local-review-candidate",
            "status": "assembled-awaiting-loopback-acceptance", "publicDeploymentApproved": False,
            "runtimeAcceptance": "NOT RUN", "createdAtUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "buildID": args.expected_build_id, "buildEvidencePath": evidence.relative_to(root).as_posix(),
            "buildArtifactReceipt": {"sourcePath": (evidence / ARTIFACT_RECEIPT).relative_to(root).as_posix(),
                                     "sha256": binding["sha256"],
                                     "artifactBindingSHA256": binding["receipt"]["artifactBindingSHA256"],
                                     "buildInvocation": binding["receipt"]["buildInvocation"]},
            "gitCommitObservedAtPackaging": head,
            "sourceBinding": {"currentFilesMatchAcceptedBuildSnapshot": True,
                              "buildReceiptHashes": snapshot["receiptHashes"],
                              "sourceFileHashes": snapshot["snapshot"]["source"],
                              "dependencies": snapshot["snapshot"].get("dependencies", {}),
                              "upstream": snapshot["snapshot"].get("upstream", {})},
            "inputInventories": [{key: plan[key] for key in ("sourcePath", "target", "role", "kind", "rootMode", "inventorySHA256")}
                                 for plan in plans],
            "publicDirectoryPresent": extra["publicDirectoryPresent"],
            "payloadInventoryAlgorithm": "SHA-256 of path-sorted entries serialized as UTF-8 JSON with sort_keys=True, separators=(comma,colon), ensure_ascii=False and one LF. Control files are excluded to avoid self-reference. Regular bytes, modes, directories and relative symlinks are recorded; timestamps are not.",
            "payloadInventorySHA256": digest(canonical(payload)), "payload": payload,
            "counts": {"regularFiles": sum(r["type"] == "file" for r in payload),
                       "symlinks": sum(r["type"] == "symlink" for r in payload),
                       "regularFileBytes": sum(r.get("bytes", 0) for r in payload)},
            "pdfWorker": {"path": worker.relative_to(candidate).as_posix(), "bytes": worker.stat().st_size,
                          "sha256": file_hash(worker)},
            "licenseReview": {"publicationGate": extra["noticeManifest"].get("publicationGate"), "artifactRows": review},
            "limitations": ["Assembly is not runtime acceptance, deployment authorization or license clearance.",
                            "All traced dependencies and platform alternatives are preserved; none is pruned.",
                            "Historical provenance retains its original build scope; it is not converted into acceptance for this build.",
                            "No broker database, credentials, invitations, room media or private content is part of this candidate."]}
        manifest_raw = encoded(manifest)
        write_new(candidate / MANIFEST_NAME, manifest_raw)
        ready = {"schemaVersion": 1, "status": "assembled-awaiting-loopback-acceptance",
                 "manifestSHA256": digest(manifest_raw), "buildID": args.expected_build_id,
                 "publicDeploymentApproved": False}
        write_new(candidate / READY_NAME, encoded(ready))
        verified = verify_candidate(candidate)
        return {"candidate": str(candidate), **verified}
    except Exception as error:
        # Preserve this new incomplete candidate for the owner. Never remove a
        # directory, repair an active release, or rewrite existing candidate data.
        failure = {"status": "assembly-failed-incomplete-candidate-retained", "publicDeploymentApproved": False,
                   "safeCode": error.code if isinstance(error, CandidateError) else "assembly_io_or_metadata_error"}
        try:
            write_new(candidate / "CANDIDATE_FAILURE.json", encoded(failure))
        except OSError:
            pass
        raise


def verify_candidate(candidate: Path) -> dict:
    require(candidate.is_absolute() and candidate.is_dir() and not candidate.is_symlink() and
            candidate.resolve(strict=True) == candidate, "candidate_verify_path_invalid")
    require(stat.S_IMODE(candidate.lstat().st_mode) & 0o077 == 0, "candidate_root_not_private")
    manifest, raw = read_json(candidate / MANIFEST_NAME, candidate)
    ready, _ = read_json(candidate / READY_NAME, candidate)
    require(manifest.get("schemaVersion") == 1 and manifest.get("kind") == "local-review-candidate" and
            ready.get("schemaVersion") == 1, "candidate_manifest_schema_invalid")
    require(ready.get("manifestSHA256") == digest(raw), "candidate_manifest_hash_mismatch")
    require(manifest.get("publicDeploymentApproved") is False and ready.get("publicDeploymentApproved") is False,
            "candidate_approval_flag_invalid")
    require(not (candidate / "CANDIDATE_FAILURE.json").exists(), "candidate_has_failure_receipt")
    current = scan_tree(candidate, omit_controls=True)
    require(current == manifest.get("payload") and digest(canonical(current)) == manifest.get("payloadInventorySHA256"),
            "candidate_payload_changed")
    build_receipt, build_raw = read_json(candidate / "provenance/build" / ARTIFACT_RECEIPT, candidate)
    validate_binding_document(build_receipt)
    require(digest(build_raw) == manifest.get("buildArtifactReceipt", {}).get("sha256") and
            build_receipt["artifactBindingSHA256"] == manifest["buildArtifactReceipt"].get("artifactBindingSHA256") and
            build_receipt["buildID"] == manifest.get("buildID"), "candidate_build_receipt_binding_changed")
    for name, expected_hash in build_receipt["buildReceiptHashes"].items():
        require(file_hash(candidate / "provenance/build" / name) == expected_hash,
                "candidate_source_receipt_changed", name)
    observed = {row["path"]: row for row in current}
    targets = {"standalone": "web", "static": "web/apps/meetings/.next/static", "public": "web/apps/meetings/public"}
    for name, target in targets.items():
        root_record = build_receipt["roots"][name]
        actual_root = observed.get(target)
        if not root_record["present"]:
            require(actual_root is None and not any(path.startswith(target + "/") for path in observed),
                    "candidate_added_absent_public_root")
            continue
        require(actual_root is not None and actual_root["type"] == "directory" and
                actual_root.get("mode") == root_record["rootMode"], "candidate_artifact_root_changed", target)
        for entry in root_record["entries"]:
            copied = observed.get(target + "/" + entry["path"])
            require(copied is not None and {**copied, "path": entry["path"]} == entry,
                    "candidate_differs_from_build_owner_capture", target + "/" + entry["path"])
        if name != "standalone":
            actual_entries = [{**entry, "path": path[len(target) + 1:]}
                              for path, entry in observed.items() if path.startswith(target + "/")]
            require(sorted(actual_entries, key=lambda entry: entry["path"]) == root_record["entries"],
                    "candidate_added_unrecorded_artifact_asset", target)
    require(ready.get("buildID") == manifest.get("buildID") and
            (candidate / "web/apps/meetings/.next/BUILD_ID").read_text().strip() == manifest.get("buildID"),
            "candidate_build_id_changed")
    worker = manifest["pdfWorker"]
    path = candidate / relative_name(worker["path"])
    require(path.is_file() and path.resolve(strict=True).is_relative_to(candidate) and
            path.stat().st_size == worker["bytes"] and file_hash(path) == worker["sha256"],
            "candidate_worker_changed")
    return {"status": "verified-local-candidate-bytes", "buildID": manifest["buildID"],
            "manifestSHA256": digest(raw), "payloadInventorySHA256": manifest["payloadInventorySHA256"],
            "counts": manifest["counts"], "runtimeAcceptance": manifest["runtimeAcceptance"],
            "publicDeploymentApproved": False}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    capture = commands.add_parser("capture-build", help="Build-owner-only capture of completed frozen artifact roots; does not assemble")
    capture.add_argument("--root", default=str(DEFAULT_ROOT))
    capture.add_argument("--expected-build-id", required=True)
    capture.add_argument("--build-evidence", required=True)
    capture.add_argument("--build-pid", required=True, type=int)
    build = commands.add_parser("assemble", help="Create a new local candidate; does not launch or deploy it")
    build.add_argument("--root", default=str(DEFAULT_ROOT), help="Existing Meetings checkout")
    build.add_argument("--expected-build-id", required=True)
    build.add_argument("--build-evidence", required=True, help="Accepted build evidence directory under docs/evidence/build")
    build.add_argument("--candidate", required=True, help="New absolute path; its real parent must already exist")
    check = commands.add_parser("verify", help="Read-only verification of an assembled candidate")
    check.add_argument("--candidate", required=True)
    args = parser.parse_args()
    try:
        if args.command == "capture-build":
            result = capture_build(args)
        elif args.command == "assemble":
            result = assemble(args)
        else:
            result = verify_candidate(Path(args.candidate))
        print(json.dumps(result, ensure_ascii=False))
        return 0
    except CandidateError as error:
        print(json.dumps({"status": "refused", "safeCode": error.code,
                          "relativePath": error.path, "publicDeploymentApproved": False}), file=sys.stderr)
        return 1
    except (OSError, ValueError, KeyError, TypeError, RuntimeError, subprocess.SubprocessError):
        print(json.dumps({"status": "failed", "safeCode": "filesystem_or_metadata_error",
                          "publicDeploymentApproved": False}), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
