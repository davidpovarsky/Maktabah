#!/usr/bin/env python3
"""Admit only the two reviewed original Mac-built engine artifacts.

This is component input admission. It neither constructs prior app receipts nor
grants runtime, signing or distribution credit. Historical preparation stays
unchanged when this explicit route is not selected.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import stat
import subprocess
import tarfile

MODULE = "Scripts/CI/local_engine_artifacts.py"
REVIEW = "Scripts/CI/reviewed-local-engine-artifacts.inputs.json"
REVIEW_SHA256 = "d9a63ce9c1be1c6a11ca88ec72eebf307cd045a95fe71331f4d117f10f409801"
SOURCE = "95c4e64ebbeefd2bf30fc6f3eb607d48cfb35f38"
BASELINE = "99f7927e4da72f2463417f5c2de2c4d20c6aa168"
SCOPE = "EXACT_ORIGINAL_MAC_ENGINE_ARTIFACTS_ONLY_NO_APP_ACCEPTANCE"
OTZARIA = "Vendor/OtzariaSearchEngine"
RUST = "Vendor/ZayitSearchPort/Rust"
ZAYIT = "ios-build-zayit-xcframework"
ENGINES = {"ios-build-otzaria-xcframework", ZAYIT}


def require(value, message):
    if not value:
        raise RuntimeError(message)


def checksum(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def file_record(path):
    return {"bytes": Path(path).stat().st_size, "sha256": checksum(path)}


def git(root, *args):
    return subprocess.check_output(
        ["git", "-C", str(root), *args],
        env=dict(os.environ, GIT_ATTR_NOSYSTEM="1"),
        stderr=subprocess.PIPE,
    )


def text(root, *args):
    return git(root, *args).decode().strip()


def regular(path, boundary):
    path, boundary = Path(path), Path(boundary)
    require(path.is_relative_to(boundary), "Engine input escaped its boundary")
    require(not any(p.is_symlink() for p in [path, *path.parents] if p.is_relative_to(boundary)),
            "Engine input contains a symbolic link: " + str(path))
    require(stat.S_ISREG(path.lstat().st_mode), "Engine input is not a regular file: " + str(path))
    return path


def committed(root, path):
    raw = git(root, "show", "HEAD:" + path)
    require(regular(root / path, root).read_bytes() == raw,
            "Committed engine admission input changed: " + path)
    return raw


def tree_entries(root, revision, path):
    rows = {}
    for raw in git(root, "ls-tree", "-r", "-z", revision, "--", path).split(b"\0"):
        if raw:
            meta, name = raw.decode().split("\t", 1)
            mode, kind, blob = meta.split()
            require(name not in rows, "Duplicate engine source path")
            rows[name] = {"mode": mode, "kind": kind, "blob": blob}
    return rows


def object_identity(root, revision, path):
    raw = git(root, "show", revision + ":" + path)
    mode, kind, blob = git(root, "ls-tree", revision, "--", path).decode().split("\t")[0].split()
    return {"mode": mode, "kind": kind, "blob": blob,
            "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


def load_review(root):
    root = Path(root).resolve(strict=True)
    committed(root, MODULE)
    raw = committed(root, REVIEW)
    require(hashlib.sha256(raw).hexdigest() == REVIEW_SHA256, "Local engine review identity changed")
    value = json.loads(raw)
    require(value.get("schema") == "otzaria.reviewed-local-engine-artifacts/1"
            and value.get("scope") == SCOPE and value.get("qualified_source") == SOURCE
            and value.get("baseline_engine_producer") == BASELINE
            and set(value.get("engines", {})) == ENGINES
            and all(value.get(key) is False for key in
                    ("native_acceptance", "app_acceptance", "release_acceptance")),
            "Unknown local engine admission contract")
    for row in value["engines"].values():
        for path, expected in row["receipts"].items():
            raw = committed(root, path)
            require({"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()} == expected,
                    "Original native producer receipt changed: " + path)
    return value


def verify_source(root, config, review):
    root = Path(root).resolve(strict=True)
    require(config.get("engine_producer_sha") == BASELINE
            and config.get("engine_trees") == review["baseline_engine_trees"]
            and config.get("rebuild_zayit_framework") is False,
            "Local engines require the unchanged reviewed baseline input contract")
    subprocess.run(["git", "-C", str(root), "merge-base", "--is-ancestor", SOURCE, "HEAD"],
                   check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    for path, expected in review["source_trees"].items():
        require(text(root, "rev-parse", SOURCE + ":" + path)
                == text(root, "rev-parse", "HEAD:" + path) == expected,
                "Changed compiled engine or packaging source tree: " + path)
    for path, expected in review["baseline_engine_trees"].items():
        require(text(root, "rev-parse", BASELINE + ":" + path) == expected,
                "Original engine producer identity changed: " + path)
    original = tree_entries(root, BASELINE, OTZARIA)
    current = tree_entries(root, "HEAD", OTZARIA)
    additions = review["otzaria_exact_test_additions"]
    require(original == review["otzaria_original_inputs"]
            and not set(original).intersection(additions)
            and all(p.startswith(OTZARIA + "/Tests/OccurrenceSwift/") for p in additions)
            and current == {**original, **additions},
            "Otzaria compiled input or exact standalone test additions changed")
    original_rust = tree_entries(root, BASELINE, RUST)
    modulemap = review["zayit_original_modulemap"]
    added = modulemap["path"]
    require(added == RUST + "/include/module.modulemap" and added not in original_rust
            and original_rust == review["zayit_original_rust_inputs"]
            and object_identity(root, modulemap["source"], added) == modulemap["identity"]
            and tree_entries(root, "HEAD", RUST)
                == {**original_rust, added: {k: modulemap["identity"][k] for k in ("mode", "kind", "blob")}},
            "Zayit compiled input or original packaged module map changed")
    checked = 0
    inputs = {}
    for row in review["engines"].values():
        inputs.update(row["compiled_source_objects"])
    verifier = review["original_framework_verifier"]
    inputs[verifier["path"]] = verifier["identity"]
    for path, expected in inputs.items():
        require(object_identity(root, SOURCE, path) == expected
                and object_identity(root, "HEAD", path) == expected,
                "Engine input Git identity changed: " + path)
        actual = regular(root / path, root)
        require(file_record(actual) == {key: expected[key] for key in ("bytes", "sha256")}
                and bool(actual.stat().st_mode & 0o111) == (expected["mode"] == "100755"),
                "Physical compiled engine input changed: " + path)
        checked += 1
    return {"qualified_source": SOURCE, "current_checkout": text(root, "rev-parse", "HEAD"),
            "original_engine_producer": BASELINE, "physical_inputs_verified": checked,
            "otzaria_preserved_entries": len(original), "otzaria_exact_test_additions": len(additions),
            "zayit_preserved_entries": len(original_rust), "zayit_original_packaged_modulemap": modulemap,
            "native_acceptance": False, "app_acceptance": False}


def inspect_archive(path, row):
    path = Path(path)
    regular(path, path.parent)
    require(file_record(path) == {k: row["archive"][k] for k in ("bytes", "sha256")},
            "Local framework archive is stale or substituted: " + row["framework"])
    files = {row["framework"] + "/" + name: value for name, value in row["framework_files"].items()}
    directories = {row["framework"]}
    for name in files:
        directories.update(str(p) for p in PurePosixPath(name).parents if str(p) != ".")
    seen = set()
    with tarfile.open(path) as packed:
        for member in packed.getmembers():
            name = member.name
            require(name == PurePosixPath(name).as_posix() and not name.startswith("/")
                    and "\\" not in name and ".." not in PurePosixPath(name).parts
                    and name not in seen, "Unsafe or duplicate local engine archive member")
            seen.add(name)
            if member.isdir():
                require(name in directories, "Unreviewed engine archive directory")
            else:
                require(member.isfile() and name in files and member.size == files[name]["bytes"],
                        "Unreviewed or aliased engine archive member")
                with packed.extractfile(member) as stream:
                    actual = hashlib.file_digest(stream, "sha256").hexdigest()
                require(actual == files[name]["sha256"], "Local engine archive member changed")
    require(set(files).issubset(seen) and seen.issubset(set(files) | directories),
            "Local engine archive inventory differs")
    return file_record(path)


def architecture(path):
    return set(subprocess.check_output(["xcrun", "lipo", "-archs", str(path)],
                                       stderr=subprocess.PIPE, text=True).split())


def inspect_framework(root, row):
    root = Path(root).resolve(strict=True)
    framework = root / row["destination"] / row["framework"]
    require(framework.is_dir() and not framework.is_symlink(), "Missing original local framework")
    actual = {}
    for path in sorted(framework.rglob("*")):
        require(not path.is_symlink(), "Local framework contains a symbolic link")
        if path.is_dir():
            continue
        regular(path, root)
        actual[path.relative_to(framework).as_posix()] = file_record(path)
    require(actual == row["framework_files"], "Installed local framework is stale or substituted")
    info = plistlib.loads((framework / "Info.plist").read_bytes())
    require(info.get("CFBundlePackageType") == "XFWK"
            and info.get("XCFrameworkFormatVersion") == "1.0", "Unknown local framework format")
    rows = info.get("AvailableLibraries", [])
    require(len(rows) == 2, "Local framework must contain exactly device and Simulator libraries")
    expected = {"ios-arm64": ({"arm64"}, None),
                "ios-arm64_x86_64-simulator": ({"arm64", "x86_64"}, "simulator")}
    observed = {}
    for entry in rows:
        name = entry["LibraryIdentifier"]
        require(name in expected and name not in observed, "Local framework slice identity changed")
        arches, variant = expected[name]
        require(set(entry["SupportedArchitectures"]) == arches
                and entry["SupportedPlatform"] == "ios"
                and entry.get("SupportedPlatformVariant") == variant
                and entry["LibraryPath"] == entry.get("BinaryPath", entry["LibraryPath"]) == row["library"]
                and entry["HeadersPath"] == "Headers",
                "Local framework platform or declared architecture changed")
        require(architecture(framework / name / row["library"]) == arches,
                "Local framework binary architecture changed")
        require((framework / name / "Headers" / row["header"]).is_file(),
                "Local framework original header is missing")
        observed[name] = sorted(arches)
    require(set(observed) == set(expected), "Local framework slice set changed")
    return {"framework_files": actual, "architectures": observed}


def source_plan(root, config, artifact_directory):
    root = Path(root).resolve(strict=True)
    directory = Path(artifact_directory)
    require(directory.is_absolute() and directory.is_dir() and not directory.is_symlink()
            and directory.resolve(strict=True) == directory, "Local engine archive directory must be canonical")
    review = load_review(root)
    source = verify_source(root, config, review)
    artifacts = {}
    for name, row in review["engines"].items():
        archive = directory / row["archive"]["name"]
        artifacts[name] = {"archive": str(archive), **inspect_archive(archive, row),
                           **inspect_framework(root, row)}
    return {"review": REVIEW, "review_sha256": REVIEW_SHA256,
            "directory": str(directory), "source": source, "artifacts": artifacts,
            "scope": SCOPE, "prior_app_receipt": None, "app_build_required": True,
            "engine_rebuild_skipped": True,
            "app_acceptance": False}


def zayit_plan(root, plan):
    review = load_review(Path(root))
    row = review["engines"][ZAYIT]
    return {"mode": "SOURCE_QUALIFIED_LOCAL_NATIVE_FRAMEWORK",
            "source_tree": review["source_trees"][RUST], "baseline_producer_sha": BASELINE,
            "build_script": "Vendor/ZayitSearchPort/Scripts/build-ios-xcframework.sh",
            "packaging_change": review["zayit_original_modulemap"],
            "built_files_sha256": {row["destination"] + "/" + row["framework"] + "/" + p: v["sha256"]
                                    for p, v in row["framework_files"].items()},
            "retained_archive": plan["artifacts"][ZAYIT]["archive"],
            "retained_archive_sha256": row["archive"]["sha256"],
            "status": "ORIGINAL_MAC_BUILD_COMPONENT_ONLY_NOT_APP_ACCEPTANCE"}


def admit_one(root, plan, name):
    root = Path(root)
    require(plan.get("review") == REVIEW and plan.get("review_sha256") == REVIEW_SHA256
            and plan.get("scope") == SCOPE, "Unknown local engine reuse plan")
    row = load_review(root)["engines"][name]
    expected = plan["artifacts"][name]
    archive = Path(expected["archive"])
    require(archive == Path(plan["directory"]) / row["archive"]["name"],
            "Local engine archive location changed")
    actual = inspect_archive(archive, row)
    inspected = inspect_framework(root, row)
    require(actual == {k: expected[k] for k in ("bytes", "sha256")}
            and inspected == {k: expected[k] for k in ("framework_files", "architectures")},
            "Local engine artifact changed after source admission")
    return {"name": name, "destination": row["destination"], "tar": row["archive"]["name"],
            "archive_format": "tar", "sha256": actual["sha256"], "verified_sha256": actual["sha256"],
            "bytes": actual["bytes"], "role": "EXACT_ORIGINAL_MAC_BUILD",
            "qualified_source": SOURCE, "original_native_producer_source": row["native_producer_source"],
            "review": REVIEW, "review_sha256": REVIEW_SHA256,
            "framework_files": inspected["framework_files"], "architectures": inspected["architectures"],
            "native_acceptance": False, "app_acceptance": False}


def verify_selected(root, plan):
    root = Path(root)
    review = load_review(root)
    for name, row in review["engines"].items():
        inspected = inspect_framework(root, row)
        require(inspected == {k: plan["artifacts"][name][k] for k in ("framework_files", "architectures")},
                "Local engine changed before or after app link")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", required=True)
    ap.add_argument("--artifact-directory")
    ap.add_argument("--source-only", action="store_true")
    args = ap.parse_args()
    root = Path(args.root).resolve(strict=True)
    require(args.source_only != bool(args.artifact_directory), "Select source-only or actual archive admission")
    config = json.loads((root / "Scripts/CI/hq-stage2-focused-apple.inputs.json").read_bytes())
    value = (verify_source(root, config, load_review(root)) if args.source_only
             else source_plan(root, config, args.artifact_directory))
    print(json.dumps(value, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
