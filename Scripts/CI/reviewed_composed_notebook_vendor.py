"""Closed source-only composition of original System/Zayit and Notebook inputs.

The old public gates retain their old tree predicates. This route admits only
the reviewed f14 leaves plus the original Notebook gitlink, and replays the
unchanged System gate on its actual historical source. It grants no compiled
producer, SDK, application, UI or release acceptance.
"""
import hashlib
import os
import runpy
from pathlib import Path
import subprocess
import tempfile

REVIEW_PATH = "Scripts/CI/reviewed-composed-notebook-vendor.inputs.json"
REVIEW_SHA256 = "29af695275aeeb9bbf31cfd328cf50fb62757a267e5428bfb07bef4496c69026"
REFERENCE = {"manifest": REVIEW_PATH, "sha256": REVIEW_SHA256}
F14_SOURCE = "f14bc210f2dd72b86f9714e74f8f3f9913cd1027"
DONOR_SOURCE = "57f2adb6323992c14fb56fa9b149eca4cac3d548"
VENDOR_TREE = "2ad5444d27c171ed8f7e9a0afbdd9c40c48f180c"
F14_VENDOR_TREE = "ff75cc135900142c3a103fa1f070ca577241fd6c"
SYSTEM_HELPER_SHA256 = "e814101c0bee93a66618bc42c7a27543f22162e4d057326153e405d84b4d0f00"
# Genuine metadata-only descendant of the reviewed product, including both original fixes.
SYSTEM_METADATA_SOURCE = "9b62fad8ccb20a37e1e1f7f8b43d2d6c002038ca"
ZAYIT_PATHS = [
    "Vendor/ZayitSearchPort/Rust/include/module.modulemap",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchEngineBridge.swift",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift",
]


def requires_composed_vendor(root, source, gate):
    def combined(revision):
        return (gate["source_is_ancestor"](root, F14_SOURCE, revision)
                and gate["source_is_ancestor"](root, DONOR_SOURCE, revision))
    return combined(source) or combined(gate["text"](root, "rev-parse", "HEAD"))


def load_review(root, reference, gate, system):
    require = gate["require"]
    require(reference == REFERENCE,
            "Missing exact composed Vendor review; legacy declarations cannot admit this checkout")
    raw = gate["committed_bytes"](root, REVIEW_PATH)
    require(gate["sha"](raw) == REVIEW_SHA256, "Composed Vendor contract changed")
    value = gate["strict_json"](raw)
    require(set(value) == {
        "schema", "scope", "native_qualified", "components", "vendor_tree",
        "f14_vendor_tree", "system_review", "notebook_review", "gitlink",
        "preserved_f14_inventory", "zayit_transition", "producer_scopes",
        "compiled_producer_admission"},
        "Unexpected composed Vendor contract field")
    require(value["schema"] == "otzaria.reviewed-composed-notebook-vendor-source/1"
            and value["scope"] == "EXACT_ORIGINAL_SOURCE_COMPOSITION_ONLY"
            and value["native_qualified"] is False
            and value["components"] == {"f14": F14_SOURCE, "notebook": DONOR_SOURCE}
            and value["vendor_tree"] == VENDOR_TREE
            and value["f14_vendor_tree"] == F14_VENDOR_TREE
            and value["system_review"] == {
                **system["REFERENCE"], "source": system["REVIEW_SOURCE"],
                "vendor_tree": system["REVIEW_TREE"],
                "helper": system["MODULE_PATH"], "helper_sha256": SYSTEM_HELPER_SHA256}
            and value["notebook_review"] == {
                "manifest": gate["NOTEBOOK_REVIEW_PATH"],
                "sha256": gate["NOTEBOOK_REVIEW_SHA256"],
                "source": gate["NOTEBOOK_REVIEW_SOURCE"],
                "vendor_tree": gate["NOTEBOOK_REVIEW_TREE"]}
            and value["gitlink"] == {
                "path": gate["NOTEBOOK_GITLINK"], "mode": "160000",
                "kind": "commit", "object": gate["NOTEBOOK_PIN"]}
            and value["compiled_producer_admission"] ==
                "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE",
            "Unexpected closed original composition")
    require(gate["sha"](gate["committed_bytes"](root, system["MODULE_PATH"]))
            == SYSTEM_HELPER_SHA256, "Original System verifier changed")
    return value


def verify_composed_tree(root, source, head, review, gate, system):
    """Verify real Git ancestry/trees and physical bytes, without a producer."""
    require, text = gate["require"], gate["text"]
    require(gate["source_is_ancestor"](root, system["REVIEW_SOURCE"], F14_SOURCE)
            and gate["source_is_ancestor"](root, gate["NOTEBOOK_REVIEW_SOURCE"], DONOR_SOURCE)
            and gate["source_is_ancestor"](root, F14_SOURCE, source)
            and gate["source_is_ancestor"](root, DONOR_SOURCE, source)
            and gate["source_is_ancestor"](root, source, head),
            "Composed original source ancestry differs")
    require(text(root, "rev-parse", F14_SOURCE + ":Vendor") == F14_VENDOR_TREE
            and all(text(root, "rev-parse", revision + ":Vendor") == VENDOR_TREE
                    for revision in (source, head)),
            "Current Vendor tree differs from the exact composed intake")
    raw = gate["git"](root, "cat-file", "tree", VENDOR_TREE)
    previous_raw = gate["_without_notebook_gitlink"](raw)
    require(previous_raw == gate["git"](root, "cat-file", "tree", F14_VENDOR_TREE)
            and hashlib.sha1(b"tree " + str(len(previous_raw)).encode()
                             + b"\0" + previous_raw).hexdigest() == F14_VENDOR_TREE,
            "Current Vendor changes more than the original Notebook addition")
    previous = gate["vendor_entries"](root, F14_SOURCE)
    current = gate["vendor_entries"](root, source)
    require(current.get(gate["NOTEBOOK_GITLINK"]) == {
                key: review["gitlink"][key] for key in ("mode", "kind", "object")}
            and {path: entry for path, entry in current.items()
                 if path != gate["NOTEBOOK_GITLINK"]} == previous
            and review["preserved_f14_inventory"] == {
                "entries": len(previous), "sha256": gate["canonical"](previous)},
            "An accepted f14 Vendor leaf was added, removed or changed")
    notebook = gate["load_notebook_vendor_review"](root, {
        "manifest": gate["NOTEBOOK_REVIEW_PATH"], "sha256": gate["NOTEBOOK_REVIEW_SHA256"]})
    gitmodules_sha256 = gate["verify_notebook_gitmodules"](root, source, head, notebook)
    physical = gate["_verify_regular_git_files"](root, {
        path: entry for path, entry in current.items() if entry["kind"] == "blob"})
    require(not text(root, "diff", "--name-only", "--ignore-submodules=all",
                     "HEAD", "--", "Vendor", ".gitmodules")
            and not text(root, "ls-files", "--others", "--exclude-standard",
                         "--", "Vendor", ".gitmodules"),
            "Current composed Vendor source contains unreviewed working inputs")
    return physical, notebook, gitmodules_sha256


def verify_zayit_transition(root, source, review, gate, system):
    require = gate["require"]
    before = gate["vendor_entries"](root, system["REVIEW_SOURCE"])
    after = gate["vendor_entries"](root, F14_SOURCE)
    changed = sorted(path for path in before.keys() | after.keys()
                     if before.get(path) != after.get(path))
    require(changed == ZAYIT_PATHS
            and [row["path"] for row in review["zayit_transition"]] == ZAYIT_PATHS,
            "Unreviewed f14 Zayit source transition")
    for row in review["zayit_transition"]:
        path = row["path"]
        require(row["component"] == F14_SOURCE
                and row["before"] == gate["source_object"](root, system["REVIEW_SOURCE"], path)
                and row["after"] == gate["source_object"](root, F14_SOURCE, path)
                == gate["source_object"](root, source, path)
                and row["patch"] == gate["vendor_patch"](root, system["REVIEW_SOURCE"],
                                                       F14_SOURCE, path),
                "Original f14 Zayit object or patch changed: " + path)
    system_review = system["load_review"](root, system["REFERENCE"], gate)
    require(set(review["producer_scopes"]) == {"zayit", "sefaria"}
            and review["producer_scopes"]["sefaria"] == system_review["producer_scopes"]["sefaria"],
            "Original Sefaria producer scope changed")
    for name, scope in review["producer_scopes"].items():
        old = system_review["producer_scopes"][name]
        require(all(scope[key] == old[key] for key in ("producer", "producer_tree", "root")),
                "Original compiled producer identity changed: " + name)
    # Original exact source-delta validator is mandatory. A changed tree/patch
    # fails here; this is source attribution, never a rebuilt binary receipt.
    return {name: gate["verify_vendor_scope"](root, source, scope)
            for name, scope in review["producer_scopes"].items()}


def replay_original_system(root, gate, system):
    """Replay the product using its genuine later, source-identical metadata."""
    require, text = gate["require"], gate["text"]
    objects = text(root, "rev-parse", "--path-format=absolute", "--git-path", "objects")
    require(Path(objects).is_absolute() and "\n" not in objects and "\r" not in objects,
            "Invalid original Git object directory")
    source = system["REVIEW_SOURCE"]
    metadata = SYSTEM_METADATA_SOURCE
    head = text(root, "rev-parse", "HEAD")
    require(gate["source_is_ancestor"](root, source, metadata)
            and gate["source_is_ancestor"](root, metadata, F14_SOURCE)
            and gate["source_is_ancestor"](root, metadata, head),
            "Original System metadata carrier ancestry differs")
    require(all(text(root, "rev-parse", revision + ":Vendor") == system["REVIEW_TREE"]
                for revision in (source, metadata)),
            "Original System metadata carrier changed the product Vendor tree")
    prior_paths = [gate["VENDOR_REVIEW_PATH"], gate["SEMANTIC_REVIEW_PATH"],
                   gate["HANLIN_REVIEW_PATH"]]
    paths = [system["MODULE_PATH"], system["REVIEW_PATH"], *prior_paths]
    metadata_bytes = {}
    for path in paths:
        entry = gate["source_object"](root, metadata, path)
        require(entry is not None and entry["mode"] == "100644" and entry["kind"] == "blob"
                and entry == gate["source_object"](root, head, path),
                "A retained original System metadata object changed: " + path)
        raw = gate["git"](root, "show", metadata + ":" + path)
        require(raw == gate["committed_bytes"](root, path),
                "A retained original System metadata file changed: " + path)
        if path in prior_paths:
            require(entry == gate["source_object"](root, source, path),
                    "Original System metadata changed a prior contract: " + path)
        metadata_bytes[path] = raw
    require(gate["sha"](metadata_bytes[system["MODULE_PATH"]]) == SYSTEM_HELPER_SHA256,
            "Original System verifier changed")
    entries = gate["vendor_entries"](root, source)
    with tempfile.TemporaryDirectory(prefix="maktabah-original-system-") as directory:
        snapshot = Path(directory).resolve()
        env = dict(os.environ, GIT_ATTR_NOSYSTEM="1", GIT_NO_LAZY_FETCH="1")
        def run(*args):
            return subprocess.check_output(["git", *args], cwd=snapshot, env=env, timeout=90)
        run("init", "-q")
        (snapshot / ".git/objects/info/alternates").write_bytes((objects + "\n").encode())
        run("config", "core.autocrlf", "false")
        run("config", "core.hooksPath", str(snapshot / ".empty-hooks"))
        run("read-tree", metadata)
        run("update-ref", "HEAD", metadata)
        for path, entry in entries.items():
            target = snapshot / path
            if entry["kind"] == "commit":
                target.mkdir(parents=True, exist_ok=True)
                continue
            require(entry["mode"] == "100644", "Unexpected original System Vendor mode")
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(gate["git"](root, "show", source + ":" + path))
        for path, raw in metadata_bytes.items():
            target = snapshot / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(raw)
        result = system["verify_system_vendor"](snapshot, source, system["REFERENCE"], gate)
        require(run("rev-parse", "HEAD").decode().strip() == metadata
                and result["application_source_sha"] == source
                and result["reviewed_product_source"] == source
                and result["vendor_tree"] == system["REVIEW_TREE"]
                and result["native_qualified"] is False,
                "Historical System replay lost its original source identity")
    return result


def verify_composed_vendor(root, source, reference, gate, system):
    root = Path(root).resolve(strict=True)
    head = gate["text"](root, "rev-parse", "HEAD")
    review = load_review(root, reference, gate, system)
    physical, notebook, gitmodules_sha256 = verify_composed_tree(
        root, source, head, review, gate, system)
    scopes = verify_zayit_transition(root, source, review, gate, system)
    sdk = gate["verify_notebook_sdk_checkout"](root, notebook)
    predecessor = replay_original_system(root, gate, system)
    gate["require"](gate["text"](root, "rev-parse", "HEAD") == head
                    and not gate["text"](root, "status", "--porcelain=v1",
                        "--untracked-files=all", "--ignore-submodules=none", "--",
                        "Vendor", ".gitmodules"),
                    "Composed source changed during admission")
    return {
        "scope": review["scope"], "manifest": REVIEW_PATH,
        "manifest_sha256": REVIEW_SHA256, "application_source_sha": source,
        "vendor_tree": VENDOR_TREE, "components": review["components"],
        "physical_source_sha256": physical, "gitmodules_sha256": gitmodules_sha256,
        "original_notebook_sdk": sdk, "producer_scopes": scopes,
        "build_inputs": predecessor["build_inputs"],
        "consumer_inputs": predecessor["consumer_inputs"],
        "historical_predecessor": predecessor,
        "reviewed_zayit_source_transition": review["zayit_transition"],
        "compiled_producer_admission": review["compiled_producer_admission"],
        "native_qualified": False, "new_app_build_required": True,
        "new_metro_bundle_required": True,
    }


def _predecessor(review, gate, system):
    gate["require"](review.get("manifest") == REVIEW_PATH
                    and review.get("manifest_sha256") == REVIEW_SHA256
                    and review.get("native_qualified") is False
                    and review.get("compiled_producer_admission") ==
                        "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE",
                    "Unpinned composed source consumer plan")
    previous = review["historical_predecessor"]
    gate["require"](previous.get("manifest") == system["REVIEW_PATH"]
                    and previous.get("manifest_sha256") == system["REVIEW_SHA256"]
                    and previous.get("native_qualified") is False,
                    "Original System predecessor was relabelled")
    return previous


def consumer_paths(review, gate, system):
    return system["consumer_paths"](_predecessor(review, gate, system), gate)


def additional_consumer_paths(review, gate, system):
    return system["additional_consumer_paths"](_predecessor(review, gate, system), gate)


def verify_build_inputs(before, after, review, gate, system):
    return system["verify_system_build_inputs"](
        before, after, _predecessor(review, gate, system), gate)

# Explicit full-application successor. The earlier public routes and predicates
# above retain their original contracts and source/native acceptance scope.
APPLICATION_REVIEW_PATH = "Scripts/CI/reviewed-composed-hanlin99-vendor.inputs.json"
APPLICATION_REVIEW_SHA256 = "77039dc0a917dacf88fe11ed9dc30ce87376507033a693eef19188f62946f5a0"
APPLICATION_REFERENCE = {"manifest": APPLICATION_REVIEW_PATH,
                         "sha256": APPLICATION_REVIEW_SHA256}
APPLICATION_BASE = "918fb34d8ff31722ae1d3ac1c8e341f99b327bde"
APPLICATION_MIGRATION = "4a4523ada4e4991149e535d5abf6a7eecbfd844f"
APPLICATION_VENDOR_TREE = "061a9d224e9440ea08fad74eb0198801081fdd9d"


def requires_application_vendor(root, source, gate):
    return (requires_application73_vendor(root, source, gate)
            or gate["source_is_ancestor"](root, APPLICATION_MIGRATION, source)
            or gate["source_is_ancestor"](
                root, APPLICATION_MIGRATION, gate["text"](root, "rev-parse", "HEAD")))


def application_contract_selection(application, gate):
    """Select an original contract explicitly; omission preserves source-v1."""
    selection = application.get("application_contract", "source-v1")
    gate["require"](selection in ("source-v1", "package-graph-v1"),
                    "Unknown explicit composed application contract")
    return selection


def load_application_review(root, reference, gate):
    if reference == APPLICATION73_REFERENCE:
        return load_application73_review(root, reference, gate)
    require = gate["require"]
    require(reference == APPLICATION_REFERENCE,
            "Missing exact managed Hanlin application Vendor review")
    raw = gate["committed_bytes"](root, APPLICATION_REVIEW_PATH)
    require(gate["sha"](raw) == APPLICATION_REVIEW_SHA256,
            "Managed Hanlin application Vendor contract changed")
    review = gate["strict_json"](raw)
    require(set(review) == {
        "schema", "scope", "native_qualified", "compiled_producer_admission",
        "base_source", "base_vendor_tree", "migration_source", "migration_parent",
        "vendor_tree", "prior_review", "gitlink_transition", "preserved_inventory",
        "host_ignore", "application", "build_input_transition"}
        and review["schema"] == "otzaria.reviewed-composed-hanlin-application-vendor-source/1"
        and review["scope"] ==
            "EXACT_ORIGINAL_SOURCE_COMPOSITION_AND_MANAGED_HANLIN_INSTALLATION_ONLY"
        and review["native_qualified"] is False
        and review["compiled_producer_admission"] ==
            "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE"
        and review["base_source"] == APPLICATION_BASE
        and review["base_vendor_tree"] == VENDOR_TREE
        and review["migration_source"] == APPLICATION_MIGRATION
        and review["vendor_tree"] == APPLICATION_VENDOR_TREE
        and review["prior_review"] == REFERENCE
        and review["gitlink_transition"]["path"] == "Vendor/HanlinSDK"
        and review["application"]["mode"] == "application-v1"
        and review["application"]["native_acceptance"] is False
        and review["application"]["original_app_admission"] is False
        and review["build_input_transition"] == {
            "field": "hanlin_source_mode", "before": "ABSENT", "after": "application-v1"},
        "Unexpected managed Hanlin application Vendor transition")
    application_contract_selection(review["application"], gate)
    return review


def application_transition(root, source, reference, gate):
    """Return only the pinned source transition, not installation acceptance."""
    require_application73_reference(root, source, reference, gate)
    if reference == APPLICATION73_REFERENCE:
        return application73_transition(root, source, reference, gate)
    if not requires_application_vendor(root, source, gate) and reference != APPLICATION_REFERENCE:
        return None
    review = load_application_review(root, reference, gate)
    return {
        "reference": dict(APPLICATION_REFERENCE),
        "hanlin_source": review["application"]["revision"],
        "hanlin_source_mode": review["application"]["mode"],
        "profile_input_paths": [
            APPLICATION_REVIEW_PATH, review["application"]["verifier"]["path"],
            review["application"]["contract"]["path"], review["host_ignore"]["path"]],
    }


def verify_application_tree(root, source, head, review, prior, gate, system):
    """Bind the real migration, retained original lineage and physical leaves."""
    require, text = gate["require"], gate["text"]
    base, migration = review["base_source"], review["migration_source"]
    require(text(root, "rev-list", "--parents", "-n", "1", migration).split()
                == [migration, review["migration_parent"]]
            and text(root, "rev-list", "--parents", "-n", "1",
                     review["migration_parent"]).split()
                == [review["migration_parent"], base]
            and gate["source_is_ancestor"](root, system["REVIEW_SOURCE"], F14_SOURCE)
            and gate["source_is_ancestor"](root, gate["NOTEBOOK_REVIEW_SOURCE"], DONOR_SOURCE)
            and gate["source_is_ancestor"](root, F14_SOURCE, base)
            and gate["source_is_ancestor"](root, DONOR_SOURCE, base)
            and gate["source_is_ancestor"](root, migration, source)
            and gate["source_is_ancestor"](root, source, head),
            "Managed Hanlin migration lost its genuine original ancestry")
    require(text(root, "rev-parse", base + ":Vendor") == VENDOR_TREE
            and text(root, "rev-parse", F14_SOURCE + ":Vendor") == F14_VENDOR_TREE
            and all(text(root, "rev-parse", revision + ":Vendor") == APPLICATION_VENDOR_TREE
                    for revision in (migration, source, head)),
            "Managed Hanlin Vendor tree differs from the exact migration")
    # Retain the original binary-tree and leaf proof of the Notebook addition
    # at its real preceding source; the current HEAD is never relabelled as it.
    raw = gate["git"](root, "cat-file", "tree", VENDOR_TREE)
    original_raw = gate["_without_notebook_gitlink"](raw)
    require(original_raw == gate["git"](root, "cat-file", "tree", F14_VENDOR_TREE)
            and hashlib.sha1(b"tree " + str(len(original_raw)).encode()
                             + b"\0" + original_raw).hexdigest() == F14_VENDOR_TREE,
            "Retained original Notebook addition changed")
    f14, previous = gate["vendor_entries"](root, F14_SOURCE), gate["vendor_entries"](root, base)
    require(previous.get(gate["NOTEBOOK_GITLINK"]) == {
                key: prior["gitlink"][key] for key in ("mode", "kind", "object")}
            and {path: entry for path, entry in previous.items()
                 if path != gate["NOTEBOOK_GITLINK"]} == f14
            and prior["preserved_f14_inventory"] == {
                "entries": len(f14), "sha256": gate["canonical"](f14)},
            "Retained f14/Notebook original leaf inventory changed")
    current = gate["vendor_entries"](root, source)
    change = review["gitlink_transition"]
    preserved = {path: row for path, row in previous.items() if path != change["path"]}
    require(previous.get(change["path"]) == change["before"]
            and current.get(change["path"]) == change["after"]
            and {path: row for path, row in current.items() if path != change["path"]} == preserved
            and review["preserved_inventory"] == {
                "entries": len(preserved), "sha256": gate["canonical"](preserved)},
            "An original Vendor leaf changed outside the exact Hanlin gitlink")
    ignore = review["host_ignore"]
    ignore_raw = gate["committed_bytes"](root, ignore["path"])
    require(len(ignore_raw) == ignore["bytes"] and gate["sha"](ignore_raw) == ignore["sha256"]
            and text(root, "rev-parse", source + ":" + ignore["path"]) == ignore["git_blob"]
            and text(root, "rev-parse", migration + ":" + ignore["path"]) == ignore["git_blob"],
            "Original managed Hanlin host ignore binding changed")
    notebook = gate["load_notebook_vendor_review"](root, {
        "manifest": gate["NOTEBOOK_REVIEW_PATH"], "sha256": gate["NOTEBOOK_REVIEW_SHA256"]})
    gitmodules_sha256 = gate["verify_notebook_gitmodules"](root, source, head, notebook)
    physical = gate["_verify_regular_git_files"](root, {
        path: entry for path, entry in current.items() if entry["kind"] == "blob"})
    require(not text(root, "diff", "--name-only", "--ignore-submodules=all",
                     "HEAD", "--", "Vendor", ".gitmodules")
            and not text(root, "ls-files", "--others", "--exclude-standard",
                         "--", "Vendor", ".gitmodules"),
            "Managed application Vendor source contains unreviewed working inputs")
    return physical, notebook, gitmodules_sha256


def application_host_status(root, gate):
    """No staged or unrelated work is admitted by an installed SDK exception."""
    require = gate["require"]
    require(not gate["git"](root, "diff", "--cached", "--name-only", "-z", "HEAD"),
            "Staged host changes are not managed Hanlin source")
    raw = gate["git"](root, "status", "--porcelain=v1", "-z",
                      "--untracked-files=all", "--ignore-submodules=none")
    require(raw in (b"", b" M Vendor/HanlinSDK\0"),
            "Only the original managed Hanlin worktree indication is allowed")
    return raw.decode("utf-8")


def original_application_observation(root, review, gate):
    """Run the unchanged original installation/inventory check, without install."""
    require = gate["require"]
    application = review["application"]
    selection = application_contract_selection(application, gate)
    verifier, contract_binding = application["verifier"], application["contract"]
    helper_raw = gate["committed_bytes"](root, verifier["path"])
    contract_raw = gate["committed_bytes"](root, contract_binding["path"])
    require(gate["sha"](helper_raw) == verifier["sha256"]
            and gate["sha"](contract_raw) == contract_binding["sha256"],
            "Original application verifier or contract changed")
    original = runpy.run_path(str(root / verifier["path"]))
    contract_path = original["CONTRACT"] if selection == "source-v1" else original["GRAPH_CONTRACT"]
    require(contract_binding["path"] == contract_path,
            "Composed application contract path differs from its explicit selection")
    contract, actual_raw = original["selected_application_contract"](root, selection)
    profile = original["qualified_profile"](contract)
    require(actual_raw == contract_raw and contract["revision"] == application["revision"]
            and contract["tree"] == application["tree"]
            and contract["products"] == application["products"]
            and profile["generatedSHA256"] == application["generated_sha256"]
            and profile["nativePreparedSourceQualification"]["filesSHA256"]
                == application["native_prepared_source_sha256"]
            and profile["nativePreparedSourceQualification"]["bindingSHA256"]
                == application["native_prepared_binding_sha256"],
            "Original application selected profile differs from the transition")
    checkout = original["parent_destination_guard"](root, contract)
    marker = original["owned_path"](checkout, original["MARKER"])
    # Capture the genuine original marker bytes; their content is not authority
    # for skipping the complete original verification below.
    marker_raw = original["regular_bytes"](marker)
    observed = original["prepare_application"](
        root, application["revision"], check=True, application_contract=selection)
    require(original["regular_bytes"](marker) == marker_raw
            and original["json_value"](marker_raw) == observed
            and observed["schema"] == contract["schema"]
            and observed["mode"] == application["mode"]
            and observed["revision"] == application["revision"]
            and observed["tree"] == application["tree"]
            and observed["products"] == application["products"]
            and observed["contractSHA256"] == contract_binding["sha256"]
            and observed["profileQualification"] == profile
            and observed["nativeManagedSourceSHA256"] == application["native_prepared_source_sha256"]
            and observed["acceptance"] == application["acceptance"]
            and observed["nativeAcceptance"] is False and observed["originalAppAdmission"] is False,
            "Original managed application observation or marker changed")
    require(gate["committed_bytes"](root, verifier["path"]) == helper_raw
            and gate["committed_bytes"](root, contract_binding["path"]) == contract_raw,
            "Original application inputs changed during inspection")
    return observed, gate["sha"](marker_raw)


def verify_application_vendor(root, source, reference, gate, system):
    require_application73_reference(root, source, reference, gate)
    if reference == APPLICATION73_REFERENCE:
        return verify_application73_vendor(root, source, reference, gate, system)
    root = Path(root).resolve(strict=True)
    head = gate["text"](root, "rev-parse", "HEAD")
    review = load_application_review(root, reference, gate)
    prior = load_review(root, review["prior_review"], gate, system)
    physical, notebook, gitmodules_sha256 = verify_application_tree(
        root, source, head, review, prior, gate, system)
    scopes = verify_zayit_transition(root, source, prior, gate, system)
    notebook_sdk = gate["verify_notebook_sdk_checkout"](root, notebook)
    predecessor = replay_original_system(root, gate, system)
    observed, marker_sha256 = original_application_observation(root, review, gate)
    host_status = application_host_status(root, gate)
    gate["require"](gate["text"](root, "rev-parse", "HEAD") == head,
                    "Managed application host changed during admission")
    return {
        "scope": review["scope"], "manifest": APPLICATION_REVIEW_PATH,
        "manifest_sha256": APPLICATION_REVIEW_SHA256, "application_source_sha": source,
        "observed_head": head, "vendor_tree": APPLICATION_VENDOR_TREE,
        "components": {**prior["components"], "hanlin_migration": APPLICATION_MIGRATION},
        "physical_source_sha256": physical, "gitmodules_sha256": gitmodules_sha256,
        "original_notebook_sdk": notebook_sdk, "producer_scopes": scopes,
        "build_inputs": predecessor["build_inputs"], "consumer_inputs": predecessor["consumer_inputs"],
        "historical_predecessor": predecessor, "reviewed_zayit_source_transition": prior["zayit_transition"],
        "original_hanlin_application": observed, "original_hanlin_marker_sha256": marker_sha256,
        "hanlin_source_mode": "application-v1", "host_status": host_status,
        "compiled_producer_admission": review["compiled_producer_admission"],
        "native_qualified": False, "new_app_build_required": True,
        "new_metro_bundle_required": True,
    }


def verify_application_host_status(root, previous, gate):
    """Fresh SDK-only reinspection, not a reuse of the outer Git M indicator."""
    if {"manifest": previous.get("manifest"), "sha256": previous.get("manifest_sha256")} == APPLICATION73_REFERENCE:
        return verify_application73_host_status(root, previous, gate)
    root = Path(root).resolve(strict=True)
    require, text = gate["require"], gate["text"]
    review = load_application_review(root, {
        "manifest": previous.get("manifest"), "sha256": previous.get("manifest_sha256")}, gate)
    head = text(root, "rev-parse", "HEAD")
    require(previous.get("scope") == review["scope"] and previous.get("native_qualified") is False
            and previous.get("vendor_tree") == APPLICATION_VENDOR_TREE
            and previous.get("hanlin_source_mode") == "application-v1"
            and previous.get("observed_head") == head
            and gate["source_is_ancestor"](root, APPLICATION_MIGRATION, previous["application_source_sha"])
            and gate["source_is_ancestor"](root, previous["application_source_sha"], head)
            and text(root, "rev-parse", head + ":Vendor") == APPLICATION_VENDOR_TREE,
            "Managed application recheck lost its exact host/source identity")
    observed, marker_sha256 = original_application_observation(root, review, gate)
    require(observed == previous.get("original_hanlin_application")
            and marker_sha256 == previous.get("original_hanlin_marker_sha256"),
            "Original managed application inventory or marker drifted after admission")
    host_status = application_host_status(root, gate)
    require(type(previous.get("host_status")) is str and host_status == previous["host_status"]
            and text(root, "rev-parse", "HEAD") == head,
            "Host source or managed application status changed after admission")
    return host_status


def application_predecessor(review, gate, system):
    gate["require"](is_application_plan(review)
                    and review.get("hanlin_source_mode") == "application-v1"
                    and review.get("vendor_tree") == (APPLICATION73_VENDOR_TREE
                        if {"manifest": review.get("manifest"), "sha256": review.get("manifest_sha256")}
                            == APPLICATION73_REFERENCE else APPLICATION_VENDOR_TREE)
                    and review.get("native_qualified") is False
                    and review.get("compiled_producer_admission") ==
                        "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE",
                    "Unpinned managed application consumer plan")
    previous = review["historical_predecessor"]
    gate["require"](previous.get("manifest") == system["REVIEW_PATH"]
                    and previous.get("manifest_sha256") == system["REVIEW_SHA256"]
                    and previous.get("native_qualified") is False,
                    "Original System predecessor was relabelled")
    return previous


def application_consumer_paths(review, gate, system):
    return system["consumer_paths"](application_predecessor(review, gate, system), gate)


def application_additional_consumer_paths(review, gate, system):
    return system["additional_consumer_paths"](application_predecessor(review, gate, system), gate)


def verify_application_build_inputs(before, after, review, gate, system):
    gate["require"]("hanlin_source_mode" not in before
                    and after.get("hanlin_source_mode") == "application-v1"
                    and after.get("hanlin_gitlink") ==
                        review["original_hanlin_application"]["revision"],
                    "Only the exact original full application build mode is admitted")
    previous = application_predecessor(review, gate, system)
    without_mode = {key: value for key, value in after.items() if key != "hanlin_source_mode"}
    original = system["verify_system_build_inputs"](before, without_mode, previous, gate)
    return {
        "original_system": original,
        "hanlin_application": {
            "field": "hanlin_source_mode", "before": "ABSENT", "after": "application-v1",
            "revision": review["original_hanlin_application"]["revision"],
            "review_manifest": review["manifest"],
            "review_sha256": review["manifest_sha256"]},
    }


# Exact73ff application selection is independent of the historical99 route.
# The product migration changes only the Hanlin gitlink at the frozen55c base.
APPLICATION73_REVIEW_PATH = "Scripts/CI/reviewed-composed-hanlin73ff-vendor.inputs.json"
APPLICATION73_REVIEW_SHA256 = "d1691b3486868f3a18aab274dc40e23e205c6d6d0f5a5486bbcc68b0a1a56203"
APPLICATION73_REFERENCE = {"manifest": APPLICATION73_REVIEW_PATH,
                           "sha256": APPLICATION73_REVIEW_SHA256}
APPLICATION73_BASE = "55c006b544b2ee3eb92ad243f8bd12a322a38ab5"
APPLICATION73_BASE_TREE = "241b2c034e33791c66afc6e97410f5e9c9cd9924"
APPLICATION73_BASE_VENDOR_TREE = "933e9b1ee7c075b467e8379696d90584264bd3fc"
APPLICATION73_MIGRATION = "80398c6ee628a1ff4e8b586dbe80fddd6c176409"
APPLICATION73_VENDOR_TREE = "fd8cedc3db075159cc5410d91eb2353f1b240271"
APPLICATION73_SDK = "73ff7415a09fa4884ac7dc7447e9a76a6b5c8548"
APPLICATION73_SDK_TREE = "71e86a7b46285a68045a16577964de19f507e1b4"


def is_application_reference(reference):
    return reference == APPLICATION_REFERENCE or reference == APPLICATION73_REFERENCE


def is_application_plan(review):
    return is_application_reference({"manifest": review.get("manifest"),
                                     "sha256": review.get("manifest_sha256")})


def requires_application73_vendor(root, source, gate):
    head = gate["text"](root, "rev-parse", "HEAD")
    # The literal current gitlink imposes the stricter declaration requirement;
    # it never selects or authenticates a review. Unknown references still fail.
    current_pin = {"mode": "160000", "kind": "commit", "object": APPLICATION73_SDK}
    if any(gate["source_object"](root, revision, "Vendor/HanlinSDK") == current_pin
           for revision in (source, head)):
        return True
    # A genuinely historical repository need not contain this future object.
    # Accept only Git's exact absent-revision exit; all other errors survive.
    try:
        present = gate["git"](root, "rev-parse", "--verify", "--quiet",
                              APPLICATION73_MIGRATION + "^{commit}")
    except subprocess.CalledProcessError as error:
        gate["require"](error.returncode == 1,
                        "Current application migration availability cannot be determined")
        return False
    gate["require"](present.decode().strip() == APPLICATION73_MIGRATION,
                    "Current application migration object differs")
    return (gate["source_is_ancestor"](root, APPLICATION73_MIGRATION, source)
            or gate["source_is_ancestor"](root, APPLICATION73_MIGRATION, head))


def require_application73_reference(root, source, reference, gate):
    if requires_application73_vendor(root, source, gate):
        gate["require"](reference == APPLICATION73_REFERENCE,
                        "Current73ff source cannot select a historical application declaration")


def load_application73_review(root, reference, gate):
    require = gate["require"]
    require(reference == APPLICATION73_REFERENCE, "Missing exact73ff application review")
    raw = gate["committed_bytes"](root, APPLICATION73_REVIEW_PATH)
    require(gate["sha"](raw) == APPLICATION73_REVIEW_SHA256,
            "Current73ff application review changed")
    review = gate["strict_json"](raw)
    require(set(review) == {"schema", "scope", "native_qualified", "compiled_producer_admission",
            "base_source", "base_tree", "base_vendor_tree", "migration_source", "migration_parent",
            "vendor_tree", "prior_review", "legacy_application_review", "notebook_source_review",
            "base_notebook_transition", "gitlink_transition", "preserved_inventory",
            "host_ignore", "application", "build_input_transition"}
            and review["schema"] == "otzaria.reviewed-composed-hanlin73ff-vendor-source/1"
            and review["scope"] == "EXACT_ORIGINAL_SOURCE_COMPOSITION_AND_MANAGED_HANLIN_INSTALLATION_ONLY"
            and review["native_qualified"] is False
            and review["compiled_producer_admission"] == "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE"
            and review["base_source"] == review["migration_parent"] == APPLICATION73_BASE
            and review["base_tree"] == APPLICATION73_BASE_TREE
            and review["base_vendor_tree"] == APPLICATION73_BASE_VENDOR_TREE
            and review["migration_source"] == APPLICATION73_MIGRATION
            and review["vendor_tree"] == APPLICATION73_VENDOR_TREE
            and review["prior_review"] == REFERENCE
            and review["legacy_application_review"] == APPLICATION_REFERENCE
            and review["notebook_source_review"] == gate["NOTEBOOK7162_REFERENCE"]
            and review["build_input_transition"] == {
                "field": "hanlin_source_mode", "before": "ABSENT", "after": "application-v1"},
            "Unexpected closed73ff application transition")
    application = review["application"]
    require(set(application) == {"mode", "application_contract", "acceptance", "revision", "tree",
            "products", "verifier", "contract", "generated_sha256", "native_prepared_source_sha256",
            "native_prepared_binding_sha256", "native_acceptance", "original_app_admission"}
            and application["application_contract"] == "package-graph-v1"
            and application["mode"] == "application-v1"
            and application["revision"] == APPLICATION73_SDK
            and application["tree"] == APPLICATION73_SDK_TREE
            and application["acceptance"] == "ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY"
            and application["native_acceptance"] is False
            and application["original_app_admission"] is False
            and application["verifier"] == {
                "path": "Scripts/CI/hanlin_application_source.py",
                "sha256": "30eb88162d5d4880933c364ed0464467ec92f6bb55bc875c48b10ada1dfaaa0f"}
            and application["contract"] == {
                "path": "Scripts/CI/hanlin-application-package-graph.inputs.json",
                "sha256": "240354923d1162184db0512cbb17728f5db46c5b14660d904f5d10894ec3e174"},
            "Current73ff must select its exact original qualified package graph")
    return review


def application73_transition(root, source, reference, gate):
    review = load_application73_review(root, reference, gate)
    require, text = gate["require"], gate["text"]
    head = text(root, "rev-parse", "HEAD")
    require(text(root, "rev-list", "--parents", "-n", "1", APPLICATION73_MIGRATION).split()
                == [APPLICATION73_MIGRATION, APPLICATION73_BASE]
            and text(root, "rev-parse", APPLICATION73_BASE + "^{tree}") == APPLICATION73_BASE_TREE
            and text(root, "rev-parse", APPLICATION73_BASE + ":Vendor") == APPLICATION73_BASE_VENDOR_TREE
            and gate["source_is_ancestor"](root, APPLICATION73_MIGRATION, source)
            and gate["source_is_ancestor"](root, source, head)
            and all(text(root, "rev-parse", rev + ":Vendor") == APPLICATION73_VENDOR_TREE
                    for rev in (APPLICATION73_MIGRATION, source, head)),
            "Current73ff source selection differs from its exact original migration")
    return {"reference": dict(APPLICATION73_REFERENCE),
        "hanlin_source": APPLICATION73_SDK, "hanlin_source_mode": "application-v1",
        "profile_input_paths": [APPLICATION73_REVIEW_PATH,
            review["application"]["verifier"]["path"], review["application"]["contract"]["path"],
            review["host_ignore"]["path"], gate["NOTEBOOK7162_REVIEW_PATH"],
            gate["NOTEBOOK7162_INVENTORY_PATH"]]}


def verify_application73_tree(root, source, head, review, prior, gate, system):
    require, text = gate["require"], gate["text"]
    legacy = load_application_review(root, APPLICATION_REFERENCE, gate)
    base, migration = APPLICATION73_BASE, APPLICATION73_MIGRATION
    # Genuine historical Git ancestry remains mandatory. Its physical Notebook
    # result is not reused: current7162 is inspected separately below.
    require(text(root, "rev-list", "--parents", "-n", "1", migration).split() == [migration, base]
            and text(root, "rev-parse", base + "^{tree}") == APPLICATION73_BASE_TREE
            and text(root, "rev-list", "--parents", "-n", "1", APPLICATION_MIGRATION).split()
                == [APPLICATION_MIGRATION, legacy["migration_parent"]]
            and text(root, "rev-list", "--parents", "-n", "1", legacy["migration_parent"]).split()
                == [legacy["migration_parent"], APPLICATION_BASE]
            and gate["source_is_ancestor"](root, system["REVIEW_SOURCE"], F14_SOURCE)
            and gate["source_is_ancestor"](root, gate["NOTEBOOK_REVIEW_SOURCE"], DONOR_SOURCE)
            and gate["source_is_ancestor"](root, F14_SOURCE, APPLICATION_BASE)
            and gate["source_is_ancestor"](root, DONOR_SOURCE, APPLICATION_BASE)
            and gate["source_is_ancestor"](root, APPLICATION_MIGRATION, base)
            and gate["source_is_ancestor"](root, "7c3e0d531d04b547cf6f5669f76b1b225bb4f4c6", base)
            and gate["source_is_ancestor"](root, migration, source)
            and gate["source_is_ancestor"](root, source, head),
            "Current73ff migration lost its genuine historical or frozen-base ancestry")
    require(text(root, "rev-parse", APPLICATION_BASE + ":Vendor") == VENDOR_TREE
            and text(root, "rev-parse", F14_SOURCE + ":Vendor") == F14_VENDOR_TREE
            and text(root, "rev-parse", APPLICATION_MIGRATION + ":Vendor") == APPLICATION_VENDOR_TREE
            and text(root, "rev-parse", base + ":Vendor") == APPLICATION73_BASE_VENDOR_TREE
            and all(text(root, "rev-parse", rev + ":Vendor") == APPLICATION73_VENDOR_TREE
                    for rev in (migration, source, head)),
            "Current73ff original Vendor snapshot changed")
    raw = gate["git"](root, "cat-file", "tree", VENDOR_TREE)
    original_raw = gate["_without_notebook_gitlink"](raw)
    require(original_raw == gate["git"](root, "cat-file", "tree", F14_VENDOR_TREE)
            and hashlib.sha1(b"tree " + str(len(original_raw)).encode() + b"\0" + original_raw).hexdigest()
                == F14_VENDOR_TREE, "Historical original Notebook addition changed")
    f14 = gate["vendor_entries"](root, F14_SOURCE)
    legacy_base = gate["vendor_entries"](root, APPLICATION_BASE)
    legacy_current = gate["vendor_entries"](root, APPLICATION_MIGRATION)
    notebook_path = gate["NOTEBOOK_GITLINK"]
    require(legacy_base.get(notebook_path) == {key: prior["gitlink"][key] for key in ("mode", "kind", "object")}
            and {path: entry for path, entry in legacy_base.items() if path != notebook_path} == f14
            and prior["preserved_f14_inventory"] == {"entries": len(f14), "sha256": gate["canonical"](f14)},
            "Historical f14/Notebook source inventory changed")
    old_change = legacy["gitlink_transition"]
    legacy_preserved = {p: e for p, e in legacy_base.items() if p != old_change["path"]}
    require(legacy_base.get(old_change["path"]) == old_change["before"]
            and legacy_current.get(old_change["path"]) == old_change["after"]
            and {p: e for p, e in legacy_current.items() if p != old_change["path"]} == legacy_preserved
            and legacy["preserved_inventory"] == {"entries": len(legacy_preserved), "sha256": gate["canonical"](legacy_preserved)},
            "Historical99 original Vendor transition changed")
    previous = gate["vendor_entries"](root, base)
    notebook_change = review["base_notebook_transition"]
    require(notebook_change["path"] == notebook_path
            and legacy_current.get(notebook_path) == notebook_change["before"]
            and previous.get(notebook_path) == notebook_change["after"]
            and notebook_change["before"] == {"mode": "160000", "kind": "commit", "object": gate["NOTEBOOK_PIN"]}
            and notebook_change["after"] == {"mode": "160000", "kind": "commit", "object": gate["NOTEBOOK7162_PIN"]}
            and {p: e for p, e in legacy_current.items() if p != notebook_path}
                == {p: e for p, e in previous.items() if p != notebook_path},
            "Frozen55c changes a Vendor leaf outside the exact original Notebook intake")
    current = gate["vendor_entries"](root, source)
    change = review["gitlink_transition"]
    preserved = {p: e for p, e in previous.items() if p != "Vendor/HanlinSDK"}
    require(change["path"] == "Vendor/HanlinSDK"
            and change["before"] == {"mode": "160000", "kind": "commit", "object": legacy["application"]["revision"]}
            and change["after"] == {"mode": "160000", "kind": "commit", "object": APPLICATION73_SDK}
            and previous.get(change["path"]) == change["before"]
            and current.get(change["path"]) == change["after"]
            and {p: e for p, e in current.items() if p != change["path"]} == preserved
            and review["preserved_inventory"] == {"entries": len(preserved), "sha256": gate["canonical"](preserved)},
            "Current73ff changes a Vendor leaf outside its exact Hanlin gitlink")
    ignore = review["host_ignore"]
    ignore_raw = gate["committed_bytes"](root, ignore["path"])
    require(len(ignore_raw) == ignore["bytes"] and gate["sha"](ignore_raw) == ignore["sha256"]
            and all(text(root, "rev-parse", rev + ":" + ignore["path"]) == ignore["git_blob"]
                    for rev in (base, migration, source, head)), "Original73ff host ignore binding changed")
    historical_notebook = gate["load_notebook_vendor_review"](root, {
        "manifest": gate["NOTEBOOK_REVIEW_PATH"], "sha256": gate["NOTEBOOK_REVIEW_SHA256"]})
    gitmodules_sha256 = gate["verify_notebook_gitmodules"](root, source, head, historical_notebook)
    notebook = gate["load_notebook7162_source_review"](root, review["notebook_source_review"])
    physical = gate["_verify_regular_git_files"](root, {
        p: e for p, e in current.items() if e["kind"] == "blob"})
    require(not text(root, "diff", "--name-only", "--ignore-submodules=all", "HEAD", "--", "Vendor", ".gitmodules")
            and not text(root, "ls-files", "--others", "--exclude-standard", "--", "Vendor", ".gitmodules"),
            "Current73ff Vendor source contains unreviewed working inputs")
    return physical, notebook, gitmodules_sha256


def verify_application73_vendor(root, source, reference, gate, system):
    root = Path(root).resolve(strict=True)
    head = gate["text"](root, "rev-parse", "HEAD")
    require_application73_reference(root, source, reference, gate)
    review = load_application73_review(root, reference, gate)
    prior = load_review(root, review["prior_review"], gate, system)
    physical, notebook, gitmodules_sha256 = verify_application73_tree(root, source, head, review, prior, gate, system)
    scopes = verify_zayit_transition(root, source, prior, gate, system)
    notebook_sdk = gate["verify_notebook7162_sdk_checkout"](root, notebook)
    predecessor = replay_original_system(root, gate, system)
    observed, marker_sha256 = original_application_observation(root, review, gate)
    host_status = application_host_status(root, gate)
    gate["require"](gate["text"](root, "rev-parse", "HEAD") == head,
                    "Current73ff host changed during admission")
    return {
        "scope": review["scope"], "manifest": APPLICATION73_REVIEW_PATH,
        "manifest_sha256": APPLICATION73_REVIEW_SHA256, "application_source_sha": source,
        "observed_head": head, "vendor_tree": APPLICATION73_VENDOR_TREE,
        "components": {**prior["components"], "notebook_source_intake": "7c3e0d531d04b547cf6f5669f76b1b225bb4f4c6",
            "consumer_base": APPLICATION73_BASE, "hanlin_migration": APPLICATION73_MIGRATION},
        "physical_source_sha256": physical, "gitmodules_sha256": gitmodules_sha256,
        "original_notebook_sdk": notebook_sdk, "producer_scopes": scopes,
        "build_inputs": predecessor["build_inputs"], "consumer_inputs": predecessor["consumer_inputs"],
        "historical_predecessor": predecessor, "reviewed_zayit_source_transition": prior["zayit_transition"],
        "original_hanlin_application": observed, "original_hanlin_marker_sha256": marker_sha256,
        "hanlin_source_mode": "application-v1", "host_status": host_status,
        "compiled_producer_admission": review["compiled_producer_admission"],
        "native_qualified": False, "new_app_build_required": True, "new_metro_bundle_required": True,
    }


def verify_application73_host_status(root, previous, gate):
    root = Path(root).resolve(strict=True)
    require, text = gate["require"], gate["text"]
    review = load_application73_review(root, {
        "manifest": previous.get("manifest"), "sha256": previous.get("manifest_sha256")}, gate)
    head = text(root, "rev-parse", "HEAD")
    require(previous.get("scope") == review["scope"] and previous.get("native_qualified") is False
            and previous.get("vendor_tree") == APPLICATION73_VENDOR_TREE
            and previous.get("hanlin_source_mode") == "application-v1"
            and previous.get("observed_head") == head
            and gate["source_is_ancestor"](root, APPLICATION73_MIGRATION, previous["application_source_sha"])
            and gate["source_is_ancestor"](root, previous["application_source_sha"], head)
            and text(root, "rev-parse", head + ":Vendor") == APPLICATION73_VENDOR_TREE,
            "Current73ff recheck lost its exact host/source identity")
    notebook = gate["load_notebook7162_source_review"](root, review["notebook_source_review"])
    require(gate["verify_notebook7162_sdk_checkout"](root, notebook) == previous.get("original_notebook_sdk"),
            "Current Notebook7162 physical source drifted after admission")
    observed, marker_sha256 = original_application_observation(root, review, gate)
    require(observed == previous.get("original_hanlin_application")
            and marker_sha256 == previous.get("original_hanlin_marker_sha256"),
            "Current73ff original installation or marker drifted after admission")
    host_status = application_host_status(root, gate)
    require(type(previous.get("host_status")) is str and host_status == previous["host_status"]
            and text(root, "rev-parse", "HEAD") == head,
            "Current73ff host changed after inspection")
    return host_status
