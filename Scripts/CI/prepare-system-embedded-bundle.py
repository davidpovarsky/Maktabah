#!/usr/bin/env python3
"""Build the original Embedded bundle from an exact, immutable system source.

This additive admission does not amend or inherit historical reviewed-vendor
receipts. It verifies committed bytes, original upstream inputs, the installed
npm lock and package versions, then binds the actual bundle and assets. It does
not claim npm tarball byte attestation, native linking, or device execution.
"""

import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile


UPSTREAM = "Vendor/SefariaMobile/Upstream"
INTEGRATION = "Vendor/SefariaMobile/Integration"
PIN = "cb649ccd31a1a61a1ee30cb82dafaad3e42aa96f"
SCHEMA = "maktabah.system-embedded-bundle/1"
SCRIPT = "Scripts/CI/prepare-system-embedded-bundle.py"
CONTRACT_PATHS = [
    SCRIPT, INTEGRATION,
    "Source/SefariaEmbedded/Bridge",
    "Source/SefariaEmbedded/Runtime",
    "Source/ChavrusaText/SystemIntegration/Background/Core/BackgroundSharedStorage.swift",
    "Source/ChavrusaText/SystemIntegration/Background/Integration/MaktabahBackgroundLibraryService.swift",
]
PACKAGES = ["expo", "expo-modules-core", "expo-file-system", "react-native",
            "metro", "@react-native/metro-config", "react-native-svg-transformer"]


class AdmissionError(RuntimeError):
    pass


def require(condition, message):
    if not condition:
        raise AdmissionError(message)


def command(arguments, cwd, env=None):
    result = subprocess.run(arguments, cwd=cwd, env=env, capture_output=True)
    if result.returncode:
        raise AdmissionError("Command failed: " + " ".join(arguments) + "\n" +
                             result.stderr.decode("utf-8", errors="replace")[-4000:])
    return result.stdout


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":")).encode("utf-8")


def stable_file(path, boundary):
    """Accept OS ancestor aliases, but no symlink within the admitted root."""
    path, boundary = Path(path), Path(boundary)
    relative = path.relative_to(boundary)
    cursor = boundary
    for part in relative.parts:
        cursor = cursor / part
        require(not cursor.is_symlink(), "Symlink input is not admitted: " + str(cursor))
    before = path.stat()
    require(stat.S_ISREG(before.st_mode), "Expected regular file: " + str(path))
    data = path.read_bytes()
    after = path.stat()
    signature = lambda value: (value.st_dev, value.st_ino, value.st_size,
                                value.st_mtime_ns, value.st_ctime_ns)
    require(signature(before) == signature(after) and len(data) == before.st_size,
            "Input changed while reading: " + str(path))
    return data


def tracked_snapshot(repository, revision, paths):
    records = command(["git", "ls-tree", "-r", "-z", revision, "--", *paths], repository)
    result = {}
    for record in records.split(b"\0"):
        if not record:
            continue
        header, name = record.split(b"\t", 1)
        mode, kind, oid = header.decode("ascii").split()
        name = name.decode("utf-8")
        require(mode in ("100644", "100755") and kind == "blob",
                "Unsupported source entry: " + name)
        data = stable_file(repository / name, repository)
        actual_oid = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        require(actual_oid == oid, "Working bytes differ from committed source: " + name)
        result[name] = {"git_blob": oid, "sha256": digest(data), "bytes": len(data)}
    require(bool(result), "No committed source inputs found")
    return result


def source_snapshot(root, source_sha):
    require(re.fullmatch(r"[0-9a-f]{40}", source_sha) is not None, "Expected full source SHA")
    require(command(["git", "rev-parse", "HEAD"], root).decode().strip() == source_sha,
            "Frozen application HEAD differs from requested source SHA")
    require(Path(command(["git", "rev-parse", "--show-toplevel"], root).decode().strip()).resolve() == root,
            "Root must be the exact application Git checkout")
    link = command(["git", "ls-tree", source_sha, "--", UPSTREAM], root).decode().split()
    require(link[:3] == ["160000", "commit", PIN], "Original upstream gitlink differs")
    upstream = root / UPSTREAM
    require(upstream.is_dir() and not upstream.is_symlink(), "Original upstream checkout is required")
    require(command(["git", "rev-parse", "HEAD"], upstream).decode().strip() == PIN,
            "Original upstream HEAD differs from the admitted pin")
    downstream = tracked_snapshot(root, source_sha, CONTRACT_PATHS)
    for required in CONTRACT_PATHS:
        require(required in downstream or any(p.startswith(required + "/") for p in downstream),
                "Missing committed contract input: " + required)
    originals = tracked_snapshot(upstream, PIN, ["."])
    for repository, scopes in ((root, [INTEGRATION]), (upstream, ["."])):
        unknown = command(["git", "ls-files", "--others", "--exclude-standard", "-z", "--", *scopes], repository)
        # Native Firebase configuration is provisioned separately and is never
        # a JavaScript module. All other untracked upstream source is rejected.
        allowed = {b"GoogleService-Info.plist", b"ios/GoogleService-Info.plist"} if repository == upstream else set()
        # Git's node_modules/ ignore rule does not match a directory symlink.
        # Its exact lock and installed package identities are admitted below.
        if repository == upstream and (upstream / "node_modules").is_symlink():
            require((upstream / "node_modules").is_dir(), "Dependency symlink target is unavailable")
            allowed.add(b"node_modules")
        unexpected = [p.decode() for p in unknown.split(b"\0") if p and p not in allowed]
        require(not unexpected, "Untracked source could change Metro resolution: " + repr(unexpected[:12]))
    return {"application": downstream, "upstream": originals}


def platform_allows(values, actual):
    if not values:
        return True
    if "!" + actual in values:
        return False
    positives = [v for v in values if not v.startswith("!")]
    return not positives or actual in positives or "any" in positives


def installed_dependencies(upstream):
    modules = (upstream / "node_modules").resolve(strict=True)
    require(modules.is_dir(), "Existing node_modules directory is required")
    wanted_bytes = stable_file(upstream / "package-lock.json", upstream)
    installed_bytes = stable_file(modules / ".package-lock.json", modules)
    wanted, installed = json.loads(wanted_bytes), json.loads(installed_bytes)
    require(wanted.get("lockfileVersion") == installed.get("lockfileVersion") == 3,
            "Expected matching npm lockfile version 3")
    probe = """const fs=require('fs'); const out={node:process.version,platform:process.platform,arch:process.arch,packages:{}};
for (const name of JSON.parse(process.argv[1])) { const file=require.resolve(name+'/package.json');
out.packages[name]={file,version:JSON.parse(fs.readFileSync(file)).version}; }
console.log(JSON.stringify(out));"""
    actual = json.loads(command(["node", "-e", probe, json.dumps(PACKAGES)], upstream))
    expected, present = wanted["packages"], installed["packages"]
    missing = []
    package_files = {}
    for path, entry in present.items():
        require(path in expected and path.startswith("node_modules/") and ".." not in Path(path).parts,
                "Unpinned installed npm package: " + path)
        require(all(entry.get(k) == expected[path].get(k) for k in ("version", "resolved", "integrity", "link")),
                "Installed npm lock identity differs: " + path)
        require(not entry.get("link"), "Linked npm package requires separate admission: " + path)
        package_file = modules / Path(path).relative_to("node_modules") / "package.json"
        contents = stable_file(package_file, modules)
        require(json.loads(contents).get("version") == entry.get("version"),
                "Installed npm package version differs: " + path)
        package_files[path] = digest(contents)
    for path, entry in expected.items():
        if not path or path in present:
            continue
        incompatible = (not platform_allows(entry.get("os"), actual["platform"]) or
                        not platform_allows(entry.get("cpu"), actual["arch"]))
        require(entry.get("optional") and incompatible, "Required npm package is absent: " + path)
        missing.append(path)
    for name, entry in actual["packages"].items():
        resolved = Path(entry["file"]).resolve()
        require(modules in resolved.parents, "Node resolved outside admitted installation: " + name)
        require(entry["version"] == expected["node_modules/" + name]["version"],
                "Node resolution version differs: " + name)
    return {"root": str(modules), "package_lock_sha256": digest(wanted_bytes),
            "installed_lock_sha256": digest(installed_bytes), "installed_package_count": len(present),
            "installed_package_manifests_sha256": digest(canonical(package_files)),
            "optional_packages_omitted_for_platform": sorted(missing), "resolved_tools": actual,
            "npm_version": command(["npm", "--version"], upstream).decode().strip(),
            "basis": "exact npm lock identities and installed manifests; not tarball byte attestation"}


def patch_admission(root):
    probe = """const fs=require('fs'),path=require('path'),crypto=require('crypto');
const p=require(process.argv[1]); const hash=s=>crypto.createHash('sha256').update(s).digest('hex');
const files=p.manifest.files.map(row=>{const file=path.join(p.upstreamDirectory,row.path),src=fs.readFileSync(file,'utf8');
const out=p.applyOriginalStoragePatch(src,file); return {path:row.path,input_sha256:hash(src),output_sha256:hash(out)};});
console.log(JSON.stringify({upstream_gitlink:p.manifest.upstream_gitlink,patch_sha256:p.manifest.patch_sha256,cache_key:p.cacheKey(),files}));"""
    return json.loads(command(["node", "-e", probe,
        str(root / INTEGRATION / "Transformers/original-storage-patch.js")], root / UPSTREAM))


def inputs(root, source_sha):
    return {"source": source_snapshot(root, source_sha),
            "dependencies": installed_dependencies(root / UPSTREAM), "path_patch": patch_admission(root)}


def output_manifest(directory):
    result = {}
    for path in sorted(directory.rglob("*")):
        require(not path.is_symlink(), "Generated output must not contain a symlink: " + str(path))
        if path.is_dir():
            continue
        data = stable_file(path, directory)
        result[path.relative_to(directory).as_posix()] = {"sha256": digest(data), "bytes": len(data)}
    require(result.get("main.jsbundle", {}).get("bytes", 0) > 0, "Metro did not produce a nonempty main.jsbundle")
    return result


def atomic_json(path, value):
    temporary = path.with_suffix(path.suffix + ".tmp")
    with temporary.open("xb") as stream:
        stream.write(json.dumps(value, indent=2, sort_keys=True).encode() + b"\n")
        stream.flush()
        os.fsync(stream.fileno())
    os.replace(temporary, path)


def build(root, source_sha, max_workers=None, check_only=False):
    require(not os.environ.get("NODE_OPTIONS") and not os.environ.get("NODE_PATH"),
            "Unadmitted NODE_OPTIONS or NODE_PATH can alter bundle execution")
    before = inputs(root, source_sha)
    summary = {"schema": SCHEMA, "source_sha": source_sha, "upstream_pin": PIN,
               "input_sha256": digest(canonical(before)), "native_runtime_executed": False,
               "native_link_validated": False}
    if check_only:
        return dict(summary, status="inputs_admitted", bundle_built=False,
                    original_files=len(before["source"]["upstream"]),
                    downstream_files=len(before["source"]["application"]))
    build_root = root / "build"
    require(not build_root.is_symlink(), "Build root may not be a symlink")
    build_root.mkdir(exist_ok=True)
    lock = build_root / ".system-embedded-bundle.lock"
    try:
        lock_fd = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    except FileExistsError as error:
        raise AdmissionError("Another bundle admission owns " + str(lock)) from error
    os.write(lock_fd, str(os.getpid()).encode())
    os.close(lock_fd)
    try:
        work = Path(tempfile.mkdtemp(prefix="system-embedded-" + source_sha[:12] + "-", dir=build_root))
        output, temporary_cache = work / "output", work / "cache"
        output.mkdir()
        temporary_cache.mkdir()
        args = ["npx", "--no-install", "react-native", "bundle", "--config", "../Integration/metro.config.embedded.js",
                "--platform", "ios", "--dev", "false", "--entry-file", "../Integration/index.embedded.js",
                "--bundle-output", str(output / "main.jsbundle"), "--assets-dest", str(output)]
        if max_workers is not None:
            require(max_workers > 0, "max-workers must be positive")
            args += ["--max-workers", str(max_workers)]
        environment = dict(os.environ, TMPDIR=str(temporary_cache), CI="1", EXPO_NO_TELEMETRY="1")
        log = work / "metro.log"
        print("Building original Metro bundle; log=" + str(log), flush=True)
        with log.open("wb") as stream:
            completed = subprocess.run(args, cwd=root / UPSTREAM, env=environment, stdout=stream, stderr=subprocess.STDOUT)
        require(completed.returncode == 0, "Original Metro command failed; inspect " + str(log))
        after = inputs(root, source_sha)
        require(before == after, "Source or installed dependency identity changed during Metro execution")
        artifacts = output_manifest(output)
        target = build_root / "jsbundle"
        require(not target.is_symlink(), "Existing bundle output may not be a symlink")
        previous = None
        if target.exists():
            require(target.is_dir(), "Existing bundle output is not a directory")
            previous = work / "prior-jsbundle"
            target.rename(previous)
        try:
            output.rename(target)
        except BaseException:
            if previous is not None and not target.exists():
                previous.rename(target)
            raise
        receipt = dict(summary, status="bundle_built_and_bound", bundle_built=True,
                       created_at=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                       command=args, log=str(log), output=str(target), artifacts=artifacts,
                       preserved_previous_output=str(previous) if previous else None, inputs=before,
                       before_after_inputs_identical=True,
                       limitation="Native extension linking, cold execution and cancellation are separate gates")
        atomic_json(work / "receipt.json", receipt)
        atomic_json(build_root / "system-embedded-bundle-receipt.json", receipt)
        return dict(summary, status=receipt["status"], bundle_built=True, output=str(target),
                    artifact_count=len(artifacts), bundle_sha256=artifacts["main.jsbundle"]["sha256"],
                    receipt=str(work / "receipt.json"), log=str(log))
    finally:
        lock.unlink()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--check-only", action="store_true")
    parser.add_argument("--max-workers", type=int)
    options = parser.parse_args()
    try:
        result = build(options.root.resolve(strict=True), options.source_sha,
                       options.max_workers, options.check_only)
        print(json.dumps(result, indent=2, sort_keys=True))
    except (AdmissionError, OSError, ValueError, KeyError) as error:
        print("System Embedded admission failed: " + str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
