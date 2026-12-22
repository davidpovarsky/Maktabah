#!/usr/bin/env python3
"""Check that every TorahInspectorKit pin the app builds with names one revision.

The five places (docs/FORK_DECISIONS.md, "TorahInspectorKit is pinned in five places"):
  1. Package.swift
  2. Maktabah.xcodeproj/project.pbxproj
  3. Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
  4. Vendor/HanlinSDK at its submodule commit (every Package.swift that pins the kit)
  5. Vendor/NotebookEditorSDK at its submodule commit (likewise)

The submodule commits are the ones recorded in the index. Their contents are read
from the initialized submodule, or, with --fetch, from a shallow fetch into a
temporary folder. Package.resolved files inside the SDKs belong to their own
stand-alone builds; a different revision there is reported but is not an error.

Exit status: 0 all pins agree, 1 a pin differs or is missing, 2 cannot read a submodule.
"""
import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

KIT = "TorahInspectorKit"
SUBMODULES = ["Vendor/HanlinSDK", "Vendor/NotebookEditorSDK"]
SWIFT_PIN = re.compile(r'TorahInspectorKit(?:\.git)?"\s*,\s*revision:\s*"([0-9a-f]{40})"')
PBX_PIN = re.compile(
    r'XCRemoteSwiftPackageReference "TorahInspectorKit" \*/ = \{.*?revision = ([0-9a-f]{40});', re.S)
COPIES = re.compile(r'(^|/)(docs|Documentation|evidence|fixtures)/', re.I)


def git(*args, cwd):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


def resolved_pin(text):
    pins = json.loads(text).get("pins") or json.loads(text).get("object", {}).get("pins", [])
    for pin in pins:
        if (pin.get("identity") or pin.get("package", "")).lower() == KIT.lower():
            return pin.get("state", {}).get("revision")
    return None


def sdk_reader(root, path, commit, fetch, scratch):
    """Return a function that lists and reads files of the submodule at commit."""
    local = root / path
    if (local / ".git").exists():
        try:
            git("cat-file", "-e", f"{commit}^{{commit}}", cwd=local)
            return local
        except subprocess.CalledProcessError:
            pass
    if not fetch:
        print(f"{path}: commit {commit} is not available locally. Run "
              f"'git submodule update --init {path}', or pass --fetch.", file=sys.stderr)
        sys.exit(2)
    url = git("config", "-f", ".gitmodules", f"submodule.{path}.url", cwd=root).strip()
    repo = Path(scratch) / Path(path).name
    git("init", "-q", str(repo), cwd=root)
    try:
        git("fetch", "-q", "--depth", "1", url, commit, cwd=repo)
    except subprocess.CalledProcessError as error:
        print(error.stderr, file=sys.stderr)
        sys.exit(2)
    return repo


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--fetch", action="store_true", help="fetch submodule commits that are not checked out")
    args = parser.parse_args()

    root = Path(git("rev-parse", "--show-toplevel", cwd=Path.cwd()).strip())
    found = []  # (place, revision)
    notes = []

    match = SWIFT_PIN.search((root / "Package.swift").read_text(encoding="utf-8"))
    found.append(("Package.swift", match.group(1) if match else None))
    match = PBX_PIN.search((root / "Maktabah.xcodeproj/project.pbxproj").read_text(encoding="utf-8"))
    found.append(("Maktabah.xcodeproj/project.pbxproj", match.group(1) if match else None))
    resolved = root / "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    found.append((str(resolved.relative_to(root)), resolved_pin(resolved.read_text(encoding="utf-8"))))

    with tempfile.TemporaryDirectory(prefix="kit-pins-") as scratch:
        for path in SUBMODULES:
            entry = git("ls-files", "-s", "--", path, cwd=root).split()
            if len(entry) < 2 or entry[0] != "160000":
                found.append((path, None))
                continue
            commit = entry[1]
            repo = sdk_reader(root, path, commit, args.fetch, scratch)
            files = git("ls-tree", "-r", "--name-only", commit, cwd=repo).splitlines()
            pins = 0
            for name in files:
                if COPIES.search(name):
                    continue
                if name.endswith("Package.swift"):
                    text = git("show", f"{commit}:{name}", cwd=repo)
                    for revision in SWIFT_PIN.findall(text):
                        found.append((f"{path}@{commit[:10]}:{name}", revision))
                        pins += 1
                elif name.endswith("Package.resolved"):
                    try:
                        revision = resolved_pin(git("show", f"{commit}:{name}", cwd=repo))
                    except (json.JSONDecodeError, subprocess.CalledProcessError):
                        continue
                    if revision:
                        notes.append((f"{path}@{commit[:10]}:{name}", revision))
            if pins == 0:
                found.append((f"{path}@{commit[:10]}", None))

    expected = found[0][1]
    failed = False
    for place, revision in found:
        ok = revision is not None and revision == expected
        failed |= not ok
        print(f"{'ok ' if ok else 'BAD'} {revision or 'no pin found':40}  {place}")
    for place, revision in notes:
        if revision != expected:
            print(f"note {revision}  {place} (the SDK's own stand-alone resolution; not used by the app)")
    stale = root / "Scripts/CI/prepare-swift-packages.py"
    if stale.exists():
        for revision in re.findall(r'TorahInspectorKit\.git",\s*"state":\s*\{\s*"revision":\s*"([0-9a-f]{40})"',
                                   stale.read_text(encoding="utf-8")):
            if revision != expected:
                print(f"note {revision}  {stale.relative_to(root)} (no workflow uses it)")
    if failed:
        print(f"\nTorahInspectorKit pins differ. Expected {expected} everywhere above.", file=sys.stderr)
        return 1
    print(f"\nAll TorahInspectorKit pins name {expected}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
