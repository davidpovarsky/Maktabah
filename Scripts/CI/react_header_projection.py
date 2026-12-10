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
    config_text = ('OTHER_CFLAGS = $(inherited) -ivfsoverlay "'+str(overlay)+'"'+abi+'\n'
                   'OTHER_CPLUSPLUSFLAGS = $(inherited) -ivfsoverlay "'+str(overlay)+'"'+abi+'\n'
                   'OTHER_SWIFT_FLAGS = $(inherited) -Xcc -ivfsoverlay -Xcc "'+str(overlay)+'"'+swift_abi+'\n')
    # Xcode 27.2 build 27B52 emitted a broken explicit dependency graph
    # for the actual ExpoModulesCore PCM (missing _DarwinFoundation1).
    # Ordinary Swift module loading retains compiler type/module checks.
    # Limit the workaround to the observed SDK, toolchain and Release ABI.
    ordinary_swift_modules = (release_abi
        and xcode_version == "Xcode 27.2\nBuild version 27B52"
        and target.parent.name == "Debug-iphonesimulator")
    if ordinary_swift_modules:
        config_text += "SWIFT_ENABLE_EXPLICIT_MODULES[sdk=iphonesimulator*] = NO\n"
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
              "swiftModuleDependencyMode":"ordinary" if ordinary_swift_modules else "default",
              "xcodeVersion":xcode_version,
              "qualifiedFrameworkModified":False,"compilerAcceptance":False}
    record = output / "RESULT.json"
    if verify_existing:
        require(record.is_file() and not record.is_symlink()
                and json.loads(record.read_text()) == result,
                "Previously admitted React projection receipt changed")
    else:
        record.write_text(json.dumps(result,indent=2)+"\n")
    return result

def simulator_arguments(root, derived_data, output, *, accepted=None):
    """Bind the original Pod admission and retain identical flags for hosted tests.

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
    products = derived_data / "Build/Products/Debug-iphonesimulator/include"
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
