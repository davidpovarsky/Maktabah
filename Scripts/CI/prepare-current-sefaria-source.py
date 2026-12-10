#!/usr/bin/env python3
"""Apply the closed Sefaria setter and original R6 phase to the pinned preparer.

All original source, SDK, profile, build-input and runtime-credit predicates
remain in the original body. The exact executed derivation and this driver
are recorded in the separate review, original receipt and execution profiles.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

ORIGINAL = "Scripts/CI/prepare-system-phase-source.py"
ORIGINAL_SHA256 = "a3c915da3018aff281fb30c1cd3df3737f0ffdcdd0ba49de326c681af340c821"
DRIVER = "Scripts/CI/prepare-current-sefaria-source.py"
DESCRIPTOR = "Scripts/CI/current-sefaria-source-preparer.inputs.json"
GUARD = "Scripts/CI/reviewed_current_native15_vendor.py"
RESOURCE_PROOF = "docs/hq-integration/20261208-current-sefaria-build/RESOURCE-OBSERVATION.json"
R6_SOURCE = "a706db906e12a64791ecb7c0b7ae2dfe996819f1"
R6_SOURCE_BLOB = "9484ef8a7ecff1925e13fd932863a7e99df41663"
R6_SOURCE_SHA256 = "241f21573e1c8dadc1b6dc67e5f523b43aa3bc45178dc42af63579f0b46b5676"
R6_BEFORE = b'self.review.get("phase") in {"R2", "R3", "R4", "R5"}'
R6_AFTER = b'self.review.get("phase") in {"R2", "R3", "R4", "R5", "R6"}'
ANCHOR = b'            proposed["hanlin_source_mode"] = "application-v1"\n'
SETTER = b'''            sefaria = self.application_transition["sefaria_build_source"]
            require(sefaria["before"] == historical_build["sefaria_gitlink"]
                    and sefaria["after"] == self.text(
                        "rev-parse", self.source + ":Vendor/SefariaMobile/Upstream"),
                    "Reviewed current Sefaria source transition changed")
            proposed["sefaria_gitlink"] = sefaria["after"]
'''


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def inverse(derived):
    require(derived.count(ANCHOR + SETTER) == 1
            and derived.count(R6_AFTER) == 1 and R6_BEFORE not in derived,
            "Current preparer lost an exact reviewed transform")
    without_setter = derived.replace(ANCHOR + SETTER, ANCHOR, 1)
    return without_setter.replace(R6_AFTER, R6_BEFORE, 1)


def derive(original):
    require(sha(original) == ORIGINAL_SHA256 and original.count(ANCHOR) == 1
            and SETTER not in original, "The pinned original preparer changed")
    require(original.count(R6_BEFORE) == 1 and R6_AFTER not in original,
            "The pinned original phase support changed")
    derived = original.replace(R6_BEFORE, R6_AFTER, 1)
    derived = derived.replace(ANCHOR, ANCHOR + SETTER, 1)
    require(derived.count(SETTER) == 1 and inverse(derived) == original,
            "Current preparer is not the exact reviewed two-transform derivation")
    return derived


def validate_r6_source(source):
    require(sha(source) == R6_SOURCE_SHA256
            and source.count(R6_AFTER) == 1 and R6_BEFORE not in source,
            "The original R6 phase donor changed")
    return {"revision": R6_SOURCE, "path": ORIGINAL, "git_blob": R6_SOURCE_BLOB,
            "sha256": sha(source), "before": R6_BEFORE.decode(), "after": R6_AFTER.decode()}


def controller_record(root, raw):
    original, driver, guard, resources = (raw(path) for path in (
        ORIGINAL, DRIVER, GUARD, RESOURCE_PROOF))
    derived = derive(original)
    phase_source = subprocess.check_output(["git", "show", R6_SOURCE + ":" + ORIGINAL], cwd=root)
    phase_support = validate_r6_source(phase_source)
    record = {
        "schema": "otzaria.current-sefaria-source-preparer/1",
        "scope": "ONE_REVIEWED_SEFARIA_GITLINK_SETTER_AND_ORIGINAL_R6_PHASE_WITH_ORIGINAL_PREDICATES",
        "driver": {"path": DRIVER, "sha256": sha(driver)},
        "original": {"path": ORIGINAL, "sha256": sha(original)},
        "derived": {"bytes": len(derived), "sha256": sha(derived)},
        "inverse": {"exact": True, "sha256": sha(original), "transforms": [
            {"operation": "remove_exact_sefaria_setter",
             "sha256": sha(derived.replace(ANCHOR + SETTER, ANCHOR, 1))},
            {"operation": "restore_original_phase_set", "sha256": sha(inverse(derived))},
        ]},
        "phase_support": phase_support,
        "guard": {"path": GUARD, "sha256": sha(guard)},
        "resource_proof": {"path": RESOURCE_PROOF, "sha256": sha(resources)},
        "native_acceptance": False,
    }
    return record, derived


def checked_controller(root):
    def committed(path):
        actual = (root / path).read_bytes()
        expected = subprocess.check_output(["git", "show", "HEAD:" + path], cwd=root)
        require(actual == expected, "Uncommitted preparer input: " + path)
        return actual
    record, derived = controller_record(root, committed)
    descriptor = committed(DESCRIPTOR)
    require(json.loads(descriptor) == record, "Actual preparer controller differs")
    require(Path(__file__).resolve() == root / DRIVER, "Use the committed current preparer")
    return dict(record, descriptor={"path": DESCRIPTOR, "sha256": sha(descriptor)}), derived


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True)
    parser.add_argument("--review", required=True)
    parser.add_argument("--review-sha256", required=True)
    args = parser.parse_args()
    root = Path(args.root).resolve(strict=True)
    record, derived = checked_controller(root)
    raw = Path(args.review).resolve(strict=True).read_bytes()
    require(sha(raw) == args.review_sha256, "Separate current source review changed")
    review = json.loads(raw)
    require(review.get("preparation_controller") == record,
            "Review does not declare the actual executed current preparer")
    namespace = {"__name__": "otzaria_current_sefaria_preparation", "__file__": str(root / DRIVER)}
    exec(compile(derived, str(root / DRIVER) + "::derived-original", "exec"), namespace)
    namespace["Preparation"](root, args.review, args.review_sha256).prepare()
    print(json.dumps({"actual_preparation_controller": record,
                      "native_ui_executed": 0, "testflight_uploaded": False},
                     sort_keys=True, indent=2))


if __name__ == "__main__":
    main()
