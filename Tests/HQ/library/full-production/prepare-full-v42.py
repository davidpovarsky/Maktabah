#!/usr/bin/env python3
"""Prepare original production services and the existing full-pair acceptance gate.

This exports exact committed source and adapts fixture identities for the actual
v42 corpus. It does not compile, install, download, run a test, copy the corpus,
publish a package, or mark any acceptance gate passed.
"""
from __future__ import annotations
import argparse
import datetime
import hashlib
import json
import pathlib
import re
import subprocess

HERE = pathlib.Path(__file__).resolve().parent
VERSION = "v42-20261206004418"
RELEASE_ID = 470805587
DATABASE_BYTES = 4623663104
DATABASE_SHA256 = "a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9"
CORPUS_MANIFEST_SHA256 = "b15251eb4bd7b3a23a92748a836393bca6385072030326ca73b483f923df1caa"
ARCHIVE_SHA256 = "bb7d91b337237a7d52dc67ee14d83ddcf4ac16259df9a5bd21aa4591d0733115"
ORIGINAL_GATE_SHA256 = "9fb92b6a9f77ee4a9a96e896fb8a32958b1212d5b8c52eb1dc594e4f75a373c7"
ORIGINAL_BOUNDARY_SHA256 = "0802ed3b8bd887149c4abfcfe59e755c2403b55127b8f5a3529c20d45f59d1b3"

def identity(data):
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}

def require(condition, message):
    if not condition:
        raise RuntimeError(message)

def git(repo, *arguments):
    return subprocess.check_output(["git", "-C", str(repo), *arguments], timeout=60)

def regular_bytes(path):
    require(path.is_file() and not path.is_symlink(), "Require original regular input: " + str(path))
    return path.read_bytes()

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--repo", type=pathlib.Path, required=True)
    p.add_argument("--source-ref", required=True)
    p.add_argument("--release-api", type=pathlib.Path, required=True)
    p.add_argument("--corpus-manifest", type=pathlib.Path, required=True)
    p.add_argument("--zayit-manifest", type=pathlib.Path, required=True)
    p.add_argument("--expected-index-manifest-sha256", required=True)
    p.add_argument("--output", type=pathlib.Path, required=True)
    args = p.parse_args()
    require(re.fullmatch("[0-9a-f]{40}", args.source_ref), "Require full immutable source SHA")
    require(re.fullmatch("[0-9a-f]{64}", args.expected_index_manifest_sha256),
            "Require independently supplied Search package manifest SHA")
    actual_ref = git(args.repo, "rev-parse", args.source_ref + "^{commit}").decode().strip()
    require(actual_ref == args.source_ref, "Selected source ref differs")
    require(not args.output.exists(), "Refuse to overwrite an existing preparation")
    target = args.output.absolute()
    require(target.resolve() == target and ".." not in target.parts,
            "Refuse aliases and parent traversal in output")
    allowed = (
        target.parent == pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
        and target.name.startswith("full-v42-prepared-")
    ) or (
        target.parent == pathlib.Path("/Users/m1/builds/otz-core-data-04cf8e1a")
        and target.name.startswith("full-v42-")
    )
    require(allowed, "Require this run's isolated preparation namespace")

    original_gate = regular_bytes(HERE / "original/FullV40PublicationAcceptance.swift")
    original_boundary = regular_bytes(HERE / "original/FullV40ComponentBoundary.swift")
    require(identity(original_gate)["sha256"] == ORIGINAL_GATE_SHA256, "Original gate bytes changed")
    require(identity(original_boundary)["sha256"] == ORIGINAL_BOUNDARY_SHA256, "Original boundary bytes changed")
    old = json.loads(regular_bytes(HERE / "original/INPUTS.json"))
    source_names = old["source_files"] + ["Source/Otzaria/Bootstrap/OtzariaLibraryReleaseClient.swift"]
    product_names = source_names + [old["background_source"]]

    api_raw = regular_bytes(args.release_api)
    api = json.loads(api_raw)
    releases = api if isinstance(api, list) else [api]
    selected = [row for row in releases if row.get("id") == RELEASE_ID and row.get("tag_name") == VERSION]
    require(len(selected) == 1, "Official retained API must identify exactly one current v42 release")
    release = selected[0]
    require(not release.get("draft") and not release.get("prerelease"), "Require production release")
    # A selected API object is a fixture projection; keep the raw parent receipt.
    release_data = (json.dumps(release, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode()
    corpus_data = regular_bytes(args.corpus_manifest)
    require(identity(corpus_data)["sha256"] == CORPUS_MANIFEST_SHA256, "Wrong current corpus manifest")
    manifest_asset = [a for a in release["assets"] if a["name"] == "seforim-schema7.db.zst.manifest.json"]
    require(len(manifest_asset) == 1 and manifest_asset[0]["id"] == 839058507
            and manifest_asset[0]["size"] == len(corpus_data)
            and manifest_asset[0]["digest"] == "sha256:" + CORPUS_MANIFEST_SHA256,
            "Official API does not bind the retained manifest")
    corpus = json.loads(corpus_data)
    require(corpus["sha256"] == ARCHIVE_SHA256 and corpus["size"] == 2362063196,
            "Wrong complete original compressed corpus")
    index_data = regular_bytes(args.zayit_manifest)
    index_sha = identity(index_data)["sha256"]
    require(index_sha == args.expected_index_manifest_sha256, "Index differs from Search handoff")
    index = json.loads(index_data)
    require(index["component"] == "zayitIndex" and index["manifestSchemaVersion"] == 1,
            "Require original Zayit artifact contract")
    needed = index["requiredDatabase"]
    require(needed == {
        "bytes": DATABASE_BYTES, "canonicalSHA256": DATABASE_SHA256,
        "compressedAssetSHA256": CORPUS_MANIFEST_SHA256, "releaseTag": VERSION},
        "Index is not bound to this actual production corpus")
    require(index["extractedBytes"] > 0 and index["packagedBytes"] > 0 and index["parts"],
            "An empty or provisional package is not runtime input")
    # This admission joins identities only. Original Swift artifact validation
    # remains in the full gate and no native/package PASS is inferred here.
    template = regular_bytes(HERE / "FullProductionPublicationAcceptance.swift.in").decode()
    require(template.count("__INDEX_MANIFEST_SHA256__") == 1 and template.count("__RELEASE_JSON_SHA256__") == 1,
            "Unexpected fixture token count")
    rendered = template.replace("__INDEX_MANIFEST_SHA256__", index_sha).replace(
        "__RELEASE_JSON_SHA256__", identity(release_data)["sha256"])
    require("__INDEX_" not in rendered and "__RELEASE_" not in rendered, "Unresolved input identity")
    # All reads complete before creating a new output. No checked-out source is edited.
    source_bytes = {name: git(args.repo, "show", args.source_ref + ":" + name) for name in product_names}
    root = args.output
    root.mkdir(parents=True, exist_ok=False)
    source = root / "source"
    for name, data in source_bytes.items():
        target = source / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    (source / "FullProductionPublicationAcceptance.swift").write_text(rendered)
    (source / "FullV40ComponentBoundary.swift").write_bytes(original_boundary)
    corpus_meta = root / "corpus-input-metadata"
    corpus_meta.mkdir()
    (corpus_meta / "release.json").write_bytes(release_data)
    (corpus_meta / "corpus-manifest.json").write_bytes(corpus_data)
    (corpus_meta / "zayit-search-manifest.json").write_bytes(index_data)
    records = {name: identity(data) for name, data in source_bytes.items()}
    records["FullProductionPublicationAcceptance.swift"] = identity(rendered.encode())
    records["FullV40ComponentBoundary.swift"] = identity(original_boundary)
    closure = {
        "source_commit": args.source_ref, "original_gate_evidence_commit": "81d186eb7c18049437d81f4cb8c80d8d4830a77f",
        "source_files": source_names, "background_source": old["background_source"],
        "inputs": records, "original_gate": identity(original_gate),
        "original_boundary": identity(original_boundary),
        "original_comparison": {name: {"original": old["inputs"].get(name), "current": records[name],
            "identical": old["inputs"].get(name) == records[name]} for name in product_names},
        "extra_original_product_file": "Source/Otzaria/Bootstrap/OtzariaLibraryReleaseClient.swift",
        "boundary": "Original complete service files; original unused UI boundary still fails if called",
        "status": "PREPARED_NOT_COMPILED_OR_RUN"}
    (root / "INPUTS.json").write_text(json.dumps(closure, indent=2, sort_keys=True) + "\n")
    receipt = {
        "status": "PREPARED_NOT_COMPILED_OR_RUN",
        "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "source_commit": args.source_ref, "platform_requirement": "Darwin",
        "raw_release_api_input": {"path": str(args.release_api), **identity(api_raw)},
        "selected_release_projection": identity(release_data),
        "corpus_manifest": identity(corpus_data), "index_manifest": identity(index_data),
        "production_database": {"bytes": DATABASE_BYTES, "sha256": DATABASE_SHA256, "books": 8300},
        "artifact_identity": index["artifactIdentity"],
        "index_extracted_bytes": index["extractedBytes"], "index_packaged_bytes": index["packagedBytes"],
        "conservative_additional_pair_bytes": 2 * (DATABASE_BYTES + index["extractedBytes"])
            + index["sharedLexicalDatabase"]["bytes"],
        "copy_on_write_assumed": False,
        "runtime_corpus_layout": {"seforim.db": "original complete readonly v42 database",
            "release.json": "retained exact selected API object",
            "corpus-manifest.json": "original published v42 compressed source manifest",
            "lexical.db": "Search-owned compatible original lexical database",
            "zayit-search-manifest.json": "Search-owned closed complete v42 artifact manifest",
            "zayit-parts/": "Search-owned complete original packaged parts"},
        "runtime_controls": ["original release parser and multipart identity",
            "original extractor and full prepared pair validation", "grouped original publication",
            "independent process pending-read rejection", "expired admission rejection",
            "second independent full pair activation-failure rollback", "previous inode and sidecar preservation",
            "fresh process managed cold-open with network denied"],
        "not_executed": ["compile", "publication", "rollback", "fresh process", "UI", "physical device"],
        "runtime_requires": ["fresh coordinated original Mac storage admission",
            "exact closed input receipt and current Search source intake",
            "source and two prepared pairs must remain distinct; no hardlink substitution"],
        "preparer": identity(pathlib.Path(__file__).read_bytes())}
    (root / "PREPARATION.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"status": receipt["status"], "source_commit": args.source_ref,
        "output": str(root), "input_count": len(product_names),
        "additional_pair_bytes_without_COW": receipt["conservative_additional_pair_bytes"]}))
if __name__ == "__main__":
    main()
