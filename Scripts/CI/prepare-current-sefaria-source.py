#!/usr/bin/env python3
"""Apply one closed Sefaria source setter to the pinned original preparer.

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


def derive(original):
    require(sha(original) == ORIGINAL_SHA256 and original.count(ANCHOR) == 1
            and SETTER not in original, "The pinned original preparer changed")
    derived = original.replace(ANCHOR, ANCHOR + SETTER, 1)
    require(derived.count(SETTER) == 1
            and derived.replace(ANCHOR + SETTER, ANCHOR, 1) == original,
            "Current preparer is not the exact single-setter derivation")
    return derived


def controller_record(root, raw):
    original, driver, guard, resources = (raw(path) for path in (
        ORIGINAL, DRIVER, GUARD, RESOURCE_PROOF))
    derived = derive(original)
    record = {
        "schema": "otzaria.current-sefaria-source-preparer/1",
        "scope": "ONE_REVIEWED_SEFARIA_GITLINK_SETTER_WITH_ORIGINAL_PREDICATES",
        "driver": {"path": DRIVER, "sha256": sha(driver)},
        "original": {"path": ORIGINAL, "sha256": sha(original)},
        "derived": {"bytes": len(derived), "sha256": sha(derived)},
        "inverse": {"exact": True, "sha256": sha(original)},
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
