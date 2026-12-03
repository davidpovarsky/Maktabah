#!/usr/bin/env python3
"""Verify original component inputs. This script never builds or changes source."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def git(directory, *arguments):
    result = subprocess.run(["git", "-C", str(directory), *arguments],
                            capture_output=True, text=True, check=False)
    require(result.returncode == 0, "Git source check failed: " + " ".join(arguments))
    return result.stdout.strip()


def git_blob_sha1(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def verify_annotation_separation(root, record):
    item = record["annotation"]
    annotation = (root / item["remaining"]).read_bytes()
    moved = (root / item["moved"]).read_bytes()
    prefix = item["newHeader"].encode()
    require(moved.startswith(prefix), "Unexpected annotation separation header")
    resolution = moved[len(prefix):]
    require(sha256(resolution) == item["movedSHA256"],
            "Original annotation resolution body changed")
    separator = item["trailingSeparator"].encode()
    schema = record.get("schemaVersion")
    require(type(schema) is int and schema in (1, 2),
            "Unsupported source-separation schema")
    if schema == 1:
        require(sha256(annotation + separator + resolution) == item["originalSHA256"],
                "Annotation declarations do not reconstruct the original source")
        return

    reconstruction = item.get("reconstruction")
    require(isinstance(reconstruction, dict),
            "Schema 2 requires the exact annotation reconstruction")
    require(reconstruction["kind"] == "f14-extension-safe-library-resolution-v1",
            "Unknown annotation source reconstruction")
    require(separator == b"\n", "Original annotation separator changed")
    signature = b"    static func extractOtzariaBookId(from workKey: String) -> Int? {\n"
    require(annotation.count(signature) == 1 and signature not in resolution,
            "The model must own exactly one original pure book-ID helper")
    model_prefix, boundary, helper_extension = annotation.rpartition(b"\nextension Annotation {\n")
    require(boundary and helper_extension.endswith(b"}\n"),
            "Unexpected pure helper model-extension boundary")
    helper = helper_extension[:-2]
    require(helper.startswith(signature) and sha256(helper) == reconstruction["pureHelperSHA256"],
            "Original pure book-ID helper changed")
    require(resolution.count(b"#if !MAKTABAH_EXTENSION\n") == 2
            and resolution.count(b"#endif\n") == 2
            and resolution.startswith(b"// MARK: - Cross-Backend Title Resolution\n\n"
                                      b"extension Annotation {\n#if !MAKTABAH_EXTENSION\n")
            and resolution.endswith(b"#endif\n"),
            "Original annotation extension eligibility changed")
    placement = b"#endif\n}\n\n#if !MAKTABAH_EXTENSION\nenum CrossBackendAnnotationResolver {"
    require(resolution.count(placement) == 1, "Original pure helper placement changed")
    original_resolution = resolution.replace(
        placement,
        b"#endif\n\n" + helper
        + b"}\n\n#if !MAKTABAH_EXTENSION\nenum CrossBackendAnnotationResolver {",
        1,
    )
    original = model_prefix + separator + original_resolution
    origin = reconstruction["origin"]
    require(origin["path"] == item["remaining"]
            and sha256(original) == item["originalSHA256"] == origin["sha256"]
            and git_blob_sha1(original) == origin["blob"],
            "Annotation declarations do not reconstruct the exact f14 Git blob")
    require(git(root, "rev-parse", "--verify", origin["commit"] + ":" + origin["path"])
            == origin["blob"], "Original f14 annotation Git identity differs")

    # Recover the exact earlier split as well; no current hash can relabel its lineage.
    donor_resolution = original_resolution.replace(b"#if !MAKTABAH_EXTENSION\n", b"")
    donor_resolution = donor_resolution.replace(b"#endif\n", b"")
    donor_moved = prefix + donor_resolution
    donor = reconstruction["donor"]
    require(sha256(model_prefix) == donor["remainingSHA256"]
            and git_blob_sha1(model_prefix) == donor["remainingBlob"]
            and sha256(donor_moved) == donor["movedSHA256"]
            and git_blob_sha1(donor_moved) == donor["movedBlob"],
            "Original donor annotation split changed")
    for path, blob in [(item["remaining"], donor["remainingBlob"]),
                       (item["moved"], donor["movedBlob"])]:
        require(git(root, "rev-parse", "--verify", donor["commit"] + ":" + path) == blob,
                "Original donor annotation Git identity differs: " + path)
    base = reconstruction["commonBase"]
    base_source = model_prefix + separator + donor_resolution
    require(base["path"] == item["remaining"]
            and sha256(base_source) == base["sha256"]
            and git_blob_sha1(base_source) == base["blob"],
            "Original common-base annotation changed")
    require(git(root, "rev-parse", "--verify", base["commit"] + ":" + base["path"])
            == base["blob"], "Original common-base annotation Git identity differs")
    require(git(root, "merge-base", origin["commit"], donor["commit"]) == base["commit"],
            "Original annotation merge lineage differs")


def verify_separation(root, record):
    verify_annotation_separation(root, record)

    remaining = (root / record["helpers"]["remaining"]).read_bytes()
    alerts_file = (root / record["helpers"]["alerts"]).read_bytes()
    array_file = (root / record["helpers"]["array"]).read_bytes()
    alerts_prefix = record["helpers"]["alertsHeader"].encode()
    array_prefix = record["helpers"]["arrayHeader"].encode()
    require(alerts_file.startswith(alerts_prefix) and alerts_file.endswith(b"}\n"),
            "Unexpected original alert type boundary")
    require(array_file.startswith(array_prefix), "Unexpected original collection boundary")
    alerts = alerts_file[len(alerts_prefix):-2]
    array = array_file[len(array_prefix):]
    require(sha256(alerts) == record["helpers"]["alertsSHA256"], "Original alert implementation changed")
    require(sha256(array) == record["helpers"]["arraySHA256"], "Original chunked implementation changed")
    old_declaration = b"@MainActor\nclass ReusableFunc {\n"
    new_declaration = b"extension ReusableFunc {\n"
    require(remaining.count(new_declaration) == 1, "Shared helper must have one original extension")
    reconstructed = remaining.replace(new_declaration, old_declaration, 1)
    reconstructed += record["helpers"]["trailingSeparator"].encode()
    insertion = reconstructed.index(b"    #if os(macOS)\n    static func helpSearchOpt")
    reconstructed = reconstructed[:insertion] + alerts + reconstructed[insertion:] + array
    require(sha256(reconstructed) == record["helpers"]["originalSHA256"],
            "Helper declarations do not reconstruct the complete original file")

    digits_record = record["arabicDigits"]
    digits_file = (root / digits_record["moved"]).read_bytes()
    digits_prefix = digits_record["newHeader"].encode() + b"extension String {\n"
    require(digits_file.startswith(digits_prefix) and digits_file.endswith(b"}\n"),
            "Unexpected original digit conversion boundary")
    string_body, scalar_body = digits_file[len(digits_prefix):-2].split(
        b"}\n\nextension UnicodeScalar {\n")
    direct_start = string_body.index(b"    private func convertToArabicDigitsDirect()")
    scalar_start = scalar_body.index(b"    func toArabicDigit()")
    blocks = [string_body[:direct_start], string_body[direct_start:],
              scalar_body[:scalar_start], scalar_body[scalar_start:]]
    require([sha256(body) for body in blocks] == digits_record["bodySHA256"],
            "Original Arabic digit conversion implementation changed")
    reconstructed = (root / digits_record["remaining"]).read_bytes()
    for marker, body in zip([
        b"    func convertArabicIndicDigitsToASCII()",
        b"    /** Cari range",
        b"    var isArabicHarakat: Bool {",
        b"}\n\n// MARK: - Lucene Arabic Light10 Stemmer",
    ], blocks):
        require(reconstructed.count(marker) == 1, "Original digit conversion placement changed")
        offset = reconstructed.index(marker)
        reconstructed = reconstructed[:offset] + body + reconstructed[offset:]
    require(sha256(reconstructed) == digits_record["originalSHA256"],
            "Digit conversion declarations do not reconstruct the complete original file")



def verify_app_group_identifiers(root, record):
    source_commit = record["sourceCommit"]
    require(re.fullmatch(r"[0-9a-f]{40}", source_commit) is not None,
            "Invalid original App Group source identity")
    require(set(record["files"]) == {
        "Source/Otzaria/Storage/ITorahSharedContainer.swift",
        "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataEnvironment.swift",
    }, "App Group separation source inventory differs")
    for relative, entry in record["files"].items():
        current = (root / relative).read_bytes()
        require(sha256(current) == entry["currentSHA256"],
                "App Group production source differs: " + relative)
        reconstructed = current
        for change in entry["replacements"]:
            moved = change["current"].encode()
            original = change["original"].encode()
            require(reconstructed.count(moved) == 1,
                    "App Group original declaration placement changed: " + relative)
            reconstructed = reconstructed.replace(moved, original, 1)
        original = subprocess.check_output(
            ["git", "-C", str(root), "show", source_commit + ":" + relative])
        require(sha256(original) == entry["originalSHA256"] and reconstructed == original,
                "App Group production bodies do not reconstruct original source: " + relative)
    canonical = (root / record["canonicalPath"]).read_text()
    require(sha256(canonical.encode()) == record["canonicalSHA256"],
            "Canonical App Group source differs")
    for declaration in record["originalDeclarations"]:
        require(canonical.count(declaration) == 1,
                "Canonical App Group literal differs from original declaration")
    require(record["originalDeclarations"] == [
        '    static let appGroupIdentifier = "group.com.davidpovarsky.itorah"',
        '    static let chavrusaTextAppGroupIdentifier = "group.com.davidpovarsky.chavrusatext"',
    ], "Canonical App Group identifiers changed")
    return "VERIFIED_ORIGINAL_IDENTIFIER_BYTES_AND_STORAGE_OWNER"


def verify_provider(path, dependencies):
    require(path.is_absolute() and path.is_dir(), "Provider checkout must be an existing absolute path")
    for relative, expected_tree in dependencies["providerModules"].items():
        require(git(path, "rev-parse", "HEAD:" + relative) == expected_tree,
                "Original provider module tree differs: " + relative)
        verify_provider_files(path, relative)
        require(not git(path, "diff", "--name-only", "HEAD", "--", relative),
                "Original provider module has edited tracked files: " + relative)
        require(not git(path, "ls-files", "--others", "--exclude-standard", "--", relative),
                "Original provider module has untracked files: " + relative)
        require(not git(path, "ls-files", "--others", "--ignored", "--exclude-standard", "--",
                        relative + "/Sources"),
                "Original provider sources contain ignored extra inputs: " + relative)
    return "VERIFIED_ORIGINAL_MODULE_TREES"


def verify_provider_files(root, module):
    # Git's index may mark a tracked file skip-worktree or assume-unchanged.
    # Neither an unchanged HEAD tree nor an empty diff proves those bytes are
    # physically present for SwiftPM. Check the real compiler inputs as well.
    records = git(root, "ls-tree", "-rz", "--full-tree", "HEAD", "--", module)
    require(records, "Original provider module has no tracked inputs: " + module)
    for record in records.split("\0"):
        if not record:
            continue
        header, relative = record.split("\t", 1)
        mode, kind, expected_blob = header.split(" ")
        require(kind == "blob" and mode in ("100644", "100755"),
                "Unsupported original provider input mode: " + relative)
        components = Path(relative).parts
        require(not Path(relative).is_absolute() and ".." not in components,
                "Invalid original provider input path: " + relative)
        parent = root
        for component in components[:-1]:
            parent = parent / component
            require(parent.is_dir() and not parent.is_symlink(),
                    "Original provider directory is missing or redirected: " + relative)
        physical = root / relative
        require(physical.exists() and not physical.is_symlink(),
                "Original provider input is missing or redirected: " + relative)
        observed = physical.stat()
        require(stat.S_ISREG(observed.st_mode),
                "Original provider input is not a regular file: " + relative)
        require(bool(observed.st_mode & 0o111) == (mode == "100755"),
                "Original provider executable mode differs: " + relative)
        require(git_blob_sha1(physical.read_bytes()) == expected_blob,
                "Original provider physical bytes differ: " + relative)


def verify_resolved(path, dependencies):
    resolved = json.loads(path.read_text())
    actual = {pin["identity"]: pin for pin in resolved["pins"]}
    expected = {pin["identity"]: pin for pin in dependencies["externalPins"]}
    require(set(actual) == set(expected), "External dependency set differs from original pinned closure")
    for identity, pin in expected.items():
        observed = actual[identity]
        require(observed["location"] == pin["location"], "Dependency origin differs: " + identity)
        require(observed["state"] == pin["state"], "Dependency resolution differs: " + identity)
    return "VERIFIED_ORIGINAL_EXTERNAL_PINS"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shared-root", type=Path,
                        default=Path(os.environ["OTZARIA_COMPONENT_SHARED_ROOT"])
                        if "OTZARIA_COMPONENT_SHARED_ROOT" in os.environ else None)
    parser.add_argument("--resolved", type=Path,
                        help="After the sole Mac owner's resolution, validate that Package.resolved.")
    parser.add_argument("--output", type=Path, help="Optional source-verification receipt, outside tracked inputs.")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    config = Path(__file__).resolve().parent
    packet = json.loads((config / "source-inputs.json").read_text())
    dependencies = json.loads((config / "dependencies.json").read_text())
    separation = json.loads((config / "source-separation.json").read_text())
    for relative, expected in packet["files"].items():
        require(sha256((root / relative).read_bytes()) == expected, "Frozen source differs: " + relative)
    for relative in packet["completeDirectories"]:
        prefix = relative.rstrip("/") + "/"
        expected = {name for name in packet["files"] if name.startswith(prefix)}
        actual = {str(path.relative_to(root)) for path in (root / relative).rglob("*")
                  if path.is_file()}
        require(actual == expected, "Original package source inventory differs: " + relative)
    verify_separation(root, separation)
    app_groups = verify_app_group_identifiers(
        root, json.loads((config / "app-group-source-separation.json").read_text()))
    observed_cases = {}
    for suite, entry in packet["testCases"].items():
        source = (root / entry["path"]).read_text()
        names = re.findall(r"^    func (test[A-Za-z0-9_]+)\(", source, flags=re.MULTILINE)
        require(names == entry["methods"], "Original test inventory changed: " + suite)
        require(len(names) == dependencies["expectedTests"][suite], "Original case count differs: " + suite)
        observed_cases[suite] = len(names)
    result = {
        "sourceStatus": "VERIFIED_ORIGINAL_SOURCES_AND_MOVED_BODIES",
        "sourcePacketSHA256": sha256((config / "source-inputs.json").read_bytes()),
        "sourceInputCount": len(packet["files"]),
        "appGroupIdentifierSeparation": app_groups,
        "providerStatus": verify_provider(args.shared_root, dependencies)
                          if args.shared_root else "NOT_CHECKED_PHYSICAL_CHECKOUT",
        "resolutionStatus": verify_resolved(args.resolved, dependencies)
                            if args.resolved else "NOT_CHECKED_RESOLVED_FILE",
        "expectedOriginalCases": observed_cases,
        "nativeCompilation": "NOT_RUN",
        "nativeTests": "NOT_RUN",
        "applicationUI": "NOT_RUN",
    }
    serialized = json.dumps(result, ensure_ascii=False, indent=2) + "\n"
    if args.output:
        require(not args.output.exists(), "Refusing to replace an existing verification receipt")
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with args.output.open("x") as output:
            output.write(serialized)
    print(serialized, end="")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(json.dumps({"sourceStatus": "FAILED", "reason": str(error),
                          "nativeTests": "NOT_RUN"}), file=sys.stderr)
        sys.exit(1)
