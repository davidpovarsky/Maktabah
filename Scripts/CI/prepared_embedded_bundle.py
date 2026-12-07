"""Run the original Metro producer after authentic native preparation.

The ordinary cold producer remains unchanged. A compiler retry has real generated
host outputs, so its source observations use the existing prepared-host contract.
This adapter grants no SDK, compiler, UI, archive or distribution acceptance.
"""
import ast
import copy
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess

HQ = "Scripts/CI/hq-stage2-focused-apple.py"
PREPARED = "Scripts/CI/prepared_native_host_source.py"
BINDING = "Scripts/CI/final_integration_source.py"
RETRY = "Scripts/CI/prepared_compile_retry.py"


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def committed_module(root, name):
    path = root / name
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            "Prepared bundle verifier must be a physical original source")
    raw = path.read_bytes()
    expected = subprocess.check_output(["git", "show", "HEAD:" + name], cwd=root,
        env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0"), timeout=90)
    require(raw == expected, "Prepared bundle verifier differs from committed source: " + name)
    result = runpy.run_path(str(path))
    require(path.read_bytes() == raw, "Prepared bundle verifier changed during import")
    return result


def verify_prepared_source(root, config, report):
    """Both production admission and real boundary controls use this original gate."""
    root = Path(root)
    require(root.is_absolute() and root.resolve() == root, "Aliased prepared bundle root")
    prepared = committed_module(root, PREPARED)
    prepared["verify"](root, config, report)
    return prepared


def original_metro_command(root, bundle, retry, retained):
    """Read the exact original producer argv instead of creating another recipe."""
    path = root / HQ
    raw = path.read_bytes()
    require(retry["original_functions"](raw) == retained["original_hq_functions"],
            "Original HQ preparation, compiler or post-build functions changed")
    functions = [node for node in ast.parse(raw).body
                 if isinstance(node, ast.FunctionDef)
                 and node.name == "prepare_matching_embedded_bundle"]
    require(len(functions) == 1, "Original Metro producer is ambiguous")
    calls = [node for node in ast.walk(functions[0]) if isinstance(node, ast.Call)
             and isinstance(node.func, ast.Name) and node.func.id == "logged"]
    require(len(calls) == 1, "Original Metro logged command is ambiguous")
    call = calls[0]
    require(len(call.args) == 3 and isinstance(call.args[0], ast.List)
            and isinstance(call.args[1], ast.Constant)
            and call.args[1].value == "matching-embedded-bundle.log"
            and isinstance(call.args[2], ast.Name) and call.args[2].id == "report"
            and len(call.keywords) == 1 and call.keywords[0].arg == "cwd"
            and isinstance(call.keywords[0].value, ast.Name)
            and call.keywords[0].value.id == "vendor", "Original Metro command shape changed")
    command = []
    for node in call.args[0].elts:
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            command.append(node.value)
        elif (isinstance(node, ast.Call) and isinstance(node.func, ast.Name)
              and node.func.id == "str" and len(node.args) == 1 and not node.keywords):
            value = node.args[0]
            if isinstance(value, ast.Name) and value.id == "bundle":
                command.append(str(bundle))
            elif (isinstance(value, ast.Attribute) and value.attr == "parent"
                  and isinstance(value.value, ast.Name) and value.value.id == "bundle"):
                command.append(str(bundle.parent))
            else:
                raise RuntimeError("Original Metro producer has an unknown path expression")
        else:
            raise RuntimeError("Original Metro producer has an unknown argument")
    return command, call.args[1].value


def prepare(root, config, report, retained, logged):
    root = Path(root)
    prepared = verify_prepared_source(root, config, report)
    binding = committed_module(root, BINDING)
    retry = committed_module(root, RETRY)
    receipt = report.get("prepared_compiler_retry")
    require(isinstance(receipt, dict)
            and receipt.get("original_preparation_only") is True
            and receipt.get("prior_app_build_accepted") is False
            and receipt.get("regenerate_reviewed_embedded_bundle") is True,
            "Prepared Metro requires its explicit failed-compiler retry admission")
    _, authenticated, _, _, _, _ = retry["retained_capture"](
        root, receipt["manifest"], receipt["manifest_sha256"])
    require(authenticated == retained, "Prepared Metro uses a different original capture")
    plan = binding["reviewed_vendor_source_plan"](root, config, prepared_report=report)
    require(isinstance(plan, dict) and config.get("embedded_js_overlay_paths")
            and report["embedded_bundle_build"] == plan["embedded_bundle_build"],
            "Prepared bundle plan differs from the exact current source")
    bundle = root / "build/jsbundle/main.jsbundle"
    vendor = root / "Vendor/SefariaMobile/Upstream"
    require(bundle.is_file() and not bundle.is_symlink() and bundle.resolve() == bundle
            and vendor.is_dir() and not vendor.is_symlink() and vendor.resolve() == vendor,
            "Original Metro inputs are absent or aliased")
    historical = digest(bundle)
    require(historical == config["resource_bundle_sha256"],
            "Metro baseline is not the original verified resource bundle")
    proof = copy.deepcopy(report[prepared["FIELD"]])
    command, log_name = original_metro_command(root, bundle, retry, retained)
    phase = {
        "scope": "ORIGINAL_METRO_PRODUCER_ON_VERIFIED_PREPARED_HOST",
        "status": "ORIGINAL_PRODUCER_RUNNING",
        "source_sha": report["checkout_sha"], "manifest": receipt["manifest"],
        "manifest_sha256": receipt["manifest_sha256"], "command": command,
        "log": log_name, "working_directory": str(vendor),
        "historical_bundle_sha256": historical,
        "app_build_accepted": False, "runtime_accepted": False}
    report["prepared_embedded_bundle"] = phase
    try:
        logged(command, log_name, report, cwd=vendor)
        require(bundle.is_file() and not bundle.is_symlink() and bundle.resolve() == bundle
                and bundle.stat().st_size > 0, "Matching Metro bundle is missing or empty")
        current = digest(bundle)
        source_tree = subprocess.check_output(
            ["git", "rev-parse", "HEAD:Vendor/SefariaMobile"], cwd=root,
            env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0"), timeout=90).decode().strip()
        require(source_tree == report["embedded_bundle_build"]["source_tree"],
                "Embedded source changed during bundling")
        require(report[prepared["FIELD"]] == proof, "Original prepared phase proof was replaced")
        require(binding["reviewed_vendor_source_plan"](root, config, prepared_report=report) == plan,
                "Prepared source changed during the original Metro command")
        require(current != historical, "Historical bundle cannot be relabelled as newly built")
        report["embedded_bundle_build"]["reviewed_source_before_after"] = (
            plan["embedded_bundle_build"]["source_sha256"])
        report["embedded_bundle_build"].update(historical_bundle_sha256=historical,
            bundle_sha256=current,
            overlay_source_sha256={name: digest(root / name)
                                   for name in config["embedded_js_overlay_paths"]})
        report["resource_inputs"]["jsbundle_sha256"] = current
        # Reverify the unchanged host proof after publishing the actual Metro identity.
        prepared["verify"](root, config, report)
        require(report[prepared["FIELD"]] == proof, "Prepared proof changed after Metro publication")
        phase.update(status="ORIGINAL_METRO_ON_PREPARED_HOST_PASS",
            prepared_source_verified_before_and_after=True, bundle_sha256=current)
    except BaseException as error:
        phase.update(status="FAILED", error=type(error).__name__ + ": " + str(error))
        raise
