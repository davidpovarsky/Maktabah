"""Closed source successor for the original integration release.

The historical System, Notebook and Hanlin application validators remain
unchanged. This route admits three enumerated original Vendor leaves and
rechecks the original Hanlin installation. Source identity never confers
compiled SDK, application, UI, signing or release acceptance.
"""
from pathlib import Path

REVIEW_PATH = "Scripts/CI/reviewed-integration-release-vendor.inputs.json"
REVIEW_SHA256 = "1ae26528beb123a65f7874d11d254d24632ad656c250a15cc90707cfad922f6c"
REFERENCE = {"manifest": REVIEW_PATH, "sha256": REVIEW_SHA256}
MODULE_PATH = "Scripts/CI/reviewed_integration_release_vendor.py"
SOURCE = "95c4e64ebbeefd2bf30fc6f3eb607d48cfb35f38"
VENDOR_TREE = "fa455e014acb93f6ce5b2b5ea52417a77bfa3c29"
NOTEBOOK_PIN = "7162a75e0c8d5783959aac69b7e049fea2c61165"
NOTEBOOK_TREE = "5431998c1ad020232accb2876abb85f509e99679"
HANLIN_PIN = "99cee455f07354153d12e5213e0be68b5bfc37ca"
PATHS = [
    "Vendor/NotebookEditorSDK",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchViewModel.swift",
]
COMPONENTS = {
    PATHS[0]: "2ddcfc7b9ec35fd1f2b25fcfb241f60ef74c8254",
    PATHS[1]: "b4dfff4b549cb4639b06fd820dd75c0c103da9f5",
    PATHS[2]: "6b7dbd172c19ae09167de2b5f574da235ba0ff83",
}
SCOPE = "EXACT_THREE_LEAF_SUCCESSOR_AND_ORIGINAL_SDK_INSTALLATION_ONLY"
PENDING = "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE"


def required(root, source, gate):
    return (gate["source_is_ancestor"](root, SOURCE, source)
            or gate["source_is_ancestor"](
                root, SOURCE, gate["text"](root, "rev-parse", "HEAD")))


def validate_review(value, prior, gate, composed):
    require = gate["require"]
    require(set(value) == {
        "schema", "scope", "source", "base_source", "vendor_tree",
        "base_vendor_tree", "prior_review", "native_qualified",
        "compiled_producer_admission", "entries", "preserved_inventory",
        "producer_scopes", "notebook", "application", "native_acceptance"},
        "Unexpected integration successor review field")
    require(value["schema"] == "otzaria.reviewed-integration-release-vendor-source/1"
            and value["scope"] == SCOPE and value["source"] == SOURCE
            and value["base_source"] == composed["APPLICATION_MIGRATION"]
            and value["base_vendor_tree"] == composed["APPLICATION_VENDOR_TREE"]
            and value["vendor_tree"] == VENDOR_TREE
            and value["prior_review"] == composed["APPLICATION_REFERENCE"]
            and value["native_qualified"] is False
            and value["native_acceptance"] == "NOT_CLAIMED"
            and value["compiled_producer_admission"] == PENDING,
            "Unpinned integration successor source or acceptance")
    require([row["path"] for row in value["entries"]] == PATHS
            and {row["path"]: row["component"] for row in value["entries"]} == COMPONENTS
            and all(isinstance(row["reason"], str) and row["reason"].strip()
                    for row in value["entries"]),
            "Only the three reviewed original Vendor leaves are admitted")
    require(value["application"] == prior["application"]
            and value["application"]["revision"] == HANLIN_PIN
            and composed["application_contract_selection"](value["application"], gate)
                == "source-v1",
            "Original Hanlin application contract or selected cohort changed")
    notebook = value["notebook"]
    require(notebook["repository"] == gate["NOTEBOOK_REPOSITORY"]
            and notebook["revision"] == NOTEBOOK_PIN
            and notebook["tree"] == NOTEBOOK_TREE
            and notebook["previous_revision"] == gate["NOTEBOOK_PIN"]
            and notebook["package_trees"] == {
                "Packages/NotebookKit": "1c0b07dc36be99c5ae675b69110386f45a2326e7",
                "Packages/NotesSyncKit": "aee8e19c4d9a88517a9568296f4faefb20961770"},
            "Original forward Notebook source cohort changed")


def load_review(root, reference, gate, composed):
    gate["require"](reference == REFERENCE,
                    "Missing exact integration successor Vendor review")
    raw = gate["committed_bytes"](root, REVIEW_PATH)
    gate["require"](gate["sha"](raw) == REVIEW_SHA256,
                    "Integration successor Vendor contract changed")
    value = gate["strict_json"](raw)
    prior = composed["load_application_review"](
        root, composed["APPLICATION_REFERENCE"], gate)
    validate_review(value, prior, gate, composed)
    return value, prior


def application_transition(root, source, reference, gate, composed):
    if not required(root, source, gate) and reference != REFERENCE:
        return None
    review, prior = load_review(root, reference, gate, composed)
    application = prior["application"]
    return {
        "reference": dict(REFERENCE),
        "hanlin_source": application["revision"],
        "hanlin_source_mode": application["mode"],
        "profile_input_paths": [
            MODULE_PATH, REVIEW_PATH, "Scripts/CI/reviewed_composed_notebook_vendor.py",
            composed["APPLICATION_REVIEW_PATH"], composed["REVIEW_PATH"],
            gate["NOTEBOOK_REVIEW_PATH"], application["verifier"]["path"],
            application["contract"]["path"], prior["host_ignore"]["path"],
            review["notebook"]["intake"]["path"]],
    }


def verify_source_objects(root, source, review, prior, gate, composed, system):
    """Closed Git identity proof only; the public gate also requires physical SDKs."""
    require, text = gate["require"], gate["text"]
    head = text(root, "rev-parse", "HEAD")
    validate_review(review, prior, gate, composed)
    base = review["base_source"]
    require(gate["source_is_ancestor"](root, base, SOURCE)
            and gate["source_is_ancestor"](root, SOURCE, source)
            and gate["source_is_ancestor"](root, source, head)
            and text(root, "rev-parse", base + ":Vendor") == review["base_vendor_tree"]
            and all(text(root, "rev-parse", rev + ":Vendor") == VENDOR_TREE
                    for rev in (SOURCE, source, head)),
            "Integration successor source ancestry or Vendor tree differs")
    before, after = gate["vendor_entries"](root, base), gate["vendor_entries"](root, source)
    changed = sorted(path for path in before.keys() | after.keys()
                     if before.get(path) != after.get(path))
    require(changed == PATHS, "Unreviewed integration successor Vendor path")
    preserved = {path: row for path, row in before.items() if path not in PATHS}
    require(len(preserved) == 215
            and review["preserved_inventory"] == {
                "entries": len(preserved), "sha256": gate["canonical"](preserved)}
            and {path: row for path, row in after.items() if path not in PATHS} == preserved
            and after[gate["HANLIN_GITLINK"]]["object"] == HANLIN_PIN,
            "An original preserved Vendor leaf or Hanlin gitlink changed")
    for row in review["entries"]:
        path = row["path"]
        require(gate["source_is_ancestor"](root, row["component"], SOURCE)
                and gate["source_object"](root, base, path) == row["before"]
                and gate["source_object"](root, row["component"], path)
                    == gate["source_object"](root, source, path) == row["after"]
                and gate["vendor_patch"](root, base, source, path) == row["patch"],
                "Original successor component object or patch changed: " + path)
    # Authenticate retained original reviews; their exact public predicates are unchanged.
    composed_review = composed["load_review"](
        root, composed["REFERENCE"], gate, system)
    notebook_review = gate["load_notebook_vendor_review"](root, {
        "manifest": gate["NOTEBOOK_REVIEW_PATH"], "sha256": gate["NOTEBOOK_REVIEW_SHA256"]})
    require(review["notebook"]["resource_script"]
                == notebook_review["original_sdk"]["resource_script"],
            "Original Notebook resource producer changed")
    intake = review["notebook"]["intake"]
    intake_raw = gate["committed_bytes"](root, intake["path"])
    require(gate["source_object"](root, SOURCE, intake["path"]) == intake["object"]
            and gate["source_object"](root, head, intake["path"]) == intake["object"]
            and gate["sha"](intake_raw) == intake["object"]["sha256"],
            "Original Notebook forward intake evidence changed")
    intake_value = gate["strict_json"](intake_raw)
    require(intake_value["previousNotebook"] == gate["NOTEBOOK_PIN"]
            and intake_value["notebookSource"] == NOTEBOOK_PIN
            and intake_value["notebookTree"] == NOTEBOOK_TREE,
            "Notebook source review does not bind the original published cohort")
    scopes = review["producer_scopes"]
    require(set(scopes) == {"zayit", "sefaria"}
            and scopes["sefaria"] == composed_review["producer_scopes"]["sefaria"]
            and all(scopes["zayit"][key] == composed_review["producer_scopes"]["zayit"][key]
                    for key in ("producer", "producer_tree", "root", "producer_entries")),
            "Original native engine or Sefaria producer identity changed")
    verified_scopes = {
        name: gate["verify_vendor_scope"](root, source, scope)
        for name, scope in scopes.items()}
    ignore = prior["host_ignore"]
    ignore_raw = gate["committed_bytes"](root, ignore["path"])
    require(len(ignore_raw) == ignore["bytes"]
            and gate["sha"](ignore_raw) == ignore["sha256"]
            and text(root, "rev-parse", source + ":" + ignore["path"]) == ignore["git_blob"],
            "Original managed application ignore binding changed")
    gitmodules_sha256 = gate["verify_notebook_gitmodules"](
        root, source, head, notebook_review)
    return {"observed_head": head, "entries": after, "producer_scopes": verified_scopes,
            "gitmodules_sha256": gitmodules_sha256, "native_qualified": False}


def verify_notebook(root, review, gate):
    """Verify the exact original forward checkout, with no relaxed dirty-file rule."""
    require, text = gate["require"], gate["text"]
    contract = review["notebook"]
    sdk = root / gate["NOTEBOOK_GITLINK"]
    require(sdk.is_dir() and sdk.resolve() == sdk and not sdk.is_symlink(),
            "Missing or aliased original forward Notebook SDK checkout")
    require(Path(text(sdk, "rev-parse", "--show-toplevel")).resolve() == sdk
            and text(sdk, "rev-parse", "HEAD") == NOTEBOOK_PIN
            and text(sdk, "rev-parse", "HEAD^{tree}") == NOTEBOOK_TREE
            and text(sdk, "config", "--get", "remote.origin.url") == contract["repository"]
            and gate["source_is_ancestor"](sdk, contract["previous_revision"], NOTEBOOK_PIN),
            "Notebook checkout is not the reviewed original forward cohort")
    require(not text(sdk, "status", "--porcelain=v1", "--untracked-files=all",
                     "--ignore-submodules=none"),
            "Forward Notebook SDK contains dirty or untracked source")
    for path, identity in contract["package_trees"].items():
        require(text(sdk, "rev-parse", NOTEBOOK_PIN + ":" + path) == identity,
                "Forward original Notebook package tree changed: " + path)
    resource = contract["resource_script"]
    require(gate["source_object"](sdk, NOTEBOOK_PIN, resource["path"]) == resource["object"],
            "Forward Notebook resource producer differs")
    entries = {}
    for raw in gate["git"](sdk, "ls-tree", "-r", "-z", NOTEBOOK_PIN).split(b"\0"):
        if not raw:
            continue
        metadata, path = raw.decode().split("\t", 1)
        mode, kind, identity = metadata.split()
        require(path not in entries, "Duplicate original forward Notebook source")
        entries[path] = {"mode": mode, "kind": kind, "object": identity}
    physical = gate["_verify_regular_git_files"](sdk, entries)
    require(text(sdk, "rev-parse", "HEAD") == NOTEBOOK_PIN
            and not text(sdk, "status", "--porcelain=v1", "--untracked-files=all",
                         "--ignore-submodules=none"),
            "Forward original Notebook checkout changed during verification")
    return {"repository": contract["repository"], "revision": NOTEBOOK_PIN,
            "tree": NOTEBOOK_TREE, "package_trees": contract["package_trees"],
            "resource_script": resource, "verified_tracked_files": len(physical),
            "physical_source_sha256": physical, "native_qualified": False}


def verify_vendor(root, source, reference, gate, composed, system):
    root = Path(root).resolve(strict=True)
    review, prior = load_review(root, reference, gate, composed)
    identity = verify_source_objects(root, source, review, prior, gate, composed, system)
    physical = gate["_verify_regular_git_files"](root, {
        path: row for path, row in identity["entries"].items() if row["kind"] == "blob"})
    notebook = verify_notebook(root, review, gate)
    predecessor = composed["replay_original_system"](root, gate, system)
    # The original source-v1 installer check executes unchanged on the real host.
    observed, marker_sha256 = composed["original_application_observation"](root, prior, gate)
    status = composed["application_host_status"](root, gate)
    gate["require"](gate["text"](root, "rev-parse", "HEAD") == identity["observed_head"],
                    "Integration successor host changed during source admission")
    return {
        "scope": SCOPE, "manifest": REVIEW_PATH, "manifest_sha256": REVIEW_SHA256,
        "application_source_sha": source, "observed_head": identity["observed_head"],
        "vendor_tree": VENDOR_TREE, "reviewed_product_source": SOURCE,
        "physical_source_sha256": physical, "gitmodules_sha256": identity["gitmodules_sha256"],
        "original_notebook_sdk": notebook, "producer_scopes": identity["producer_scopes"],
        "build_inputs": predecessor["build_inputs"], "consumer_inputs": predecessor["consumer_inputs"],
        "historical_predecessor": predecessor,
        "original_hanlin_application": observed, "original_hanlin_marker_sha256": marker_sha256,
        "hanlin_source_mode": "application-v1", "host_status": status,
        "compiled_producer_admission": PENDING, "native_qualified": False,
        "new_app_build_required": True, "new_metro_bundle_required": True,
    }


def verify_host_status(root, previous, gate, composed):
    root = Path(root).resolve(strict=True)
    review, prior = load_review(root, {
        "manifest": previous.get("manifest"), "sha256": previous.get("manifest_sha256")},
        gate, composed)
    head = gate["text"](root, "rev-parse", "HEAD")
    gate["require"](previous.get("scope") == SCOPE
                    and previous.get("native_qualified") is False
                    and previous.get("vendor_tree") == VENDOR_TREE
                    and previous.get("hanlin_source_mode") == "application-v1"
                    and previous.get("observed_head") == head
                    and gate["source_is_ancestor"](root, SOURCE, previous["application_source_sha"])
                    and gate["source_is_ancestor"](root, previous["application_source_sha"], head)
                    and gate["text"](root, "rev-parse", head + ":Vendor") == VENDOR_TREE,
                    "Successor host source or exact tree changed")
    observed, marker_sha256 = composed["original_application_observation"](root, prior, gate)
    gate["require"](observed == previous.get("original_hanlin_application")
                    and marker_sha256 == previous.get("original_hanlin_marker_sha256"),
                    "Original Hanlin installation changed after successor admission")
    status = composed["application_host_status"](root, gate)
    gate["require"](type(previous.get("host_status")) is str
                    and status == previous["host_status"]
                    and gate["text"](root, "rev-parse", "HEAD") == head,
                    "Successor host or managed application changed during recheck")
    return status


def predecessor(review, gate, system):
    gate["require"](review.get("manifest") == REVIEW_PATH
                    and review.get("manifest_sha256") == REVIEW_SHA256
                    and review.get("scope") == SCOPE
                    and review.get("vendor_tree") == VENDOR_TREE
                    and review.get("hanlin_source_mode") == "application-v1"
                    and review.get("native_qualified") is False
                    and review.get("compiled_producer_admission") == PENDING,
                    "Unpinned integration successor consumer plan")
    previous = review["historical_predecessor"]
    gate["require"](previous.get("manifest") == system["REVIEW_PATH"]
                    and previous.get("manifest_sha256") == system["REVIEW_SHA256"]
                    and previous.get("native_qualified") is False,
                    "Original System predecessor changed or was relabelled")
    return previous


def consumer_paths(review, gate, system):
    return system["consumer_paths"](predecessor(review, gate, system), gate)


def additional_consumer_paths(review, gate, system):
    return system["additional_consumer_paths"](predecessor(review, gate, system), gate)


def verify_build_inputs(before, after, review, gate, system):
    previous = predecessor(review, gate, system)
    gate["require"]("hanlin_source_mode" not in before
                    and after.get("hanlin_source_mode") == "application-v1"
                    and after.get("hanlin_gitlink") == HANLIN_PIN
                    and review["original_hanlin_application"]["revision"] == HANLIN_PIN,
                    "Original successor Hanlin source or full application mode differs")
    without_mode = {key: value for key, value in after.items() if key != "hanlin_source_mode"}
    original = system["verify_system_build_inputs"](before, without_mode, previous, gate)
    return {
        "original_system": original,
        "hanlin_application": {
            "field": "hanlin_source_mode", "before": "ABSENT", "after": "application-v1",
            "revision": HANLIN_PIN, "review_manifest": REVIEW_PATH, "review_sha256": REVIEW_SHA256},
    }
