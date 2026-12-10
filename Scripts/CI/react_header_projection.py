#!/usr/bin/env python3
"""Project the authenticated original React module headers onto Xcode's copied include paths.

The qualified SDK and existing module map are never modified. Only a per-build
Clang VFS overlay and additive Xcode flags are generated. The caller must
bind the actual prepared native input receipt and exact products location.
"""
import argparse
import hashlib
import json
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

def projection(root, receipt_path, receipt_sha256, products_include, output):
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
    output.mkdir(parents=True)
    overlay = output / "headers-overlay.json"
    overlay.write_text(json.dumps({"version":0,"case-sensitive":"true",
        "use-external-names":"true","roots":rows}, indent=2))
    require(not any(c in str(overlay) for c in ('"', "\n", "\r")),
            "Invalid xcconfig path")
    # C++ inherits C flags through the existing generated CocoaPods settings.
    xcconfig = output / "ReactHeaderProjection.xcconfig"
    xcconfig.write_text('OTHER_CFLAGS = $(inherited) -ivfsoverlay "'+str(overlay)+'"\n'
                        'OTHER_SWIFT_FLAGS = $(inherited) -Xcc -ivfsoverlay -Xcc "'+str(overlay)+'"\n')
    result = {"source":source,"headerCount":len(rows),"receiptSHA256":receipt_sha256,
              "originalMapSHA256":staged["sha256"],"overlaySHA256":digest(overlay),
              "xcconfigSHA256":digest(xcconfig),"productsInclude":str(target),
              "qualifiedFrameworkModified":False,"compilerAcceptance":False}
    (output / "RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
    return result

if __name__ == "__main__":
    ap = argparse.ArgumentParser(__doc__)
    ap.add_argument("--root", required=True)
    ap.add_argument("--receipt", required=True)
    ap.add_argument("--receipt-sha256", required=True)
    ap.add_argument("--products-include", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    print(json.dumps(projection(args.root,args.receipt,args.receipt_sha256,
                               args.products_include,args.out),indent=2))
