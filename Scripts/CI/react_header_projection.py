#!/usr/bin/env python3
"""Project the authenticated original React module headers onto Xcode's copied include paths.

The qualified SDK and existing module map are never modified. Only a per-build
Clang VFS overlay and additive Xcode flags are generated. The caller must
bind the actual prepared native input receipt and exact products location.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import tarfile

def require(ok, message):
    if not ok:
        raise ValueError(message)

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def owned(root, path):
    path = Path(path)
    if not path.is_absolute():
        path = root / path
    require(path.resolve() == path and path.is_relative_to(root),
            "Projection path escaped its owned repository or uses an alias")
    return path

def dependency_headers(root, receipt, products_include):
    """Verify the original Pod's complete transitive header provider.

    Slice framework inventories contain binaries, not the XCFramework-root
    Headers. The already admitted whole dependencies archive is their source.
    """
    if "ReactNativeDependencies" not in receipt.get("embedOwner", {}).get("frameworks", []):
        return None
    configuration, separator, platform = products_include.parent.name.partition("-")
    require(separator and (configuration, platform) in (
        ("Debug", "iphonesimulator"), ("Release", "iphonesimulator"),
        ("Release", "iphoneos")), "Unsupported native dependency products")
    comparisons = [row for row in receipt.get("wholeFrameworkComparisons", [])
                   if row.get("framework") == "ReactNativeDependencies"
                   and row.get("configuration") == configuration
                   and row.get("platform") == platform]
    require(len(comparisons) == 1
            and receipt.get("embedOwner", {}).get("wholeNormalizedInventoryEqual") is True,
            "Missing original native dependency platform admission")
    record = receipt.get("archives", {}).get("dependencies")
    require(isinstance(record, dict) and isinstance(record.get("path"), str),
            "Missing original native dependency archive")
    archive = owned(root, record["path"])
    require(archive.is_relative_to(root / ".build") and archive.is_file()
            and archive.stat().st_size == record.get("bytes")
            and digest(archive) == record.get("sha256"),
            "Original native dependency archive changed")
    canonical = owned(root, "Pods/ReactNativeDependencies/Headers")
    require(canonical.is_dir(), "Missing canonical native dependency headers")
    prefix = "packages/react-native/third-party/ReactNativeDependencies.xcframework/Headers/"
    expected, expected_directories, members = {}, set(), set()
    with tarfile.open(archive, "r:gz") as original:
        for member in original:
            name = member.name.rstrip("/") if member.isdir() else member.name
            rel = PurePosixPath(name)
            require(not rel.is_absolute() and rel.as_posix() == name
                    and all(part not in ("", ".", "..") for part in rel.parts)
                    and name not in members, "Unsafe or duplicate native dependency archive member")
            members.add(name)
            if name == prefix.rstrip("/"):
                require(member.isdir(), "Invalid original native dependency header root")
                continue
            if not name.startswith(prefix):
                continue
            relative = name[len(prefix):]
            if member.isdir():
                expected_directories.add(relative)
                continue
            require(member.isfile(), "Aliased original native dependency header")
            data = original.extractfile(member).read()
            require(len(data) == member.size, "Truncated original native dependency header")
            expected[relative] = {"bytes": member.size,
                                  "sha256": hashlib.sha256(data).hexdigest()}
            expected_directories.update(str(parent) for parent in PurePosixPath(relative).parents
                                        if str(parent) != ".")
    require(expected, "Original native dependency archive has no headers")
    actual, actual_directories = {}, set()
    for directory, directories, files in os.walk(canonical, followlinks=False):
        for name in directories:
            path = owned(root, Path(directory) / name)
            require(path.is_dir(), "Invalid canonical native dependency directory")
            actual_directories.add(path.relative_to(canonical).as_posix())
        for name in files:
            path = owned(root, Path(directory) / name)
            require(path.is_file(), "Invalid canonical native dependency header")
            actual[path.relative_to(canonical).as_posix()] = {
                "bytes": path.stat().st_size, "sha256": digest(path)}
    require(actual == expected and actual_directories == expected_directories,
            "Canonical native dependency headers differ from original archive")
    inventory = json.dumps(expected, sort_keys=True, separators=(",", ":")).encode()
    return {"path": str(canonical), "archiveSHA256": record["sha256"],
            "headerCount": len(expected), "inventorySHA256": hashlib.sha256(inventory).hexdigest(),
            "configuration": configuration, "platform": platform}

def projection(root, receipt_path, receipt_sha256, products_include, output, *, verify_existing=False, xcode_version=None):
    root = Path(root).resolve(strict=True)
    receipt_path = owned(root, receipt_path)
    require(receipt_path.is_file() and digest(receipt_path) == receipt_sha256,
            "Original native input receipt changed")
    receipt = json.loads(receipt_path.read_text())
    source = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root,
                                     text=True).strip()
    require(receipt["applicationRoot"] == str(root)
            and receipt["applicationSource"] == source,
            "Native receipt belongs to another application source")
    # The original React header ABI is selected by react/debug/flags.h.
    # An admitted Release framework does not contain the Debug-only Fabric
    # methods. Keep application Debug configuration and NDEBUG unchanged.
    owner = receipt.get("embedOwner", {})
    release_abi = owner.get("actualNativeConfiguration") == "Release"
    if release_abi:
        require(owner.get("ownerTarget") == "Maktabah-iOS"
                and "React" in owner.get("frameworks", [])
                and owner.get("wholeNormalizedInventoryEqual") is True,
                "Unverified React ABI owner")
    proof = receipt["reactHeaderModulemap"]
    require(proof["schema"] == "otzaria.original-react-native-header-map/1"
            and proof["qualifiedFrameworkModified"] is False,
            "Unadmitted original header map")
    staged = proof["stagedModulemap"]
    original = owned(root, staged["path"])
    canonical = owned(root, "Pods/React-Core-prebuilt/Headers")
    copied_map = canonical / "module.modulemap"
    require(original.is_file() and copied_map.is_file()
            and not copied_map.is_symlink()
            and original.stat().st_size == staged["bytes"]
            and digest(original) == staged["sha256"]
            and copied_map.read_bytes() == original.read_bytes(),
            "Original CocoaPods module map is not exact")
    require(len(proof["slices"]) == 2 and all(
        row["sha256"] == staged["sha256"] for row in proof["slices"]),
        "Original slice maps do not agree")
    names = re.findall(r'\bheader\s+"([^"]+)"', original.read_text())
    require(names and len(names) == len(set(names)), "Invalid module header ownership")
    target = owned(root, products_include)
    require(target.name == "include" and "build" in target.relative_to(root).parts,
            "Expected an owned Xcode generated include directory")
    require(not target.exists() or target.is_dir(), "Invalid generated include root")
    dependencies = dependency_headers(root, receipt, target)
    output = owned(root, output)
    if verify_existing:
        require(output.is_dir(), "Missing previously verified React projection")
    else:
        require(not output.exists(), "Retain earlier projection outputs")
    rows = []
    for name in names:
        rel = PurePosixPath(name)
        require(not rel.is_absolute() and rel.as_posix() == name
                and all(part not in ("", ".", "..") for part in rel.parts),
                "Unsafe original header name")
        a = owned(root, canonical / name)
        b = owned(root, target / name)
        expected = proof["headersInventory"][name]
        require(a.is_file() and a.stat().st_size == expected["bytes"]
                and digest(a) == expected["sha256"],
                "Canonical original header changed: " + name)
        if b.exists():
            require(b.is_file() and b.read_bytes() == a.read_bytes(),
                    "Generated header copy differs: " + name)
        rows.append({"type":"file", "name":str(b), "external-contents":str(a)})
    overlay = output / "headers-overlay.json"
    overlay_text = json.dumps({"version":0,"case-sensitive":"true",
        "use-external-names":"true","roots":rows}, indent=2)
    if verify_existing:
        require(overlay.is_file() and not overlay.is_symlink()
                and overlay.read_text() == overlay_text,
                "Previously admitted React overlay changed")
    else:
        output.mkdir(parents=True)
        overlay.write_text(overlay_text)
    require(not any(c in str(overlay) for c in ('"', "\n", "\r")),
            "Invalid xcconfig path")
    # C++ inherits C flags through the existing generated CocoaPods settings.
    xcconfig = output / "ReactHeaderProjection.xcconfig"
    abi = " -DREACT_NATIVE_PRODUCTION=1" if release_abi else ""
    swift_abi = " -Xcc -DREACT_NATIVE_PRODUCTION=1" if release_abi else ""
    # Clang explicit scans can prune a VFS overlay after resolving physical
    # header identity. Search the authenticated canonical headers first so the
    # emitted PCM command resolves the same originals even after that pruning.
    dependency_include = ' -Xcc -I"'+dependencies["path"]+'"' if dependencies else ""
    config_text = ('OTHER_CFLAGS = $(inherited) -ivfsoverlay "'+str(overlay)+'"'+abi+'\n'
                   'OTHER_CPLUSPLUSFLAGS = $(inherited) -ivfsoverlay "'+str(overlay)+'"'+abi+'\n'
                   'OTHER_SWIFT_FLAGS = -Xcc -I"'+str(canonical)+'"'+dependency_include+' $(inherited) -Xcc -ivfsoverlay -Xcc "'+str(overlay)+'"'+swift_abi+'\n')
    # Preserve the native toolchain's module scheduling. The ordinary-mode
    # experiment failed on the original C++ interop ExpoWidgetsHost target;
    # fresh explicit target probes succeeded without changing SDK bytes.
    if verify_existing:
        require(xcconfig.is_file() and not xcconfig.is_symlink()
                and xcconfig.read_text() == config_text,
                "Previously admitted React compiler settings changed")
    else:
        xcconfig.write_text(config_text)
    result = {"source":source,"headerCount":len(rows),"receiptSHA256":receipt_sha256,
              "originalMapSHA256":staged["sha256"],"overlaySHA256":digest(overlay),
              "xcconfigSHA256":digest(xcconfig),"productsInclude":str(target),
              "reactNativeABI":"Release" if release_abi else None,
              "swiftModuleDependencyMode":"default",
              "xcodeVersion":xcode_version,
              "qualifiedFrameworkModified":False,"compilerAcceptance":False}
    if dependencies is not None:
        result["nativeDependencyHeaders"] = dependencies
    record = output / "RESULT.json"
    if verify_existing:
        require(record.is_file() and not record.is_symlink()
                and json.loads(record.read_text()) == result,
                "Previously admitted React projection receipt changed")
    else:
        record.write_text(json.dumps(result,indent=2)+"\n")
    return result

def simulator_arguments(root, derived_data, output, *, accepted=None, configuration="Debug"):
    """Bind the original Pod admission for Debug or Release Simulator builds.

    The caller's existing original native input verification remains mandatory.
    This checks source identity, every projected header and exact generated flags.
    A hosted/observer build cannot regenerate or silently alter its earlier input.
    """
    root = Path(root).resolve(strict=True)
    receipt = owned(root, os.environ.get("OTZARIA_ORIGINAL_EXPO_POD_INPUTS",
                    ".build/ci/original-expo-pods/pod-inputs.json"))
    require(receipt.is_file() and receipt.is_relative_to(root / ".build"),
            "Missing original native Pod admission for React projection")
    derived_data = owned(root, derived_data)
    output = owned(root, output)
    require(derived_data.is_relative_to(root / "build")
            and output.is_relative_to(root / "build"), "Foreign native build paths")
    require(configuration in ("Debug", "Release"), "Unsupported simulator configuration")
    products = derived_data / f"Build/Products/{configuration}-iphonesimulator/include"
    version = subprocess.check_output(["xcodebuild", "-version"], cwd=root, text=True).strip()
    result = projection(root, receipt, digest(receipt), products, output,
                        verify_existing=accepted is not None, xcode_version=version)
    require(result["reactNativeABI"] == "Release", "Missing verified original React Release ABI")
    if accepted is not None:
        require(result == accepted, "Original simulator compiler projection differs")
    return ["-xcconfig", str(output / "ReactHeaderProjection.xcconfig")], result

def archive_products_include(root, derived_data, settings):
    """Use the original archive action's observed build settings, not a guessed path."""
    root = Path(root).resolve(strict=True)
    derived = owned(root, derived_data)
    require(derived.is_relative_to(root / "build"), "Foreign archive DerivedData")
    app = [row for row in settings if row.get("target") == "Maktabah-iOS"]
    require(len(app) == 1, "Require a unique Maktabah-iOS archive settings row")
    values = app[0]["buildSettings"]
    require(values.get("CONFIGURATION") == "Release"
            and values.get("PLATFORM_NAME") == "iphoneos",
            "Require original Release device build settings")
    products = owned(root, values["BUILT_PRODUCTS_DIR"])
    require(products.is_relative_to(derived), "Archive products outside DerivedData")
    require(products.name == "Release-iphoneos", "Unexpected original device products path")
    for row in settings:
        extension = row.get("buildSettings", {})
        if extension.get("WRAPPER_EXTENSION") == "appex":
            require(extension.get("CONFIGURATION") == "Release"
                    and extension.get("PLATFORM_NAME") == "iphoneos"
                    and Path(extension["BUILT_PRODUCTS_DIR"]) == products,
                    "Archive extension has different products directory")
    return products / "include"

if __name__ == "__main__":
    ap = argparse.ArgumentParser(__doc__)
    ap.add_argument("--root", required=True)
    ap.add_argument("--receipt", required=True)
    ap.add_argument("--receipt-sha256", required=True)
    group = ap.add_mutually_exclusive_group(required=True)
    group.add_argument("--products-include")
    group.add_argument("--archive-settings", type=Path)
    ap.add_argument("--derived-data")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    products = args.products_include
    if args.archive_settings:
        require(args.derived_data, "Original archive DerivedData is required")
        products = archive_products_include(args.root,args.derived_data,
                    json.loads(args.archive_settings.read_text()))
    version = subprocess.check_output(["xcodebuild","-version"],cwd=args.root,text=True).strip() if args.archive_settings else None
    result = projection(args.root,args.receipt,args.receipt_sha256,products,args.out,xcode_version=version)
    if args.archive_settings:
        require(result["reactNativeABI"] == "Release", "Original Release React ABI is required for archive")
    print(json.dumps(result,indent=2))
