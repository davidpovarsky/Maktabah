#!/usr/bin/env python3
"""Build the exact assigned portable ActionCore once; never dispatch native work."""
import argparse, datetime, hashlib, json, pathlib, subprocess, sys

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    root, out = args.source.resolve(), args.output.resolve()
    package = root / "Source/Otzaria/Actions"
    production = package / "Sources/OtzariaActionCore/Engine/ActionExecutor.swift"
    expected = "68524bf1f9cc8d2326af32b29a9ed6f7d0d9681070b01b4be46c62b5df2a7be7"
    assert sha(production) == expected
    assert not out.exists(), "Existing build evidence must be reconciled, never replayed."
    out.mkdir(parents=True)
    tracked = [package / "Package.swift"] + sorted((package / "Sources/OtzariaActionCore").rglob("*"))
    before = {str(p.relative_to(root)): sha(p) for p in tracked if p.is_file()}
    (out / "SOURCE-MANIFEST.json").write_text(json.dumps(before, sort_keys=True, indent=2) + "\n")
    swift = "/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swift"
    command = [swift, "build", "--package-path", str(package), "--scratch-path", str(out / "CoreBuild"),
               "--target", "OtzariaActionCore", "--jobs", "2"]
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    with (out / "build.log").open("wb") as log:
        result = subprocess.run(command, cwd=root, stdout=log, stderr=subprocess.STDOUT, timeout=300)
    receipt = {
        "started_at": started, "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "command": command, "exit_code": result.returncode, "source_sha256": expected,
        "source_manifest_sha256": sha(out / "SOURCE-MANIFEST.json"),
        "log_sha256": sha(out / "build.log"), "native_executions": 0,
        "compiler": subprocess.run([swift, "--version"], capture_output=True, check=True).stdout.decode().strip(),
        "sources_unchanged": before == {str(p.relative_to(root)): sha(p) for p in tracked if p.is_file()}
    }
    if result.returncode == 0:
        products = out / "CoreBuild/out/Products/Debug-linux-x86_64"
        assert (products / "OtzariaActionCore.o").is_file(), "Retain actual build output; do not guess a different module."
        assert (products / "OtzariaActionCore.swiftmodule").exists()
        receipt["products_directory"] = str(products)
        receipt["artifacts"] = {str(p.relative_to(products)): sha(p) for p in sorted(products.rglob("*")) if p.is_file()}
        receipt["object_sha256"] = sha(products / "OtzariaActionCore.o")
        receipt["portable_scope"] = "Original SwiftPM ActionCore target, full actual source; no Apple frameworks or app acceptance."
    (out / "RESULT.json").write_text(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
    print(json.dumps(receipt, ensure_ascii=False))
    return result.returncode

if __name__ == "__main__":
    sys.exit(main())
