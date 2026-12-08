#!/usr/bin/env python3
"""Review a CI-only local Debug bootstrap intake before the ORIGINAL six-file preparer."""
import argparse
import datetime
import hashlib
import json
from pathlib import Path
import runpy
import subprocess
import sys

parser = argparse.ArgumentParser(__doc__)
parser.add_argument("--root", type=Path, required=True)
parser.add_argument("--source", required=True)
parser.add_argument("--component", required=True, help="Actual integrated compatibility commit, not its unmerged donor")
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()
root = args.root.resolve(strict=True)
def require(value, reason):
    if not value:
        raise ValueError(reason)
def git(*parts):
    return subprocess.check_output(["git", "-c", "gc.auto=0", "-C", str(root), *parts], timeout=120)
def text(*parts):
    return git(*parts).decode().strip()
def raw(path):
    return git("show", args.source + ":" + path)
def sha(body):
    return hashlib.sha256(body).hexdigest()
require(text("rev-parse", "HEAD") == args.source, "Review the exact current frozen successor")
require(len(args.source) == len(args.component) == 40, "Supply full source identities")
git("merge-base", "--is-ancestor", args.component, args.source)
expected = {
    "Scripts/CI/runtime27-debug-consumer.py": "d4fab8aa428441e052fac715b6e80161d13a4dcc91bfc7c510eafd6cee69a603",
    "Scripts/CI/runtime27-original-editor-native.py": "84e165e846a7120f7468e3ecfca5cb25030d8ce6d83c66de7ca07efc9d08270b",
    "Scripts/CI/final_integration_source.py": "c7f7d97735cb297b6fe161b09c2f2f75f2414baec7058f6e21d7e76d3bd19860",
}
for path, checksum in expected.items():
    require(sha(raw(path)) == checksum and (root / path).read_bytes() == raw(path),
            "Reviewed compatibility source differs: " + path)
    require(git("show", args.component + ":" + path) == raw(path),
            "Integrated component did not supply the reviewed source: " + path)
manifest_path = "Scripts/CI/final-integration-source.inputs.json"
manifest_raw = raw(manifest_path)
prior = json.loads(manifest_raw)
roots = prior["product_roots"]
require(not text("diff", "--name-only", prior["application_source_sha"], args.source, "--", *roots),
        "This plan is only for the product-identical CI successor")
require(not text("diff", "--name-only", prior["application_source_sha"], args.source, "--", "Maktabah-iOSNativeTests"),
        "The native test tree changed")
require(not text("diff", "--name-only", args.component + "^", args.component, "--", *roots, "Maktabah-iOSNativeTests"),
        "The compatibility component changes product or native tests")
sys.path.insert(0, str(root / "Scripts/CI"))
binding = runpy.run_path(str(root / "Scripts/CI/final_integration_source.py"))
binding["verify_shape"](prior)
transition = binding["application_vendor_transition"](root, args.source, prior["reviewed_vendor_source"])
provenance = [
    "Scripts/CI/final_integration_source.py",
    "Scripts/CI/reviewed_system_vendor.py",
    "Scripts/CI/reviewed-system-vendor.inputs.json",
]
for path in transition["profile_input_paths"]:
    if path not in provenance:
        provenance.append(path)
require(len(provenance) == 118, "Original source transition provenance count changed")
component = "release_local_debug_source_" + args.component[:12]
require(component not in prior["accepted_components"], "Compatibility component is already in the prior binding")
review = {
    "schema": "otzaria.system-phase-source-review/1", "phase": "R5",
    "application_source_sha": args.source,
    "application_trees": {path: text("rev-parse", args.source + ":" + path) for path in roots},
    "native_test_tree": text("rev-parse", args.source + ":Maktabah-iOSNativeTests"),
    "previous_manifest_sha256": sha(manifest_raw),
    "new_components": {component: args.component},
    "reviewed_product_delta": [], "reviewed_native_test_delta": [],
    "reviewed_vendor_source": prior["reviewed_vendor_source"],
    "build_input_updates": {}, "profile_input_additions": provenance,
    "project_review_scope": (
        "Product-identical local Debug source-observer bootstrap compatibility. Retain every accepted "
        "product component and original Source/Vendor/project/native/UI tree. The three reviewed CI files "
        "add only explicit authentic local schema3 selection, current same-SHA successful HQ admission, "
        "and forwarding of the existing original prepared-host proof through complete final source verification. "
        "Original historical/hosted selectors, full SDK/API/ABI/projection/codesign validation, cases and "
        "acceptance gates remain. No product delta, SDK policy update, allowlist change or runtime credit. "
        "38 distinct policy controls passed; initial canonical temporary-directory refusal is retained. "
        "The unchanged source preparer must generate its exact six metadata files once, commit, and run "
        "the original full source gate and a real successor build. Existing predecessor compilation is "
        "not relabelled. This review does not authorize any additional product or SDK intake."
    ),
}
output = args.output.resolve()
require(not output.exists(), "Preserve every prior review")
output.parent.mkdir(parents=True, exist_ok=True)
body = (json.dumps(review, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode()
with output.open("xb") as stream:
    stream.write(body)
require(output.read_bytes() == body, "Review readback changed")
print(json.dumps({
    "status": "CI_ONLY_SOURCE_REVIEW_READY_ORIGINAL_PREPARER_NOT_RUN",
    "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "source": args.source, "component": args.component,
    "review": str(output), "bytes": len(body), "sha256": sha(body),
    "previous_manifest_sha256": sha(manifest_raw), "product_delta": 0,
    "native_test_delta": 0, "ordered_profile_inputs": len(provenance),
    "consumer_mutated": False, "native_acceptance": False,
}, sort_keys=True))
