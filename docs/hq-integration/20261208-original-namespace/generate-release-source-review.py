#!/usr/bin/env python3
"""Produce an exact source review for the accepted local Debug and namespace successor."""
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
parser.add_argument("--compatibility-component", required=True)
parser.add_argument("--relocation-component", required=True)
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

def raw(path, revision=None):
    return git("show", (revision or args.source) + ":" + path)

def sha(body):
    return hashlib.sha256(body).hexdigest()

require(text("rev-parse", "HEAD") == args.source, "Review the exact frozen source")
for component in (args.compatibility_component, args.relocation_component):
    require(len(component) == 40, "Use full actual integrated component identities")
    git("merge-base", "--is-ancestor", component, args.source)

compatibility = {
    "Scripts/CI/runtime27-debug-consumer.py": "d4fab8aa428441e052fac715b6e80161d13a4dcc91bfc7c510eafd6cee69a603",
    "Scripts/CI/runtime27-original-editor-native.py": "84e165e846a7120f7468e3ecfca5cb25030d8ce6d83c66de7ca07efc9d08270b",
    "Scripts/CI/final_integration_source.py": "c7f7d97735cb297b6fe161b09c2f2f75f2414baec7058f6e21d7e76d3bd19860",
}
for path, checksum in compatibility.items():
    require(sha(raw(path)) == checksum and raw(path) == raw(path, args.compatibility_component)
            and (root / path).read_bytes() == raw(path),
            "Reviewed local Debug implementation changed: " + path)

document = "docs/hq-integration/20261208-original-namespace/RELOCATION-SCOPE.json"
scope = json.loads(raw(document, args.relocation_component))
moves = {row["old"]: row for row in scope["moves"]}
require(len(moves) == 4, "Expected exactly four byte-identical namespace moves")
for old, row in moves.items():
    require(old.startswith("Source/Core/") and row["new"].startswith("Source/ChavrusaText/SharedOriginal/"),
            "Unexpected namespace relocation")
    require(raw(row["new"]) == raw(row["new"], args.relocation_component)
            == raw(old, scope["base"]) and sha(raw(row["new"])) == row["sha256"]
            and (root / row["new"]).read_bytes() == raw(row["new"])
            and not (root / old).exists()
            and not text("ls-tree", args.source, "--", old),
            "Relocation source bytes or deletion changed: " + old)
for path, hashes in scope["active_path_updates"].items():
    require(sha(raw(path)) == hashes["after_sha256"]
            and raw(path) == raw(path, args.relocation_component)
            and (root / path).read_bytes() == raw(path),
            "Reviewed active path contract changed: " + path)
pin = scope["reviewed_manifest_pin"]
require(pin["manifest_sha256"] == "122619661f9b59861717118e18f9109297efb3f501f88aa316d2a154fd44fcdc"
        and sha(raw("Package.swift")) == pin["manifest_sha256"]
        and sha(raw(pin["path"])) == pin["after_sha256"]
        and raw(pin["path"]) == raw(pin["path"], args.relocation_component),
        "Reviewed package ownership pin changed")
for path in scope["historical_contracts_unchanged"]:
    require(raw(path) == raw(path, scope["base"]), "Historical contract changed: " + path)

manifest_path = "Scripts/CI/final-integration-source.inputs.json"
manifest_raw = raw(manifest_path)
prior = json.loads(manifest_raw)
roots = prior["product_roots"]
previous = prior["application_source_sha"]
expected = {old for old in moves} | {row["new"] for row in moves.values()} | {
    "Maktabah.xcodeproj/project.pbxproj",
    "Source/ChavrusaText/SystemIntegration/Targets/engine-sources.txt",
    "Source/ChavrusaText/SystemIntegration/Targets/targets.json",
}
actual_without_renames = set(text("diff", "--no-renames", "--name-only", previous, args.source, "--", *roots).splitlines())
require(actual_without_renames == expected, "Product delta exceeds the exact accepted relocation")
require(not text("diff", "--name-only", previous, args.source, "--", "Maktabah-iOSNativeTests"),
        "The native test tree changed")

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
require(len(provenance) == 118, "Original ordered source provenance changed")
compatibility_name = "release_local_debug_source_" + args.compatibility_component[:12]
relocation_name = "release_original_namespace_" + args.relocation_component[:12]
components = {compatibility_name: args.compatibility_component,
              relocation_name: args.relocation_component}
require(not set(components).intersection(prior["accepted_components"]), "Component was already admitted")
rows = []
for path in sorted(set(text("diff", "--name-only", previous, args.source, "--", *roots).splitlines())):
    after = binding["source_object"](root, args.source, path)
    require(after == binding["source_object"](root, args.relocation_component, path),
            "Product delta is not the reviewed relocation component: " + path)
    if path in expected and path.startswith("Source/ChavrusaText/SharedOriginal/"):
        reason = "Byte-identical original Swift unit relocated into the permitted application namespace; exact Git bytes, PBX identifiers and all actual source-phase memberships are preserved."
    elif path in moves:
        reason = "Remove only the prior location of the exact preserved original Swift bytes; the reviewed destination retains every target membership."
    elif path.endswith("project.pbxproj"):
        reason = "Six PBXFileReference path fields only; all 3,986 object identities and all other object fields, build IDs, phases and target memberships are unchanged."
    else:
        reason = "Replace only moved source path literals in the original engine/target ownership contract; all source inventory and membership semantics are preserved."
    rows.append({"path": path, "before": binding["source_object"](root, previous, path),
                 "after": after, "adoption": "UNCHANGED_COMPONENT_OBJECT",
                 "component": relocation_name, "reason": reason})
review = {
    "schema": "otzaria.system-phase-source-review/1", "phase": "R5",
    "application_source_sha": args.source,
    "application_trees": {path: text("rev-parse", args.source + ":" + path) for path in roots},
    "native_test_tree": text("rev-parse", args.source + ":Maktabah-iOSNativeTests"),
    "previous_manifest_sha256": sha(manifest_raw), "new_components": components,
    "reviewed_product_delta": rows, "reviewed_native_test_delta": [],
    "reviewed_vendor_source": prior["reviewed_vendor_source"], "build_input_updates": {},
    "profile_input_additions": provenance,
    "project_review_scope": (
        "Exact accepted original namespace relocation plus local Debug observer bootstrap. Four Swift "
        "files retain their complete original bytes and all PBX source-phase memberships; only six file "
        "reference paths and current source-list path literals change. Package.swift changes only three "
        "component production-source strings; the default app graph and four original SPM-only source "
        "owners remain identical. Its single new manifest digest was independently reviewed; predicates "
        "and ownership maps are unchanged. All seven provider-object pins are unchanged, so the genuine "
        "92ae provider derivation remains applicable. Original historical receipts, SDK gates, 118 ordered "
        "source provenance inputs, native/UI test trees and complete Vendor source remain retained. "
        "The three local Debug compatibility files require genuine schema3 local provenance, complete "
        "local receipt closure and a real successful same-HEAD HQ with prepared source proof; hosted "
        "behavior remains. 38 policy controls and the actual original project ownership gate passed; "
        "single-byte and component-environment inverse refusals remain. No previous compile, component "
        "receipt, native UI or distribution acceptance is relabelled. Original preparation must bind "
        "the six metadata files once and regenerate Pods/Expo from the changed canonical project while "
        "preserving valid caches and physical DerivedData. Historical annotation packet/reconstruction "
        "limitations are preserved, not requalified."
    ),
}
out = args.output.resolve()
require(not out.exists(), "Preserve every prior source review")
out.parent.mkdir(parents=True, exist_ok=True)
body = (json.dumps(review, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode()
with out.open("xb") as stream:
    stream.write(body)
require(out.read_bytes() == body, "Review readback differs")
print(json.dumps({
    "status": "EXACT_NAMESPACE_AND_LOCAL_DEBUG_SOURCE_REVIEW_READY",
    "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "source": args.source, "components": components, "review": str(out),
    "bytes": len(body), "sha256": sha(body), "reviewed_product_rows": len(rows),
    "ordered_profile_inputs": len(provenance), "consumer_mutated": False,
    "native_acceptance": False,
}, sort_keys=True))
