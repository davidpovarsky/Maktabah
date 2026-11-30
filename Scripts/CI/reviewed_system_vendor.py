"""Exact R2 Vendor intake layered over the unchanged historical source gates.

The historical verifier executes in a small, real, detached Git snapshot of
the prior bound product. Current source and all current Vendor files are then
verified independently. Neither stage grants native or runtime acceptance.
"""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

REVIEW_PATH = "Scripts/CI/reviewed-system-vendor.inputs.json"
REVIEW_SHA256 = "8b98c1c363b7e4baf1d0676bd6f6de41345232d15ef2fb554fe357679694af07"
REVIEW_SOURCE = "33f8fdfec4e1a61d828b674881d83f3b7ca16739"
NATIVE_SOURCE = "a23a45e8bf74323b8e7c48824976d65f08faeae5"
PREVIOUS_SOURCE = "5abf96f6ea7c9961bfe807d140cafffdfd9b1eb4"
REVIEW_TREE = "30c26c027b258b5ef913d5a97e37459716e48fe9"
MODULE_PATH = "Scripts/CI/reviewed_system_vendor.py"
REFERENCE = {"manifest": REVIEW_PATH, "sha256": REVIEW_SHA256}
PREFIX = "Vendor/SefariaMobile/Integration/"
JS_PATHS = [PREFIX + "JS/" + name for name in (
    "ChavrusaOriginalTextReadControls.js", "ChavrusaRoot.js",
    "ChavrusaStoragePaths.js", "ChavrusaVisibleSemanticTargets.js",
    "ChavrusaVisibleSurface.js", "ChavrusaVisibleSurfaceRegistry.js",
    "chavrusaRPCFacade.js")]
NATIVE_PATHS = [PREFIX + "iOS/ChavrusaSefariaBridgeModule." + suffix
                for suffix in ("m", "swift")]
BUILD_TIME_PATHS = [PREFIX + name for name in (
    "Patches/native-extension-auth-v1.json",
    "Patches/native-extension-compatibility-v2.json",
    "Patches/original-native-auth-extension-v1.patch",
    "Patches/original-native-extension-helpers-v2.patch",
    "Patches/original-storage-paths-v1.json",
    "Patches/original-storage-paths-v1.patch",
    "Transformers/embedded-transformer.js",
    "Transformers/original-storage-patch.js",
    "metro.config.embedded.js")]
SUPPORT_PATHS = [PREFIX + "JS/mocks/firebase-" + name + ".js"
                 for name in ("analytics", "app", "crashlytics", "remote-config")]
SUPPORT_PATHS += [PREFIX + "index.embedded.js"]
CONSUMERS = {"javascript": JS_PATHS, "native": NATIVE_PATHS,
             "build_time": BUILD_TIME_PATHS, "support": SUPPORT_PATHS}


def requires_system_vendor(root, source, gate):
    ancestor = gate["source_is_ancestor"]
    return (ancestor(root, REVIEW_SOURCE, source)
            or ancestor(root, REVIEW_SOURCE, gate["text"](root, "rev-parse", "HEAD")))


def consumer_paths(review, gate):
    gate["require"](review.get("manifest") == REVIEW_PATH
                    and review.get("manifest_sha256") == REVIEW_SHA256
                    and review.get("consumer_inputs") == CONSUMERS,
                    "Unpinned system Vendor consumer plan")
    return list(JS_PATHS), list(NATIVE_PATHS)


def additional_consumer_paths(review, gate):
    consumer_paths(review, gate)
    return {"build_time_source_paths": list(BUILD_TIME_PATHS),
            "support_source_paths": list(SUPPORT_PATHS)}


def load_review(root, reference, gate):
    require = gate["require"]
    require(reference == REFERENCE,
            "Missing exact R2 Vendor contract; a historical declaration cannot admit this checkout")
    raw = gate["committed_bytes"](root, REVIEW_PATH)
    require(gate["sha"](raw) == REVIEW_SHA256, "R2 Vendor contract changed")
    value = gate["strict_json"](raw)
    require(set(value) == {
        "schema", "scope", "native_qualified", "reviewed_product_source",
        "native_product_source", "previous_source", "historical_source",
        "integration_base", "vendor_tree", "previous_vendor_tree",
        "previous_review", "historical_contracts", "historical_proofs",
        "entries", "preserved_inventory", "producer_scopes", "consumer_inputs",
        "build_inputs", "build_input_transition", "historical_fixture",
        "historical_evidence"}, "Unexpected R2 Vendor contract field")
    require(value["schema"] == "otzaria.reviewed-system-vendor-source/1"
            and value["scope"] == "EXACT_DOWNSTREAM_SOURCE_IDENTITY_AND_PRODUCER_ATTRIBUTION_ONLY"
            and value["native_qualified"] is False
            and value["reviewed_product_source"] == REVIEW_SOURCE
            and value["native_product_source"] == NATIVE_SOURCE
            and value["previous_source"] == PREVIOUS_SOURCE
            and value["historical_source"] == gate["HISTORICAL_SOURCE"]
            and value["integration_base"] == gate["INTEGRATION_BASE"]
            and value["vendor_tree"] == REVIEW_TREE
            and value["previous_vendor_tree"] == gate["HANLIN_REVIEW_TREE"]
            and value["consumer_inputs"] == CONSUMERS,
            "Unexpected exact R2 source declaration")
    return value


def replay_original_predecessor(root, review, gate):
    """Run the original verifier unchanged on actual prior canonical Git bytes."""
    require = gate["require"]
    prior = {"manifest": gate["HANLIN_REVIEW_PATH"], "sha256": gate["HANLIN_REVIEW_SHA256"]}
    require(review["previous_review"] == {
        **prior, "reviewed_source": gate["HANLIN_REVIEW_SOURCE"],
        "snapshot_source": PREVIOUS_SOURCE, "vendor_tree": gate["HANLIN_REVIEW_TREE"]},
        "Prior Hanlin snapshot was relabelled")
    names = [gate["VENDOR_REVIEW_PATH"], gate["SEMANTIC_REVIEW_PATH"],
             gate["HANLIN_REVIEW_PATH"]]
    original = {}
    for row in review["historical_contracts"]:
        path = row["path"]
        require(path in names
                and gate["source_object"](root, PREVIOUS_SOURCE, path) == row["object"]
                and gate["source_object"](root, "HEAD", path) == row["object"],
                "Historical contract object changed")
        raw = gate["committed_bytes"](root, path)
        require(gate["sha"](raw) == row["sha256"], "Historical contract bytes changed")
        original[path] = raw
    require(list(original) == names, "Historical contract set or order changed")
    old = gate["strict_json"](original[gate["HANLIN_REVIEW_PATH"]])
    require(review["historical_proofs"] == old["hanlin_review"]
            and review["historical_fixture"] == old["legacy_input_fixture"]
            and review["historical_evidence"] == old["evidence"],
            "Historical proof or fixture was replaced")
    for row in review["historical_proofs"]:
        require(gate["source_object"](root, PREVIOUS_SOURCE, row["path"]) == row["object"]
                and gate["source_object"](root, "HEAD", row["path"]) == row["object"],
                "Retained original Hanlin proof changed")
    objects = gate["text"](root, "rev-parse", "--path-format=absolute", "--git-path", "objects")
    require(Path(objects).is_absolute() and "\n" not in objects and "\r" not in objects,
            "Invalid original Git object directory")
    entries = gate["vendor_entries"](root, PREVIOUS_SOURCE)
    with tempfile.TemporaryDirectory(prefix="maktabah-prior-vendor-") as directory:
        snapshot = Path(directory).resolve()
        env = dict(os.environ, GIT_ATTR_NOSYSTEM="1")
        def run(*args):
            return subprocess.check_output(["git", *args], cwd=snapshot, env=env, timeout=90)
        run("init", "-q")
        (snapshot / ".git/objects/info/alternates").write_bytes((objects + "\n").encode("utf-8"))
        run("config", "core.autocrlf", "false")
        run("config", "core.hooksPath", str(snapshot / ".empty-hooks"))
        run("read-tree", PREVIOUS_SOURCE)
        run("update-ref", "HEAD", PREVIOUS_SOURCE)
        for path, entry in entries.items():
            target = snapshot / path
            if entry["kind"] == "commit":
                target.mkdir(parents=True, exist_ok=True)
                continue
            require(entry["mode"] == "100644", "Unexpected original Vendor file mode")
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(gate["git"](root, "show", PREVIOUS_SOURCE + ":" + path))
        for path, raw in original.items():
            target = snapshot / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(raw)
        result = gate["verify_hanlin_vendor"](snapshot, PREVIOUS_SOURCE, prior)
        require(run("rev-parse", "HEAD").decode().strip() == PREVIOUS_SOURCE
                and result["vendor_tree"] == gate["HANLIN_REVIEW_TREE"]
                and result["native_qualified"] is False,
                "Original predecessor replay did not verify its actual source")
    return old, {"source": PREVIOUS_SOURCE, "vendor_tree": result["vendor_tree"],
                 "manifest": result["manifest"], "manifest_sha256": result["manifest_sha256"],
                 "method": "UNCHANGED_ORIGINAL_VERIFIER_ON_ISOLATED_CANONICAL_GIT_SNAPSHOT",
                 "native_qualified": False}


def verify_system_vendor(root, source, reference, gate):
    root = Path(root).resolve(strict=True)
    require, text = gate["require"], gate["text"]
    head = text(root, "rev-parse", "HEAD")
    review = load_review(root, reference, gate)
    require(gate["source_is_ancestor"](root, PREVIOUS_SOURCE, NATIVE_SOURCE)
            and gate["source_is_ancestor"](root, NATIVE_SOURCE, REVIEW_SOURCE)
            and gate["source_is_ancestor"](root, REVIEW_SOURCE, source)
            and gate["source_is_ancestor"](root, source, head),
            "Exact prior/R2 product/current source ancestry differs")
    require(text(root, "rev-parse", REVIEW_SOURCE + ":Vendor") == REVIEW_TREE
            and text(root, "rev-parse", source + ":Vendor") == REVIEW_TREE
            and text(root, "rev-parse", head + ":Vendor") == REVIEW_TREE,
            "Current Vendor tree differs from the exact R2 intake")
    before, after = (gate["vendor_entries"](root, revision)
                     for revision in (PREVIOUS_SOURCE, source))
    changed = sorted(p for p in before.keys() | after.keys() if before.get(p) != after.get(p))
    require(len(changed) == 18 and changed == [row["path"] for row in review["entries"]]
            and all(p.startswith(PREFIX) for p in changed),
            "Unexpected R2 Vendor addition, removal, mode or source path")
    preserved = {p: entry for p, entry in before.items() if p not in changed}
    require(review["preserved_inventory"] == {
        "previous_entries": len(before), "accepted_entries": len(after),
        "unchanged_entries": len(preserved), "sha256": gate["canonical"](preserved)}
        and len(before) == 203 and len(after) == 216 and len(preserved) == 198
        and all(after.get(p) == entry for p, entry in preserved.items()),
        "A prior Vendor input changed outside the eighteen reviewed paths")
    physical = {}
    for path, entry in after.items():
        if entry["kind"] == "commit":
            continue
        require(entry["mode"] == "100644", "Unexpected current Vendor file mode")
        raw = gate["regular_source_bytes"](root, path)
        oid = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
        require(oid == entry["object"], "Working original or reviewed Vendor bytes differ: " + path)
        physical[path] = gate["sha"](raw)
    require(len(physical) == 214
            and not text(root, "diff", "--name-only", "--ignore-submodules=all", "HEAD", "--", "Vendor")
            and not text(root, "ls-files", "--others", "--exclude-standard", "--", "Vendor"),
            "Vendor source has uncommitted content/mode or an unreviewed input")
    for row in review["entries"]:
        path = row["path"]
        require(gate["source_object"](root, PREVIOUS_SOURCE, path) == row["before"]
                and gate["source_object"](root, source, path) == row["after"]
                and gate["source_object"](root, row["component"], path) == row["after"]
                and gate["source_is_ancestor"](root, row["component"], REVIEW_SOURCE)
                and gate["vendor_patch"](root, PREVIOUS_SOURCE, source, path) == row["patch"],
                "Exact R2 source object, component or patch changed: " + path)
        require(row["component_steps"] and row["component_steps"][-1]["source"] == row["component"],
                "R2 component lineage is missing")
        for step in row["component_steps"]:
            require(text(root, "rev-parse", step["source"] + "^") == step["parent"]
                    and gate["source_is_ancestor"](root, step["source"], REVIEW_SOURCE)
                    and gate["source_object"](root, step["parent"], path) == step["before"]
                    and gate["source_object"](root, step["source"], path) == step["after"]
                    and gate["vendor_patch"](root, step["parent"], step["source"], path) == step["patch"],
                    "Actual R2 intake lineage differs: " + path)
    old, predecessor = replay_original_predecessor(root, review, gate)
    require(review["producer_scopes"]["zayit"] == old["producer_scopes"]["zayit"],
            "R2 intake relabelled the original compiled engine")
    for name, scope in review["producer_scopes"].items():
        require(scope["producer"] == old["producer_scopes"][name]["producer"]
                and scope["producer_tree"] == old["producer_scopes"][name]["producer_tree"],
                "R2 intake changed an original producer")
    scopes = {name: gate["verify_vendor_scope"](root, source, scope)
              for name, scope in review["producer_scopes"].items()}
    require(set(scopes) == {"zayit", "sefaria"}, "Wrong original producer scopes")
    binding, prior_binding = review["build_inputs"], old["build_inputs"]
    baseline = prior_binding["baseline_common"]
    prior_common = dict(baseline, embedded_js_overlay_paths=gate["SEMANTIC_JS_PATHS"])
    current_common = dict(baseline, embedded_js_overlay_paths=JS_PATHS)
    require(binding == dict(prior_binding, after=JS_PATHS,
                            accepted_canonical_sha256=gate["canonical"](current_common))
            and review["build_input_transition"] == {
                "single_reviewed_field": "embedded_js_overlay_paths",
                "before": gate["SEMANTIC_JS_PATHS"], "after": JS_PATHS,
                "before_common_sha256": gate["canonical"](prior_common),
                "after_common_sha256": gate["canonical"](current_common)},
            "R2 changed another engine, artifact, resource or dependency input")
    require(all(path in physical for group in CONSUMERS.values() for path in group),
            "A consumed original JS, native or build-time source was omitted")
    require(text(root, "rev-parse", "HEAD") == head, "Checkout changed during R2 admission")
    return {"scope": review["scope"], "manifest": REVIEW_PATH,
            "manifest_sha256": REVIEW_SHA256, "reviewed_product_source": REVIEW_SOURCE,
            "application_source_sha": source, "vendor_tree": REVIEW_TREE,
            "reviewed_vendor_changes": 18, "preserved_historical_vendor_entries": 198,
            "physical_source_sha256": physical, "consumer_inputs": CONSUMERS,
            "producer_scopes": scopes, "build_inputs": binding,
            "previous_review": review["previous_review"],
            "source_transition": review["build_input_transition"],
            "historical_source_replay": predecessor,
            "hanlin_consumer_revision": gate["HANLIN_CONSUMER_PIN"],
            "native_qualified": False, "new_app_build_required": True,
            "new_metro_bundle_required": True}


def verify_system_build_inputs(before, after, review, gate):
    consumer_paths(review, gate)
    common = lambda value: {key: item for key, item in value.items()
                            if key not in gate["BINDING_FIELDS"]}
    baseline, binding = common(before), review["build_inputs"]
    expected = dict(baseline, embedded_js_overlay_paths=JS_PATHS)
    gate["require"](baseline == binding["baseline_common"]
                    and gate["canonical"](baseline) == binding["baseline_canonical_sha256"]
                    and baseline["embedded_js_overlay_paths"] == binding["before"]
                    and binding["after"] == JS_PATHS
                    and common(after) == expected
                    and gate["canonical"](expected) == binding["accepted_canonical_sha256"],
                    "Unreviewed R2 engine, resource, artifact or build input")
    return {"field": "embedded_js_overlay_paths", "before": binding["before"], "after": list(JS_PATHS),
            "historical_common_sha256": binding["baseline_canonical_sha256"],
            "current_common_sha256": binding["accepted_canonical_sha256"]}
