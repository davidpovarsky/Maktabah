"""Consume original Hanlin source proofs without installing or rewriting them.

Application admission belongs to the existing composed Vendor source plan. Its
original managed observation invokes prepare_application(check=True); this
adapter preserves that whole proof and does not implement SDK inspection.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import subprocess

INPUTS = "Scripts/CI/hq-stage2-focused-apple.inputs.json"
APPLICATION_IMPLEMENTATIONS = (
    "Scripts/CI/runtime27_hanlin_source.py",
    "Scripts/CI/final_integration_source.py",
    "Scripts/CI/reviewed_composed_notebook_vendor.py",
    "Scripts/CI/reviewed_system_vendor.py",
    "Scripts/CI/hanlin_application_source.py",
)
APPLICATION_SCHEMAS = {
    "source-v1": "maktabah-hanlin-original-application-source-v1",
    "package-graph-v1": "maktabah-hanlin-original-application-package-graph-v1",
}


def require(value, reason):
    if not value:
        raise ValueError(reason)


def committed_bytes(root, name):
    path = Path(root) / name
    require(path.is_file() and not path.is_symlink()
            and path.resolve() == path, "Missing or aliased Hanlin consumer input: " + name)
    raw = path.read_bytes()
    expected = subprocess.check_output(["git", "show", "HEAD:" + name], cwd=root,
        env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0"), timeout=90)
    require(raw == expected, "Uncommitted Hanlin consumer input: " + name)
    return raw


def read_config(root):
    return json.loads(committed_bytes(Path(root).resolve(strict=True), INPUTS))


def source_mode(config):
    require(isinstance(config, dict), "Missing original Hanlin source configuration")
    mode = config.get("hanlin_source_mode", "packages-v1")
    require(mode in ("packages-v1", "application-v1"), "Unknown original Hanlin source mode")
    return mode


def proof_pin(dependencies):
    """Read the format selected by original candidate verification, never infer it.

    This is a format check of an already verified proof, not source admission.
    Callers must retain whole-proof equality with the fresh original verifier.
    """
    mode = source_mode(dependencies)
    proof = dependencies.get("hanlin_sdk_source")
    require(isinstance(proof, dict), "Missing original Hanlin source proof")
    if mode == "packages-v1":
        require("schema" not in proof and "revision" not in proof,
                "Application or unknown Hanlin proof cannot use the legacy source format")
        pin = proof.get("sha")
    else:
        selection = dependencies.get("hanlin_application_contract", "source-v1")
        require(selection in APPLICATION_SCHEMAS, "Unknown verified application contract")
        require(proof.get("schema") == APPLICATION_SCHEMAS[selection]
                and proof.get("mode") == "application-v1" and "sha" not in proof
                and proof.get("nativeAcceptance") is False
                and proof.get("originalAppAdmission") is False,
                "Original application proof differs from its selected schema")
        pin = proof.get("revision")
    require(isinstance(pin, str) and re.fullmatch(r"[a-f0-9]{40}", pin),
            "Missing immutable original Hanlin proof revision")
    return pin


def verify_application_source(root, config):
    """Obtain the genuine installed observation from the original source gate."""
    root = Path(root).resolve(strict=True)
    require(source_mode(config) == "application-v1" and config == read_config(root),
            "Application source requires its explicit committed preparation inputs")
    before = {name: committed_bytes(root, name) for name in APPLICATION_IMPLEMENTATIONS}
    binding = runpy.run_path(str(root / "Scripts/CI/final_integration_source.py"))
    # This unchanged source gate authenticates ancestry, input transition,
    # selected contract and the complete original check=True installed proof.
    vendor = binding["reviewed_vendor_source_plan"](root, config)
    require(isinstance(vendor, dict) and vendor.get("hanlin_source_mode") == "application-v1"
            and isinstance(config.get("application_source_sha"), str)
            and re.fullmatch(r"[a-f0-9]{40}", config["application_source_sha"])
            and vendor.get("application_source_sha") == config["application_source_sha"],
            "Missing authenticated application Vendor source admission")
    composed = binding["composed_vendor_module"]()
    if vendor.get("manifest") == "Scripts/CI/reviewed-integration-release-vendor.inputs.json":
        successor = binding["integration_release_vendor_module"]()
        review, _ = successor["load_review"](root, {
            "manifest": vendor.get("manifest"),
            "sha256": vendor.get("manifest_sha256")}, binding, composed)
    else:
        review = composed["load_application_review"](root, {
            "manifest": vendor.get("manifest"), "sha256": vendor.get("manifest_sha256")}, binding)
    application = review["application"]
    selection = composed["application_contract_selection"](application, binding)
    verifier = application["verifier"]
    require(verifier["path"] == "Scripts/CI/hanlin_application_source.py"
            and hashlib.sha256(before[verifier["path"]]).hexdigest() == verifier["sha256"],
            "Original application verifier differs from its reviewed binding")
    original = runpy.run_path(str(root / verifier["path"]))
    contract_path = original["CONTRACT"] if selection == "source-v1" else original["GRAPH_CONTRACT"]
    require(application["contract"]["path"] == contract_path,
            "Application contract path differs from its reviewed selection")
    contract, raw = original["selected_application_contract"](root, selection)
    require(hashlib.sha256(raw).hexdigest() == application["contract"]["sha256"],
            "Application contract differs from its reviewed binding")
    proof = vendor.get("original_hanlin_application")
    result = {"hanlin_sdk_source": proof, "hanlin_source_mode": "application-v1",
              "hanlin_application_contract": selection}
    require(proof_pin(result) == config["hanlin_gitlink"] == contract["revision"]
                == application["revision"]
            and proof["schema"] == contract["schema"]
            and proof.get("contractSHA256") == application["contract"]["sha256"]
            and proof.get("profileQualification") == original["qualified_profile"](contract),
            "Original application proof differs from its authenticated source profile")
    checkout = original["parent_destination_guard"](root, contract)
    marker = original["owned_path"](checkout, original["MARKER"])
    marker_raw = original["regular_bytes"](marker)
    require(original["json_value"](marker_raw) == proof
            and hashlib.sha256(marker_raw).hexdigest() == vendor.get("original_hanlin_marker_sha256"),
            "Original application marker changed after source admission")
    require(all(committed_bytes(root, name) == raw for name, raw in before.items()),
            "Original Hanlin consumer implementation changed during verification")
    return result
