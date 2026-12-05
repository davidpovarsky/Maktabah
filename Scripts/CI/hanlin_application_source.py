#!/usr/bin/env python3
"""Full original Hanlin application source admission, never legacy SDK credit.

The application mode delegates to the unchanged original installer. Contract-only
verification does not run the generator, Swift, a resolver or the installer.
"""
from __future__ import annotations

import fnmatch
import hashlib
import importlib.util
import json
import os
import posixpath
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
import tempfile

REPOSITORY = "https://github.com/davidpovarsky/hanlin-ai.git"
SCHEMA = "maktabah-hanlin-original-application-source-v1"
CONTRACT = "Scripts/CI/hanlin-application-source.inputs.json"
GRAPH_SCHEMA = "maktabah-hanlin-original-application-package-graph-v1"
GRAPH_CONTRACT = "Scripts/CI/hanlin-application-package-graph.inputs.json"
SDK15_GRAPH_CONTRACT = "Scripts/CI/hanlin-application-sdk15.inputs.json"
GRAPH_INPUTS = frozenset((
    "AI_HLY/Downstream/RuntimeCore/Node/Package.swift",
    "Packages/HanlinAgentSDK/Package.swift",
    "Packages/HanlinAppExtensionsSDK/Package.swift",
    "Packages/HanlinExpoNativeAPI/Artifacts/Package.swift",
    "Packages/HanlinExpoNativeAPI/Package.swift",
    "Packages/HanlinExpoNativeAPI/Sources/Package.swift",
    "Packages/HanlinExpoRuntime/Package.swift",
    "Packages/HanlinExpoWidgetSubset/Package.swift",
    "Packages/HanlinExternalBridge/Package.swift",
    "Packages/HanlinMiniAppsBridge/Package.swift",
    "Packages/HanlinNativeScriptRuntime/Package.swift",
    "Packages/HanlinParityMiniApp/Package.swift",
    "Packages/HanlinPlatform/Package.swift",
    "Packages/HanlinPresentationSDK/Package.swift",
    "Packages/HanlinProductSplit/Package.swift",
    "Packages/HanlinQuickJS/Package.swift",
    "Packages/HanlinSefariaMiniApp/Package.swift",
    "Packages/HanlinSkillFormat/Package.swift",
    "Packages/HanlinTextStudioMiniApp/Package.swift",
    "Packages/HanlinTorahTools/Package.swift",
    "Packages/HanlinWidgetSDK/Package.swift",
    "Packages/HanlinWikipediaMiniApp/Package.swift",
    "Packages/IOSSystemLite/Package.swift",
    "Packages/TorahLibraryKit/Package.swift",
    "Scripts/SDK/application_products.json",
    "Vendor/NodeMobile/Package.swift",
))
# These are the retained original package owners, not replacement modules.
GRAPH_PACKAGES = {
    "AI_HLY/Downstream/RuntimeCore/Node": (
        "node", "HanlinNodeBridge", ("HanlinNodeBridge",)),
    "Packages/HanlinExpoNativeAPI/Artifacts": (
        "artifacts", "HanlinExpoLibffi", ("Libffi",)),
    "Packages/HanlinExpoNativeAPI/Sources": (
        "sources", "HanlinExpoNativeCore", ("HanlinExpoNativeAPICore", "HanlinExpoWorklets")),
    "Vendor/NodeMobile": (
        "nodemobile", "HanlinNodeMobileBinary", ("NodeMobile",)),
}
GRAPH_LOCAL_EDGES = frozenset((
    (".", "sources", "HanlinExpoNativeCore", "Packages/HanlinExpoNativeAPI/Sources"),
    (".", "node", "HanlinNodeBridge", "AI_HLY/Downstream/RuntimeCore/Node"),
    ("Packages/HanlinExpoNativeAPI/Sources", "artifacts", "HanlinExpoLibffi",
     "Packages/HanlinExpoNativeAPI/Artifacts"),
    ("AI_HLY/Downstream/RuntimeCore/Node", "nodemobile", "HanlinNodeMobileBinary",
     "Vendor/NodeMobile"),
))
DESTINATION = "Vendor/HanlinSDK"
MARKER = ".hanlin-sdk/maktabah-application-source.json"
INSTALLATION = ".hanlin-sdk/installation.json"
NATIVE_INSTALLATION = ".hanlin-sdk/native-artifacts-installed.json"
BOOTSTRAP = ("Scripts/SDK/install.py", "Scripts/SDK/native_artifacts.py")
GENERATOR = "Scripts/SDK/generate_manifest.py"
CATALOG = "docs/native-artifacts.json"
GENERATED = ("Package.swift", "docs/agent-sdk/unified-package-manifest.json")
CACHE_NAMES = frozenset((".build", ".swiftpm"))
PRODUCTS = (
    "HanlinAgentCore", "HanlinApplication", "HanlinChatCore", "HanlinChatUI",
    "HanlinExternalBridge", "HanlinExternalBridgeUI", "HanlinHostContracts",
    "HanlinMiniAppsBridge", "HanlinMiniAppsPicker", "HanlinPlatformContracts",
    "HanlinPresentationKit", "HanlinRichUI", "HanlinScriptUI", "HanlinTorahTools",
)
SDK15_PRODUCTS = tuple(sorted((*PRODUCTS, "HanlinScriptExtensions")))
API_PATHS = (
    "Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinAgentSession.swift",
    "AI_HLY/Downstream/SDK/HanlinApplicationHostModel.swift",
    "AI_HLY/Downstream/SDK/HanlinAssistantServices.swift",
    "AI_HLY/Downstream/SDK/HanlinAssistantConversationHost.swift",
    "AI_HLY/Downstream/SDK/HanlinOriginalToolExecution.swift",
    "AI_HLY/Downstream/SDK/HanlinApplicationContext.swift",
    "AI_HLY/Downstream/SDK/HanlinConversationView.swift",
    "AI_HLY/Downstream/SDK/HanlinApplicationBridge.swift",
)
PROFILE_FIELDS = ("generatedSHA256", "description", "descriptionSHA256", "originalDescriptionSHA256", "targetCount",
                  "binaryTargets", "managedNativeTargets", "sourcePaths", "receiptSHA256",
                  "nativePreparedSourceQualification")


def require(value, message):
    if not value:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def json_value(data):
    def unique(items):
        value = {}
        for key, item in items:
            require(key not in value, "Duplicate JSON member")
            value[key] = item
        return value
    return json.loads(data, object_pairs_hook=unique)


def git(root, *arguments):
    return subprocess.run(
        ["git", "--no-replace-objects", "-C", str(root), *arguments],
        check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=180,
        env={**os.environ, "GIT_TERMINAL_PROMPT": "0", "GIT_NO_LAZY_FETCH": "1",
             "GIT_OPTIONAL_LOCKS": "0"},
    ).stdout


def safe_relative(name):
    require(isinstance(name, str) and name and "\\" not in name,
            "Expected a relative POSIX path")
    path = PurePosixPath(name)
    require(not path.is_absolute() and all(p not in ("", ".", "..") for p in name.split("/")),
            "Path escapes its original source root")
    return path


def owned_path(root, name):
    path = root
    for part in safe_relative(name).parts:
        path = path / part
        require(not path.is_symlink(), "An original source path is aliased")
    return path


def identity(path):
    value = path.lstat()
    return (value.st_dev, value.st_ino, value.st_mode, value.st_nlink,
            value.st_uid, value.st_gid, value.st_size, value.st_mtime_ns, value.st_ctime_ns)


def regular_bytes(path):
    before = identity(path)
    require(stat.S_ISREG(before[2]), "Expected a regular original source file")
    with path.open("rb") as stream:
        opened = os.fstat(stream.fileno())
        require((opened.st_dev, opened.st_ino) == before[:2], "Source changed while opening")
        value = stream.read()
    require(identity(path) == before and len(value) == before[6], "Source changed while reading")
    return value


def fingerprint(data):
    return {"bytes": len(data), "sha256": digest(data), "gitBlob": git_blob(data)}


def verify_blob(data, expected, name):
    require(isinstance(expected, dict) and set(expected) == {"bytes", "sha256", "gitBlob"}
            and fingerprint(data) == expected, "Original source identity differs: " + name)


def hex_value(value, length):
    return isinstance(value, str) and re.fullmatch("[a-f0-9]{" + str(length) + "}", value) is not None


def require_repository(root):
    require(root.is_dir() and not root.is_symlink(), "Expected a genuine original Git checkout")
    dotgit = root / ".git"
    require(dotgit.exists() and not dotgit.is_symlink()
            and (dotgit.is_dir() or stat.S_ISREG(dotgit.lstat().st_mode)),
            "Unmanaged original source destination")
    require(Path(git(root, "rev-parse", "--show-toplevel").decode().strip()).resolve() == root.resolve(),
            "Git toplevel is not the exact original checkout")
    remote = git(root, "remote", "get-url", "origin").decode().strip()
    require(remote.rstrip("/").removesuffix(".git") == REPOSITORY.removesuffix(".git"),
            "Original source origin is not the canonical Hanlin repository")


def source_rows(contract):
    return {**contract.get("bootstrap", {}), GENERATOR: contract.get("generator"),
            CATALOG: contract.get("nativeCatalog"), **contract.get("requiredOriginalSource", {})}


def qualified_profile(contract):
    value = contract.get("profileQualification", {})
    require(value.get("status") == "QUALIFIED_ORIGINAL_GENERATOR",
            "Profile14 is pending the original generator/dump-package qualification")
    require(value.get("sourceRevision") == contract["revision"]
            and value.get("sourceTree") == contract["tree"]
            and value.get("selectedProducts") == contract["products"],
            "Qualified profile does not belong to this source")
    generated = value.get("generatedSHA256")
    require(isinstance(generated, dict) and set(generated) == set(GENERATED)
            and all(hex_value(v, 64) for v in generated.values())
            and hex_value(value.get("descriptionSHA256"), 64)
            and hex_value(value.get("originalDescriptionSHA256"), 64)
            and hex_value(value.get("receiptSHA256"), 64)
            and type(value.get("targetCount")) is int and value["targetCount"] > 0,
            "Qualified original generator output identities are incomplete")
    description = value.get("description")
    require(isinstance(description, dict) and isinstance(description.get("targets"), list)
            and isinstance(description.get("products"), list)
            and digest(json.dumps(description, sort_keys=True, separators=(",", ":")).encode())
                == value["descriptionSHA256"], "Original root description identity differs")
    paths = value.get("sourcePaths")
    require(isinstance(paths, list) and paths and all(isinstance(p, str) for p in paths)
            and paths == sorted(set(paths)), "Qualified original selected_source_paths are required")
    for path in paths:
        safe_relative(path)
    targets = value.get("binaryTargets")
    require(isinstance(targets, list) and targets, "Qualified original binary target records are required")
    names = []
    for target in targets:
        require(isinstance(target, dict) and target.get("type") == "binary"
                and isinstance(target.get("name"), str)
                and re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", target["name"]),
                "Malformed qualified original binary target")
        names.append(target["name"])
        if target.get("path") is not None:
            safe_relative(target["path"])
        else:
            require(isinstance(target.get("url"), str) and target["url"].startswith("https://")
                    and hex_value(target.get("checksum"), 64), "Qualified URL binary identity is incomplete")
    require(len(names) == len(set(names)), "Duplicate qualified binary target")
    managed = value.get("managedNativeTargets")
    require(isinstance(managed, list) and managed and all(isinstance(p, str) for p in managed)
            and managed == sorted(set(managed)) and set(managed).issubset(names),
            "Qualified managed native target set is required")
    prepared = value.get("nativePreparedSourceQualification")
    require(isinstance(prepared, dict)
            and prepared.get("status") == "QUALIFIED_ORIGINAL_PUBLISHED_SUPPORT"
            and prepared.get("target") == "HanlinExpoWidgetRuntimeSupport"
            and prepared.get("sourceRevision") == contract["revision"]
            and prepared.get("sourceTree") == contract["tree"]
            and hex_value(prepared.get("archiveSHA256"), 64)
            and type(prepared.get("archiveBytes")) is int and prepared["archiveBytes"] > 0
            and hex_value(prepared.get("bindingSHA256"), 64),
            "Independent immutable published native source qualification is required")
    files = prepared.get("filesSHA256")
    require(isinstance(files, dict) and len(files) == 5
            and all(hex_value(v, 64) for v in files.values()),
            "Independent immutable published native file qualification is incomplete")
    for name in files:
        safe_relative(name)
    return value


def verify_prepared_source_qualification(profile, catalog, native):
    prepared = profile["nativePreparedSourceQualification"]
    record = next((row for row in catalog["supportArtifacts"]
                   if row["target"] == prepared["target"]), None)
    require(catalog.get("state") == "published" and record is not None
            and record["checksum"] == prepared["archiveSHA256"]
            and record["bytes"] == prepared["archiveBytes"]
            and set(prepared["filesSHA256"]) == native.PREPARED_WIDGET_FILES,
            "Independent native source qualification differs from the original catalog/helper")
    return prepared["filesSHA256"]


def read_contract(root):
    raw = regular_bytes(owned_path(root, CONTRACT))
    require(raw == git(root, "show", "HEAD:" + CONTRACT),
            "Application source contract is not its committed host input")
    value = json_value(raw)
    require(value.get("schema") == SCHEMA and value.get("repository") == REPOSITORY
            and value.get("packageName") == "HanlinSDK" and value.get("destination") == DESTINATION
            and value.get("runtimeAcceptance") is False, "Unexpected application contract or acceptance scope")
    require(hex_value(value.get("revision"), 40) and hex_value(value.get("tree"), 40),
            "Application source needs exact original commit and tree")
    require(value.get("products") == list(PRODUCTS), "Actual Maktabah application products differ")
    require(set(value.get("bootstrap", {})) == set(BOOTSTRAP)
            and set(value.get("requiredOriginalSource", {})) == set(API_PATHS),
            "Original bootstrap or API inventory differs")
    inputs = value.get("manifestInputs")
    require(isinstance(inputs, dict) and len(inputs) == 22
            and "Scripts/SDK/application_products.json" in inputs
            and sum(len(safe_relative(p).parts) == 3 and p.startswith("Packages/")
                    and p.endswith("/Package.swift") for p in inputs) == 21,
            "Complete twenty-one-manifest/application input map is required")
    for name, checksum in inputs.items():
        safe_relative(name)
        require(hex_value(checksum, 64), "Malformed original input checksum")
    for name, row in source_rows(value).items():
        safe_relative(name)
        require(isinstance(row, dict) and set(row) == {"bytes", "sha256", "gitBlob"}
                and type(row["bytes"]) is int and row["bytes"] >= 0
                and hex_value(row["sha256"], 64) and hex_value(row["gitBlob"], 40),
                "Malformed original source fingerprint")
    require(type(value.get("applicationSourceCount")) is int and value["applicationSourceCount"] > 0,
            "Original full application source count is required")
    profile = value.get("profileQualification", {})
    require(profile.get("sourceRevision") == value["revision"]
            and profile.get("sourceTree") == value["tree"]
            and profile.get("selectedProducts") == value["products"],
            "Profile qualification has a different source or product scope")
    if profile.get("status") == "PENDING_ORIGINAL_GENERATOR":
        require(all(profile.get(key) is None for key in PROFILE_FIELDS),
                "Pending profile must not invent generated/native values")
    else:
        qualified_profile(value)
    return value, raw


def canonical_json_sha256(value):
    # Same explicit UTF-8 encoding as the original graph qualification receipt.
    return digest(json.dumps(value, sort_keys=True, ensure_ascii=False,
                             separators=(",", ":"), allow_nan=False).encode("utf-8"))


def graph_relative_path(source_root, package, value):
    """Interpret a recorded path without consulting a host or evaluating Swift."""
    require(isinstance(source_root, str) and source_root.startswith("/")
            and posixpath.normpath(source_root) == source_root and source_root != "/"
            and "\\" not in source_root, "Qualified graph source root is not canonical")
    require(package == "." or isinstance(package, str), "Malformed original package owner")
    if package != ".":
        safe_relative(package)
    require(isinstance(value, str) and value and "\\" not in value,
            "Malformed original package path")
    joined = posixpath.normpath(value if value.startswith("/")
                               else posixpath.join(source_root, package, value))
    require(joined.startswith(source_root + "/"),
            "Recorded package path escapes the qualified original source")
    result = joined[len(source_root) + 1:]
    safe_relative(result)
    return result


def qualified_package_graph(contract, profile):
    """Join a qualified original graph; never rediscover it by executing manifests."""
    qualification = profile.get("packageGraphQualification")
    require(isinstance(qualification, dict)
            and qualification.get("status") == "QUALIFIED_ORIGINAL_SELECTED_PACKAGE_GRAPH"
            and qualification.get("sourceRevision") == contract["revision"]
            and qualification.get("sourceTree") == contract["tree"]
            and qualification.get("selectedProducts") == contract["products"]
            and qualification.get("installerSHA256") == contract["bootstrap"][BOOTSTRAP[0]]["sha256"]
            and qualification.get("rootDescriptionSHA256") == profile["descriptionSHA256"]
            and hex_value(qualification.get("receiptSHA256"), 64),
            "A genuine source-bound original complete graph qualification is required")
    graph = qualification.get("graph")
    require(isinstance(graph, dict)
            and set(graph) == {"sourcePaths", "filesystemPackages", "targetOwners", "binaryTargets"}
            and canonical_json_sha256(graph) == qualification.get("graphSHA256"),
            "Complete original graph identity differs")
    require(graph["sourcePaths"] == profile["sourcePaths"]
            and graph["binaryTargets"] == profile["binaryTargets"],
            "Profile omits part of the original selected graph")
    patterns = qualification.get("sourcePatterns")
    require(isinstance(patterns, list) and patterns
            and all(isinstance(item, str) and item.startswith("/") for item in patterns)
            and len(patterns) == len(set(patterns)), "Original sparse patterns are incomplete")
    source_root = qualification.get("sourceRoot")
    graph_relative_path(source_root, ".", "Package.swift")
    metadata = qualification.get("generatedManifest")
    require(isinstance(metadata, dict)
            and canonical_json_sha256(metadata) == qualification.get("generatedManifestSHA256")
            and metadata.get("inputs") == contract["manifestInputs"]
            and metadata.get("schemaVersion") == 1
            and metadata.get("sourceOwnership") == "one original source path per target"
            and metadata.get("selectedProducts") == contract["products"]
            and sorted(metadata.get("products", [])) == contract["products"]
            and metadata.get("applicationModule") == "AI_Hanlin"
            and metadata.get("applicationSourceCount") == contract["applicationSourceCount"] == 643
            and metadata.get("targets") == profile["targetCount"] == 82
            and metadata.get("localPackageEdgesRemaining") == 2
            and metadata.get("localPackageEdgesInClosure") == 4,
            "Original complete generated manifest differs")

    # These are independently recorded return values from the original helper.
    # We check their declared ownership; we do not select products or traverse a
    # substitute package graph, and do not execute package_description here.
    recorded = qualification.get("packageDescriptions")
    require(isinstance(recorded, dict) and set(recorded) == set(GRAPH_PACKAGES),
            "All four original retained package descriptions are required")
    descriptions = {".": profile["description"]}
    for folder, row in recorded.items():
        require(isinstance(row, dict)
                and set(row) == {"description", "sha256", "returnReceiptSHA256"}
                and isinstance(row["description"], dict)
                and canonical_json_sha256(row["description"]) == row["sha256"]
                and hex_value(row["returnReceiptSHA256"], 64),
                "Original retained description identity differs")
        descriptions[folder] = row["description"]
    packages = graph["filesystemPackages"]
    require(isinstance(packages, list)
            and [row.get("path") for row in packages] == sorted(GRAPH_PACKAGES),
            "Exact four-package closure is required")
    retained = metadata.get("retainedPackages")
    require(isinstance(retained, list)
            and [row.get("path") for row in retained] == sorted(GRAPH_PACKAGES),
            "Generated retained-package closure differs")
    selected_targets = {}
    original_targets = {}
    for folder, description in descriptions.items():
        targets = description.get("targets")
        require(isinstance(targets, list) and targets
                and all(isinstance(row, dict) and isinstance(row.get("name"), str) for row in targets),
                "Original target description is incomplete")
        target_map = {row["name"]: row for row in targets}
        require(len(target_map) == len(targets), "Duplicate original target declaration")
        if folder == ".":
            require(len(targets) == 82 and description.get("name") == "HanlinSDK"
                    and sorted(row["name"] for row in description.get("products", []))
                        == contract["products"], "Original root target/product scope differs")
            names = sorted(target_map)
        else:
            identity_name, package_name, expected_targets = GRAPH_PACKAGES[folder]
            row = next(item for item in packages if item["path"] == folder)
            manifest = folder + "/Package.swift"
            require(set(row) == {"path", "identity", "name", "packageName",
                                "manifestSHA256", "products", "targets"}
                    and row["identity"] == identity_name
                    and row["name"] == row["packageName"] == description.get("name") == package_name
                    and row["manifestSHA256"] == contract["manifestInputs"][manifest]
                    and row["targets"] == list(expected_targets),
                    "Retained original package/manifest/target owner differs")
            products = row["products"]
            require(isinstance(products, list) and products and products == sorted(set(products)),
                    "Retained selected product list differs")
            for product in products:
                matches = [item for item in description.get("products", []) if item.get("name") == product]
                require(len(matches) == 1 and matches[0].get("targets")
                        and set(matches[0]["targets"]).issubset(expected_targets),
                        "Selected product has no exact retained original target owner")
            names = list(expected_targets)
            declared = next(item for item in retained if item["path"] == folder)
            require(set(declared) == {"path", "identity", "name", "packageName",
                                     "manifestSHA256", "targets", "dependencies"}
                    and all(declared[key] == row[key] for key in
                            ("path", "identity", "name", "packageName", "manifestSHA256"))
                    and sorted(declared["targets"]) == names,
                    "Generated retained package provenance differs")
            declared_edges = {(folder, edge["identity"], edge["name"], edge["path"])
                              for edge in declared["dependencies"]}
            require(len(declared_edges) == len(declared["dependencies"])
                    and declared_edges == {edge for edge in GRAPH_LOCAL_EDGES if edge[0] == folder},
                    "Generated retained local edges differ")
        for name in names:
            require(name in target_map and name not in selected_targets,
                    "Missing or duplicate module across original package owners")
            selected_targets[name] = folder
            original_targets[name] = target_map[name]

    edges = set()
    for folder, description in descriptions.items():
        dependency_names = {}
        for dependency in description.get("dependencies", []):
            require(isinstance(dependency, dict) and len(dependency) == 1,
                    "Malformed recorded package dependency")
            if "fileSystem" in dependency:
                values = dependency["fileSystem"]
                require(isinstance(values, list) and len(values) == 1,
                        "Malformed filesystem dependency")
                item = values[0]
                name = item.get("nameForTargetDependencyResolutionOnly") or item.get("identity")
                require(isinstance(name, str) and isinstance(item.get("identity"), str),
                        "Malformed original package identity")
                path = graph_relative_path(source_root, folder, item.get("path"))
                record = (item["identity"].lower(), name, path)
                edges.add((folder, *record))
            else:
                require("sourceControl" in dependency
                        and isinstance(dependency["sourceControl"], list)
                        and len(dependency["sourceControl"]) == 1,
                        "Unsupported recorded package dependency")
                item = dependency["sourceControl"][0]
                name = item.get("nameForTargetDependencyResolutionOnly") or item.get("identity")
                require(isinstance(name, str) and isinstance(item.get("identity"), str),
                        "Malformed remote package identity")
                record = (item["identity"].lower(), name, None)
            require(name.lower() not in dependency_names,
                    "Ambiguous recorded package dependency")
            dependency_names[name.lower()] = record
    require(edges == GRAPH_LOCAL_EDGES, "Exact root and retained local package edges differ")

    owners = graph["targetOwners"]
    require(isinstance(owners, dict) and len(owners) == 87
            and set(owners) == set(selected_targets), "Complete 87-module ownership differs")
    expected_paths = {folder + "/Package.swift" for folder in GRAPH_PACKAGES}
    binary_map = {}
    for name, folder in selected_targets.items():
        target = original_targets[name]
        owner = owners[name]
        require(isinstance(owner, dict) and set(owner) == {"packagePath", "targetPath"}
                and owner["packagePath"] == folder, "Canonical original module owner differs")
        remote_binary = target.get("type") == "binary" and target.get("url")
        if remote_binary:
            expected_path = None
        else:
            default = ("Tests/" if target.get("type") == "test" else "Sources/") + name
            expected_path = graph_relative_path(source_root, folder, target.get("path") or default)
        require(owner["targetPath"] == expected_path,
                "Canonical original target path differs")
        if target.get("type") == "binary":
            binary_map[name] = target
        else:
            expected_paths.add(expected_path)
            for setting in target.get("settings", []):
                relative = setting.get("kind", {}).get("headerSearchPath", {}).get("_0")
                if relative:
                    expected_paths.add(graph_relative_path(source_root, expected_path, relative))
    # Preserve original helper-added metadata/AppIntents resource source paths.
    if {"TNSWidgets", "NSCWinterTC"} & owners.keys():
        expected_paths.update(("Scripts/NativeScript/metadata_public_headers.py",
                               "Scripts/NativeScript/build-metadata-tool.py"))
    if "HanlinScriptingWidgets" in owners:
        expected_paths.add("Packages/HanlinWidgetSDK/HostResources")
    require(graph["sourcePaths"] == sorted(expected_paths),
            "Original graph omits or adds a selected source/header/resource path")
    binaries = graph["binaryTargets"]
    require(isinstance(binaries, list) and len(binaries) == 23
            and len({item.get("name") for item in binaries}) == 23
            and {item["name"]: item for item in binaries} == binary_map
            and {"Libffi", "NodeMobile"}.issubset(binary_map)
            and len(profile["managedNativeTargets"]) == 15
            and {"Libffi", "NodeMobile"}.issubset(profile["managedNativeTargets"]),
            "Complete original binary/managed closure differs")
    application = original_targets.get("AI_Hanlin", {})
    require(isinstance(application.get("sources"), list)
            and len(application["sources"]) == len(set(application["sources"])) == 643
            and isinstance(application.get("resources"), list)
            and len(application["resources"]) == 37,
            "Original application source/resource declaration differs")
    for name in application["sources"]:
        safe_relative(name)
    resource_paths = [item.get("path") for item in application["resources"]]
    require(len(set(resource_paths)) == 37, "Duplicate original application resource")
    for name in resource_paths:
        safe_relative(name)
    return graph


def inspect_package_graph(checkout, contract, profile, original):
    graph = qualified_package_graph(contract, profile)
    # This original API only checks canonical selected paths and manifest bytes.
    # The graph-producing APIs evaluate Swift and are deliberately not invoked.
    original.verify_package_closure(checkout, graph)
    patterns = original.source_patterns(graph["sourcePaths"])
    require(patterns == profile["packageGraphQualification"]["sourcePatterns"],
            "Original sparse patterns differ from the complete graph qualification")
    return graph, patterns


def read_graph_contract(root, *, sdk15=False):
    contract_path = SDK15_GRAPH_CONTRACT if sdk15 else GRAPH_CONTRACT
    products = SDK15_PRODUCTS if sdk15 else PRODUCTS
    raw = regular_bytes(owned_path(root, contract_path))
    require(raw == git(root, "show", "HEAD:" + contract_path),
            "Package graph contract is not its committed host input")
    value = json_value(raw)
    require(value.get("schema") == GRAPH_SCHEMA
            and value.get("bindingStatus") == "BOUND_ORIGINAL_GRAPH",
            "Current package graph contract is unbound; genuine qualification is required")
    require(value.get("repository") == REPOSITORY
            and value.get("packageName") == "HanlinSDK" and value.get("destination") == DESTINATION
            and value.get("runtimeAcceptance") is False
            and hex_value(value.get("revision"), 40) and hex_value(value.get("tree"), 40)
            and value.get("products") == list(products),
            "Unexpected current package graph source or acceptance scope")
    require(set(value.get("bootstrap", {})) == set(BOOTSTRAP)
            and set(value.get("requiredOriginalSource", {})) == set(API_PATHS),
            "Current original bootstrap or API inventory differs")
    inputs = value.get("manifestInputs")
    require(isinstance(inputs, dict) and set(inputs) == GRAPH_INPUTS
            and all(hex_value(checksum, 64) for checksum in inputs.values()),
            "Exact twenty-six original graph inputs are required")
    for name, row in source_rows(value).items():
        safe_relative(name)
        require(isinstance(row, dict) and set(row) == {"bytes", "sha256", "gitBlob"}
                and type(row["bytes"]) is int and row["bytes"] >= 0
                and hex_value(row["sha256"], 64) and hex_value(row["gitBlob"], 40),
                "Malformed current original source fingerprint")
    profile = qualified_profile(value)
    qualified_package_graph(value, profile)
    return value, raw


def selected_application_contract(root, selection):
    if selection == "source-v1":
        return read_contract(root)
    if selection == "package-graph-v1":
        return read_graph_contract(root)
    require(selection == "package-graph-sdk15-v1", "Unknown explicit application contract")
    return read_graph_contract(root, sdk15=True)


def verify_source(source, contract):
    require_repository(source)
    revision = contract["revision"]
    require(git(source, "rev-parse", revision + "^{commit}").decode().strip() == revision
            and git(source, "rev-parse", revision + "^{tree}").decode().strip() == contract["tree"],
            "Supplied source lacks the exact public commit/tree")
    rows = source_rows(contract)
    for name, expected in rows.items():
        verify_blob(git(source, "show", revision + ":" + name), expected, name)
    for name, expected in contract["manifestInputs"].items():
        require(digest(git(source, "show", revision + ":" + name)) == expected,
                "Original manifest input differs: " + name)
    metadata = json_value(git(source, "show", revision + ":" + GENERATED[1]))
    require(metadata.get("inputs") == contract["manifestInputs"]
            and metadata.get("applicationModule") == "AI_Hanlin"
            and metadata.get("applicationSourceCount") == contract["applicationSourceCount"],
            "Original DEFAULT source manifest does not join the contract")
    return {"revision": revision, "tree": contract["tree"],
            "verifiedSourceFiles": len(set(rows) | set(contract["manifestInputs"])),
            "manifestInputCount": len(contract["manifestInputs"])}


def parent_destination_guard(root, contract):
    require(Path(git(root, "rev-parse", "--show-toplevel").decode().strip()).resolve() == root,
            "Host is not its exact original Git toplevel")
    committed = git(root, "ls-tree", "-z", "HEAD", "--", DESTINATION)
    staged = git(root, "ls-files", "--stage", "-z", "--", DESTINATION)
    expected_tree = ("160000 commit " + contract["revision"] + "\t" + DESTINATION + "\0").encode()
    expected_index = ("160000 " + contract["revision"] + " 0\t" + DESTINATION + "\0").encode()
    require((not committed and not staged) or (committed == expected_tree and staged == expected_index),
            "Original owner must admit the exact application gitlink; legacy/staged source is preserved")
    ignore = owned_path(root, ".gitignore")
    raw = regular_bytes(ignore)
    require(raw == git(root, "show", "HEAD:.gitignore")
            and "/" + DESTINATION + "/" in raw.decode().splitlines(),
            "Original owner must pre-admit the exact ignore line; installer may not edit host source")
    # A tracked gitlink is not judged by plain check-ignore. The committed line
    # above is the exact fallback used by original ignore_checkout.
    git(root, "check-ignore", "--no-index", "--quiet", "--", DESTINATION + "/")
    return owned_path(root, DESTINATION)


def original_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def head_index(checkout, contract):
    require_repository(checkout)
    require(git(checkout, "rev-parse", "HEAD^{commit}").decode().strip() == contract["revision"]
            and git(checkout, "rev-parse", "HEAD^{tree}").decode().strip() == contract["tree"],
            "Existing SDK source differs; preserve the original destination")
    head = {}
    for row in git(checkout, "ls-tree", "-r", "-z", "HEAD").split(b"\0"):
        if row:
            metadata, name = row.split(b"\t", 1)
            mode, kind, blob = metadata.decode().split()
            name = name.decode()
            safe_relative(name)
            head[name] = (mode, kind, blob)
    index = {}
    for row in git(checkout, "ls-files", "--stage", "-z").split(b"\0"):
        if row:
            metadata, name = row.split(b"\t", 1)
            mode, blob, stage = metadata.decode().split()
            require(stage == "0", "Original SDK index has unresolved stages")
            index[name.decode()] = (mode, "commit" if mode == "160000" else "blob", blob)
    require(index == head, "Original SDK index differs from the selected HEAD")
    return head


def selected_file(name, source_paths, bootstrap_patterns):
    if any(name == root or name.startswith(root + "/") for root in source_paths):
        return True
    parts = safe_relative(name).parts
    for pattern in bootstrap_patterns:
        require(pattern.startswith("/") and not pattern.startswith("!"),
                "Unexpected original bootstrap sparse pattern")
        pattern_parts = pattern.strip("/").split("/")
        if ((pattern.endswith("/") and len(parts) >= len(pattern_parts))
                or (not pattern.endswith("/") and len(parts) == len(pattern_parts))):
            if all(fnmatch.fnmatchcase(part, rule) for part, rule in zip(parts, pattern_parts)):
                return True
    return False


def installed_inventory(checkout, head, profile, bootstrap_patterns, native_paths, native_owned):
    """Verify selected HEAD bytes/modes and retain the complete physical snapshot.

    Tracked-byte exceptions are the two qualified generated outputs and the
    exact original helper's authenticated, selected native-prepared resources.
    Native files may be untracked only within the original catalog's exact
    install roots. Tracked files never disappear behind SwiftPM cache exclusions.
    """
    expected = {name for name in head
                if selected_file(name, profile["sourcePaths"], bootstrap_patterns)}
    require(expected, "Original selected source inventory is empty")
    prefixes = set()
    for name in head:
        parts = safe_relative(name).parts
        require(parts[0] not in (".git", ".hanlin-sdk"),
                "Tracked source cannot hide behind installation metadata")
        prefixes.update("/".join(parts[:index]) for index in range(1, len(parts)))
    rows, snapshots = {}, {}
    def native_member(name):
        return any(name == path or name.startswith(path + "/") for path in native_paths)
    def walk(directory, in_cache=False):
        before_directory = identity(directory)
        require(stat.S_ISDIR(before_directory[2]), "Installation directory changed type")
        snapshots[directory.relative_to(checkout).as_posix()] = before_directory
        for path in sorted(directory.iterdir()):
            name = path.relative_to(checkout).as_posix()
            if directory == checkout and path.name in (".git", ".hanlin-sdk"):
                continue
            cache = in_cache or path.name in CACHE_NAMES
            if cache and name not in head and name not in prefixes:
                continue
            before = identity(path)
            mode = stat.S_IMODE(before[2])
            if stat.S_ISDIR(before[2]):
                require(name not in head, "Original tracked source changed into a directory: " + name)
                rows[name] = {"kind": "directory", "mode": mode}
                walk(path, cache)
                require(identity(path) == before, "Installed directory changed during inventory")
                continue
            if stat.S_ISLNK(before[2]):
                target = os.readlink(path)
                require(not os.path.isabs(target)
                        and (path.parent / target).resolve().is_relative_to(checkout),
                        "Installed symlink escapes the original root")
                raw = os.fsencode(target)
                row = {"kind": "symlink", "mode": mode, "bytes": len(raw),
                       "sha256": digest(raw), "target": target}
                actual_blob, git_mode = git_blob(raw), "120000"
            else:
                require(stat.S_ISREG(before[2]), "Unsupported physical installation file")
                checksum, object_hash = hashlib.sha256(), hashlib.sha1()
                object_hash.update(b"blob " + str(before[6]).encode() + b"\0")
                size = 0
                with path.open("rb") as stream:
                    opened = os.fstat(stream.fileno())
                    require((opened.st_dev, opened.st_ino) == before[:2], "Installed file changed while opening")
                    while chunk := stream.read(1024 * 1024):
                        checksum.update(chunk)
                        object_hash.update(chunk)
                        size += len(chunk)
                require(size == before[6], "Installed file size changed during inventory")
                row = {"kind": "file", "mode": mode, "bytes": size, "sha256": checksum.hexdigest()}
                actual_blob = object_hash.hexdigest()
                git_mode = "100755" if mode & 0o111 else "100644"
            require(identity(path) == before, "Installed file changed during inventory")
            snapshots[name] = before
            if name in head:
                original_mode, kind, original_blob = head[name]
                require(kind == "blob" and git_mode == original_mode,
                        "Original source mode/type differs: " + name)
                if name in GENERATED:
                    require(row["sha256"] == profile["generatedSHA256"][name],
                            "Generated output differs from qualified profile14")
                else:
                    require(actual_blob == original_blob
                            or (name in native_owned and row["sha256"] == native_owned[name]),
                            "Original physical source bytes differ: " + name)
                row["originalSource"] = {"mode": original_mode, "gitBlob": original_blob}
            else:
                require(native_member(name), "Unexpected untracked source/member: " + name)
            rows[name] = row
        require(identity(directory) == before_directory, "Physical installation membership changed")
    walk(checkout)
    require(expected.issubset(rows), "Complete selected original source inventory is missing")
    return dict(sorted(rows.items())), snapshots


def invoke_original(installer, root, lock, cache, *, check, source_cache=None):
    require(source_cache is None or not check,
            "An explicit source cache is only used for new application installation")
    argv = [sys.executable, str(installer), "--host-root", str(root),
            "--lock", str(lock), "--destination", DESTINATION]
    if check:
        argv.append("--check")
    else:
        require(cache is not None and cache.is_absolute(), "Explicit owned native cache is required")
        argv.extend(("--cache", str(cache)))
        if source_cache is not None:
            argv.extend(("--source-cache", str(source_cache)))
    try:
        result = subprocess.run(argv, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1",
                                     "GIT_TERMINAL_PROMPT": "0"})
    except subprocess.CalledProcessError as failure:
        # These PIPEs are binary. Preserve the original bytes before the caller's
        # traceback, without changing this failure into a different exception.
        for name, data in (("stdout", failure.stdout), ("stderr", failure.stderr)):
            if data:
                try:
                    stream = getattr(sys, name).buffer
                    stream.write(data)
                    stream.flush()
                except Exception as forwarding_error:
                    failure.add_note(
                        f"Could not forward original installer {name}: {forwarding_error!r}")
        raise
    return json_value(result.stdout)


def inspect_application(root, contract, raw, installer, lock, original, native):
    checkout = parent_destination_guard(root, contract)
    profile = qualified_profile(contract)
    require(contract.get("schema") in (SCHEMA, GRAPH_SCHEMA), "Unknown application proof schema")
    graph_mode = contract["schema"] == GRAPH_SCHEMA
    head = head_index(checkout, contract)
    for name, row in source_rows(contract).items():
        verify_blob(regular_bytes(owned_path(checkout, name)), row, name)
    for name, expected in contract["manifestInputs"].items():
        require(digest(regular_bytes(owned_path(checkout, name))) == expected, "Physical manifest input differs")
    for name, checksum in profile["generatedSHA256"].items():
        require(digest(regular_bytes(owned_path(checkout, name))) == checksum,
                "Generated output differs from independently qualified profile14")
    description = profile["description"]
    if graph_mode:
        graph, patterns = inspect_package_graph(checkout, contract, profile, original)
        source_paths = graph["sourcePaths"]
    else:
        source_paths = original.selected_source_paths(checkout, description)
        patterns = original.source_patterns(source_paths)
    targets = (graph["binaryTargets"] if graph_mode else
               [item for item in description["targets"] if item["type"] == "binary"])
    require(source_paths == profile["sourcePaths"] and targets == profile["binaryTargets"]
            and sorted(item["name"] for item in description["products"]) == contract["products"]
            and len(description["targets"]) == profile["targetCount"],
            "Qualified original description/helper closure differs")
    metadata = json_value(regular_bytes(owned_path(checkout, GENERATED[1])))
    if graph_mode:
        qualification = profile["packageGraphQualification"]
        require(metadata == qualification["generatedManifest"],
                "Physical generated graph or original sparse patterns differ")
    require(metadata.get("selectedProducts") == contract["products"]
            and sorted(metadata.get("products", [])) == contract["products"]
            and metadata.get("applicationModule") == "AI_Hanlin"
            and metadata.get("applicationSourceCount") == contract["applicationSourceCount"]
            and metadata.get("targets") == profile["targetCount"]
            and (graph_mode or metadata.get("localPackageEdgesRemaining") == 0)
            and metadata.get("inputs") == contract["manifestInputs"],
            "Generated profile lost the exact full application/input closure")
    receipt = json_value(regular_bytes(owned_path(checkout, INSTALLATION)))
    names = [item["name"] for item in targets]
    catalog = native.load_catalog(owned_path(checkout, CATALOG))
    managed = sorted(set(names).intersection(catalog["requiredTargets"]))
    require(managed == profile["managedNativeTargets"], "Qualified native targets differ from original catalog")
    artifacts = {item["target"]: item for item in catalog["artifacts"]}
    for target in targets:
        if target["name"] in managed:
            target_path = (graph["targetOwners"][target["name"]]["targetPath"]
                           if graph_mode else target.get("path"))
            require(target_path == artifacts[target["name"]]["installPath"],
                    "Original native target install path differs")
        else:
            require(target.get("url") is not None, "Unmanaged local native target is not admitted")
    require(receipt.get("state") == "installed" and receipt.get("packageName") == "HanlinSDK"
            and receipt.get("hostRelativePath") == DESTINATION
            and receipt.get("revision") == contract["revision"]
            and receipt.get("products") == contract["products"]
            and receipt.get("generatedSHA256") == profile["generatedSHA256"]
            and receipt.get("sourcePaths") == source_paths
            and (not graph_mode or
                 (receipt.get("filesystemPackages") == graph["filesystemPackages"]
                  and receipt.get("targetOwners") == graph["targetOwners"]))
            and receipt.get("sparsePatterns") == patterns
            and sorted(receipt.get("binaryTargets", [])) == sorted(names)
            and sorted(receipt.get("managedNativeTargets", [])) == managed,
            "Original installation receipt differs from qualified source/native scope")
    records = native.selected_records(catalog, managed, True)
    expected_native_source = verify_prepared_source_qualification(profile, catalog, native)
    native_receipt = json_value(regular_bytes(owned_path(checkout, NATIVE_INSTALLATION)))
    # The unchanged helper's local proof is an additional check. Its mutable
    # receipt cannot replace the independent checksum-verified archive hashes.
    native_owned = native.managed_source_outputs(checkout)
    require(native_owned == native_receipt.get("preparedSourceSHA256", {}),
            "Original native preparation receipt changed during validation")
    require(not native_owned or any(item["target"] == "HanlinExpoWidgetRuntimeSupport"
                                    for item in records),
            "Native prepared source has no selected original support owner")
    if any(item["target"] == "HanlinExpoWidgetRuntimeSupport" for item in records):
        require(native_owned == expected_native_source,
                "Prepared native source differs from the immutable published archive")
    native_paths = {}
    for record in records:
        paths = [record["installPath"]] if record["kind"] == "xcframework" else record["installPaths"]
        for name in paths:
            safe_relative(name)
            require(name not in native_paths, "Duplicate original native install path")
            native_paths[name] = record["checksum"]
    require(native_receipt.get("paths") == native_paths, "Complete original native/support receipt differs")
    for name in native_paths:
        require(owned_path(checkout, name).exists(), "An original native/support installation is absent")
    inventory, snapshots = installed_inventory(checkout, head, profile, original.BOOTSTRAP_PATTERNS,
                                               native_paths, native_owned)
    # Bind independent source/profile/native sets BEFORE the unchanged original
    # validator, whose mutable receipt fields are not themselves authority.
    actual = invoke_original(installer, root, lock, None, check=True)
    require(actual == receipt, "Original installation changed during check")
    require(head_index(checkout, contract) == head, "Original index changed during validation")
    require(all(identity(checkout / name) == before for name, before in snapshots.items()),
            "Physical source/native inventory changed during original validation")
    require(json_value(regular_bytes(owned_path(checkout, INSTALLATION))) == receipt
            and json_value(regular_bytes(owned_path(checkout, NATIVE_INSTALLATION))) == native_receipt,
            "Original receipts changed during validation")
    return {
        "schema": contract["schema"], "mode": "application-v1", "repository": REPOSITORY,
        "revision": contract["revision"], "tree": contract["tree"], "packageName": "HanlinSDK",
        "products": contract["products"], "contractSHA256": digest(raw),
        "profileQualification": profile,
        "originalInstallationSHA256": digest(regular_bytes(owned_path(checkout, INSTALLATION))),
        "originalNativeInstallationSHA256": digest(regular_bytes(owned_path(checkout, NATIVE_INSTALLATION))),
        "inventory": inventory,
        "nativeManagedSourceSHA256": dict(sorted(native_owned.items())),
        "excludedInstallationMetadata": [".git", ".hanlin-sdk", "untracked SwiftPM cache members"],
        "acceptance": "ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY",
        "nativeAcceptance": False, "originalAppAdmission": False,
    }


def prepare_application(root, pin, *, source=None, cache=None, check=False, contract_only=False,
                        source_cache=None, application_contract="source-v1"):
    require(application_contract not in ("package-graph-v1", "package-graph-sdk15-v1")
            or not (check and contract_only),
            "Current graph contract-only and installed verification are mutually exclusive")
    require(source_cache is None or not (check or contract_only),
            "An explicit source cache is only used for new application installation")
    root = Path(root).resolve(strict=True)
    contract, raw = selected_application_contract(root, application_contract)
    require(pin == contract["revision"], "Explicit SHA differs from the committed application contract")
    if contract_only:
        require(source is not None, "Contract-only verification needs the original source repository")
        proof = verify_source(Path(source).resolve(strict=True), contract)
        return {"schema": contract["schema"], "mode": "application-v1", "status": "SOURCE_CONTRACT_VERIFIED",
                **proof, "contractSHA256": digest(raw), "products": contract["products"],
                "profileStatus": contract["profileQualification"]["status"],
                "materializationExecuted": False, "nativeAcceptance": False, "originalAppAdmission": False}
    profile = qualified_profile(contract)
    checkout = parent_destination_guard(root, contract)
    exists = os.path.lexists(checkout)
    if exists:
        require(source_cache is None,
                "An explicit source cache is only used for new application installation")
        head_index(checkout, contract)
        require(owned_path(checkout, MARKER).is_file(),
                "Unmanaged/interrupted SDK is preserved; no relabel or overwrite")
    else:
        require(not check, "Original application installation is absent")
    require(source is not None or exists, "Original immutable source repository is required")
    source = Path(source).resolve(strict=True) if source is not None else checkout
    verify_source(source, contract)
    shared_source = None
    if source_cache is not None:
        shared_source = Path(source_cache)
        require(shared_source.is_absolute(), "Explicit source cache must be an absolute original checkout")
        shared_source = shared_source.resolve(strict=True)
        if shared_source != source:
            verify_source(shared_source, contract)
    bootstrap = {name: git(source, "show", contract["revision"] + ":" + name) for name in BOOTSTRAP}
    with tempfile.TemporaryDirectory(prefix="maktabah-original-hanlin-installer-") as temporary:
        stage = Path(temporary)
        for name, body in bootstrap.items():
            path = stage / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(body)
        lock = stage / "HanlinSDK.lock.json"
        lock.write_text(json.dumps({"revision": contract["revision"], "products": contract["products"]}) + "\n")
        installer = stage / BOOTSTRAP[0]
        original = original_module(installer, "maktabah_original_hanlin_installer")
        native = original.native_artifact_tools()
        # Authenticate the exception before any original installation can run.
        immutable_catalog = json_value(git(source, "show", contract["revision"] + ":" + CATALOG))
        verify_prepared_source_qualification(profile, immutable_catalog, native)
        if exists:
            previous = json_value(regular_bytes(owned_path(checkout, MARKER)))
            observed = inspect_application(root, contract, raw, installer, lock, original, native)
            require(previous == observed, "Preserved installation differs from its retained full inventory")
            return observed
        # Only the byte-identical original installer mutates its dependency.
        # Failure preserves literal partial output for original-owner review.
        original_options = {"source_cache": shared_source} if shared_source is not None else {}
        invoke_original(installer, root, lock, Path(cache) if cache is not None else None,
                        check=False, **original_options)
        observed = inspect_application(root, contract, raw, installer, lock, original, native)
        marker = owned_path(checkout, MARKER)
        with marker.open("x", encoding="utf-8") as stream:
            json.dump(observed, stream, indent=2, sort_keys=True)
            stream.write("\n")
        require(json_value(regular_bytes(marker)) == observed, "Physical inventory marker readback differs")
        return observed
