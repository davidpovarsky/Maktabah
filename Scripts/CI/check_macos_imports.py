#!/usr/bin/env python3
"""Check the Xcode Mac targets' active Swift imports without an Apple SDK."""
from pathlib import Path
import runpy
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
parse = runpy.run_path(str(ROOT / "docs/hq-integration/verify_source_registration.py"))["parse"]
project, _ = parse((ROOT / "Maktabah.xcodeproj/project.pbxproj").read_text())
objects = project["objects"]
pbx = objects[project["rootObject"]]
parents = {child: key for key, group in objects.items() for child in group.get("children", [])}

# Model the Mac SDK modules used here explicitly. Unknown imports require review,
# so a new iOS-only framework cannot silently pass on the Linux runner.
SDK = set("""
Accessibility AppIntents AppKit CloudKit Cocoa Combine CoreGraphics CoreSpotlight
CoreText CryptoKit Darwin Dispatch Foundation IOKit Network OSLog ObjectiveC
Observation QuickLook SQLite3 SafariServices Security Swift SwiftUI Synchronization
Testing UniformTypeIdentifiers WidgetKit XCTest notify os
""".split())
# Product names are module names for the current Mac links. Additional modules
# exported via those packages belong here, scoped to the linking target.
TRANSITIVE = {"MaayanotBackgroundCore": {"OtzariaActionCore"}}


def path(key):
    item = objects[key]
    if key == pbx["mainGroup"] or item["sourceTree"] == "SOURCE_ROOT":
        base = ROOT
    else:
        base = path(parents[key])
    return (base / item.get("path", "")).resolve()


def mac(item):
    filters = item.get("platformFilters") or [item.get("platformFilter", "macos")]
    return "macos" in filters


def inputs(target_id):
    target = objects[target_id]
    files, modules = set(), set()
    for phase_id in target["buildPhases"]:
        phase = objects[phase_id]
        if not mac(phase):
            continue
        for key in phase.get("files", []):
            build = objects[key]
            if not mac(build):
                continue
            if phase["isa"] == "PBXSourcesBuildPhase":
                file = path(build["fileRef"])
                if file.suffix == ".swift":
                    files.add(file)
            if phase["isa"] == "PBXFrameworksBuildPhase" and "productRef" in build:
                product = objects[build["productRef"]]["productName"]
                modules.add(product)
                modules.update(TRANSITIVE.get(product, ()))
    for key in target.get("fileSystemSynchronizedGroups", []):
        group = path(key)
        excluded = {group / name for ref in objects[key].get("exceptions", [])
                    if objects[ref].get("target") == target_id
                    for name in objects[ref].get("membershipExceptions", [])}
        files.update(set(group.rglob("*.swift")) - excluded)
    if not files:
        sys.exit(f"No Swift files for {target['name']}")
    return sorted(files), modules


def configurations(item):
    refs = objects[item["buildConfigurationList"]]["buildConfigurations"]
    return {objects[key]["name"]: objects[key]["buildSettings"] for key in refs}


def scan(files, available, settings, flags):
    command = ["swiftc", "-frontend", "-emit-imported-modules", "-module-name", "ImportCheck",
               "-target", "arm64-apple-macosx" + settings["MACOSX_DEPLOYMENT_TARGET"],
               "-swift-version", settings["SWIFT_VERSION"].split(".")[0]]
    for flag in flags:
        command += ["-D", flag]
    for module in sorted(available):
        command += ["-module-can-import", module]
    output = subprocess.check_output(command + files, text=True)
    return set(output.split()) - available


if __name__ == "__main__":
    failed = False
    defaults = configurations(pbx)
    for name in ("Maktabah", "Maktabah-Direct", "MaktabahTests"):
        target_id = next(key for key in pbx["targets"] if objects[key]["name"] == name)
        target = objects[target_id]
        files, linked = inputs(target_id)
        for config, overrides in configurations(target).items():
            settings = defaults[config] | overrides
            key = "SWIFT_ACTIVE_COMPILATION_CONDITIONS"
            inherited = defaults[config].get(key, "").replace("$(inherited)", "")
            flags = overrides.get(key, "$(inherited)").replace("$(inherited)", inherited).split()
            available = SDK | linked
            if "TEST_HOST" in settings:
                available.add(Path(settings["TEST_HOST"]).name.replace(" ", "_"))
            missing = scan(files, available, settings, flags)
            print(f"{name} {config} ({len(files)} files, {flags}): "
                  + ("unavailable: " + ", ".join(sorted(missing)) if missing else "OK"))
            failed |= bool(missing)
    sys.exit(failed)
