"""Focused original-source custody controls; no SDK/native build acceptance."""
from pathlib import Path
import argparse
import copy
import hashlib
import json
import runpy
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--hanlin-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[3]
    host = runpy.run_path(str(root / "Scripts/CI/original_expo_pod_inputs.py"))
    native = runpy.run_path(str(args.hanlin_root / "Scripts/SDK/native_artifacts.py"))
    catalog = native["load_catalog"](args.hanlin_root / "docs/native-artifacts.json")
    revision = subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=args.hanlin_root, text=True).strip()
    relative = host["JSI_FACADE_SOURCE"]
    original = subprocess.check_output(
        ["git", "show", revision + ":" + relative], cwd=args.hanlin_root)
    assert not (args.hanlin_root / relative).exists(), "This control needs the real sparse SDK case"
    markers = {name: hashlib.sha256((args.hanlin_root / ".hanlin-sdk" / name).read_bytes()).hexdigest()
               for name in ("installation.json", "native-artifacts-installed.json")}
    get = host["original_jsi_facade_bytes"]
    checks = []

    def reject(name, function, message):
        try:
            function()
        except (ValueError, RuntimeError) as error:
            assert message in str(error), str(error)
            checks.append({"control": name, "result": "REJECTED", "error": str(error)})
        else:
            raise AssertionError(name + " was accepted")

    raw = get(native, catalog, args.hanlin_root, revision)
    assert raw == original and hashlib.sha256(raw).hexdigest() == catalog["inputSHA256"][relative]
    checks.append({"control": "actual_sparse_original_git_and_catalog_bytes", "result": "PASS"})
    changed = copy.deepcopy(catalog)
    changed["inputSHA256"][relative] = "0" * 64
    reject("changed_catalog_helper_digest",
           lambda: get(native, changed, args.hanlin_root, revision),
           "differs from the published catalog")
    reject("different_original_source_revision",
           lambda: get(native, catalog, args.hanlin_root, "0" * 40),
           "Native preparation input revision changed")

    with tempfile.TemporaryDirectory(prefix="otz-original-jsi-sparse-control-") as temporary:
        fixture = Path(temporary)
        path = fixture / relative
        path.parent.mkdir(parents=True)
        path.write_bytes(original)
        for command in (
                ["git", "init", "--quiet"],
                ["git", "add", relative],
                ["git", "-c", "user.name=Otzaria Source Custody Control",
                 "-c", "user.email=source-custody-control@invalid.local",
                 "-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "Original helper fixture"]):
            subprocess.run(command, cwd=fixture, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        fixture_revision = subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=fixture, text=True).strip()
        assert get(native, catalog, fixture, fixture_revision) == original
        checks.append({"control": "original_reader_materialized_exact_source", "result": "PASS"})
        path.write_bytes(original + b"\n# altered materialized helper\n")
        reject("modified_materialized_original_source",
               lambda: get(native, catalog, fixture, fixture_revision),
               "Modified native preparation input")
    assert not (args.hanlin_root / relative).exists()
    for name, expected in markers.items():
        assert hashlib.sha256((args.hanlin_root / ".hanlin-sdk" / name).read_bytes()).hexdigest() == expected
    output = {
        "schema": "otzaria.original-jsi-sparse-helper-controls/1",
        "status": "PASS_ORIGINAL_SOURCE_CUSTODY_COMPONENT",
        "hanlin_source": revision,
        "helper_source_path": relative,
        "helper_git_blob": subprocess.check_output(
            ["git", "rev-parse", revision + ":" + relative], cwd=args.hanlin_root, text=True).strip(),
        "helper_sha256": hashlib.sha256(raw).hexdigest(),
        "catalog_sha256": hashlib.sha256(
            (args.hanlin_root / "docs/native-artifacts.json").read_bytes()).hexdigest(),
        "generator_sha256": hashlib.sha256(
            (root / "Scripts/CI/original_expo_pod_inputs.py").read_bytes()).hexdigest(),
        "controls": checks,
        "installed_sdk_source_and_markers_modified": False,
        "native_builds": 0,
        "pods_installed": False,
        "application_acceptance": False,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(output, indent=2, sort_keys=True) + "\n")
    print(json.dumps(output, sort_keys=True))


if __name__ == "__main__":
    main()
