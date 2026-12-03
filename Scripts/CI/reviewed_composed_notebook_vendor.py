"""Closed source-only composition of original System/Zayit and Notebook inputs.

The old public gates retain their old tree predicates. This route admits only
the reviewed f14 leaves plus the original Notebook gitlink, and replays the
unchanged System gate on its actual historical source. It grants no compiled
producer, SDK, application, UI or release acceptance.
"""
import hashlib
import os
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
