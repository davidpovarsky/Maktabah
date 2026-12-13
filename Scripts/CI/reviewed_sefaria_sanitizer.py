"""One closed original Sefaria dependency transition after authentic native15.

The existing native15 descriptor is historical and is never rewritten. Its
unchanged source validator is replayed at its real preceding Git snapshot.
Current source is admitted only after its complete Vendor inverse is exact.
This module grants no SDK binary, native runtime, signing or release credit.
"""
from contextlib import contextmanager
import copy
import io
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile

MODULE_PATH = "Scripts/CI/reviewed_sefaria_sanitizer.py"
REVIEW_PATH = "Scripts/CI/reviewed-sefaria-sanitizer.inputs.json"
REVIEW_SHA256 = "6960b650aa28ab847df520980711b7f869cec985d04720395ffc23cf3cc46ce0"
RESOURCE_PATH = "Scripts/CI/reviewed-sefaria-sanitizer-resources.inputs.json"
RESOURCE_SHA256 = "1393391e8ede32ba0c2aabcbd2a39625636b2f3c69950624a64e4111f4e14b0f"
BASE = "5cf3521ad13dfd80679193f0d0174aa783a06dc2"
COMPONENT = "2a5e9705428e2e1da9a9af7059a697d57e56155e"
BASE_TREE = "a77571dbbdb24b9fb2ca0856e0e8f1e3f0325888"
SANITIZER_TREE = "07c5575a782572fb037ff4e9353a134068c14802"
TREE = "a54972b7e3b4a2008d331c640057ec4bc46d75c2"
GESTURE_BASE = "e71eaaed92466d0f6fad86285740611a1831d91b"
GESTURE_COMPONENT = "b65571d321cc4fd7b73c74451d95a4f4635c285b"
GESTURE_TRANSFORMER = "Vendor/SefariaMobile/Integration/Transformers/embedded-transformer.js"
GESTURE_REVIEW = "Scripts/CI/reviewed-sefaria-gesture-root.inputs.json"
GESTURE_REVIEW_SHA256 = "40ca3e5ed6faecefc4cac2bb3e7b53d9df2099d5a1bcbf760480d88d96d14487"
BEFORE = "cb649ccd31a1a61a1ee30cb82dafaad3e42aa96f"
AFTER = "1e7db4c9ce517c89fbae294c4ce299b9822f2bdc"
GITLINK = "Vendor/SefariaMobile/Upstream"
ORIGINAL_MODULE = "Scripts/CI/reviewed_current_native15_vendor.py"
ORIGINAL_MODULE_SHA256 = "873264f89ff1d1351cad755daebfcfceff0ef6d5b56f65f162f1b4f1f68a6cf2"
VENDOR_PATHS = [
    "Vendor/SefariaMobile/Integration/JS/ChavrusaRoot.js",
    "Vendor/SefariaMobile/Integration/JS/ChavrusaVisibleSurfaceRegistry.js",
    "Vendor/SefariaMobile/Integration/Patches/original-storage-paths-v1.json",
    "Vendor/SefariaMobile/Integration/Transformers/original-storage-patch.js",
    GITLINK,
]
IDENTITY_PATHS = sorted([
    *VENDOR_PATHS[:-1],
    "Source/ChavrusaText/ThirdPartyNotices/NOTICE.txt",
    "Source/SefariaEmbedded/UI/SefariaEmbeddedSurfaceContract.swift",
    "Scripts/CI/prepare-system-embedded-bundle.py",
])
REFERENCE = {"manifest": REVIEW_PATH, "sha256": REVIEW_SHA256}

# Each addition delegates only the independently closed current transition.
# Removing these exact additions must reproduce the whole original file.
ADDITIONS = [
    ('    """Admit only the reviewed test API adaptation; retain the original review."""\n',
     '    if sanitizer_source_module()["active"](root, source, gate):\n'
     '        sanitizer_source_module()["verify_current_vendor"](root, source, head, gate)\n'
     '        return native_test_review()\n'),
    ('    """Authenticate the source-only transition carried to original consumers."""\n',
     '    if "sanitizer_source_transition" in observation.get("sefaria_build_source", {}):\n'
     '        return sanitizer_source_module()["observation_vendor_tree"](observation, gate)\n'),
    ('def verify_source_objects(root, source, review, gate, composed, previous, selected, overlay):\n',
     '    if sanitizer_source_module()["active"](root, source, gate):\n'
     '        return sanitizer_source_module()["verify_source_objects"](\n'
     '            root, source, review, gate, composed, previous, selected, overlay)\n'),
    ('    """Admit only the already reviewed gitlink and byte-identical resources."""\n',
     '    if sanitizer_source_module()["active"](root, source, gate):\n'
     '        return sanitizer_source_module()["sefaria_build_transition"](root, source, review, gate)\n'),
    ('def verify_sefaria_build_transition(before, after, transition, gate):\n',
     '    if "sanitizer_source_transition" in transition:\n'
     '        return sanitizer_source_module()["verify_build_transition"](before, after, transition, gate)\n'),
    ('                "Scripts/CI/prepare-system-phase-source.py", SEFARIA_PREPARER,\n',
     '                *sanitizer_source_module()["profile_input_paths"](root, source, gate),\n'),
]
LOADER = '\n\ndef sanitizer_source_module():\n    return runpy.run_path(str(Path(__file__).with_name("reviewed_sefaria_sanitizer.py")))\n'


def active(root, source, gate):
    return any(gate["source_object"](root, revision, GITLINK).get("object") == AFTER
               for revision in (source, "HEAD"))


def original_module(root, gate):
    raw = gate["git"](root, "show", BASE + ":" + ORIGINAL_MODULE)
    gate["require"](gate["sha"](raw) == ORIGINAL_MODULE_SHA256,
                    "The authentic native15 historical validator changed")
    namespace = {"__name__": "otzaria_authentic_native15_predecessor",
                 "__file__": str(Path(root) / ORIGINAL_MODULE)}
    exec(compile(raw, BASE + ":" + ORIGINAL_MODULE, "exec"), namespace)
    return namespace


def verify_guard_derivation(root, gate):
    require = gate["require"]
    current = gate["committed_bytes"](root, ORIGINAL_MODULE).decode("utf-8")
    require(current.endswith(LOADER) and current.count(LOADER) == 1,
            "The closed sanitizer source loader changed")
    inverse = current[:-len(LOADER)]
    for anchor, addition in ADDITIONS:
        require(inverse.count(anchor + addition) == 1,
                "The sanitizer source dispatch is missing or ambiguous")
        inverse = inverse.replace(anchor + addition, anchor, 1)
    original = gate["git"](root, "show", BASE + ":" + ORIGINAL_MODULE)
    require(inverse.encode() == original and gate["sha"](original) == ORIGINAL_MODULE_SHA256,
            "A historical native15 predicate changed outside the exact additive dispatch")
    return {"original_sha256": ORIGINAL_MODULE_SHA256,
            "current_sha256": gate["sha"](current.encode()), "inverse_exact": True}


def load_review(root, gate):
    require = gate["require"]
    gate["committed_bytes"](root, MODULE_PATH)
    raw = gate["committed_bytes"](root, REVIEW_PATH)
    require(gate["sha"](raw) == REVIEW_SHA256, "The exact sanitizer source review changed")
    review = gate["strict_json"](raw)
    original = original_module(root, gate)
    require(review["schema"] == "otzaria.reviewed-sefaria-sanitizer-source/1"
            and review["scope"] == "EXACT_ORIGINAL_SANITIZER_SOURCE_AND_IDENTITY_PINS_ONLY"
            and review["base_source"] == BASE and review["source"] == COMPONENT
            and review["base_vendor_tree"] == BASE_TREE and review["vendor_tree"] == SANITIZER_TREE
            and review["historical_review"] == original["REFERENCE"]
            and review["historical_guard"] == {
                "path": ORIGINAL_MODULE, "sha256": ORIGINAL_MODULE_SHA256}
            and review["upstream"]["before"] == BEFORE and review["upstream"]["after"] == AFTER
            and review["resource_proof"] == {"path": RESOURCE_PATH, "sha256": RESOURCE_SHA256}
            and [row["path"] for row in review["transitions"]] == VENDOR_PATHS
            and sorted(review["identity_pin_changes"]) == IDENTITY_PATHS
            and review["native_acceptance"] is False
            and review["new_app_build_required"] is True
            and review["new_metro_bundle_required"] is True,
            "Unexpected sanitizer transition identity or acceptance scope")
    original["load_review"](root, original["REFERENCE"], gate)
    verify_guard_derivation(root, gate)
    return review


def gesture_transition_active(root, source, gate):
    return gate["source_is_ancestor"](root, GESTURE_COMPONENT, source)


def gesture_review(root, source, head, gate):
    require, text = gate["require"], gate["text"]
    raw = gate["committed_bytes"](root, GESTURE_REVIEW)
    require(gate["sha"](raw) == GESTURE_REVIEW_SHA256
            and all(gate["git"](root, "show", revision + ":" + GESTURE_REVIEW) == raw
                    for revision in (source, head)), "Exact gesture root review changed")
    review = gate["strict_json"](raw)
    require(review["schema"] == "otzaria.sefaria-gesture-root-transition/1"
            and review["base"] == GESTURE_BASE and review["component"] == GESTURE_COMPONENT
            and review["before_vendor_tree"] == SANITIZER_TREE and review["after_vendor_tree"] == TREE
            and review["path"] == GESTURE_TRANSFORMER and review["upstream_gitlink"] == AFTER,
            "Unexpected original Sefaria gesture root review")
    require(text(root, "rev-parse", GESTURE_COMPONENT + "^") == GESTURE_BASE
            and text(root, "rev-parse", GESTURE_BASE + ":Vendor") == SANITIZER_TREE
            and text(root, "rev-parse", GESTURE_COMPONENT + ":Vendor") == TREE
            and text(root, "diff", "--name-only", GESTURE_BASE, GESTURE_COMPONENT).splitlines()
                == [GESTURE_TRANSFORMER],
            "Gesture root component changed another source")
    require(gate["source_object"](root, GESTURE_BASE, GESTURE_TRANSFORMER) == review["before"]
            and all(gate["source_object"](root, revision, GESTURE_TRANSFORMER) == review["after"]
                    for revision in (GESTURE_COMPONENT, source, head))
            and gate["vendor_patch"](root, GESTURE_BASE, GESTURE_COMPONENT, GESTURE_TRANSFORMER)
                == review["patch"], "Exact gesture root source or patch changed")
    return review


def verify_current_vendor(root, source, head, gate):
    require, text = gate["require"], gate["text"]
    review = load_review(root, gate)
    gestures = gesture_transition_active(root, source, gate)
    current_tree = TREE if gestures else SANITIZER_TREE
    require(head == text(root, "rev-parse", "HEAD")
            and gate["source_is_ancestor"](root, BASE, COMPONENT)
            and gate["source_is_ancestor"](root, COMPONENT, source)
            and gate["source_is_ancestor"](root, source, head)
            and text(root, "rev-parse", COMPONENT + "^") == BASE
            and text(root, "rev-parse", BASE + ":Vendor") == BASE_TREE
            and text(root, "rev-parse", COMPONENT + ":Vendor") == SANITIZER_TREE
            and all(text(root, "rev-parse", rev + ":Vendor") == current_tree
                    for rev in (source, head)),
            "The exact sanitizer source ancestry or whole Vendor tree differs")
    for name in (MODULE_PATH, REVIEW_PATH, RESOURCE_PATH, ORIGINAL_MODULE):
        committed = gate["committed_bytes"](root, name)
        require(all(gate["git"](root, "show", rev + ":" + name) == committed
                    for rev in (source, head)),
                "The sanitizer helper or review is not bound to the actual source: " + name)
    before = gate["vendor_entries"](root, BASE)
    observed = gate["vendor_entries"](root, source)
    current = gate["vendor_entries"](root, head)
    require(observed == current, "Current sanitizer Vendor source changed after binding")
    after = observed
    if gestures:
        gesture_review(root, source, head, gate)
        original_vendor = gate["vendor_entries"](root, COMPONENT)
        after = dict(observed)
        after[GESTURE_TRANSFORMER] = original_vendor[GESTURE_TRANSFORMER]
        require(after == original_vendor, "Gesture root change exceeds its single-file Vendor inverse")
    changed = sorted(p for p in before.keys() | after.keys() if before.get(p) != after.get(p))
    require(changed == VENDOR_PATHS, "Vendor source changed outside the five admitted Sefaria leaves")
    inverse = dict(after)
    for row in review["transitions"]:
        name = row["path"]
        require(gate["source_object"](root, BASE, name) == row["before"]
                and all(gate["source_object"](root, rev, name) == row["after"]
                        for rev in (COMPONENT, source, head))
                and gate["vendor_patch"](root, BASE, COMPONENT, name) == row["patch"],
                "The exact sanitizer Vendor leaf or patch changed: " + name)
        inverse[name] = before[name]
    require(inverse == before, "The complete current Vendor inverse differs from authentic native15")
    preserved = {p: row for p, row in before.items() if p not in VENDOR_PATHS}
    require(review["preserved_vendor_inventory"] == {
                "entries": len(preserved), "sha256": gate["canonical"](preserved)},
            "The preserved Vendor inventory changed")
    component_delta = text(root, "diff", "--name-only", BASE, COMPONENT).splitlines()
    require(component_delta == sorted([*IDENTITY_PATHS, GITLINK]),
            "The original host pin component contains unrelated changes")
    for name, record in review["identity_pin_changes"].items():
        old = gate["git"](root, "show", BASE + ":" + name)
        accepted = gate["git"](root, "show", COMPONENT + ":" + name)
        require(old.count(BEFORE.encode()) == accepted.count(AFTER.encode()) == 1
                and old.replace(BEFORE.encode(), AFTER.encode(), 1) == accepted
                and accepted.replace(AFTER.encode(), BEFORE.encode(), 1) == old
                and record == {"before_sha256": gate["sha"](old),
                               "after_sha256": gate["sha"](accepted), "inverse_exact": True}
                and all(gate["git"](root, "show", rev + ":" + name) == accepted
                        for rev in (source, head))
                and gate["committed_bytes"](root, name) == accepted,
                "A current identity pin changed beyond the single reviewed replacement: " + name)
    return review, observed


@contextmanager
def historical_snapshot(root, gate, names):
    """Materialize real committed bytes; never relabel the current working tree."""
    objects = gate["text"](root, "rev-parse", "--path-format=absolute", "--git-path", "objects")
    gate["require"](Path(objects).is_absolute() and "\n" not in objects and "\r" not in objects,
                    "Invalid original object directory")
    archive = gate["git"](root, "archive", "--format=tar", BASE, "--", *names)
    with tempfile.TemporaryDirectory(prefix="otz-authentic-pre-sanitizer-") as directory:
        snapshot = Path(directory).resolve()
        env = dict(os.environ, GIT_ATTR_NOSYSTEM="1", GIT_NO_LAZY_FETCH="1")
        def run(*args):
            return subprocess.check_output(["git", *args], cwd=snapshot, env=env, timeout=120)
        run("init", "-q")
        (snapshot / ".git/objects/info/alternates").write_text(objects + "\n")
        run("config", "core.autocrlf", "false")
        run("config", "core.hooksPath", str(snapshot / ".empty-hooks"))
        run("read-tree", BASE)
        run("update-ref", "HEAD", BASE)
        with tarfile.open(fileobj=io.BytesIO(archive), mode="r:") as packed:
            for member in packed.getmembers():
                target = snapshot / member.name
                gate["require"](not Path(member.name).is_absolute()
                                and ".." not in Path(member.name).parts
                                and (member.isfile() or member.isdir()),
                                "Unexpected historical Git archive member")
                if member.isdir():
                    target.mkdir(parents=True, exist_ok=True)
                else:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(packed.extractfile(member).read())
                    target.chmod(member.mode & 0o777)
        yield snapshot
        gate["require"](run("rev-parse", "HEAD").decode().strip() == BASE,
                        "Authentic historical snapshot HEAD changed")


def verify_source_objects(root, source, historical_review, gate, composed, previous, selected, overlay):
    head = gate["text"](root, "rev-parse", "HEAD")
    review, after = verify_current_vendor(root, source, head, gate)
    original = original_module(root, gate)
    original["materialize_original_blobs"](root, gate, composed, previous, selected, overlay)
    selected_review = gate["strict_json"](gate["git"](
        root, "show", BASE + ":" + selected["REVIEW_PATH"]))
    names = list(dict.fromkeys([
        "Scripts/CI", ".gitmodules", ".gitignore", original["PROOF_PATH"],
        original["SEFARIA_RESOURCE_PROOF"],
        *(row["path"] for row in selected_review["qualification_inputs"]
          if not row["path"].startswith("Scripts/CI/")),
    ]))
    with historical_snapshot(root, gate, names) as snapshot:
        old_review = original["load_review"](snapshot, original["REFERENCE"], gate)
        gate["require"](old_review == historical_review, "The original native15 descriptor was relabeled")
        actual = original["verify_source_objects"](
            snapshot, BASE, old_review, gate, composed, previous, selected, overlay)
        gate["require"](actual["observed_head"] == BASE and actual["vendor_tree"] == BASE_TREE
                        and actual["entries"] == gate["vendor_entries"](root, BASE),
                        "The unchanged original native15 source replay did not close")
    scopes = dict(actual["producer_scopes"])
    sefaria = review["producer_scope"]
    tree = gate["text"](root, "rev-parse", source + ":Vendor")
    if tree == TREE:
        gesture = gesture_review(root, source, head, gate)
        sefaria = copy.deepcopy(sefaria)
        sefaria["accepted_tree"] = gate["text"](root, "rev-parse", GESTURE_COMPONENT + ":" + sefaria["root"])
        transformer = next(row for row in sefaria["changes"] if row["path"] == GESTURE_TRANSFORMER)
        transformer["after"] = gesture["after"]
        transformer["patch"] = gate["vendor_patch"](
            root, sefaria["producer"], GESTURE_COMPONENT, GESTURE_TRANSFORMER)
        gate["require"](gate["canonical"](sefaria) == gesture["producer_scope_sha256"],
                        "Original Sefaria producer scope changed beyond the reviewed gesture root")
    scopes["sefaria"] = gate["verify_vendor_scope"](root, source, sefaria)
    # The old native-test adaptation and all original non-Sefaria scopes are
    # preserved by the complete five-leaf inverse, not newly qualified here.
    return dict(actual, observed_head=head, entries=after, producer_scopes=scopes,
                vendor_tree=tree)


def transition_record(tree=SANITIZER_TREE):
    if tree not in (SANITIZER_TREE, TREE):
        raise ValueError("Unexpected Sefaria transition tree")
    result = {"scope": "EXACT_ORIGINAL_SANITIZER_SOURCE_AND_IDENTITY_PINS_ONLY",
            "review": dict(REFERENCE), "base_source": BASE, "component": COMPONENT,
            "before": BEFORE, "after": AFTER, "before_vendor_tree": BASE_TREE,
            "after_vendor_tree": tree,
            "resource_proof": {"path": RESOURCE_PATH, "sha256": RESOURCE_SHA256},
            "native_acceptance": False, "new_app_build_required": True,
            "new_metro_bundle_required": True}
    if tree == TREE:
        result["gesture_root_review"] = {"path": GESTURE_REVIEW, "sha256": GESTURE_REVIEW_SHA256}
    return result


def resource_observation(root, gate):
    raw = gate["committed_bytes"](root, RESOURCE_PATH)
    gate["require"](gate["sha"](raw) == RESOURCE_SHA256, "The new genuine resource observation changed")
    proof = gate["strict_json"](raw)
    gate["require"](proof["schema"] == "otzaria.original-sefaria-sanitizer-resources/1"
                    and proof["before"] == BEFORE and proof["after"] == AFTER
                    and proof["native_acceptance"] is False
                    and proof["all_seven_original_bytes_preserved"] is True
                    and len(proof["resources"]) == 7,
                    "The new original resource observation has unexpected scope")
    result = {}
    for row in proof["resources"]:
        path = row["path"]
        gate["require"](path.startswith("ios/sources/") and path.count("/") == 2
                        and path.removeprefix("ios/") not in result and row["http_status"] == 200
                        and row["same_original_resource"] is True
                        and row["git_before_object"] == row["git_after_object"]
                        and row["url"] == "https://raw.githubusercontent.com/Sefaria/Sefaria-Mobile/"
                            + AFTER + "/" + path,
                        "A current original resource or its actual URL observation differs")
        result[path.removeprefix("ios/")] = {"size": row["bytes"], "sha256": row["sha256"]}
    gate["require"](len(result) == 7, "Duplicate current original resource observation")
    return result


def sefaria_build_transition(root, source, historical_review, gate):
    verify_current_vendor(root, source, gate["text"](root, "rev-parse", "HEAD"), gate)
    original = original_module(root, gate)
    with historical_snapshot(root, gate, [original["SEFARIA_RESOURCE_PROOF"]]) as snapshot:
        prior = original["sefaria_build_transition"](snapshot, BASE, historical_review, gate)
    resources = resource_observation(root, gate)
    gate["require"](prior["resources"] == resources, "The sanitizer changed an original resource contract")
    tree = gate["text"](root, "rev-parse", source + ":Vendor")
    return dict(prior, after=AFTER, sanitizer_source_transition=transition_record(tree),
                original_sefaria_build_transition=prior)


def observation_vendor_tree(observation, gate):
    transition = observation.get("sefaria_build_source", {})
    root = Path(__file__).resolve().parents[2]
    expected_native_test = original_module(root, gate)["native_test_review"]()
    # No arbitrary caller-supplied tree, source, pin or acceptance assertion is admitted.
    tree = observation.get("vendor_tree")
    gate["require"](tree in (SANITIZER_TREE, TREE)
                    and observation.get("native_test_api_transition") == expected_native_test
                    and transition.get("after") == AFTER
                    and transition.get("sanitizer_source_transition") == transition_record(tree),
                    "The exact sanitizer transition is absent from the current consumer plan")
    return tree


def verify_build_transition(before, after, transition, gate):
    require = gate["require"]
    observed = transition.get("sanitizer_source_transition", {})
    tree = observed.get("after_vendor_tree")
    require(set(transition) == {"field", "before", "after", "review", "resource_proof", "resources",
                               "sanitizer_source_transition", "original_sefaria_build_transition"}
            and tree in (SANITIZER_TREE, TREE)
            and observed == transition_record(tree)
            and transition["after"] == after.get("sefaria_gitlink") == AFTER,
            "The build inputs do not carry the exact sanitizer source transition")
    prior = transition["original_sefaria_build_transition"]
    require(prior["after"] == BEFORE
            and {k: v for k, v in transition.items()
                 if k not in ("after", "sanitizer_source_transition", "original_sefaria_build_transition")}
                == {k: v for k, v in prior.items() if k != "after"}
            and transition["resources"] == before.get("resources") == after.get("resources"),
            "A prior original Sefaria transition or resource was relabeled")
    projected = dict(after, sefaria_gitlink=BEFORE)
    require([key for key in after if after[key] != projected[key]] == ["sefaria_gitlink"],
            "The sanitizer build projection changed another field")
    # This is the original historical verifier's exact source, not a changed predicate.
    root = Path(__file__).resolve().parents[2]
    return original_module(root, gate)["verify_sefaria_build_transition"](before, projected, prior, gate)


def profile_input_paths(root, source, gate):
    return [MODULE_PATH, REVIEW_PATH, RESOURCE_PATH,
            "Scripts/CI/system-extension-native-lock.rb",
            "Scripts/CI/reviewed-sefaria-native-lock-equivalence.inputs.json",
            "Scripts/CI/fixtures/sefaria-native-lock-cb649ccd.json.gz",
            "Scripts/CI/study-original-provider-derivation-20261209.inputs.json",
            "docs/hq-integration/20261209-original-provider-derivation/DERIVATION-RESULT.json",
            "docs/hq-integration/20261209-original-provider-derivation/DERIVATION-ADMISSION.json",
            "docs/hq-integration/20261209-original-provider-derivation/DERIVATION-LEASE-CLOSED.json",
            "docs/hq-integration/20261209-original-provider-derivation/DERIVATION-COMMAND.json",
            "docs/hq-integration/20261209-original-provider-derivation/RECIPE-REVIEW.json",
            "docs/hq-integration/20261209-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json",
            "docs/hq-integration/20261209-original-provider-derivation/RAW-INPUT-APPLICABILITY.json",
            "docs/hq-integration/20261209-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json",
            "docs/hq-integration/20261209-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-01-CONTEXT.json",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-01-STDOUT.json",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-01-STDERR.txt",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-02-CONTEXT.json",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-02-STDOUT.json",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-02-STDERR.txt",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-03-CONTEXT.json",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-03-STDOUT.json",
            "docs/hq-integration/20261209-original-provider-derivation/STAGE-03-STDERR.txt",
            # Bind the fresh Expo rederivation and actual compiler/intake evidence.
            *(["Scripts/CI/study-original-provider-derivation-20261209-expo.inputs.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/DERIVATION-ADMISSION.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/DERIVATION-COMMAND.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/DERIVATION-LEASE-CLOSED.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/DERIVATION-RESULT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/RAW-INPUT-APPLICABILITY.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/RECIPE-REVIEW.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-01-CONTEXT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-01-STDERR.txt",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-01-STDOUT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-02-CONTEXT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-02-STDERR.txt",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-02-STDOUT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-03-CONTEXT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-03-STDERR.txt",
                "docs/hq-integration/20261209-expo-original-provider-derivation/STAGE-03-STDOUT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/RAW-ARCHIVE-MANIFEST.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/DERIVATION-RAW.tgz",
                "docs/hq-integration/20261209-expo-original-provider-derivation/INTAKE-RESULT.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/INTAKE-INPUTS.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/INTAKE-LEASE-CLOSED.json",
                "docs/hq-integration/20261209-expo-original-provider-derivation/EXPO-COMPILER-RESULT.json"
            ] if gate["source_is_ancestor"](root,
                "4926003c6e395c983d5048ffa0ef994bb0e0ca5d", source) else []),
            *(['Scripts/CI/study-original-provider-derivation-20261211-release.inputs.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/DERIVATION-ADMISSION.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/DERIVATION-COMMAND.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/DERIVATION-LEASE-CLOSED.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/DERIVATION-RESULT.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/RAW-INPUT-APPLICABILITY.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/RECIPE-REVIEW.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-01-CONTEXT.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-01-STDERR.txt',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-01-STDOUT.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-02-CONTEXT.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-02-STDERR.txt',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-02-STDOUT.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-03-CONTEXT.json',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-03-STDERR.txt',
                'docs/hq-integration/20261211-release-original-provider-derivation/STAGE-03-STDOUT.json',
            ] if gate["source_is_ancestor"](root,
                '1a3ddda9eafe8996ae54d413edf275dd3f87bd24', source) else []),
            *(['Scripts/CI/study-original-provider-derivation-20261213-release.inputs.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/DERIVATION-ADMISSION.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/DERIVATION-COMMAND.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/DERIVATION-LEASE-CLOSED.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/DERIVATION-RESULT.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/RAW-INPUT-APPLICABILITY.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/RECIPE-REVIEW.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-01-CONTEXT.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-01-STDERR.txt',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-01-STDOUT.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-02-CONTEXT.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-02-STDERR.txt',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-02-STDOUT.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-03-CONTEXT.json',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-03-STDERR.txt',
                'docs/hq-integration/20261213-release-original-provider-derivation/STAGE-03-STDOUT.json',
            ] if gate["source_is_ancestor"](root,
                '702f5b2c483063357952ffad57171b3a72a6ccae', source) else []),
            *(['Scripts/CI/study-original-provider-derivation-20261213-catalog.inputs.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/DERIVATION-ADMISSION.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/DERIVATION-COMMAND.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/DERIVATION-LEASE-CLOSED.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/DERIVATION-RESULT.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/RAW-INPUT-APPLICABILITY.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/RECIPE-REVIEW.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-01-CONTEXT.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-01-STDERR.txt',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-01-STDOUT.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-02-CONTEXT.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-02-STDERR.txt',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-02-STDOUT.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-03-CONTEXT.json',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-03-STDERR.txt',
                'docs/hq-integration/20261213-catalog-original-provider-derivation/STAGE-03-STDOUT.json',
            ] if gate["source_is_ancestor"](root,
                'b7dc7ea9637f6ff9a3dfc304ff52dcbc21c0cb93', source) else []),
            *(['Scripts/CI/study-original-provider-derivation-20261213-rashi.inputs.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/DERIVATION-ADMISSION.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/DERIVATION-COMMAND.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/DERIVATION-LEASE-CLOSED.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/DERIVATION-RESULT.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/RAW-INPUT-APPLICABILITY.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/RECIPE-REVIEW.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-01-CONTEXT.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-01-STDERR.txt',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-01-STDOUT.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-02-CONTEXT.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-02-STDERR.txt',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-02-STDOUT.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-03-CONTEXT.json',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-03-STDERR.txt',
                'docs/hq-integration/20261213-rashi-original-provider-derivation/STAGE-03-STDOUT.json',
            ] if gate["source_is_ancestor"](root,
                '605db7b6ed6ff2c67bc18558ad6cfeec57b0fdd7', source) else []),
            *([GESTURE_REVIEW, GESTURE_TRANSFORMER]
              if gesture_transition_active(root, source, gate) else []),
            ] if active(root, source, gate) else []
