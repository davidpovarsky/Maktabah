"""Closed cold-search JS overlay on the retained original selected15 cohort.

The historical selected15 contract and its verifier execute unchanged. The new
source route admits one reviewed facade object; every SDK, other Vendor object,
original producer check and native/runtime requirement remains in force.
"""
import ast
import copy
import os
from pathlib import Path
import runpy
import subprocess
import tempfile

MODULE_PATH = "Scripts/CI/reviewed_selected15_overlay.py"
REVIEW_PATH = "Scripts/CI/reviewed-selected15-overlay.inputs.json"
REVIEW_SHA256 = "e994a58a5433f370bc7851e5f57738c90b7b4e9cf77636c5acc924ab210175d4"
REFERENCE = {"manifest": REVIEW_PATH, "sha256": REVIEW_SHA256}
SCHEMA = "otzaria.reviewed-selected15-overlay-source/1"
SCOPE = "EXACT_COLD_SEARCH_FACADE_OVERLAY_ON_UNCHANGED_SELECTED15_ONLY"
BASE = "7e9909992589ce51a06dc3937a110fb9235f3a84"
SOURCE = "3816151cc551d4f1b2364654007a687e77eb4874"
METADATA = "2bf288ebceb5a6e4e8c2e6818de964462d2ea18e"
ORIGINAL = "a9b7253cbc25f9a6882ca11c74453cda424397ef"
PATH = "Vendor/SefariaMobile/Integration/JS/chavrusaRPCFacade.js"
TREE = "040e49d5e20669b7bef30f9c7508275c3141759d"
PENDING = "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE"


def required(root, source, gate):
    """A changed selected15 Vendor tree cannot fall back to its old review."""
    head = gate["text"](root, "rev-parse", "HEAD")
    return (gate["source_is_ancestor"](root, BASE, head)
            and gate["text"](root, "rev-parse", head + ":Vendor")
                != gate["text"](root, "rev-parse", BASE + ":Vendor"))


def validate_review(review, selected_review, prior, gate, selected):
    require = gate["require"]
    require(set(review) == {
        "schema", "scope", "source", "base_source", "metadata_source",
        "base_vendor_tree", "vendor_tree", "prior_review", "original_selected15_helper",
        "transition", "preserved_inventory", "sefaria_producer_scope", "application",
        "native_qualified", "native_acceptance", "compiled_producer_admission"},
        "Unexpected selected15 overlay field")
    require(review["schema"] == SCHEMA and review["scope"] == SCOPE
            and review["source"] == SOURCE and review["base_source"] == BASE
            and review["metadata_source"] == METADATA and review["vendor_tree"] == TREE
            and review["base_vendor_tree"] == selected_review["vendor_tree"]
            and review["prior_review"] == selected["REFERENCE"]
            and review["application"] == selected_review["application"]
            and review["native_qualified"] is False
            and review["native_acceptance"] == "NOT_CLAIMED"
            and review["compiled_producer_admission"] == PENDING,
            "Unpinned overlay source, original SDK selection or acceptance")
    transition = review["transition"]
    require(set(transition) == {
        "path", "original_component", "original_parent", "adopted_component",
        "adopted_parent", "before", "after", "patch"}
        and transition["path"] == PATH and transition["original_component"] == ORIGINAL
        and transition["original_parent"] == BASE and transition["adopted_component"] == SOURCE
        and all(transition[name]["mode"] == "100644"
                and transition[name]["kind"] == "blob" for name in ("before", "after")),
        "Overlay is not the exact reviewed regular facade source")
    helper = review["original_selected15_helper"]
    require(set(helper) == {"path", "metadata_sha256", "current_sha256"}
            and helper["path"] == selected["MODULE_PATH"],
            "Original selected15 verifier binding differs")
    scope = copy.deepcopy(review["sefaria_producer_scope"])
    old_scope = prior["producer_scopes"]["sefaria"]
    require([row["path"] for row in scope["changes"]].count(PATH) == 1,
            "Overlay producer scope has an ambiguous facade")
    scope["accepted_tree"] = old_scope["accepted_tree"]
    scope["changes"] = [next(item for item in old_scope["changes"] if item["path"] == PATH)
                        if row["path"] == PATH else row for row in scope["changes"]]
    require(scope == old_scope,
            "Overlay changed original Sefaria producer provenance beyond its facade result")


def load_review(root, reference, gate, composed, previous, selected):
    gate["require"](reference == REFERENCE, "Missing exact selected15 overlay review")
    raw = gate["committed_bytes"](root, REVIEW_PATH)
    gate["require"](gate["sha"](raw) == REVIEW_SHA256, "Selected15 overlay review changed")
    review = gate["strict_json"](raw)
    selected_review, prior = selected["load_review"](
        root, selected["REFERENCE"], gate, composed, previous)
    validate_review(review, selected_review, prior, gate, selected)
    return review, selected_review, prior


def replay_original_selected15_source(root, review, selected_review, gate, composed, previous, selected):
    """Run the original source verifier against a genuine original Git snapshot.

    This is historical source identity only. It never provides current SDK,
    build, runtime or distribution acceptance.
    """
    require, text = gate["require"], gate["text"]
    helper = review["original_selected15_helper"]
    original_raw = gate["git"](root, "show", METADATA + ":" + helper["path"])
    current_raw = gate["committed_bytes"](root, helper["path"])
    require(gate["sha"](original_raw) == helper["metadata_sha256"]
            and gate["sha"](current_raw) == helper["current_sha256"],
            "Original selected15 verifier bytes changed")
    def functions(raw):
        return {node.name: ast.dump(node, include_attributes=False)
                for node in ast.parse(raw).body
                if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef))}
    require(functions(original_raw) == functions(current_raw),
            "A retained original selected15 verification function changed")
    require(gate["source_is_ancestor"](root, BASE, METADATA)
            and all(text(root, "rev-parse", rev + ":Vendor") == selected_review["vendor_tree"]
                    for rev in (BASE, METADATA)),
            "Original selected15 metadata carrier changed its product identity")
    names = list(dict.fromkeys([
        ".gitmodules", ".gitignore", selected["REVIEW_PATH"], selected["VERIFIER_PATH"],
        selected["CONTRACT_PATH"], "Scripts/CI/hanlin-application-source.inputs.json",
        "Scripts/CI/hanlin-application-package-graph.inputs.json", previous["REVIEW_PATH"],
        composed["APPLICATION_REVIEW_PATH"], gate["NOTEBOOK_REVIEW_PATH"],
        *(row["path"] for row in selected_review["qualification_inputs"])]))
    retained = {}
    for name in names:
        raw = gate["git"](root, "show", METADATA + ":" + name)
        require(raw == gate["committed_bytes"](root, name),
                "Retained selected15 metadata changed: " + name)
        retained[name] = raw
    objects = text(root, "rev-parse", "--path-format=absolute", "--git-path", "objects")
    require(Path(objects).is_absolute() and "\n" not in objects and "\r" not in objects,
            "Invalid original Git object directory")
    with tempfile.TemporaryDirectory(prefix="maktabah-original-selected15-") as name:
        snapshot = Path(name).resolve()
        env = dict(os.environ, GIT_ATTR_NOSYSTEM="1", GIT_NO_LAZY_FETCH="1")
        def run(*args):
            return subprocess.check_output(["git", *args], cwd=snapshot, env=env, timeout=90)
        run("init", "-q")
        (snapshot / ".git/objects/info/alternates").write_bytes((objects + "\n").encode())
        run("config", "core.autocrlf", "false")
        run("config", "core.hooksPath", str(snapshot / ".empty-hooks"))
        run("read-tree", METADATA)
        run("update-ref", "HEAD", METADATA)
        for relative, raw in {**retained, helper["path"]: original_raw}.items():
            target = snapshot / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(raw)
        original = runpy.run_path(str(snapshot / helper["path"]))
        actual, prior = original["load_review"](
            snapshot, original["REFERENCE"], gate, composed, previous)
        identity = original["verify_source_objects"](
            snapshot, BASE, actual, prior, gate, composed, previous)
        require(run("rev-parse", "HEAD").decode().strip() == METADATA
                and identity["observed_head"] == METADATA
                and identity["native_qualified"] is False,
                "Historical selected15 replay lost its original source identity")
    return identity, names


def verify_source_objects(root, source, review, selected_review, prior, gate, composed, previous, selected):
    require, text = gate["require"], gate["text"]
    validate_review(review, selected_review, prior, gate, selected)
    head = text(root, "rev-parse", "HEAD")
    require(gate["source_is_ancestor"](root, BASE, SOURCE)
            and gate["source_is_ancestor"](root, SOURCE, source)
            and gate["source_is_ancestor"](root, source, head)
            and all(text(root, "rev-parse", rev + ":Vendor") == TREE
                    for rev in (SOURCE, ORIGINAL, source, head)),
            "Overlay source ancestry or exact Vendor tree differs")
    historical, metadata_names = replay_original_selected15_source(
        root, review, selected_review, gate, composed, previous, selected)
    before, after = gate["vendor_entries"](root, BASE), gate["vendor_entries"](root, source)
    preserved = {name: row for name, row in before.items() if name != PATH}
    require(before == historical["entries"] and len(preserved) == 217
            and review["preserved_inventory"] == {
                "entries": len(preserved), "sha256": gate["canonical"](preserved)}
            and sorted(p for p in before.keys() | after.keys() if before.get(p) != after.get(p)) == [PATH]
            and {name: row for name, row in after.items() if name != PATH} == preserved,
            "An original selected15 Vendor input changed outside the reviewed facade")
    transition = review["transition"]
    for component, parent in ((ORIGINAL, BASE), (SOURCE, transition["adopted_parent"])):
        require(text(root, "rev-parse", component + "^") == parent
                and text(root, "rev-parse", parent + ":Vendor") == review["base_vendor_tree"]
                and gate["source_object"](root, parent, PATH) == transition["before"]
                and gate["source_object"](root, component, PATH) == transition["after"]
                and gate["vendor_patch"](root, parent, component, PATH) == transition["patch"],
                "Original facade component or exact adopted patch changed")
    require(gate["source_object"](root, source, PATH) == transition["after"]
            and gate["source_object"](root, head, PATH) == transition["after"],
            "Current facade differs from its exact reviewed component")
    for name in metadata_names:
        require(gate["source_object"](root, source, name)
                    == gate["source_object"](root, METADATA, name),
                "Current source changed retained original selected15 metadata: " + name)
    notebook = gate["load_notebook_vendor_review"](root, {
        "manifest": gate["NOTEBOOK_REVIEW_PATH"], "sha256": gate["NOTEBOOK_REVIEW_SHA256"]})
    gitmodules = gate["verify_notebook_gitmodules"](root, source, head, notebook)
    scopes = {"zayit": gate["verify_vendor_scope"](root, source, prior["producer_scopes"]["zayit"]),
              "sefaria": gate["verify_vendor_scope"](root, source, review["sefaria_producer_scope"])}
    return {"observed_head": head, "entries": after, "gitmodules_sha256": gitmodules,
            "producer_scopes": scopes, "native_qualified": False,
            "original_selected15_source": {
                "source": BASE, "metadata": METADATA, "review": dict(selected["REFERENCE"]),
                "verifier_sha256": review["original_selected15_helper"]["metadata_sha256"],
                "vendor_tree": selected_review["vendor_tree"], "entries": len(before),
                "native_qualified": False}}


def application_transition(root, source, reference, gate, composed, previous, selected):
    load_review(root, reference, gate, composed, previous, selected)
    original = selected["application_transition"](
        root, BASE, selected["REFERENCE"], gate, composed, previous)
    return {**original, "reference": dict(REFERENCE),
            "profile_input_paths": [*original["profile_input_paths"], MODULE_PATH, REVIEW_PATH]}


def verify_vendor(root, source, reference, gate, composed, system, previous, selected):
    root = Path(root).resolve(strict=True)
    review, selected_review, prior = load_review(root, reference, gate, composed, previous, selected)
    identity = verify_source_objects(
        root, source, review, selected_review, prior, gate, composed, previous, selected)
    physical = gate["_verify_regular_git_files"](root, {
        path: row for path, row in identity["entries"].items() if row["kind"] == "blob"})
    notebook = previous["verify_notebook"](root, prior, gate)
    predecessor = composed["replay_original_system"](root, gate, system)
    observed, marker = selected["original_application_observation"](root, selected_review, gate)
    status = composed["application_host_status"](root, gate)
    gate["require"](gate["text"](root, "rev-parse", "HEAD") == identity["observed_head"],
                    "Selected15 overlay host changed during source admission")
    return {"scope": SCOPE, "manifest": REVIEW_PATH, "manifest_sha256": REVIEW_SHA256,
            "application_source_sha": source, "observed_head": identity["observed_head"],
            "vendor_tree": TREE, "reviewed_product_source": SOURCE,
            "physical_source_sha256": physical, "gitmodules_sha256": identity["gitmodules_sha256"],
            "original_notebook_sdk": notebook, "producer_scopes": identity["producer_scopes"],
            "build_inputs": predecessor["build_inputs"], "consumer_inputs": predecessor["consumer_inputs"],
            "historical_predecessor": predecessor,
            "original_selected15_source": identity["original_selected15_source"],
            "original_hanlin_application": observed, "original_hanlin_marker_sha256": marker,
            "hanlin_source_mode": "application-v1", "hanlin_application_contract": selected["SELECTION"],
            "host_status": status, "compiled_producer_admission": PENDING, "native_qualified": False,
            "new_app_build_required": True, "new_metro_bundle_required": True}


def verify_host_status(root, observation, gate, composed, previous, selected):
    root = Path(root).resolve(strict=True)
    review, selected_review, prior = load_review(root, {
        "manifest": observation.get("manifest"), "sha256": observation.get("manifest_sha256")},
        gate, composed, previous, selected)
    head = gate["text"](root, "rev-parse", "HEAD")
    gate["require"](observation.get("scope") == SCOPE and observation.get("native_qualified") is False
            and observation.get("vendor_tree") == TREE
            and observation.get("hanlin_source_mode") == "application-v1"
            and observation.get("hanlin_application_contract") == selected["SELECTION"]
            and observation.get("observed_head") == head
            and gate["source_is_ancestor"](root, SOURCE, observation["application_source_sha"])
            and gate["source_is_ancestor"](root, observation["application_source_sha"], head)
            and gate["text"](root, "rev-parse", head + ":Vendor") == TREE,
            "Selected15 overlay host source or exact tree changed")
    observed, marker = selected["original_application_observation"](root, selected_review, gate)
    gate["require"](observed == observation.get("original_hanlin_application")
            and marker == observation.get("original_hanlin_marker_sha256"),
            "Original selected15 installation changed after overlay admission")
    status = composed["application_host_status"](root, gate)
    gate["require"](type(observation.get("host_status")) is str
            and status == observation["host_status"] and gate["text"](root, "rev-parse", "HEAD") == head,
            "Selected15 overlay host changed during recheck")
    return status


def predecessor(review, gate, system, selected):
    gate["require"](review.get("manifest") == REVIEW_PATH
            and review.get("manifest_sha256") == REVIEW_SHA256 and review.get("scope") == SCOPE
            and review.get("hanlin_source_mode") == "application-v1"
            and review.get("hanlin_application_contract") == selected["SELECTION"]
            and review.get("native_qualified") is False
            and review.get("compiled_producer_admission") == PENDING
            and review.get("vendor_tree") == TREE,
            "Unpinned selected15 overlay consumer plan")
    prior = review["historical_predecessor"]
    gate["require"](prior.get("manifest") == system["REVIEW_PATH"]
            and prior.get("manifest_sha256") == system["REVIEW_SHA256"]
            and prior.get("native_qualified") is False,
            "Original System predecessor changed or was relabelled")
    return prior


def consumer_paths(review, gate, system, selected):
    return system["consumer_paths"](predecessor(review, gate, system, selected), gate)


def additional_consumer_paths(review, gate, system, selected):
    return system["additional_consumer_paths"](predecessor(review, gate, system, selected), gate)


def verify_build_inputs(before, after, review, gate, system, selected):
    prior = predecessor(review, gate, system, selected)
    gate["require"]("hanlin_source_mode" not in before
            and after.get("hanlin_source_mode") == "application-v1"
            and after.get("hanlin_gitlink") == review["original_hanlin_application"]["revision"]
            and review["original_hanlin_application"]["products"] == selected["PRODUCTS"],
            "Reviewed selected15 overlay source or full application mode differs")
    original = system["verify_system_build_inputs"](
        before, {k: v for k, v in after.items() if k != "hanlin_source_mode"}, prior, gate)
    return {"original_system": original, "hanlin_application": {
        "field": "hanlin_source_mode", "before": "ABSENT", "after": "application-v1",
        "revision": review["original_hanlin_application"]["revision"],
        "application_contract": selected["SELECTION"], "review_manifest": REVIEW_PATH,
        "review_sha256": REVIEW_SHA256, "preserved_selected15_review": dict(selected["REFERENCE"])}}
