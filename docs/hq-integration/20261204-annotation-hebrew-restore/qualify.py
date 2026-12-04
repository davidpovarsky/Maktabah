#!/usr/bin/env python3
"""Compile exact before/restored catalogs and qualify actual Foundation lookup."""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import plistlib
import subprocess
import sys
import time


def sha(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-root", required=True, type=Path)
    parser.add_argument("--output-root", required=True, type=Path)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("Actual Apple resource tools/Foundation are required.")
    source = args.input_root.resolve()
    out = args.output_root.resolve()
    out.mkdir(parents=True, exist_ok=False)
    commands = []

    def run(name, command):
        start = time.time()
        result = subprocess.run(command, capture_output=True, text=True, timeout=60)
        (out / (name + ".stdout.txt")).write_text(result.stdout)
        (out / (name + ".stderr.txt")).write_text(result.stderr)
        commands.append({"name": name, "command": command, "exit": result.returncode,
                         "started": start, "seconds": round(time.time() - start, 4)})
        if result.returncode:
            (out / "FAILED-COMMANDS.json").write_text(json.dumps(commands, indent=2))
            raise SystemExit(result.returncode)
        return result

    bundles = {}
    for phase in ("before", "restored"):
        bundle = out / (phase + ".bundle")
        resources = bundle / "Contents" / "Resources"
        resources.mkdir(parents=True)
        (bundle / "Contents" / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "org.otzaria.validation.annotation-hebrew." + phase,
            "CFBundleName": "Annotation Hebrew Resource Qualification",
            "CFBundlePackageType": "BNDL", "CFBundleVersion": "1",
            "CFBundleDevelopmentRegion": "en",
        }))
        run(phase + "-catalog", ["xcrun", "xcstringstool", "compile",
                               str(source / phase / "Annotation.xcstrings"),
                               "--output-directory", str(resources)])
        bundles[phase] = bundle

    def resources_for(phase):
        directory = bundles[phase] / "Contents" / "Resources"
        return {str(p.relative_to(directory)): sha(p.read_bytes())
                for p in sorted(directory.rglob("*")) if p.is_file()}

    before_resources = resources_for("before")
    restored_resources = resources_for("restored")
    if set(restored_resources) - set(before_resources) != {"he.lproj/Annotation.strings"}:
        raise SystemExit("Unexpected resource set delta.")
    if any(restored_resources.get(k) != v for k, v in before_resources.items()):
        raise SystemExit("A pre-existing locale resource changed.")
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    cache = out / "module-cache"
    cache.mkdir()
    binary = out / "AnnotationHebrewLookup"
    run("swift-compile", [swiftc, "-parse-as-library", "-swift-version", "6", "-j", "1",
                         "-target", "arm64-apple-macos15.0", "-sdk", sdk,
                         "-module-cache-path", str(cache), str(source / "Lookup.swift"),
                         "-o", str(binary)])
    run("foundation-lookup", [str(binary), str(bundles["before"]), str(bundles["restored"]),
                              str(source / "expected-he.json"), str(out / "LOOKUP.json")])
    lookup = json.loads((out / "LOOKUP.json").read_text())
    if not lookup["passed"] or lookup["verifiedHebrewEntries"] != 37:
        raise SystemExit("Native lookup did not verify all original Hebrew entries.")
    inputs = {}
    for name in ["before/Annotation.xcstrings", "restored/Annotation.xcstrings",
                 "expected-he.json", "Lookup.swift", "qualify.py"]:
        p = source / name
        inputs[name] = {"bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
    manifest = {
        "inputs": inputs, "commands": commands,
        "beforeResources": before_resources, "restoredResources": restored_resources,
        "toolchain": {
            "swiftc": swiftc, "sdk": sdk,
            "swift": subprocess.check_output([swiftc, "--version"], text=True).strip(),
            "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True).strip(),
            "host": platform.platform(),
        },
        "qualification": "Two resource compiles and one Foundation resource-only executable. No original application/OS UI/SDK/storage/import execution.",
    }
    (out / "MANIFEST.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2))
    result = {
        "resourceCompileExits": [commands[0]["exit"], commands[1]["exit"]],
        "swiftCompileExit": commands[2]["exit"],
        "foundationLookupExit": commands[3]["exit"],
        "verifiedHebrewEntries": lookup["verifiedHebrewEntries"],
        "baselineHebrewBundleMissing": lookup["baselineHebrewBundleMissing"],
        "baselineHebrewMatches": lookup["baselineHebrewMatches"],
        "existingLocaleResourceBytesUnchanged": True,
        "formatChecks": lookup["formatChecks"],
        "lookupSHA256": sha((out / "LOOKUP.json").read_bytes()),
        "manifestSHA256": sha((out / "MANIFEST.json").read_bytes()),
    }
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2))
    print(json.dumps(result, ensure_ascii=False))


if __name__ == "__main__":
    main()
