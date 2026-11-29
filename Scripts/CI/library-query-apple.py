#!/usr/bin/env python3
"""One exact-source Apple qualification for the final private Library query.

This job does not build, install or qualify the original application. It builds
the actual Host package for the iOS SDK, executes focused macOS behavior controls,
and parses the composed original iOS source. No database or simulator is copied.
"""
import argparse
import datetime
import hashlib
import importlib.util
import json
import os
import platform
import posixpath
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path, PurePosixPath


BASE_SOURCE = "d200024721ec390d8e1657546ce94bce1094e504"
HOST = "Source/ChavrusaText/UIRoutingHost"
CORE = "Source/Otzaria/Actions"
UI = "Source/Otzaria/UIRouting"
HANDOFF = "docs/hq-integration/wave2-library-query-completion-20261129/SOURCE_HANDOFF.json"
SHARED = "docs/hq-integration/wave3-library-query-completion-20261129/SOURCE_HANDOFF.json"
CONTROLS = "Scripts/CI/library-query-source-controls"
TEST_FILES = ["NativeLibraryQueryPublicationTests.swift", "NativeLibraryQueryIntentServiceTests.swift"]


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def git(repo, *args):
    return subprocess.check_output(["git", *args], cwd=repo, text=True).strip()


def verify_checkout(repo, expected):
    if not re.fullmatch(r"[0-9a-f]{40}", expected):
        raise ValueError("EXPECTED_CHECKOUT_SHA must identify the immutable job checkout")
    if git(repo, "rev-parse", "HEAD") != expected:
        raise ValueError("Checkout changed from the requested immutable source")
    if git(repo, "status", "--porcelain", "--untracked-files=no"):
        raise ValueError("Tracked source has uncommitted changes")


def prepare(repo, out, result):
    owned = json.loads((repo / HANDOFF).read_text())
    shared = json.loads((repo / SHARED).read_text())
    supplied = owned["productSwiftFiles"] + owned["targetedTestSwiftFiles"] + shared["changedProductFiles"]
    for item in supplied:
        if sha(repo / item["path"]) != item["sha256"]:
            raise ValueError("Product handoff differs from checkout: " + item["path"])
    paths = {item["path"] for item in supplied}
    for package, module in [(CORE, "OtzariaActionCore"), (UI, "OtzariaUIRouting"), (HOST, "ChavrusaUIRoutingHost")]:
        paths.add(package + "/Package.swift")
        source = repo / package / "Sources" / module
        files = sorted(p for p in source.rglob("*") if p.is_file())
        result["originalSwiftCounts"][module] = sum(p.suffix == ".swift" for p in files)
        paths.update(str(p.relative_to(repo)) for p in files)
    if result["originalSwiftCounts"]["ChavrusaUIRoutingHost"] != 53:
        raise ValueError("Expected the final, integrated Host53 source")
    paths.update([HANDOFF, SHARED, "Scripts/CI/library-query-apple.py",
                  "Scripts/CI/select-runtime27-toolchain.py", ".github/workflows/otzaria-library-query-apple.yml",
                  HOST + "/Integration/MaktabahNativeComponentBinding.swift"])
    paths.update(str(p.relative_to(repo)) for p in (repo / CONTROLS).iterdir() if p.is_file())
    manifest = [{"path": name, "bytes": (repo / name).stat().st_size, "sha256": sha(repo / name)}
                for name in sorted(paths)]
    write_json(out / "SOURCE_INPUTS.json", manifest)
    result["sourceManifestSHA256"] = sha(out / "SOURCE_INPUTS.json")
    result["sourceInputFiles"] = len(manifest)
    result["composedSwiftFiles"] = sorted({item["path"] for item in supplied
                                           if item["path"].endswith(".swift") and "/Tests/" not in item["path"]})
    package = out / "behavior-package"
    package.mkdir()
    for path, module in [(CORE, "OtzariaActionCore"), (UI, "OtzariaUIRouting"), (HOST, "ChavrusaUIRoutingHost")]:
        source = repo / path / "Sources" / module
        target = package / "Sources" / module
        shutil.copytree(source, target)
        for original in source.rglob("*"):
            if original.is_file() and sha(original) != sha(target / original.relative_to(source)):
                raise ValueError("Copied package source changed: " + str(original))
    spec = importlib.util.spec_from_file_location("library_query_source_controls", repo / CONTROLS / "generate.py")
    generator = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(generator)
    capsule = generator.generate(repo, package / "Sources/CanonicalLibraryCategorySource")
    write_json(out / "SOURCE_EXTRACTION.json", capsule)
    package_tests = package / "Tests/LibraryQueryControls"
    category_tests = package / "Tests/CanonicalLibraryCategoryControls"
    package_tests.mkdir(parents=True); category_tests.mkdir(parents=True)
    tests = [repo / HOST / "Tests/ChavrusaUIRoutingHostTests" / name for name in TEST_FILES]
    tests.append(repo / CONTROLS / "CanonicalLibraryCategoryTests.swift")
    for test in tests:
        shutil.copy2(test, (category_tests if test.name.startswith("Canonical") else package_tests) / test.name)
    names = [name for path in tests for name in re.findall(r"\bfunc (test\w+)\(", path.read_text())]
    if len(names) != 39 or len(set(names)) != len(names):
        raise ValueError("Expected 31 publication/service and 8 original-source category controls")
    result["expectedTestNames"] = names
    (package / "Package.swift").write_text('''// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "LibraryQueryExactSourceControls", platforms: [.macOS(.v15)],
    targets: [
        .target(name: "OtzariaActionCore", resources: [.process("Resources")]),
        .target(name: "OtzariaUIRouting", dependencies: ["OtzariaActionCore"], resources: [.process("Resources")]),
        .target(name: "ChavrusaUIRoutingHost", dependencies: ["OtzariaActionCore", "OtzariaUIRouting"]),
        .target(name: "CanonicalLibraryCategorySource", dependencies: ["OtzariaActionCore", "OtzariaUIRouting", "ChavrusaUIRoutingHost"], exclude: ["SOURCE_EXTRACTION.json"]),
        .testTarget(name: "LibraryQueryControls", dependencies: ["ChavrusaUIRoutingHost", "OtzariaActionCore", "OtzariaUIRouting"]),
        .testTarget(name: "CanonicalLibraryCategoryControls", dependencies: ["CanonicalLibraryCategorySource", "ChavrusaUIRoutingHost", "OtzariaUIRouting"])
    ], swiftLanguageModes: [.v6]
)
''')
    result["behaviorManifestSHA256"] = sha(package / "Package.swift")
    result["scopeBoundary"] = capsule["notQualified"]
    return manifest, package


def run(repo, out, result, name, command, timeout=360):
    log = out / (name + ".log")
    item = {"name": name, "command": [str(x) for x in command], "startedAt": utc(), "log": log.name}
    result["commands"].append(item)
    write_json(out / "RESULT.json", result)
    print("Running " + name, flush=True)
    start = time.monotonic()
    with log.open("w") as stream:
        process = subprocess.Popen(command, cwd=repo, stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
        item["pid"] = process.pid
        try:
            item["exitCode"] = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            item["timedOut"] = True
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL); process.wait()
            item["exitCode"] = process.returncode
        item["finishedAt"] = utc()
        item["durationSeconds"] = round(time.monotonic() - start, 3)
    write_json(out / "RESULT.json", result)
    if item["exitCode"] != 0 or item.get("timedOut"):
        print(log.read_text(errors="replace")[-6000:], file=sys.stderr)
        raise RuntimeError(name + " did not pass; see " + str(log))
    return log


def verify_pbx(path):
    document = json.loads(path.read_text())
    objects = document["objects"]
    main = objects[document["rootObject"]]["mainGroup"]
    wanted = HOST + "/Integration/MaktabahNativeLibraryQueryBinding.swift"
    refs = []

    def walk(key, parent, ancestors):
        if key in ancestors:
            raise ValueError("PBX group cycle")
        item = objects[key]
        tree = item.get("sourceTree", "<group>")
        if tree not in ("<group>", "SOURCE_ROOT"):
            return
        base = PurePosixPath("") if tree == "SOURCE_ROOT" else parent
        own = PurePosixPath(posixpath.normpath(str(base / item.get("path", ""))))
        if item.get("isa") == "PBXFileReference" and str(own) == wanted:
            refs.append(key)
        for child in item.get("children", []):
            walk(child, own, ancestors | {key})

    walk(main, PurePosixPath(""), set())
    if len(refs) != 1:
        raise ValueError("QueryBinding must have one canonical PBX file reference")
    memberships = []
    for item in objects.values():
        if item.get("isa") != "PBXNativeTarget":
            continue
        for phase in item.get("buildPhases", []):
            phase = objects[phase]
            if phase.get("isa") != "PBXSourcesBuildPhase":
                continue
            for build in phase.get("files", []):
                if objects[build].get("fileRef") == refs[0]:
                    memberships.append(item["name"])
    if memberships != ["Maktabah-iOS"]:
        raise ValueError("QueryBinding has incorrect target memberships: " + repr(memberships))
    return {"path": wanted, "canonicalFileReferences": len(refs), "sourcesMemberships": memberships}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prepare-only", action="store_true", help="Generate exact-source inputs without Apple qualification")
    parser.add_argument("--output", default="build/verification/library-query-apple")
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[2]
    out = repo / args.output
    out.mkdir(parents=True, exist_ok=False)
    expected = os.environ.get("EXPECTED_CHECKOUT_SHA", "")
    result = {"schema": "otzaria.library-query-focused-apple.v1", "status": "IN_PROGRESS", "startedAt": utc(),
              "expectedCheckoutSHA": expected, "integratedProductBase": BASE_SOURCE, "commands": [],
              "originalSwiftCounts": {}, "fullAppBuilds": 0, "nativeExecutions": 0,
              "corpusCopies": 0, "TestFlightUploads": 0,
              "qualification": {"originalIOSHost53": "NOT_RUN", "focusedMacOSBehavior": "NOT_RUN",
                                "composedIOSParse": "NOT_RUN", "canonicalPBXMembership": "NOT_RUN",
                                "appLocalizationCompiler": "NOT_RUN"}}
    manifest = None
    try:
        verify_checkout(repo, expected)
        manifest, package = prepare(repo, out, result)
        if args.prepare_only:
            result["status"] = "PREPARED_ONLY_NO_APPLE_QUALIFICATION"
            return 0
        if platform.system() != "Darwin":
            raise RuntimeError("Apple qualification must run on the existing xcode-27 Apple runner")
        sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
        version = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], text=True).strip()
        if not version.startswith("27."):
            raise RuntimeError("The original runtime27 SDK is required")
        result["sdk"] = {"path": sdk, "version": version}
        result["swiftVersion"] = subprocess.check_output(["xcrun", "swiftc", "--version"], text=True).strip()
        result["xcodeVersion"] = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()
        run(repo, out, result, "ios-host53", ["xcrun", "swift", "build", "--package-path", str(repo / HOST),
            "--scratch-path", str(out / "ios-host53-build"), "--triple", "arm64-apple-ios27.0-simulator",
            "--sdk", sdk, "--target", "ChavrusaUIRoutingHost", "--jobs", "2"], timeout=600)
        result["qualification"]["originalIOSHost53"] = "PASS"
        run(repo, out, result, "composed-ios-parse", ["xcrun", "swiftc", "-frontend", "-parse",
            "-swift-version", "6", "-target", "arm64-apple-ios27.0-simulator", "-sdk", sdk,
            *[str(repo / path) for path in result["composedSwiftFiles"]]], timeout=120)
        result["qualification"]["composedIOSParse"] = "PASS"
        run(repo, out, result, "pbx-to-json", ["plutil", "-convert", "json", "-o", str(out / "project.pbx.json"),
            str(repo / "Maktabah.xcodeproj/project.pbxproj")], timeout=30)
        result["pbx"] = verify_pbx(out / "project.pbx.json")
        result["qualification"]["canonicalPBXMembership"] = "PASS"
        localization_out = out / "app-localizations"; localization_out.mkdir()
        run(repo, out, result, "app-localizations", ["xcrun", "xcstringstool", "compile", "--output-directory",
            str(localization_out), str(repo / "Source/Localizable.xcstrings")], timeout=120)
        result["qualification"]["appLocalizationCompiler"] = "PASS"
        log = run(repo, out, result, "focused-behavior", ["xcrun", "swift", "test", "--package-path", str(package),
            "--scratch-path", str(out / "behavior-build"), "--configuration", "debug", "--disable-index-store",
            "--jobs", "2", "--filter", "NativeLibraryQuery|CanonicalLibraryCategory", "-Xswiftc", "-gnone"], timeout=600)
        output = log.read_text(errors="replace")
        passed = set()
        for line in output.splitlines():
            if "Test Case " in line and " passed " in line:
                passed.update(re.findall(r"\btest\w+", line))
        missing = sorted(set(result["expectedTestNames"]) - passed)
        if missing:
            raise RuntimeError("Missing individual XCTest pass evidence: " + ", ".join(missing))
        result["passedTestNames"] = sorted(passed)
        result["qualification"]["focusedMacOSBehavior"] = "PASS"
        result["status"] = "PASS_FOCUSED_APPLE_QUERY_NO_NATIVE_ACCEPTANCE"
        return 0
    except Exception as error:
        result["status"] = "FAIL_FOCUSED_APPLE_QUERY"
        result["error"] = str(error)
        print(str(error), file=sys.stderr)
        return 1
    finally:
        try:
            verify_checkout(repo, expected)
            if manifest:
                for item in manifest:
                    if sha(repo / item["path"]) != item["sha256"]:
                        raise ValueError("Bound input changed: " + item["path"])
            result["sourceUnchanged"] = True
        except Exception as error:
            result["sourceUnchanged"] = False
            result["sourceError"] = str(error)
            result["status"] = "FAIL_SOURCE_BINDING"
        result["finishedAt"] = utc()
        write_json(out / "RESULT.json", result)
        print(json.dumps({"status": result["status"], "source": expected, "result": str(out / "RESULT.json")}), flush=True)
        if result["status"].startswith("FAIL"):
            # A finally-detected source mismatch must fail the process as well as the receipt.
            raise SystemExit(1)


if __name__ == "__main__":
    sys.exit(main())
