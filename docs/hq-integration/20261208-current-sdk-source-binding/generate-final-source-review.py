#!/usr/bin/env python3
"""Bind the reviewed namespace/observer and authentic current SDK metadata once."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

p = argparse.ArgumentParser(__doc__)
p.add_argument("--root", type=Path, required=True)
p.add_argument("--source", required=True)
p.add_argument("--compatibility-component", required=True)
p.add_argument("--relocation-component", required=True)
p.add_argument("--sdk-component", required=True)
p.add_argument("--output", type=Path, required=True)
args = p.parse_args()
root = args.root.resolve(strict=True)
def require(value, reason):
    if not value:
        raise ValueError(reason)
def git(*parts):
    return subprocess.check_output(["git", "-c", "gc.auto=0", "-C", str(root), *parts], timeout=120)
def text(*parts):
    return git(*parts).decode().strip()
def raw(path, revision=None):
    return git("show", (revision or args.source) + ":" + path)
def sha(body):
    return hashlib.sha256(body).hexdigest()
require(text("rev-parse", "HEAD") == args.source, "Review the exact root-frozen successor")
require(len(args.sdk_component) == 40, "Use the actual full integrated SDK metadata component")
git("merge-base", "--is-ancestor", args.sdk_component, args.source)
scope_path = "docs/hq-integration/20261208-current-sdk-source-binding/BINDING-REVIEW.json"
scope = json.loads(raw(scope_path, args.sdk_component))
expected_paths = {
    "Scripts/CI/original-editor-hanlin-application-source.inputs.json",
    "Scripts/CI/original-editor-application50b-debug03.inputs.json",
    "Scripts/CI/local-application-sdk-ownership-review-f34d0ffe.json",
    "Scripts/CI/original_editor_application_ownership.py",
}
require(set(scope["files"]) == expected_paths and scope["native_acceptance"] is False
        and scope["new_sdk_runtime_acceptance"] is False
        and scope["consumer_written"] is False,
        "Unexpected current SDK metadata review scope")
for path, record in scope["files"].items():
    body = raw(path)
    require(body == raw(path, args.sdk_component) == (root / path).read_bytes()
            and sha(body) == record["after_sha256"] and len(body) == record["after_bytes"],
            "Reviewed current SDK metadata changed: " + path)
require(not text("diff", "--name-only", args.sdk_component + "^", args.sdk_component, "--",
                 "Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests"),
        "SDK metadata component changes product or native tests")
# Original execution paths already include all four raw inputs. The unchanged
# preparer replaces their actual final digests; no new policy field is introduced.
profiles = [
    "Scripts/CI/reader-full-v32-ui-observation.inputs.json",
    "Scripts/CI/reader-full-v40-ui-observation.inputs.json",
]
closure = {}
for path in profiles:
    profile = json.loads(raw(path))
    paths = profile["execution_input_paths"]
    require(len(paths) == len(set(paths)) and expected_paths.issubset(paths)
            and expected_paths.issubset(profile["input_sha256"]),
            "An original execution profile lost SDK input membership")
    closure[path] = {name: sha(raw(name)) for name in sorted(expected_paths)}
out = args.output.resolve()
intermediate = out.with_name(out.stem + ".namespace-input.json")
require(not out.exists() and not intermediate.exists(), "Preserve previous source reviews")
script = root / "docs/hq-integration/20261208-original-namespace/generate-release-source-review.py"
require(script.read_bytes() == raw(script.relative_to(root).as_posix()),
        "Namespace review generator is not committed")
subprocess.run([
    sys.executable, "-B", str(script), "--root", str(root), "--source", args.source,
    "--compatibility-component", args.compatibility_component,
    "--relocation-component", args.relocation_component,
    "--output", str(intermediate),
], check=True)
review = json.loads(intermediate.read_bytes())
require(review["build_input_updates"] == {} and len(review["profile_input_additions"]) == 118,
        "Original build policy or ordered provenance changed")
name = "release_shared_sdk_binding_" + args.sdk_component[:12]
require(name not in review["new_components"], "SDK metadata component is duplicated")
review["new_components"][name] = args.sdk_component
review["project_review_scope"] += (
    " The genuine original application-source API rebind is admitted as current metadata only. "
    "Its complete prepared Hanlin proof and original producer binding remain unchanged. The source "
    "contract changes only the authenticated vendorReview manifest/digest, and Debug admission "
    "changes only that contract digest. The current ownership review updates its exact admission "
    "raw/canonical digest and source-contract digest; its helper changes only the reviewed digest "
    "literal. Producer, SDK archive, ABI, qualification, ownership, compiled controller, postbuild "
    "controller and binary identities are retained verbatim. All 19 original ownership controls "
    "passed, with exact current binding accepted and stale prior binding refused; explicit fake "
    "symbol boundaries grant no native credit. All four raw input paths already belong to both "
    "original execution profiles and must receive their true final source digests from the unchanged "
    "six-file preparer. build_input_updates remains empty; no SDK identity is encoded there. "
    "The prior ownership review is retained in evidence and Git history."
)
body = (json.dumps(review, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode()
with out.open("xb") as stream:
    stream.write(body)
require(out.read_bytes() == body, "Combined review readback differs")
print(json.dumps({
    "status": "FINAL_PRODUCT_AND_CURRENT_SDK_METADATA_REVIEW_READY",
    "source": args.source, "sdk_component": args.sdk_component,
    "review": str(out), "bytes": len(body), "sha256": sha(body),
    "product_rows": len(review["reviewed_product_delta"]),
    "component_count": len(review["new_components"]),
    "ordered_profile_inputs": len(review["profile_input_additions"]),
    "build_input_updates": review["build_input_updates"],
    "expected_regenerated_execution_closure": closure,
    "consumer_written": False, "native_acceptance": False,
}, sort_keys=True))
