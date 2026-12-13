#!/usr/bin/env python3
"""Cross-check the upstream selected application profile against the committed consumer lock.

The checkout must come from Scripts/SDK/install.py using --lock
Scripts/CI/hanlin-current.inputs.json. A failed native install can leave a
complete profile-ready source graph. Report it separately from admission.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
LOCK = Path("Scripts/CI/hanlin-current.inputs.json")
SDK = "Vendor/HanlinSDK"


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args])


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return digest(json.dumps(value, sort_keys=True, separators=(",", ":")).encode())


def require(value, message):
    if not value:
        raise ValueError(message)


def source_blobs(checkout, pin, paths):
    """Verify every selected tracked input before native resource installation."""
    rows = git(checkout, "ls-tree", "-r", "-z", pin, "--", *paths).split(b"\0")
    require(rows[-1] == b"" and len(rows) > 1, "empty SDK source inventory")
    for row in rows[:-1]:
        metadata, name = row.split(b"\t", 1)
        mode, kind, expected = metadata.split()
        path = checkout / os.fsdecode(name)
        require(kind == b"blob" and path.is_symlink() == (mode == b"120000"),
                "source file kind differs: " + str(path))
        content = os.fsencode(os.readlink(path)) if path.is_symlink() else path.read_bytes()
        header = f"blob {len(content)}\0".encode()
        require(hashlib.sha1(header + content).hexdigest().encode() == expected,
                "source blob differs: " + str(path))
    require(not git(checkout, "status", "--porcelain", "--", *paths), "unexpected SDK source edits")
    return len(rows) - 1


def verify(root, checkout):
    lock = json.loads(git(root, "show", "HEAD:" + str(LOCK)))
    require(json.loads((root / LOCK).read_bytes()) == lock, "uncommitted lock")
    pin = lock["revision"]
    require(git(root, "rev-parse", "HEAD:" + SDK).decode().strip() == pin, "host gitlink differs")
    require(git(checkout, "rev-parse", "HEAD").decode().strip() == pin, "SDK checkout differs")
    require(git(checkout, "rev-parse", "HEAD^{tree}").decode().strip() == lock["tree"], "SDK tree differs")
    for path, expected in lock["historicalInputs"].items():
        require(digest(git(root, "show", "HEAD:" + path)) == expected, "historical receipt changed: " + path)
    for path, expected in lock["originalInputs"].items():
        require(digest(git(checkout, "show", pin + ":" + path)) == expected, "SDK input changed: " + path)
        require(digest((checkout / path).read_bytes()) == expected, "prepared input changed: " + path)
    profile = json.loads((checkout / ".hanlin-sdk/installation.json").read_bytes())
    require(profile["state"] in ("profile-ready", "installed"), "incomplete SDK profile")
    fields = {name: profile[name] for name in lock["profileFields"]}
    require(canonical(fields) == lock["profileSHA256"], "generated application graph differs")
    require(profile["revision"] == pin and profile["products"] == lock["products"], "selection differs")
    for name, expected in profile["generatedSHA256"].items():
        require(digest((checkout / name).read_bytes()) == expected, "generated file differs: " + name)
    data = json.loads((checkout / "docs/agent-sdk/unified-package-manifest.json").read_bytes())
    require(data["selectedProducts"] == lock["products"] and data["applicationModule"] == "AI_Hanlin",
            "wrong application selection")
    for path, expected in data["inputs"].items():
        require(lock["originalInputs"][path] == expected, "generator input differs: " + path)
    require(all((checkout / name).exists() for name in profile["sourcePaths"]), "incomplete source checkout")
    # The native installer can replace managed resources. Its --check owns those
    # paths after installation, while a source-only profile must still be pristine.
    checked = source_blobs(checkout, pin, profile["sourcePaths"]) if profile["state"] == "profile-ready" else None
    catalog = json.loads((checkout / "docs/native-artifacts.json").read_bytes())
    mismatches = {}
    for path, expected in catalog["inputSHA256"].items():
        actual = digest(git(checkout, "show", pin + ":" + path))
        if actual != expected:
            mismatches[path] = {"required": expected, "actual": actual}
    return dict(revision=pin, sourceGraph="verified", sourceBlobsVerified=checked,
                productCount=len(profile["products"]),
                targetCount=data["targets"], moduleCount=len(profile["targetOwners"]),
                applicationSourceCount=data["applicationSourceCount"], manifestInputs=len(data["inputs"]),
                binaryTargets=len(profile["binaryTargets"]), localPackages=len(profile["filesystemPackages"]),
                historicalInputsPreserved=len(lock["historicalInputs"]), installationState=profile["state"],
                nativeInputMismatches=mismatches, nativeAcceptance=False, releaseAcceptance=False)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--checkout", type=Path, default=ROOT / SDK)
    parser.add_argument("--source-only", action="store_true", help="Only inspect source, never admit an installation")
    args = parser.parse_args()
    report = verify(ROOT, args.checkout)
    print(json.dumps(report, sort_keys=True, indent=2), flush=True)
    if not args.source_only:
        require(args.checkout.resolve() == (ROOT / SDK).resolve(), "wrong installation destination")
        require(not report["nativeInputMismatches"], "published native inputs differ from pinned source")
        require(report["installationState"] == "installed", "native install is incomplete")
        subprocess.run([sys.executable, str(args.checkout / "Scripts/SDK/install.py"), "--check",
                        "--host-root", str(ROOT), "--lock", str(ROOT / LOCK), "--destination", SDK], check=True)


if __name__ == "__main__":
    main()
