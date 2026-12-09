"""Closed current native15 source transition using unchanged original verifiers.

Historical source is checked at its authentic Git snapshot. Current native
installation is checked by the original selected15 reader. Neither observation
confers application runtime, signing, Release or TestFlight acceptance.
"""
import os
from functools import wraps
from pathlib import Path
import runpy
import subprocess
import tempfile

MODULE_PATH = "Scripts/CI/reviewed_current_native15_vendor.py"
REVIEW_PATH = "Scripts/CI/reviewed-current-native15-vendor.inputs.json"
REVIEW_SHA256 = "3c919a8bbe465a78fd8cdd930ad9cd08d5018d8f513915ac915a222eb5025885"
REFERENCE = {"manifest": REVIEW_PATH, "sha256": REVIEW_SHA256}
SCHEMA = "otzaria.reviewed-current-native15-vendor-source/1"
SCOPE = "EXACT_ORIGINAL_NATIVE15_AND_SEFARIA_COHORT_SOURCE_TRANSITION_ONLY"
SOURCE = "290fdd755bd53ff104da1db6d6ba2b0e5177f108"
BASE = "d95ce32d90df163474f9e4c2a3fed22ef57e2242"
TREE = "7da671708ff77986e5924bcea7f22caf08264644"
SELECTION = "package-graph-sdk15-v1"
CONTRACT_PATH = "Scripts/CI/hanlin-application-sdk15.inputs.json"
CONTRACT_SHA256 = "c5fed3fce2c0f3b5c2beda6aade8bac7eb53d0d88b99673be374d94e28834220"
PROOF_PATH = "docs/hq-integration/20261208-native15-source/INSTALL-INVENTORY.json"
PROOF_SHA256 = "b3116d574ad6344fae391006c625f847a088c512a613b14219be8510f6020085"
PENDING = "PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE"
TRANSITION_PATHS = [
    "Vendor/HanlinSDK",
    "Vendor/SefariaMobile/Integration/JS/ChavrusaRoot.js",
    "Vendor/SefariaMobile/Integration/JS/ChavrusaVisibleSurfaceRegistry.js",
    "Vendor/SefariaMobile/Integration/Patches/native-extension-auth-v1.json",
    "Vendor/SefariaMobile/Integration/Patches/native-extension-compatibility-expo58-host-v3.json",
    "Vendor/SefariaMobile/Integration/Patches/original-storage-paths-v1.json",
    "Vendor/SefariaMobile/Integration/Transformers/original-storage-patch.js",
    "Vendor/SefariaMobile/Upstream",
]

SEFARIA_PATH = "Vendor/SefariaMobile/Upstream"
SEFARIA_BEFORE = "2fd173a5a3bd32d94a9ba1222e4e32a37f6bd23c"
SEFARIA_AFTER = "cb649ccd31a1a61a1ee30cb82dafaad3e42aa96f"
SEFARIA_RESOURCE_PROOF = "docs/hq-integration/20261208-current-sefaria-build/RESOURCE-OBSERVATION.json"
SEFARIA_RESOURCE_PROOF_SHA256 = "1923d11c8460f92b2c1e9c8c7c9a263fbc93f3276dff6b541787207ffe8b1786"
SEFARIA_PREPARER = "Scripts/CI/prepare-current-sefaria-source.py"
SEFARIA_PREPARER_INPUTS = "Scripts/CI/current-sefaria-source-preparer.inputs.json"


NATIVE_TEST_PATH = "Vendor/SefariaNativeTests/LegacyIdentityRegistryTests.swift"
NATIVE_TEST_DONOR = "6327b2f9299471148e05b150fd70f8dfea523a0a"
NATIVE_TEST_COMPONENT = "6327b2f9299471148e05b150fd70f8dfea523a0a"
NATIVE_TEST_TREE = "a77571dbbdb24b9fb2ca0856e0e8f1e3f0325888"
NATIVE_TEST_BEFORE = {"kind": "blob", "mode": "100644",
                      "object": "3cfb2d5297ac054381b8ad7d3e7dcb1e863ab1e3"}
NATIVE_TEST_AFTER = {"kind": "blob", "mode": "100644",
                     "object": "6d5df54ecd3a9bfebd974b6a61c20eef2bb37f1a"}
NATIVE_TEST_BEFORE_SHA256 = "c96ad9dfb9ea4edae8d92b2101f755ba817ae4f1a2dc4b4ab3f0222559949827"
NATIVE_TEST_AFTER_SHA256 = "54d8a16435d3829b0571b860e6a794779b2d17a21ddd146e110a85aff65a61b0"


def native_test_review():
    return {
        "scope": "EXACT_LEGACY_IDENTITY_TEST_THROWING_API_TRANSITION_ONLY",
        "path": NATIVE_TEST_PATH, "original_component": NATIVE_TEST_DONOR,
        "application_component": NATIVE_TEST_COMPONENT,
        "before": dict(NATIVE_TEST_BEFORE), "after": dict(NATIVE_TEST_AFTER),
        "before_sha256": NATIVE_TEST_BEFORE_SHA256,
        "after_sha256": NATIVE_TEST_AFTER_SHA256,
        "before_vendor_tree": TREE, "after_vendor_tree": NATIVE_TEST_TREE,
        "assertions_preserved": 16, "inverse_sha256": NATIVE_TEST_BEFORE_SHA256,
        "native_acceptance": False,
    }


def verify_native_test_transition(root, source, head, gate):
    """Admit only the reviewed test API adaptation; retain the original review."""
    if sanitizer_source_module()["active"](root, source, gate):
        sanitizer_source_module()["verify_current_vendor"](root, source, head, gate)
        return native_test_review()
    require, text = gate["require"], gate["text"]
    trees = [text(root, "rev-parse", revision + ":Vendor")
             for revision in (source, head)]
    if trees == [TREE, TREE]:
        return None
    require(trees == [NATIVE_TEST_TREE, NATIVE_TEST_TREE]
            and gate["source_is_ancestor"](root, SOURCE, NATIVE_TEST_COMPONENT)
            and all(gate["source_is_ancestor"](root, NATIVE_TEST_COMPONENT, revision)
                    for revision in (source, head))
            and text(root, "rev-parse", NATIVE_TEST_COMPONENT + "^:Vendor") == TREE
            and text(root, "rev-parse", NATIVE_TEST_COMPONENT + ":Vendor") == NATIVE_TEST_TREE
            and text(root, "rev-parse", NATIVE_TEST_DONOR + "^:Vendor") == TREE
            and text(root, "rev-parse", NATIVE_TEST_DONOR + ":Vendor") == NATIVE_TEST_TREE,
            "Unreviewed native test Vendor tree or application component ancestry")
    before_object = dict(NATIVE_TEST_BEFORE, bytes=4085, sha256=NATIVE_TEST_BEFORE_SHA256)
    after_object = dict(NATIVE_TEST_AFTER, bytes=4131, sha256=NATIVE_TEST_AFTER_SHA256)
    require(all(gate["source_object"](root, revision, NATIVE_TEST_PATH) == before_object
                for revision in (SOURCE, NATIVE_TEST_DONOR + "^", NATIVE_TEST_COMPONENT + "^"))
            and all(gate["source_object"](root, revision, NATIVE_TEST_PATH) == after_object
                    for revision in (NATIVE_TEST_DONOR, NATIVE_TEST_COMPONENT, source, head)),
            "Native test transition differs from its exact original Git leaf")
    before = gate["git"](root, "show", NATIVE_TEST_DONOR + "^:" + NATIVE_TEST_PATH)
    after = gate["git"](root, "show", NATIVE_TEST_DONOR + ":" + NATIVE_TEST_PATH)
    require(gate["sha"](before) == NATIVE_TEST_BEFORE_SHA256
            and gate["sha"](after) == NATIVE_TEST_AFTER_SHA256
            and before.count(b"try expect(") == after.count(b"try expect(") == 16,
            "Native test source or original assertion inventory changed")
    replacements = [
        (b"    let firstIDs = locators.map(registry.id(for:))\n",
         b"    let firstIDs = try locators.map(registry.id(for:))\n"),
        (b"    try expect(locators.map(reloaded.id(for:)) == firstIDs,",
         b"    let reloadedIDs = try locators.map(reloaded.id(for:))\n"
         b"    try expect(reloadedIDs == firstIDs,"),
        (b"    let tocSurrogateID = registry.id(",
         b"    let tocSurrogateID = try registry.id("),
    ]
    forward, inverse = before, after
    for old, new in replacements:
        require(forward.count(old) == 1 and inverse.count(new) == 1,
                "Native test API adaptation anchor is missing or ambiguous")
        forward = forward.replace(old, new, 1)
        inverse = inverse.replace(new, old, 1)
    require(forward == after and inverse == before,
            "Native test changed outside its three throwing API adaptations")
    return native_test_review()


def observation_vendor_tree(observation, gate):
    """Authenticate the source-only transition carried to original consumers."""
    if "sanitizer_source_transition" in observation.get("sefaria_build_source", {}):
        return sanitizer_source_module()["observation_vendor_tree"](observation, gate)
    tree = observation.get("vendor_tree")
    transition = observation.get("native_test_api_transition")
    gate["require"](
        (tree == TREE and transition is None)
        or (tree == NATIVE_TEST_TREE and transition == native_test_review()),
        "Unpinned native test source transition in the current consumer plan")
    return tree


def required(root, source, gate):
    return gate["source_is_ancestor"](root, SOURCE, gate["text"](root, "rev-parse", "HEAD"))


def load_review(root, reference, gate):
    require = gate["require"]
    require(reference == REFERENCE, "Missing exact current native15 source review")
    raw = gate["committed_bytes"](root, REVIEW_PATH)
    require(gate["sha"](raw) == REVIEW_SHA256, "Current native15 review changed")
    review = gate["strict_json"](raw)
    require(set(review) == {
        "schema", "scope", "source", "base_source", "base_vendor_tree", "vendor_tree",
        "prior_review", "transitions", "preserved_inventory", "producer_scopes",
        "application", "original_helpers", "installation_proof", "native_qualified",
        "native_acceptance", "compiled_producer_admission"},
        "Unexpected current native15 source review fields")
    require(review["schema"] == SCHEMA and review["scope"] == SCOPE
            and review["source"] == SOURCE and review["base_source"] == BASE
            and review["vendor_tree"] == TREE and review["native_qualified"] is False
            and review["native_acceptance"] == "NOT_CLAIMED"
            and review["compiled_producer_admission"] == PENDING
            and [row["path"] for row in review["transitions"]] == TRANSITION_PATHS
            and review["installation_proof"] == {"path": PROOF_PATH, "sha256": PROOF_SHA256}
            and review["application"]["contract"] == {
                "path": CONTRACT_PATH, "sha256": CONTRACT_SHA256}
            and review["application"]["application_contract"] == SELECTION
            and review["application"]["native_acceptance"] is False
            and review["application"]["original_app_admission"] is False,
            "Unpinned native15 source or acceptance scope")
    for name, digest in review["original_helpers"].items():
        original = gate["git"](root, "show", BASE + ":" + name)
        require(gate["sha"](original) == digest
                and gate["committed_bytes"](root, name) == original,
                "Original source verifier changed: " + name)
    require(gate["sha"](gate["committed_bytes"](root, CONTRACT_PATH)) == CONTRACT_SHA256
            and gate["sha"](gate["committed_bytes"](root, PROOF_PATH)) == PROOF_SHA256,
            "Original current application contract or physical proof changed")
    return review



def original_git_environment(function):
    """Use the original preparer's declared attribute scope, restoring the caller."""
    @wraps(function)
    def invoke(*args, **kwargs):
        previous = os.environ.get("GIT_ATTR_NOSYSTEM")
        os.environ["GIT_ATTR_NOSYSTEM"] = "1"
        try:
            return function(*args, **kwargs)
        finally:
            if previous is None:
                os.environ.pop("GIT_ATTR_NOSYSTEM", None)
            else:
                os.environ["GIT_ATTR_NOSYSTEM"] = previous
    return invoke


def materialize_original_blobs(root, gate, composed, previous, selected, overlay):
    """Hydrate only authenticated original blob records before offline replay."""
    system = gate["system_vendor_module"]()
    references = [
        (gate["VENDOR_REVIEW_PATH"], gate["VENDOR_REVIEW_SHA256"]),
        (gate["SEMANTIC_REVIEW_PATH"], gate["SEMANTIC_REVIEW_SHA256"]),
        (gate["HANLIN_REVIEW_PATH"], gate["HANLIN_REVIEW_SHA256"]),
        (gate["NOTEBOOK_REVIEW_PATH"], gate["NOTEBOOK_REVIEW_SHA256"]),
        (system["REVIEW_PATH"], system["REVIEW_SHA256"]),
        (composed["REVIEW_PATH"], composed["REVIEW_SHA256"]),
        (composed["APPLICATION_REVIEW_PATH"], composed["APPLICATION_REVIEW_SHA256"]),
        (previous["REVIEW_PATH"], previous["REVIEW_SHA256"]),
        (selected["REVIEW_PATH"], selected["REVIEW_SHA256"]),
        (overlay["REVIEW_PATH"], overlay["REVIEW_SHA256"]),
    ]
    declared = {}
    def collect_objects(value):
        if isinstance(value, dict):
            if value.get("kind") == "blob" and {"object", "bytes", "sha256"} <= value.keys():
                identity = value["object"]
                record = {"bytes": value["bytes"], "sha256": value["sha256"]}
                gate["require"](identity not in declared or declared[identity] == record,
                                "Conflicting original blob fingerprints")
                declared[identity] = record
            for nested in value.values():
                collect_objects(nested)
        elif isinstance(value, list):
            for nested in value:
                collect_objects(nested)
    def collect(value):
        if isinstance(value, dict):
            # These are host Vendor before/after leaves. Nested Notebook/Hanlin
            # repository resource objects retain their own original verifiers.
            if isinstance(value.get("path"), str) and value["path"].startswith("Vendor/"):
                for field in ("before", "after", "historical", "accepted", "component_steps"):
                    collect_objects(value.get(field))
            for nested in value.values():
                collect(nested)
        elif isinstance(value, list):
            for nested in value:
                collect(nested)
    for name, digest in references:
        raw = gate["committed_bytes"](root, name)
        gate["require"](gate["sha"](raw) == digest,
                        "Original replay input contract changed: " + name)
        collect(gate["strict_json"](raw))
    # The older selected15 helper is a separately pinned real metadata revision.
    old_review = gate["strict_json"](gate["committed_bytes"](root, overlay["REVIEW_PATH"]))
    helper = old_review["original_selected15_helper"]
    raw = gate["git"](root, "show", overlay["METADATA"] + ":" + helper["path"])
    gate["require"](gate["sha"](raw) == helper["metadata_sha256"],
                    "Original selected15 replay helper differs")
    for identity, record in sorted(declared.items()):
        raw = gate["git"](root, "cat-file", "blob", identity)
        gate["require"](len(raw) == record["bytes"] and gate["sha"](raw) == record["sha256"],
                        "Original replay blob bytes differ: " + identity)
    return {"contracts": len(references), "blobs": len(declared),
            "declared_bytes": sum(row["bytes"] for row in declared.values()),
            "inputs_sha256": gate["canonical"](declared)}


def historical_source(root, review, gate, composed, previous, selected, overlay):
    """Execute the unchanged historical overlay against its real old Git tree."""
    require, text = gate["require"], gate["text"]
    require(review["prior_review"] == overlay["REFERENCE"]
            and text(root, "rev-parse", BASE + ":Vendor") == review["base_vendor_tree"]
            and gate["source_is_ancestor"](root, BASE, SOURCE),
            "Historical overlay identity or ancestry changed")
    old_review, old_selected, prior = overlay["load_review"](
        root, overlay["REFERENCE"], gate, composed, previous, selected)
    materialized = materialize_original_blobs(root, gate, composed, previous, selected, overlay)
    names = list(dict.fromkeys([
        ".gitmodules", ".gitignore", *review["original_helpers"], overlay["REVIEW_PATH"],
        selected["REVIEW_PATH"], selected["VERIFIER_PATH"], selected["CONTRACT_PATH"],
        "Scripts/CI/hanlin-application-source.inputs.json",
        "Scripts/CI/hanlin-application-package-graph.inputs.json",
        previous["REVIEW_PATH"], composed["APPLICATION_REVIEW_PATH"],
        gate["NOTEBOOK_REVIEW_PATH"],
        *(row["path"] for row in old_selected["qualification_inputs"])]))
    retained = {}
    for name in names:
        raw = gate["git"](root, "show", BASE + ":" + name)
        if name not in (CONTRACT_PATH, ".gitmodules"):
            require(raw == gate["committed_bytes"](root, name),
                    "Retained historical source metadata changed: " + name)
        retained[name] = raw
    objects = text(root, "rev-parse", "--path-format=absolute", "--git-path", "objects")
    require(Path(objects).is_absolute() and "\n" not in objects and "\r" not in objects,
            "Invalid original Git object directory")
    with tempfile.TemporaryDirectory(prefix="maktabah-original-native15-predecessor-") as directory:
        snapshot = Path(directory).resolve()
        env = dict(os.environ, GIT_ATTR_NOSYSTEM="1", GIT_NO_LAZY_FETCH="1")
        def run(*args):
            return subprocess.check_output(["git", *args], cwd=snapshot, env=env, timeout=90)
        run("init", "-q")
        (snapshot / ".git/objects/info/alternates").write_bytes((objects + "\n").encode())
        run("config", "core.autocrlf", "false")
        run("config", "core.hooksPath", str(snapshot / ".empty-hooks"))
        run("read-tree", BASE)
        run("update-ref", "HEAD", BASE)
        for name, raw in retained.items():
            target = snapshot / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(raw)
        actual = overlay["verify_source_objects"](
            snapshot, BASE, old_review, old_selected, prior, gate, composed, previous, selected)
        require(run("rev-parse", "HEAD").decode().strip() == BASE
                and actual["observed_head"] == BASE and actual["native_qualified"] is False
                and actual["entries"] == gate["vendor_entries"](root, BASE),
                "Historical overlay replay lost original identity")
    return actual, prior, materialized


@original_git_environment
def verify_source_objects(root, source, review, gate, composed, previous, selected, overlay):
    if sanitizer_source_module()["active"](root, source, gate):
        return sanitizer_source_module()["verify_source_objects"](
            root, source, review, gate, composed, previous, selected, overlay)
    require, text = gate["require"], gate["text"]
    head = text(root, "rev-parse", "HEAD")
    require(gate["source_is_ancestor"](root, SOURCE, source)
            and gate["source_is_ancestor"](root, source, head)
            and text(root, "rev-parse", SOURCE + ":Vendor") == TREE,
            "Current native15 source ancestry or exact original Vendor tree differs")
    native_test = verify_native_test_transition(root, source, head, gate)
    old, prior, materialized = historical_source(root, review, gate, composed, previous, selected, overlay)
    before, after = old["entries"], gate["vendor_entries"](root, source)
    comparison = dict(after)
    if native_test is not None:
        comparison[NATIVE_TEST_PATH] = dict(NATIVE_TEST_BEFORE)
    changed = sorted(name for name in before.keys() | comparison.keys()
                     if before.get(name) != comparison.get(name))
    kept = {name: row for name, row in before.items() if name not in TRANSITION_PATHS}
    require(changed == TRANSITION_PATHS
            and review["preserved_inventory"] == {
                "entries": len(kept), "sha256": gate["canonical"](kept)}
            and {name: row for name, row in comparison.items()
                 if name not in TRANSITION_PATHS} == kept,
            "Original Vendor source changed outside the exact reviewed transition")
    for row in review["transitions"]:
        name = row["path"]
        require(gate["source_object"](root, BASE, name) == row["before"]
                and gate["source_object"](root, SOURCE, name) == row["after"]
                and gate["source_object"](root, source, name) == row["after"]
                and gate["source_object"](root, head, name) == row["after"]
                and gate["source_is_ancestor"](root, row["component"], SOURCE)
                and gate["source_object"](root, row["component"], name) == row["after"]
                and gate["vendor_patch"](root, BASE, SOURCE, name) == row["patch"]
                and type(row["reason"]) is str and bool(row["reason"].strip()),
                "Original current component or reviewed exact patch changed: " + name)
    for revision in (SOURCE, source, head):
        require(gate["sha"](gate["git"](root, "show", revision + ":" + CONTRACT_PATH))
                    == CONTRACT_SHA256,
                "Current original SDK contract differs at the admitted source")
    # The original Notebook and every other submodule stanza remain byte-exact.
    # The Sefaria successor source656 changed only its canonical upstream URL.
    old_modules = gate["git"](root, "show", BASE + ":.gitmodules")
    old_url = b"url = https://github.com/Sefaria/Sefaria-Mobile.git"
    new_url = b"url = https://github.com/davidpovarsky/Sefaria-Mobile.git"
    require(old_modules.count(old_url) == 1 and new_url not in old_modules,
            "Original Sefaria submodule URL is not unique")
    expected_modules = old_modules.replace(old_url, new_url)
    require(all(gate["git"](root, "show", revision + ":.gitmodules") == expected_modules
                for revision in (SOURCE, source, head))
            and gate["committed_bytes"](root, ".gitmodules") == expected_modules,
            "Current submodule declaration changed outside the exact Sefaria URL")
    gitmodules = gate["sha"](expected_modules)
    require(review["producer_scopes"]["zayit"] == prior["producer_scopes"]["zayit"]
            and set(review["producer_scopes"]) == {"zayit", "sefaria"},
            "An unrelated original producer scope changed")
    scopes = {name: gate["verify_vendor_scope"](root, source, scope)
              for name, scope in review["producer_scopes"].items()}
    return {"observed_head": head, "entries": after, "producer_scopes": scopes,
            "vendor_tree": text(root, "rev-parse", source + ":Vendor"),
            "native_test_api_transition": native_test,
            "gitmodules_sha256": gitmodules, "historical_overlay_source": {
                "source": BASE, "vendor_tree": review["base_vendor_tree"],
                "review": dict(overlay["REFERENCE"]), "native_qualified": False,
                "original_blob_materialization": materialized}}


def original_application_observation(root, review, gate, selected):
    # Execute the exact original function, including complete check=True inventory.
    observed, marker = selected["original_application_observation"](root, review, gate)
    proof = gate["strict_json"](gate["committed_bytes"](root, PROOF_PATH))
    gate["require"](marker == PROOF_SHA256 and observed == proof,
                    "Current original installed SDK differs from its authentic physical proof")
    return observed, marker


def sefaria_build_transition(root, source, review, gate):
    """Admit only the already reviewed gitlink and byte-identical resources."""
    if sanitizer_source_module()["active"](root, source, gate):
        return sanitizer_source_module()["sefaria_build_transition"](root, source, review, gate)
    require = gate["require"]
    row = next(item for item in review["transitions"] if item["path"] == SEFARIA_PATH)
    require(row["before"] == {"kind": "commit", "mode": "160000", "object": SEFARIA_BEFORE}
            and row["after"] == {"kind": "commit", "mode": "160000", "object": SEFARIA_AFTER}
            and gate["source_object"](root, source, SEFARIA_PATH) == row["after"]
            and gate["source_object"](root, "HEAD", SEFARIA_PATH) == row["after"],
            "Current Sefaria build source differs from the exact reviewed gitlink")
    raw = gate["committed_bytes"](root, SEFARIA_RESOURCE_PROOF)
    require(gate["sha"](raw) == SEFARIA_RESOURCE_PROOF_SHA256,
            "Current Sefaria resource evidence changed")
    proof = gate["strict_json"](raw)
    require(proof["schema"] == "otzaria.reviewed-current-sefaria-build-resources/1"
            and proof["historical_source"] == SEFARIA_BEFORE
            and proof["current_source"] == SEFARIA_AFTER
            and proof["review"] == REFERENCE and proof["native_acceptance"] is False
            and proof["resource_contract_changed"] is False,
            "Unexpected Sefaria resource observation scope")
    git, urls = proof["git_observation"], proof["original_url_observation"]
    require(git["source"] == urls["source"] == SEFARIA_AFTER
            and git["pass"] is True and urls["pass"] is True
            and len(git["resources"]) == len(urls["resources"]) == 7,
            "Incomplete genuine Sefaria resource observations")
    resources = {}
    for original, downloaded in zip(git["resources"], urls["resources"]):
        path = original["path"]
        require(path.startswith("ios/sources/") and path.count("/") == 2
                and path not in resources and downloaded["path"] == path
                and original["matches_original_contract"] is True
                and downloaded["pass"] is True and downloaded["http_status"] == 200
                and downloaded["size"] == original["size"]
                and downloaded["sha256"] == original["sha256"]
                and downloaded["url"] == "https://raw.githubusercontent.com/Sefaria/Sefaria-Mobile/"
                    + SEFARIA_AFTER + "/" + path,
                "Original Sefaria resource bytes or URL differ: " + path)
        resources[path.removeprefix("ios/")] = {
            "size": original["size"], "sha256": original["sha256"]}
    require(len(resources) == 7, "Duplicate original resource path")
    return {"field": "sefaria_gitlink", "before": SEFARIA_BEFORE, "after": SEFARIA_AFTER,
            "review": dict(REFERENCE),
            "resource_proof": {"path": SEFARIA_RESOURCE_PROOF,
                               "sha256": SEFARIA_RESOURCE_PROOF_SHA256},
            "resources": resources}


def verify_sefaria_build_transition(before, after, transition, gate):
    if "sanitizer_source_transition" in transition:
        return sanitizer_source_module()["verify_build_transition"](before, after, transition, gate)
    gate["require"](set(transition) == {
                "field", "before", "after", "review", "resource_proof", "resources"}
            and transition["field"] == "sefaria_gitlink"
            and transition["before"] == before.get("sefaria_gitlink") == SEFARIA_BEFORE
            and transition["after"] == after.get("sefaria_gitlink") == SEFARIA_AFTER
            and transition["review"] == REFERENCE
            and transition["resource_proof"] == {
                "path": SEFARIA_RESOURCE_PROOF, "sha256": SEFARIA_RESOURCE_PROOF_SHA256}
            and transition["resources"] == before.get("resources") == after.get("resources"),
            "Unreviewed current Sefaria source or original resource contract")
    # The unchanged original System verifier receives an explicit historical
    # comparison view for this one independently admitted source field only.
    historical_comparison = dict(after, sefaria_gitlink=SEFARIA_BEFORE)
    gate["require"]({key for key in after if after[key] != historical_comparison[key]}
                    == {"sefaria_gitlink"},
                    "Current Sefaria transition changed another field")
    return historical_comparison


def application_transition(root, source, reference, gate, composed, previous, selected):
    review = load_review(root, reference, gate)
    original = selected["application_transition"](
        root, source, selected["REFERENCE"], gate, composed, previous)
    return {"reference": dict(REFERENCE), "hanlin_source": review["application"]["revision"],
            "hanlin_source_mode": "application-v1",
            "sefaria_build_source": sefaria_build_transition(root, source, review, gate),
            "profile_input_paths": list(dict.fromkeys([
                *original["profile_input_paths"], MODULE_PATH, REVIEW_PATH, PROOF_PATH,
                "Scripts/CI/reviewed_selected15_overlay.py",
                "Scripts/CI/reviewed-selected15-overlay.inputs.json",
                "Scripts/CI/original_editor_application_ownership.py",
                "Scripts/CI/original_editor_hanlin_application_source.py",
                "Scripts/CI/original_editor_local_admission.py",
                "Scripts/CI/original_editor_split_admission.py",
                "Scripts/CI/prepare-local-original-editor-input.py",
                "Scripts/CI/local-application-sdk-ownership-review-917570b6.json",
                "Scripts/CI/original-editor-hanlin-application-source-split-debug-917570b6.inputs.json",
                "Scripts/CI/original-editor-split-debug-917570b6.inputs.json",
                "Scripts/CI/original-editor-split-debug-917570b6.provenance.json",
                "Scripts/CI/original_editor_split_release_admission.py",
                "Scripts/CI/original-editor-split-release-917570b6.provenance.json",
                "Scripts/CI/original-editor-release-device-917570b6.inputs.json",
                "Scripts/CI/original-editor-hanlin-application-source-split-release-device-917570b6.inputs.json",
                "Scripts/CI/original-editor-split-release-device-917570b6.inputs.json",
                "Scripts/CI/local-application-sdk-release-device-ownership-review-917570b6.json",
                "Scripts/CI/original-editor-split-release-simulator-917570b6.inputs.json",
                "Scripts/CI/original-editor-hanlin-application-source-split-release-simulator-917570b6.inputs.json",
                "Scripts/CI/local-application-sdk-release-simulator-ownership-review-917570b6.json",
                "Scripts/CI/runtime27-original-editor-routes.inputs.json",
                "Scripts/CI/study-layout-native.py",
                "Scripts/CI/study_layout_gate.py",
                "Scripts/CI/verify-study-layout-release-gate.py",
                "Scripts/CI/original_expo_pod_inputs.py",
                "Scripts/CI/original-expo-pods.rb",
                "Scripts/CI/original-expo-pod-projection.rb",
                "Scripts/CI/prepared_native_host_source.py",
                "Scripts/CI/prepare-system-phase-source.py", SEFARIA_PREPARER,
                *sanitizer_source_module()["profile_input_paths"](root, source, gate),
                SEFARIA_PREPARER_INPUTS, SEFARIA_RESOURCE_PROOF]))}


@original_git_environment
def verify_vendor(root, source, reference, gate, composed, system, previous, selected, overlay):
    root = Path(root).resolve(strict=True)
    review = load_review(root, reference, gate)
    identity = verify_source_objects(root, source, review, gate, composed, previous, selected, overlay)
    physical = gate["_verify_regular_git_files"](root, {
        name: row for name, row in identity["entries"].items() if row["kind"] == "blob"})
    prior, _ = previous["load_review"](root, previous["REFERENCE"], gate, composed)
    notebook = previous["verify_notebook"](root, prior, gate)
    predecessor = composed["replay_original_system"](root, gate, system)
    observed, marker = original_application_observation(root, review, gate, selected)
    status = composed["application_host_status"](root, gate)
    gate["require"](gate["text"](root, "rev-parse", "HEAD") == identity["observed_head"],
                    "Current native15 host changed during source admission")
    return {"scope": SCOPE, "manifest": REVIEW_PATH, "manifest_sha256": REVIEW_SHA256,
            "application_source_sha": source, "observed_head": identity["observed_head"],
            "vendor_tree": identity["vendor_tree"], "reviewed_product_source": SOURCE,
            **({"native_test_api_transition": identity["native_test_api_transition"]}
               if identity["native_test_api_transition"] is not None else {}),
            "physical_source_sha256": physical, "gitmodules_sha256": identity["gitmodules_sha256"],
            "original_notebook_sdk": notebook, "producer_scopes": identity["producer_scopes"],
            "build_inputs": predecessor["build_inputs"], "consumer_inputs": predecessor["consumer_inputs"],
            "historical_predecessor": predecessor,
            "historical_overlay_source": identity["historical_overlay_source"],
            "sefaria_build_source": sefaria_build_transition(root, source, review, gate),
            "original_hanlin_application": observed, "original_hanlin_marker_sha256": marker,
            "hanlin_source_mode": "application-v1", "hanlin_application_contract": SELECTION,
            "host_status": status, "compiled_producer_admission": PENDING,
            "native_qualified": False, "new_app_build_required": True,
            "new_metro_bundle_required": True}


def verify_host_status(root, observation, gate, composed, selected):
    root = Path(root).resolve(strict=True)
    review = load_review(root, {"manifest": observation.get("manifest"),
        "sha256": observation.get("manifest_sha256")}, gate)
    head = gate["text"](root, "rev-parse", "HEAD")
    native_test = verify_native_test_transition(
        root, observation["application_source_sha"], head, gate)
    tree = observation_vendor_tree(observation, gate)
    gate["require"](observation.get("scope") == SCOPE
            and observation.get("native_qualified") is False
            and observation.get("native_test_api_transition") == native_test
            and observation.get("hanlin_source_mode") == "application-v1"
            and observation.get("hanlin_application_contract") == SELECTION
            and observation.get("observed_head") == head
            and gate["source_is_ancestor"](root, SOURCE, observation["application_source_sha"])
            and gate["source_is_ancestor"](root, observation["application_source_sha"], head)
            and gate["text"](root, "rev-parse", head + ":Vendor") == tree,
            "Current native15 host source changed")
    observed, marker = original_application_observation(root, review, gate, selected)
    gate["require"](observed == observation.get("original_hanlin_application")
            and marker == observation.get("original_hanlin_marker_sha256"),
            "Current original SDK changed after source admission")
    status = composed["application_host_status"](root, gate)
    gate["require"](type(observation.get("host_status")) is str
            and status == observation["host_status"]
            and gate["text"](root, "rev-parse", "HEAD") == head,
            "Current host changed during full original source recheck")
    return status


def predecessor(review, gate, system):
    tree = observation_vendor_tree(review, gate)
    gate["require"](review.get("manifest") == REVIEW_PATH
            and review.get("manifest_sha256") == REVIEW_SHA256
            and review.get("scope") == SCOPE and review.get("vendor_tree") == tree
            and review.get("hanlin_source_mode") == "application-v1"
            and review.get("hanlin_application_contract") == SELECTION
            and review.get("native_qualified") is False
            and review.get("compiled_producer_admission") == PENDING,
            "Unpinned current native15 consumer plan")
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


def verify_build_inputs(before, after, review, gate, system, selected):
    prior = predecessor(review, gate, system)
    gate["require"]("hanlin_source_mode" not in before
            and after.get("hanlin_source_mode") == "application-v1"
            and after.get("hanlin_gitlink") == review["original_hanlin_application"]["revision"]
            and review["original_hanlin_application"]["products"] == selected["PRODUCTS"],
            "Current original application mode or complete product selection differs")
    comparison = verify_sefaria_build_transition(
        before, after, review["sefaria_build_source"], gate)
    original = system["verify_system_build_inputs"](
        before, {key: value for key, value in comparison.items() if key != "hanlin_source_mode"},
        prior, gate)
    return {"original_system": original,
            "sefaria_build_source": review["sefaria_build_source"], "hanlin_application": {
        "field": "hanlin_source_mode", "before": "ABSENT", "after": "application-v1",
        "revision": review["original_hanlin_application"]["revision"],
        "application_contract": SELECTION, "review_manifest": REVIEW_PATH,
        "review_sha256": REVIEW_SHA256, "preserved_overlay_review":
            review["historical_overlay_source"]["review"]}}


def sanitizer_source_module():
    return runpy.run_path(str(Path(__file__).with_name("reviewed_sefaria_sanitizer.py")))
