#!/usr/bin/env python3
"""Execute the original annotation tag picker as a small, isolated AppKit component."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import platform
import subprocess
import sys
import time

FULL_SOURCES = [
    "Source/Features/Annotations/macOS/OutlineView/AnnotationTagVC.swift",
    "Source/Core/Configuration/AppLogger.swift",
    "Source/ChavrusaText/SharedOriginal/Configuration/ReusableFunc+Alerts.swift",
    "Source/UI/macOS/Add-On View/TableCellViews/CellIViewIdentifier.swift",
    "Source/UI/macOS/Add-On View/BundledArabicTextField.swift",
    "Source/Extensions/PlatformColor+Hex.swift",
]
RESOURCE_SOURCES = [
    "Source/UI/macOS/Add-On View/TableCellViews/OutlineView/Tag.xib",
    "Source/Features/Annotations/Models/Annotation.xcstrings",
]
HELPER_SOURCES = [
    "Source/Core/Configuration/ReusableFunc.swift",
    "Source/Core/TextProcessing/StringExt.swift",
]
TEST_PATH = "Tests/AnnotationTagSelection/Cases.swift"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def exact_member(source, marker):
    """Keep the complete original member bytes; only the enclosing type is a shell."""
    start = source.index(marker)
    brace = source.index("{", start)
    depth = 0
    for end in range(brace, len(source)):
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
            if depth == 0:
                return source[start:end + 1] + "\n"
    raise ValueError("Unclosed original helper: " + marker)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--output-root", required=True, type=Path)
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--phase", required=True, choices=("baseline", "candidate"))
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("This proof requires actual AppKit on macOS.")
    root = args.source_root.resolve()
    out = args.output_root.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = out / "inputs"
    inputs.mkdir()
    module_cache = out / "module-cache"
    module_cache.mkdir()
    app = out / "TagSelectionComponent.app"
    macos = app / "Contents" / "MacOS"
    resources = app / "Contents" / "Resources"
    generated = out / "generated"
    for path in (macos, resources, generated):
        path.mkdir(parents=True)
    plist = {
        "CFBundleExecutable": "TagSelectionComponent",
        "CFBundleIdentifier": "org.otzaria.validation.annotation-tag-selection." + args.phase,
        "CFBundleName": "Annotation Tag Selection Component",
        "CFBundlePackageType": "APPL",
        "CFBundleVersion": "1",
        "LSUIElement": True,
    }
    (app / "Contents" / "Info.plist").write_bytes(plistlib.dumps(plist, sort_keys=True))
    manifest = {
        "base": args.source_sha, "phase": args.phase,
        "qualification": {
            "fullProductionFiles": FULL_SOURCES,
            "originalResources": RESOURCE_SOURCES,
            "extractedUnrelatedHelpers": [],
            "submitBoundary": "In-memory @MainActor recorder; no AnnotationStore or DB exists in the component.",
            "resourceContainer": "Minimal own component bundle for original nib/catalog lookup; no original App target, SDK, SwiftPM, simulator or release build.",
            "notClaimed": ["mounted original application", "pointer/keyboard UI automation", "database persistence", "full tagging acceptance"],
        },
        "inputs": [],
    }
    for relative in FULL_SOURCES + RESOURCE_SOURCES + HELPER_SOURCES + [TEST_PATH]:
        data = (root / relative).read_bytes()
        target = inputs / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        manifest["inputs"].append({
            "path": relative, "bytes": len(data), "sha256": digest(data), "gitBlob": git_blob(data)
        })
    reusable = (inputs / HELPER_SOURCES[0]).read_text()
    string_ext = (inputs / HELPER_SOURCES[1]).read_text()
    members = [
        (HELPER_SOURCES[0], "    static func bundledArabicFont("),
        (HELPER_SOURCES[0], "    static func registerNib("),
        (HELPER_SOURCES[1], "    var localized: String {"),
    ]
    extracted = []
    for relative, marker in members:
        original = reusable if relative == HELPER_SOURCES[0] else string_ext
        member = exact_member(original, marker)
        extracted.append(member)
        manifest["qualification"]["extractedUnrelatedHelpers"].append({
            "source": relative, "marker": marker,
            "bytes": len(member.encode()), "sha256": digest(member.encode())
        })
    helpers = "import AppKit\nimport OSLog\n\nextension ReusableFunc {\n" + extracted[0] + extracted[1] + "}\n\nextension String {\n" + extracted[2] + "}\n"
    helper_path = generated / "OriginalHelperMembers.swift"
    helper_path.write_text(helpers)
    commands = []

    def run(name, command, timeout=60):
        started = time.time()
        result = subprocess.run(command, text=True, capture_output=True, timeout=timeout)
        (out / (name + ".stdout.txt")).write_text(result.stdout)
        (out / (name + ".stderr.txt")).write_text(result.stderr)
        row = {"name": name, "command": command, "exit": result.returncode,
               "started": started, "seconds": round(time.time() - started, 4)}
        commands.append(row)
        return result

    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    manifest["toolchain"] = {
        "swiftc": swiftc, "sdk": sdk,
        "swiftVersion": subprocess.check_output([swiftc, "--version"], text=True).strip(),
        "xcodeVersion": subprocess.check_output(["xcodebuild", "-version"], text=True).strip(),
        "host": platform.platform(), "machine": platform.machine(),
    }
    steps = [
        ("symbols", ["xcrun", "xcstringstool", "generate-symbols",
                     str(inputs / RESOURCE_SOURCES[1]), "--output-directory", str(generated),
                     "--language", "swift"]),
        ("catalog", ["xcrun", "xcstringstool", "compile",
                     str(inputs / RESOURCE_SOURCES[1]), "--output-directory", str(resources)]),
        ("nib", ["xcrun", "ibtool", "--compile", str(resources / "Tag.nib"),
                 str(inputs / RESOURCE_SOURCES[0])]),
    ]
    for name, command in steps:
        if run(name, command).returncode:
            manifest["commands"] = commands
            (out / "MANIFEST.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2))
            raise SystemExit("Original resource preparation failed: " + name)
    generated_sources = sorted(generated.glob("*.swift"))
    if len(generated_sources) < 2:
        raise SystemExit("Actual string-catalog Swift symbol generation missing.")
    executable = macos / "TagSelectionComponent"
    command = [swiftc, "-parse-as-library", "-swift-version", "6",
               "-strict-concurrency=complete", "-module-name", "Maktabah",
               "-target", "arm64-apple-macos15.0", "-sdk", sdk, "-j", "1",
               "-module-cache-path", str(module_cache)]
    command += [str(inputs / p) for p in FULL_SOURCES]
    command += [str(p) for p in generated_sources]
    command += [str(inputs / TEST_PATH), "-o", str(executable)]
    compilation = run("compile", command, timeout=120)
    result = {"compileExit": compilation.returncode, "runExit": None, "passed": 0, "failed": 0}
    if compilation.returncode == 0:
        execution = run("execute", [str(executable), str(out / "CASES.json")], timeout=60)
        result["runExit"] = execution.returncode
        if (out / "CASES.json").is_file():
            cases = json.loads((out / "CASES.json").read_text())
            result.update({k: cases[k] for k in ("passed", "failed", "scenarios")})
            result["casesSHA256"] = digest((out / "CASES.json").read_bytes())
    manifest["commands"] = commands
    manifest["generatedSources"] = [
        {"path": p.name, "sha256": digest(p.read_bytes())} for p in generated_sources
    ]
    manifest["resourceOutputs"] = [
        {"path": str(p.relative_to(resources)), "sha256": digest(p.read_bytes())}
        for p in sorted(resources.rglob("*")) if p.is_file()
    ]
    manifest["runnerSHA256"] = digest(Path(__file__).read_bytes())
    (out / "MANIFEST.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2))
    result["manifestSHA256"] = digest((out / "MANIFEST.json").read_bytes())
    result["phase"] = args.phase
    result["output"] = str(out)
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2))
    print(json.dumps(result, ensure_ascii=False))
    if compilation.returncode:
        raise SystemExit(compilation.returncode)
    if result["runExit"] != 0:
        raise SystemExit(result["runExit"] or 1)
    if "casesSHA256" not in result or result["failed"] != 0:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
