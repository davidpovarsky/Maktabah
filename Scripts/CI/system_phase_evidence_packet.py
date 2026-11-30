"""Exact private files consumed by the additional system-surface verifier.

This is transport validation, never an XCTest or release acceptance producer.
Original products, corpus files, credentials and optional recordings are not
selected. The original complete private diagnostic retention keeps recordings.
"""
import hashlib
import json
from pathlib import Path, PurePosixPath, PureWindowsPath
import re
import stat
import tarfile

SYSTEM_ROOT = "artifacts/system-surfaces"
RESULT = SYSTEM_ROOT + "/RESULT.json"
POINTER = "artifacts/runtime27/system-phase-private-evidence.json"
EXTERNAL_FILES = {
    "hq-stage2/result.json",
    "artifacts/runtime27-hosted/hosted-build-receipt.json",
    "artifacts/production-native-fixture-install.json",
}
MAX_FILES = 4096
MAX_FILE_BYTES = 128 * 1024**2
MAX_UNPACKED_BYTES = 12 * 1024**3
MAX_TRANSFER_BYTES = 6 * 1024**3


def require(value, reason):
    if not value:
        raise ValueError(reason)


def sha(path):
    with Path(path).open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def encoded(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode()


def safe_name(name):
    require(isinstance(name, str) and name and "\\" not in name and "\0" not in name,
            "Invalid private system evidence name")
    path = PurePosixPath(name)
    require(not path.is_absolute() and ".." not in path.parts and path.as_posix() == name
            and not re.match(r"^[A-Za-z]:", name), "Escaping private system evidence name")
    require(name == RESULT or name.startswith(SYSTEM_ROOT + "/") or name in EXTERNAL_FILES,
            "Private packet cannot select another source, product or data root")
    require(not any(part.endswith(".xcresult") for part in path.parts)
            and path.suffix.lower() != ".mp4", "Raw result bundles/recordings retain their original private owner")
    return name


def read_json(path):
    path = Path(path)
    require(path.is_file() and not path.is_symlink() and path.resolve() == path
            and 0 < path.stat().st_size <= 64 * 1024**2, "Missing, aliased or unbounded private JSON")
    return json.loads(path.read_bytes())


def snapshot(root, name):
    name = safe_name(name)
    root, path = Path(root).resolve(strict=True), Path(root) / name
    require(path.is_file() and not path.is_symlink() and path.resolve() == path
            and path.resolve().is_relative_to(root), "Private evidence is not an owned regular file")
    before = path.stat()
    require(stat.S_ISREG(before.st_mode) and before.st_size <= MAX_FILE_BYTES,
            "Private evidence file exceeds its original verification bound")
    digest = sha(path)
    after = path.stat()
    require((before.st_ino, before.st_mtime_ns, before.st_size, before.st_mode)
            == (after.st_ino, after.st_mtime_ns, after.st_size, after.st_mode),
            "Private evidence changed while hashing")
    return {"path": name, "kind": "file", "mode": stat.S_IMODE(before.st_mode),
            "mtime_ns": before.st_mtime_ns, "inode": before.st_ino,
            "bytes": before.st_size, "sha256": digest}


def validate_inventory(entries):
    require(isinstance(entries, dict) and 0 < len(entries) <= MAX_FILES and RESULT in entries,
            "Missing or excessive private system evidence inventory")
    total = 0
    for name, row in entries.items():
        safe_name(name)
        require(isinstance(row, dict) and set(row) == {
            "path", "kind", "mode", "mtime_ns", "inode", "bytes", "sha256"},
            "Undeclared private inventory fields")
        require(row["path"] == name and row["kind"] == "file"
                and type(row["mode"]) is int and 0 <= row["mode"] <= 0o777
                and type(row["mtime_ns"]) is int and row["mtime_ns"] >= 0
                and type(row["inode"]) is int and row["inode"] >= 0
                and type(row["bytes"]) is int and 0 <= row["bytes"] <= MAX_FILE_BYTES
                and isinstance(row["sha256"], str) and re.fullmatch(r"[a-f0-9]{64}", row["sha256"]),
                "Invalid private evidence member identity")
        total += row["bytes"]
    require(total <= MAX_UNPACKED_BYTES, "Private system evidence exceeds the original handoff bound")
    return entries


def inventory(build, source, producer_build_root=None):
    """Follow the complete mandatory record graph, including nested receipts.

    Absolute producer paths in the UI input are only resolved while publishing;
    the packet itself contains normalized build-relative names, never a
    consumer-controlled root. No JSON or native evidence is rewritten.
    """
    build = Path(build).resolve(strict=True)
    producer_build_root = str(build) if producer_build_root is None else producer_build_root
    require(isinstance(producer_build_root, str) and producer_build_root, "Missing original build root identity")
    path_type = PureWindowsPath if re.match(r"^[A-Za-z]:[\\/]", producer_build_root) else PurePosixPath
    producer_root = path_type(producer_build_root)
    require(producer_root.is_absolute() and ".." not in producer_root.parts, "Invalid original build root identity")
    entries = {}

    def add(name, expected=None):
        row = snapshot(build, name)
        if expected is not None:
            require(set(expected) == {"path", "bytes", "sha256"}
                    and expected["path"] == name and expected["bytes"] == row["bytes"]
                    and expected["sha256"] == row["sha256"], "Referenced private record bytes changed")
        require(name not in entries or entries[name] == row, "Conflicting private record references")
        entries[name] = row
        require(len(entries) <= MAX_FILES, "Excessive private record closure")
        return build / name

    def record(value):
        require(isinstance(value, dict), "Missing private evidence record")
        return add(value.get("path"), value)

    def absolute(value):
        require(isinstance(value, dict) and set(value) == {"path", "sha256"}
                and isinstance(value["path"], str), "Invalid original UI input file reference")
        path = path_type(value["path"])
        require(path.is_absolute() and ".." not in path.parts and path.is_relative_to(producer_root),
                "Original UI input reference escaped the actual build")
        name = path.relative_to(producer_root).as_posix()
        row = snapshot(build, name)
        require(row["sha256"] == value["sha256"], "Original UI input reference changed")
        return add(name)

    result = read_json(add(RESULT))
    require(result.get("version") == 2 and result.get("status") == "SYSTEM_SURFACES_EXECUTED_PASS"
            and result.get("sourceRevision") == source, "Private transport requires the exact completed phase result")
    admission = read_json(record(result["admission"]))
    record(admission["buildReceipt"])
    record(admission["hostedBuildReceipt"])
    language = read_json(record(result["language"]))
    for value in language["resourceEvidence"].values():
        record(value["compiled"])
    for value in language["compiledCatalogs"]:
        absolute(value)
    if result.get("plan", {}).get("phase") == "R6":
        for value in language["r6SystemUI"].values():
            record(value)
    for original in result["originalInputs"]:
        record(original["input"])
        record(original["hostedVerification"])
        for key in ("summary", "tests", "log"):
            record(original["hostedRaw"][key])
    if result.get("plan", {}).get("phase") == "R6":
        transport = read_json(record(result["hanlinTransport"]))
        for key in ("freshOwner", "actualDevice", "trustCommand", "ca", "serverCertificate"):
            record(transport[key])
    for case in result["cases"]:
        incoming = read_json(record(case["runtimeInput"]))
        absolute(incoming["installationReport"])
        absolute(incoming["provenance"])
        for value in incoming["language"]["compiledCatalogs"]:
            absolute(value)
        for key in ("summary", "tests", "log", "processObservation"):
            record(case[key])
        for attachment in case["attachments"]:
            record(attachment)
        if incoming.get("hanlin") is not None:
            require(result.get("plan", {}).get("phase") == "R6", "R6 transport records in another phase")
            observation = read_json(record(case["hanlinObservation"]))
            for request in observation["requests"]:
                record(request["retainedRequest"])
    return validate_inventory(dict(sorted(entries.items())))


def verify_tree(root, entries):
    root = Path(root).resolve(strict=True)
    validate_inventory(entries)
    files = set()
    for path in root.rglob("*"):
        require(not path.is_symlink() and path.resolve() == path, "Private restored evidence contains a link")
        if path.is_file():
            files.add(path.relative_to(root).as_posix())
        else:
            require(path.is_dir(), "Private restored evidence contains a special file")
    require(files == set(entries), "Private restored evidence has missing or extra files")
    for name, expected in entries.items():
        actual = snapshot(root, name)
        require(all(actual[key] == expected[key] for key in ("path", "kind", "mode", "bytes", "sha256")),
                "Private restored evidence differs from its exact inventory")
    return {"files": len(entries), "bytes": sum(row["bytes"] for row in entries.values())}


def extract(archive, entries, destination, expected_bytes, expected_sha):
    """Verify the entire regular-file packet before publishing any member."""
    archive, destination = Path(archive), Path(destination)
    validate_inventory(entries)
    require(type(expected_bytes) is int and 0 < expected_bytes <= MAX_TRANSFER_BYTES
            and archive.is_file() and not archive.is_symlink()
            and archive.stat().st_size == expected_bytes and sha(archive) == expected_sha,
            "Private archive bytes changed")
    require(not destination.exists() and not destination.is_symlink(), "Private restore needs a fresh owned root")
    with tarfile.open(archive, "r:gz") as packed:
        members, seen = [], set()
        for member in packed:
            require(len(members) < len(entries) and member.name in entries and member.name not in seen,
                    "Private archive has extra or duplicate members")
            safe_name(member.name)
            row = entries[member.name]
            require(member.isfile() and not member.islnk() and not member.issym()
                    and member.size == row["bytes"] and member.mode == row["mode"],
                    "Private archive member type, size or mode changed")
            with packed.extractfile(member) as stream:
                require(hashlib.file_digest(stream, "sha256").hexdigest() == row["sha256"],
                        "Private archive member bytes changed")
            members.append(member)
            seen.add(member.name)
        require(seen == set(entries), "Private archive has missing members")
        destination.mkdir(parents=True)
        for member in members:
            path = destination / member.name
            require(path.parent.resolve().is_relative_to(destination.resolve()), "Private restore parent escaped")
            path.parent.mkdir(parents=True, exist_ok=True)
            with packed.extractfile(member) as incoming, path.open("xb") as output:
                while chunk := incoming.read(1024**2):
                    output.write(chunk)
            path.chmod(entries[member.name]["mode"])
    return verify_tree(destination, entries)
