"""Explicit successor for one published original selected15 SDK cohort.

A pending review cannot admit source or installation. Historical Vendor reviews
are authenticated unchanged. The original application reader/installer remains
the authority for every selected source, graph, native artifact and marker.
"""
from pathlib import Path
import re
import runpy

REVIEW_PATH = "Scripts/CI/reviewed-selected15-vendor.inputs.json"
REVIEW_SHA256 = "6a723e2b8a57935b9311268c67b666f8a728ab820c80b0fe614ea73706a37bf0"
REFERENCE = {"manifest": REVIEW_PATH, "sha256": REVIEW_SHA256}
MODULE_PATH = "Scripts/CI/reviewed_selected15_vendor.py"
SCHEMA = "otzaria.reviewed-selected15-vendor-source/1"
SCOPE = "EXACT_PUBLISHED_ORIGINAL_SELECTED15_COHORT_TRANSITION_ONLY"
BOUND = "BOUND_ORIGINAL_PUBLISHED_NATIVE_COHORT"
PENDING = "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE"
SELECTION = "package-graph-sdk15-v1"
CONTRACT_PATH = "Scripts/CI/hanlin-application-sdk15.inputs.json"
VERIFIER_PATH = "Scripts/CI/hanlin_application_source.py"
API_COMPONENT = "4d0a808607dd2aa433f80bb96d8d70fb0661e1be"
VERIFIER_SHA256 = "b69f3515e4ef47e9e83294d9e83f571cb9e1f60b9d9f69d83298f0a05c29f0a0"
PRODUCTS = [
    "HanlinAgentCore", "HanlinApplication", "HanlinChatCore", "HanlinChatUI",
    "HanlinExternalBridge", "HanlinExternalBridgeUI", "HanlinHostContracts",
    "HanlinMiniAppsBridge", "HanlinMiniAppsPicker", "HanlinPlatformContracts",
    "HanlinPresentationKit", "HanlinRichUI", "HanlinScriptExtensions",
    "HanlinScriptUI", "HanlinTorahTools",
]
ENGINE_INPUTS = [
    "Scripts/CI/local_engine_artifacts.py",
    "Scripts/CI/reviewed-local-engine-artifacts.inputs.json",
    "docs/hq-integration/20261205-original-engine-reuse/producers/otz/ARCHIVE-MANIFEST.json",
    "docs/hq-integration/20261205-original-engine-reuse/producers/otz/FRAMEWORK.json",
    "docs/hq-integration/20261205-original-engine-reuse/producers/otz/INPUTS.json",
    "docs/hq-integration/20261205-original-engine-reuse/producers/otz/STATUS.json",
    "docs/hq-integration/20261205-original-engine-reuse/producers/otz/native-occurrence-tests.log",
    "docs/hq-integration/20261205-original-engine-reuse/producers/otz/original-framework-verify.log",
    "docs/hq-integration/20261205-original-engine-reuse/producers/otz/original-xcframework.log",
    "docs/hq-integration/20261205-original-engine-reuse/producers/zayit/artifact-manifest.json",
    "docs/hq-integration/20261205-original-engine-reuse/producers/zayit/original-ios-xcframework-r3.log",
    "docs/hq-integration/20261205-original-engine-reuse/producers/zayit/original-swift-native-r2.log",
    "docs/hq-integration/20261205-original-engine-reuse/producers/zayit/rust-component-tests.log",
    "docs/hq-integration/20261205-original-engine-reuse/producers/zayit/verify-xcframework-r3.log"
]


# Bind the actual complete local Release execution, in addition to the existing
# Reader/System source profiles. This is input identity, never runtime credit.
LOCAL_RELEASE_INPUTS = [
    "Scripts/CI/runtime27.py",
    "Scripts/CI/runtime27-release.py",
    "Scripts/CI/runtime27-release-manifest.json",
    "Scripts/CI/runtime27_release_handoff.py",
    "Scripts/CI/verify-runtime27-release-gate.py",
    "Scripts/CI/runtime27-hosted-source-inputs.py",
    "Scripts/CI/run-faithful-ipad-matrix.py",
    "Scripts/CI/run-faithful-production-release.py",
    "Scripts/CI/verify-hosted-native-xctest.py",
    "Scripts/CI/test-runtime27-local-release.py",
    "Scripts/CI/prepare-local-original-editor-input.py",
    "Scripts/CI/original_editor_local_admission.py",
    "Scripts/CI/original_editor_production_admission.py",
    "Scripts/CI/original-editor-application50b-debug03.inputs.json",
    "Scripts/CI/original_editor_application_ownership.py",
    "Scripts/CI/local-application-sdk-ownership-review-f34d0ffe.json",
    "Scripts/CI/prepared_native_host_source.py",
    "Scripts/CI/prepared_compile_retry.py",
    "Scripts/CI/original_expo_provider_generation.py",
    "Scripts/CI/glog-textual-headers.rb",
    # Bind only the exact original-provider runtime and derivation evidence inputs.
    "Scripts/CI/study_layout_source_contract.py",
    "Scripts/CI/study_layout_original_derivation.py",
    "Scripts/CI/study-original-provider-derivation.inputs.json",
    "Tests/HQ/study-layout/original-provider-derivation/prepare_original_recipe_review.py",
    "Tests/HQ/study-layout/original-provider-derivation/run_original_provider_derivation.py",
    "Tests/HQ/study-layout/original-provider-derivation/ORIGINAL-CUSTODY.json",
    "Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-original/derive_original_extended_oracle.py",
    "Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-original/paired-mode/derive_original_paired_mode_oracle.py",
    "Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-final-flat-46ff0188/seal_final_original_provider_pack.py",
    "docs/hq-integration/20261206-original-provider-derivation/DERIVATION-RESULT.json",
    "docs/hq-integration/20261206-original-provider-derivation/DERIVATION-ADMISSION.json",
    "docs/hq-integration/20261206-original-provider-derivation/DERIVATION-LEASE-CLOSED.json",
    "docs/hq-integration/20261206-original-provider-derivation/DERIVATION-COMMAND.json",
    "docs/hq-integration/20261206-original-provider-derivation/RECIPE-REVIEW.json",
    "docs/hq-integration/20261206-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json",
    "docs/hq-integration/20261206-original-provider-derivation/RAW-INPUT-APPLICABILITY.json",
    "docs/hq-integration/20261206-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json",
    "docs/hq-integration/20261206-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-01-CONTEXT.json",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-01-STDOUT.json",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-01-STDERR.txt",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-02-CONTEXT.json",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-02-STDOUT.json",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-02-STDERR.txt",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-03-CONTEXT.json",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-03-STDOUT.json",
    "docs/hq-integration/20261206-original-provider-derivation/STAGE-03-STDERR.txt",
]


def required(root, source, gate, previous):
    """A changed live SDK gitlink cannot silently downgrade to a prior review."""
    head = gate["text"](root, "rev-parse", "HEAD")
    return (gate["source_is_ancestor"](root, previous["SOURCE"], head)
            and gate["text"](root, "rev-parse", head + ":Vendor/HanlinSDK")
                != previous["HANLIN_PIN"])


def validate_review(value, prior, gate, previous):
    require = gate["require"]
    require(value.get("binding_status") == BOUND,
            "Original published selected15 cohort is not bound")
    require(set(value) == {
        "schema", "scope", "binding_status", "source", "base_source",
        "vendor_tree", "base_vendor_tree", "prior_review", "gitlink_transition",
        "preserved_inventory", "application", "qualification_inputs",
        "native_qualified", "native_acceptance", "compiled_producer_admission"},
        "Unexpected selected15 successor review field")
    require(value["schema"] == SCHEMA and value["scope"] == SCOPE
            and value["base_source"] == previous["SOURCE"]
            and value["base_vendor_tree"] == previous["VENDOR_TREE"]
            and value["prior_review"] == previous["REFERENCE"]
            and value["native_qualified"] is False
            and value["native_acceptance"] == "NOT_CLAIMED"
            and value["compiled_producer_admission"] == PENDING
            and re.fullmatch(r"[a-f0-9]{40}", value["source"] or "")
            and re.fullmatch(r"[a-f0-9]{40}", value["vendor_tree"] or ""),
            "Unpinned selected15 successor source or acceptance")
    app = value["application"]
    require(set(app) == set(prior["application"]) | {"application_contract"}
            and app["application_contract"] == SELECTION
            and app["mode"] == "application-v1"
            and app["products"] == PRODUCTS
            and app["verifier"] == {"path": VERIFIER_PATH, "sha256": VERIFIER_SHA256}
            and app["contract"]["path"] == CONTRACT_PATH
            and re.fullmatch(r"[a-f0-9]{64}", app["contract"]["sha256"] or "")
            and re.fullmatch(r"[a-f0-9]{40}", app["revision"] or "")
            and app["revision"] != previous["HANLIN_PIN"]
            and re.fullmatch(r"[a-f0-9]{40}", app["tree"] or "")
            and app["acceptance"] == "ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY"
            and app["native_acceptance"] is False and app["original_app_admission"] is False,
            "Selected15 original application contract or acceptance differs")
    transition = value["gitlink_transition"]
    require(set(transition) == {"path", "before", "after", "patch", "component"}
            and transition["path"] == "Vendor/HanlinSDK"
            and transition["before"] == {
                "mode": "160000", "kind": "commit", "object": previous["HANLIN_PIN"]}
            and transition["after"] == {
                "mode": "160000", "kind": "commit", "object": app["revision"]}
            and re.fullmatch(r"[a-f0-9]{40}", transition["component"] or ""),
            "Only the reviewed original SDK gitlink transition is allowed")
    rows = value["qualification_inputs"]
    require(isinstance(rows, list) and rows
            and [row["path"] for row in rows] == sorted({row["path"] for row in rows})
            and all(set(row) == {"path", "object"} and row["path"].startswith(
                "docs/hq-integration/") for row in rows),
            "Missing exact original selected15 qualification handoff")


def load_review(root, reference, gate, composed, previous):
    gate["require"](reference == REFERENCE, "Missing exact selected15 successor Vendor review")
    raw = gate["committed_bytes"](root, REVIEW_PATH)
    gate["require"](gate["sha"](raw) == REVIEW_SHA256,
                    "Selected15 successor review changed")
    value = gate["strict_json"](raw)
    prior, _ = previous["load_review"](root, previous["REFERENCE"], gate, composed)
    validate_review(value, prior, gate, previous)
    return value, prior


def application_transition(root, source, reference, gate, composed, previous):
    review, prior = load_review(root, reference, gate, composed, previous)
    base = previous["application_transition"](
        root, previous["SOURCE"], previous["REFERENCE"], gate, composed)
    paths = [*base["profile_input_paths"], MODULE_PATH, REVIEW_PATH, CONTRACT_PATH,
             "Scripts/CI/runtime27_hanlin_source.py",
             "Scripts/CI/original_editor_hanlin_application_source.py",
             *ENGINE_INPUTS, *LOCAL_RELEASE_INPUTS,
             *(row["path"] for row in review["qualification_inputs"])]
    return {"reference": dict(REFERENCE), "hanlin_source": review["application"]["revision"],
            "hanlin_source_mode": "application-v1",
            "profile_input_paths": list(dict.fromkeys(paths))}


def verify_source_objects(root, source, review, prior, gate, composed, previous):
    require, text = gate["require"], gate["text"]
    validate_review(review, prior, gate, previous)
    head, frozen, base = text(root, "rev-parse", "HEAD"), review["source"], review["base_source"]
    require(gate["source_is_ancestor"](root, base, frozen)
            and gate["source_is_ancestor"](root, frozen, source)
            and gate["source_is_ancestor"](root, source, head)
            and text(root, "rev-parse", base + ":Vendor") == previous["VENDOR_TREE"]
            and all(text(root, "rev-parse", rev + ":Vendor") == review["vendor_tree"]
                    for rev in (frozen, source, head)),
            "Selected15 source ancestry or exact Vendor tree differs")
    before, after = gate["vendor_entries"](root, base), gate["vendor_entries"](root, source)
    path = "Vendor/HanlinSDK"
    changed = sorted(p for p in before.keys() | after.keys() if before.get(p) != after.get(p))
    preserved = {p: row for p, row in before.items() if p != path}
    require(changed == [path] and len(preserved) == 217
            and review["preserved_inventory"] == {
                "entries": len(preserved), "sha256": gate["canonical"](preserved)}
            and {p: row for p, row in after.items() if p != path} == preserved,
            "An original retained Vendor component changed outside the SDK gitlink")
    transition = review["gitlink_transition"]
    require(gate["source_is_ancestor"](root, transition["component"], frozen)
            and gate["source_object"](root, base, path) == transition["before"]
            and gate["source_object"](root, transition["component"], path)
                == gate["source_object"](root, source, path) == transition["after"]
            and gate["vendor_patch"](root, base, source, path) == transition["patch"],
            "Reviewed SDK transition component or patch differs")
    app = review["application"]
    verifier = gate["committed_bytes"](root, VERIFIER_PATH)
    require(gate["sha"](verifier) == VERIFIER_SHA256
            and verifier == gate["git"](root, "show", API_COMPONENT + ":" + VERIFIER_PATH)
            and verifier == gate["git"](root, "show", source + ":" + VERIFIER_PATH),
            "Original selected15 verifier differs from its reviewed published component")
    for contract in ("Scripts/CI/hanlin-application-source.inputs.json",
                     "Scripts/CI/hanlin-application-package-graph.inputs.json"):
        require(gate["committed_bytes"](root, contract)
                    == gate["git"](root, "show", base + ":" + contract)
                    == gate["git"](root, "show", source + ":" + contract),
                "A historical original application contract changed")
    for row in review["qualification_inputs"]:
        require(gate["source_object"](root, frozen, row["path"]) == row["object"]
                and gate["source_object"](root, source, row["path"]) == row["object"]
                and gate["source_object"](root, head, row["path"]) == row["object"]
                and gate["sha"](gate["committed_bytes"](root, row["path"]))
                    == row["object"]["sha256"],
                "Original selected15 qualification handoff changed")
    notebook_review = gate["load_notebook_vendor_review"](root, {
        "manifest": gate["NOTEBOOK_REVIEW_PATH"], "sha256": gate["NOTEBOOK_REVIEW_SHA256"]})
    gitmodules = gate["verify_notebook_gitmodules"](root, source, head, notebook_review)
    scopes = {name: gate["verify_vendor_scope"](root, source, scope)
              for name, scope in prior["producer_scopes"].items()}
    ignore = composed["load_application_review"](
        root, composed["APPLICATION_REFERENCE"], gate)["host_ignore"]
    raw = gate["committed_bytes"](root, ignore["path"])
    require(len(raw) == ignore["bytes"] and gate["sha"](raw) == ignore["sha256"]
            and text(root, "rev-parse", source + ":" + ignore["path"]) == ignore["git_blob"],
            "Original managed application ignore binding changed")
    return {"observed_head": head, "entries": after, "producer_scopes": scopes,
            "gitmodules_sha256": gitmodules, "native_qualified": False}


def original_application_observation(root, review, gate):
    """Execute the original selected15 reader and complete check=True installation."""
    require, app = gate["require"], review["application"]
    helper = gate["committed_bytes"](root, VERIFIER_PATH)
    raw = gate["committed_bytes"](root, CONTRACT_PATH)
    require(gate["sha"](helper) == VERIFIER_SHA256
            and gate["sha"](raw) == app["contract"]["sha256"],
            "Selected15 original verifier or contract changed")
    original = runpy.run_path(str(root / VERIFIER_PATH))
    require(original["SDK15_GRAPH_CONTRACT"] == CONTRACT_PATH,
            "Selected15 original contract path differs")
    contract, actual_raw = original["selected_application_contract"](root, SELECTION)
    profile = original["qualified_profile"](contract)
    require(actual_raw == raw and contract["revision"] == app["revision"]
            and contract["tree"] == app["tree"] and contract["products"] == app["products"]
            and profile["generatedSHA256"] == app["generated_sha256"]
            and profile["nativePreparedSourceQualification"]["filesSHA256"]
                == app["native_prepared_source_sha256"]
            and profile["nativePreparedSourceQualification"]["bindingSHA256"]
                == app["native_prepared_binding_sha256"],
            "Original selected15 profile differs from its reviewed cohort")
    checkout = original["parent_destination_guard"](root, contract)
    marker = original["owned_path"](checkout, original["MARKER"])
    marker_raw = original["regular_bytes"](marker)
    observed = original["prepare_application"](
        root, app["revision"], check=True, application_contract=SELECTION)
    require(original["regular_bytes"](marker) == marker_raw
            and original["json_value"](marker_raw) == observed
            and observed["schema"] == contract["schema"] and observed["mode"] == app["mode"]
            and observed["revision"] == app["revision"] and observed["tree"] == app["tree"]
            and observed["products"] == app["products"]
            and observed["contractSHA256"] == app["contract"]["sha256"]
            and observed["profileQualification"] == profile
            and observed["nativeManagedSourceSHA256"] == app["native_prepared_source_sha256"]
            and observed["acceptance"] == app["acceptance"]
            and observed["nativeAcceptance"] is False and observed["originalAppAdmission"] is False,
            "Original selected15 observation or complete installed marker changed")
    require(gate["committed_bytes"](root, VERIFIER_PATH) == helper
            and gate["committed_bytes"](root, CONTRACT_PATH) == raw,
            "Selected15 original inputs changed during inspection")
    return observed, gate["sha"](marker_raw)


def verify_vendor(root, source, reference, gate, composed, system, previous):
    root = Path(root).resolve(strict=True)
    review, prior = load_review(root, reference, gate, composed, previous)
    identity = verify_source_objects(root, source, review, prior, gate, composed, previous)
    physical = gate["_verify_regular_git_files"](root, {
        path: row for path, row in identity["entries"].items() if row["kind"] == "blob"})
    notebook = previous["verify_notebook"](root, prior, gate)
    predecessor = composed["replay_original_system"](root, gate, system)
    observed, marker_sha256 = original_application_observation(root, review, gate)
    status = composed["application_host_status"](root, gate)
    gate["require"](gate["text"](root, "rev-parse", "HEAD") == identity["observed_head"],
                    "Selected15 host changed during source admission")
    return {"scope": SCOPE, "manifest": REVIEW_PATH, "manifest_sha256": REVIEW_SHA256,
            "application_source_sha": source, "observed_head": identity["observed_head"],
            "vendor_tree": review["vendor_tree"], "reviewed_product_source": review["source"],
            "physical_source_sha256": physical, "gitmodules_sha256": identity["gitmodules_sha256"],
            "original_notebook_sdk": notebook, "producer_scopes": identity["producer_scopes"],
            "build_inputs": predecessor["build_inputs"], "consumer_inputs": predecessor["consumer_inputs"],
            "historical_predecessor": predecessor, "original_hanlin_application": observed,
            "original_hanlin_marker_sha256": marker_sha256, "hanlin_source_mode": "application-v1",
            "hanlin_application_contract": SELECTION, "host_status": status,
            "compiled_producer_admission": PENDING, "native_qualified": False,
            "new_app_build_required": True, "new_metro_bundle_required": True}


def verify_host_status(root, prior_observation, gate, composed, previous):
    root = Path(root).resolve(strict=True)
    review, _ = load_review(root, {
        "manifest": prior_observation.get("manifest"),
        "sha256": prior_observation.get("manifest_sha256")}, gate, composed, previous)
    head = gate["text"](root, "rev-parse", "HEAD")
    gate["require"](prior_observation.get("scope") == SCOPE
                    and prior_observation.get("native_qualified") is False
                    and prior_observation.get("vendor_tree") == review["vendor_tree"]
                    and prior_observation.get("hanlin_source_mode") == "application-v1"
                    and prior_observation.get("hanlin_application_contract") == SELECTION
                    and prior_observation.get("observed_head") == head
                    and gate["source_is_ancestor"](
                        root, review["source"], prior_observation["application_source_sha"])
                    and gate["source_is_ancestor"](
                        root, prior_observation["application_source_sha"], head)
                    and gate["text"](root, "rev-parse", head + ":Vendor") == review["vendor_tree"],
                    "Selected15 successor host source or exact tree changed")
    observed, marker = original_application_observation(root, review, gate)
    gate["require"](observed == prior_observation.get("original_hanlin_application")
                    and marker == prior_observation.get("original_hanlin_marker_sha256"),
                    "Original selected15 installation changed after admission")
    status = composed["application_host_status"](root, gate)
    gate["require"](type(prior_observation.get("host_status")) is str
                    and status == prior_observation["host_status"]
                    and gate["text"](root, "rev-parse", "HEAD") == head,
                    "Selected15 host or managed application changed during recheck")
    return status


def predecessor(review, gate, system):
    gate["require"](review.get("manifest") == REVIEW_PATH
                    and review.get("manifest_sha256") == REVIEW_SHA256
                    and review.get("scope") == SCOPE
                    and review.get("hanlin_source_mode") == "application-v1"
                    and review.get("hanlin_application_contract") == SELECTION
                    and review.get("native_qualified") is False
                    and review.get("compiled_producer_admission") == PENDING,
                    "Unpinned selected15 consumer plan")
    prior = review["historical_predecessor"]
    gate["require"](prior.get("manifest") == system["REVIEW_PATH"]
                    and prior.get("manifest_sha256") == system["REVIEW_SHA256"]
                    and prior.get("native_qualified") is False,
                    "Original System predecessor changed or was relabelled")
    return prior


def consumer_paths(review, gate, system):
    return system["consumer_paths"](predecessor(review, gate, system), gate)


def additional_consumer_paths(review, gate, system):
    return system["additional_consumer_paths"](predecessor(review, gate, system), gate)


def verify_build_inputs(before, after, review, gate, system):
    prior = predecessor(review, gate, system)
    gate["require"]("hanlin_source_mode" not in before
                    and after.get("hanlin_source_mode") == "application-v1"
                    and after.get("hanlin_gitlink") == review["original_hanlin_application"]["revision"]
                    and review["original_hanlin_application"]["products"] == PRODUCTS,
                    "Reviewed selected15 source or full application mode differs")
    without_mode = {key: value for key, value in after.items() if key != "hanlin_source_mode"}
    original = system["verify_system_build_inputs"](before, without_mode, prior, gate)
    return {"original_system": original, "hanlin_application": {
        "field": "hanlin_source_mode", "before": "ABSENT", "after": "application-v1",
        "revision": review["original_hanlin_application"]["revision"],
        "application_contract": SELECTION, "review_manifest": REVIEW_PATH,
        "review_sha256": REVIEW_SHA256}}
