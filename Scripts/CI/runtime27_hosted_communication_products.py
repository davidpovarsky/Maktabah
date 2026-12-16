"""Retain and restore original Simulator frameworks pruned by the hosted-only build."""

import hashlib
import json
from pathlib import Path
import re
import shlex
import shutil
import stat

from original_editor_sdk_routes import owned
from runtime27_release_handoff import capture, digest, require

PRODUCTS = "build/DerivedData/Build/Products/Debug-iphonesimulator"
STAGE_REPORT = "build/hq-stage2/result.json"
STAGE_LOG = "build/hq-stage2/simulator-build-for-testing.log"
LOCK = "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
SLICE = "ios-arm64_x86_64-simulator"
FRAMEWORKS = (("webrtc-xcframework", "LiveKitWebRTC"), ("livekit-ffi-xcframework", "RustLiveKitFFI"))
PINS = ("client-sdk-swift", *(package for package, _ in FRAMEWORKS))


def framework_inventory(directory):
    require(directory.is_dir() and not directory.is_symlink(), "Missing or aliased framework: " + str(directory))
    inventory = {}
    for path in [directory, *sorted(directory.rglob("*"))]:
        info = path.lstat()
        mode = stat.S_IMODE(info.st_mode)
        require(not mode & 0o7000 and (stat.S_ISDIR(info.st_mode) or stat.S_ISREG(info.st_mode)),
                "Unsupported framework member: " + str(path))
        row = {"mode": mode, "uid": info.st_uid, "gid": info.st_gid}
        if stat.S_ISREG(info.st_mode):
            row.update(sha256=digest(path), bytes=info.st_size)
        inventory[path.relative_to(directory).as_posix()] = row
    require(any("sha256" in value for value in inventory.values()), "Empty framework: " + str(directory))
    return inventory


def copy_exclusive(source, destination, inventory):
    def copy_file(original, new):
        with open(original, "rb") as incoming, open(new, "xb") as outgoing:
            shutil.copyfileobj(incoming, outgoing)
        shutil.copystat(original, new)
        return new

    require(framework_inventory(source) == inventory, "Framework changed before copy: " + str(source))
    # The root and every subdirectory must be new, and file creation is exclusive.
    shutil.copytree(source, destination, symlinks=True, copy_function=copy_file)
    require(framework_inventory(source) == framework_inventory(destination) == inventory,
            "Framework changed during exclusive copy: " + str(destination))


def stage_process_records(root, source_paths, products):
    commands = {name: [
        "builtin-process-xcframework", "--xcframework", str(package), "--platform", "ios",
        "--environment", "simulator", "--library-identifier", SLICE, "--target-path", str(products),
    ] for name, package in source_paths.items()}
    matches = {name: 0 for name in commands}
    sha256 = hashlib.sha256()
    with owned(root, STAGE_LOG, "build/").open("rb") as log:
        for raw in log:
            sha256.update(raw)
            if raw.lstrip().startswith(b"builtin-process-xcframework "):
                command = shlex.split(raw.decode())
                for name, expected in commands.items():
                    if command == expected:
                        matches[name] += 1
    require(all(count == 1 for count in matches.values()),
            "Stage B does not bind the two original Simulator framework products")
    return sha256.hexdigest(), commands


def retain_original_products(root, out, build, checkout_sha):
    pins = build.get("package_pins", {})
    if not any(package in pins for package, _ in FRAMEWORKS):
        return None
    require(all(re.fullmatch("[a-f0-9]{40}", pins.get(package, "")) for package in PINS),
            "Incomplete original LiveKit dependency pins")
    require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS" and build.get("checkout_sha") == checkout_sha,
            "LiveKit runtime products require the same-source successful Stage B build")
    report = owned(root, STAGE_REPORT, "build/")
    report_bytes = report.read_bytes()
    require(json.loads(report_bytes) == build, "Original Stage B build report changed")
    lock = owned(root, LOCK, "Maktabah.xcodeproj/")
    lock_bytes = lock.read_bytes()
    lock_sha = hashlib.sha256(lock_bytes).hexdigest()
    require(lock_sha == build.get("package_resolved_sha256") == build.get("package_resolved_after_sha256")
            and capture(root, "git", "hash-object", "--no-filters", str(lock))
            == capture(root, "git", "rev-parse", checkout_sha + ":" + LOCK),
            "Original Stage B package lock changed")
    lock_pins = {row["identity"]: row["state"].get("revision") for row in json.loads(lock_bytes)["pins"]}
    require(all(lock_pins.get(package) == pins[package] for package in PINS),
            "Original LiveKit package revisions differ from Stage B")

    products = owned(root, PRODUCTS, "build/")
    require(products.is_dir(), "Missing original Stage B Simulator products")
    paths = {name: owned(root, f"build/SourcePackages/artifacts/{package}/{name}/{name}.xcframework", "build/")
             for package, name in FRAMEWORKS}
    log_sha, commands = stage_process_records(root, paths, products)
    frameworks = {}
    for _, name in FRAMEWORKS:
        framework = name + ".framework"
        original = owned(root, f"{PRODUCTS}/{framework}", "build/")
        relative = f"{paths[name].relative_to(root).as_posix()}/{SLICE}/{framework}"
        artifact = owned(root, relative, "build/")
        original_inventory = framework_inventory(original)
        artifact_inventory = framework_inventory(artifact)
        require(all(item in entries and "sha256" in entries[item]
                    for entries in (original_inventory, artifact_inventory)
                    for item in (name, "Modules/module.modulemap", "Info.plist")),
                "Incomplete original Simulator framework: " + name)
        frameworks[name] = {"original": original.relative_to(root).as_posix(),
                            "original_inventory": original_inventory, "artifact": relative,
                            "artifact_inventory": artifact_inventory, "stage_b_process": commands[name]}

    out = owned(root, out.relative_to(root).as_posix(), "build/artifacts/")
    out.mkdir()
    for name, row in frameworks.items():
        copy_exclusive(root / row["original"], out / (name + ".framework"), row["original_inventory"])
    receipt = {"schema": "otzaria.hosted-stage-b-communication-products/1",
               "checkout_sha": checkout_sha, "stage_b_report_sha256": hashlib.sha256(report_bytes).hexdigest(),
               "stage_b_log_sha256": log_sha, "package_resolved_sha256": lock_sha,
               "original_package_pins": {package: pins[package] for package in PINS}, "frameworks": frameworks}
    with (out / "retained.json").open("x") as stream:
        json.dump(receipt, stream, indent=2, sort_keys=True)
    return receipt


def restore_original_products(root, out, receipt):
    out = owned(root, out.relative_to(root).as_posix(), "build/artifacts/")
    retained_receipt = owned(root, (out / "retained.json").relative_to(root).as_posix(), "build/artifacts/")
    require(json.loads(retained_receipt.read_bytes()) == receipt, "Retained framework receipt changed")
    require(digest(owned(root, STAGE_REPORT, "build/")) == receipt["stage_b_report_sha256"]
            and digest(owned(root, STAGE_LOG, "build/")) == receipt["stage_b_log_sha256"]
            and digest(owned(root, LOCK, "Maktabah.xcodeproj/")) == receipt["package_resolved_sha256"],
            "Original Stage B or package inputs changed before framework restoration")
    operations = {}
    for _, name in FRAMEWORKS:
        row = receipt["frameworks"][name]
        framework = name + ".framework"
        require(row["original"] == f"{PRODUCTS}/{framework}", "Framework destination changed")
        destination = owned(root, row["original"], "build/")
        original = owned(root, (out / framework).relative_to(root).as_posix(), "build/artifacts/")
        expected = row["original_inventory"]
        require(framework_inventory(original) == expected, "Retained original framework changed: " + name)
        present = destination.exists()
        if present:
            require(framework_inventory(destination) == expected, "Conflicting Simulator framework: " + name)
        operations[name] = (original, destination, expected, present)

    results = {}
    for name, (original, destination, expected, present) in operations.items():
        if not present:
            copy_exclusive(original, destination, expected)
        require(framework_inventory(destination) == expected, "Runtime framework differs: " + name)
        results[name] = {"path": destination.relative_to(root).as_posix(),
                         "status": "ALREADY_IDENTICAL" if present else "ORIGINAL_PRODUCT_RESTORED"}
    return results


def embedded_loads(app, dependencies):
    """A sibling of the built app is not installed by simctl install."""
    frameworks = app / "Frameworks"
    result = {}
    for _, name in FRAMEWORKS:
        relative = name + ".framework/" + name
        if "@rpath/" + relative not in dependencies:
            continue
        binary = frameworks / relative
        require(not any(p.is_symlink() for p in (frameworks, binary.parent, binary))
                and binary.is_file() and binary.stat().st_size > 0,
                "Missing embedded communication dependency before Simulator launch: " + relative)
        result[name] = digest(binary)
    return result


def verify_embedded_loads(root, app):
    dependencies = set()
    for image in (app / "Maktabah", app / "Maktabah.debug.dylib"):
        if image.is_file():
            listing = capture(root, "xcrun", "otool", "-L", str(image))
            dependencies.update(line.strip().split(" (", 1)[0] for line in listing.splitlines()[1:])
    return embedded_loads(app, dependencies)
