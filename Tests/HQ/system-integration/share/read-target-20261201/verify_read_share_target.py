#!/usr/bin/env python3
"""Verify the original R3 read-only Share target graph without Apple execution.

Reads the real manifest, original project parser and generated PBX objects.
It does not invoke a generator, compiler, host app, signing API or network.
"""
import argparse
import collections
import copy
import datetime
import hashlib
import importlib.util
import json
import pathlib
import plistlib
import re
import subprocess
import xml.etree.ElementTree as ET

BASE = "744dc7b7cb053e9e9a947fc1a4e415db9ccfaaa3"
R5_IDENTITY = "c337e4ce3934b99293ee9949a6b867062f69354f"
MANIFEST = "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
PROJECT = "Maktabah.xcodeproj/project.pbxproj"
GENERATOR = "Scripts/CI/system-integration-targets.py"
HELPER = "Scripts/CI/system-integration-project.py"
COMMON = "Source/ChavrusaText/SystemIntegration/Common/SystemIntegration.xcstrings"
ACTION_CATALOG = "Source/ChavrusaText/SystemIntegration/Share/Resources/Action/InfoPlist.xcstrings"
READ_CATALOG = "Source/ChavrusaText/SystemIntegration/Share/Resources/Read/InfoPlist.xcstrings"
SHARE_PLIST = "Source/ChavrusaText/SystemIntegration/Share/Configuration/Share-Info.plist"
ENTITLEMENTS = "Source/ChavrusaText/SystemIntegration/Targets/SystemExtension.entitlements"
SCHEMES = "Maktabah.xcodeproj/xcshareddata/xcschemes/"
CONTROLLER = "Source/ChavrusaText/SystemIntegration/Share/Integration/MaktabahShareViewController.swift"
LOADER = "Source/ChavrusaText/SystemIntegration/Share/Integration/MaktabahExtensionInputLoader.swift"
OBJECT = re.compile(r"(?ms)^\t\t([A-F0-9]{24})(?: /\* [^\n]* \*/)? = \{(?:[^\n]*\};|.*?^\t\t\};)")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    root = args.root.resolve()
    require(not args.output.exists(), "Do not overwrite an existing validation receipt")
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()

    def git(*arguments):
        return subprocess.check_output(["git", "-C", str(root), *arguments], stderr=subprocess.PIPE)

    def original(path, revision=BASE):
        return git("show", revision + ":" + path)

    def current(path):
        physical = root / path
        return physical.read_bytes() if physical.is_file() else git("show", "HEAD:" + path)

    original_manifest = json.loads(original(MANIFEST))
    manifest = json.loads(current(MANIFEST))
    action = next(t for t in original_manifest["targets"] if t["name"] == "MaktabahAction")
    expected = copy.deepcopy(action)
    expected.update(name="MaktabahShare", bundleIdentifier="com.davidpovarsky.chavrusatext.Share",
                    profileKey="SHARE", info=SHARE_PLIST)
    expected["resources"] = [READ_CATALOG if p == ACTION_CATALOG else p for p in expected["resources"]]
    share_targets = [t for t in manifest["targets"] if t["name"] == "MaktabahShare"]
    share = share_targets[0] if len(share_targets) == 1 else None
    engine = [p for p in original(original_manifest["engineSources"]).decode().splitlines()
              if p.strip() and not p.startswith("#")]
    expected_sources = sorted(set(engine + action["sources"]))
    expected_resources = sorted(set(expected["resources"]))
    checks = []
    inventory = []

    def check(name, operation):
        try:
            detail = operation()
            checks.append({"name": name, "outcome": "PASS", "detail": detail})
        except Exception as error:
            checks.append({"name": name, "outcome": "FAIL", "error": str(error)})

    # Import only the original reader, after proving its bytes are unchanged.
    require(current(HELPER) == original(HELPER), "Original project helper changed")
    spec = importlib.util.spec_from_file_location("original_r3_project", root / HELPER)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    project = module.Project(root / PROJECT)
    ident = module.Project.identifier

    def block(identifier):
        return project.block(identifier).group()

    def ids_in_array(value, key):
        match = re.search(r"(?ms)^\t\t\t" + re.escape(key) + r" = \(\n(.*?)^\t\t\t\);", value)
        require(match is not None, "Missing PBX array " + key)
        result = re.findall(r"(?m)^\t{4}([A-F0-9]{24})\b", match.group(1))
        require(len(result) == len(set(result)), "Duplicate membership in " + key)
        return result

    def phase_members(name, role):
        _, target = project.target(name)
        match = re.search(r"([A-F0-9]{24}) /\* " + re.escape(role) + r" \*/", target)
        require(match is not None, "Missing " + role + " phase")
        result = []
        for build in ids_in_array(block(match.group(1)), "files"):
            reference = re.search(r"\bfileRef = ([A-F0-9]{24})\b", block(build))
            require(reference is not None, "Non-file member in " + role)
            value = re.search(r'\bpath = ("(?:[^"\\]|\\.)*");', block(reference.group(1)))
            require(value is not None, "Missing original SOURCE_ROOT file path")
            result.append(json.loads(value.group(1)))
        return result

    def target_manifest():
        require(manifest["schemaVersion"] == 1, "Unsupported schema")
        require(len(share_targets) == 1, "Exactly one shipping Share target is required")
        require(share == expected, "Share differs from the original read-only Action source closure")
        restored = copy.deepcopy(manifest)
        restored["targets"] = [t for t in restored["targets"] if t["name"] != "MaktabahShare"]
        require(restored == original_manifest, "Unrelated manifest fields or original targets changed")
        require(current(original_manifest["engineSources"]) == original(original_manifest["engineSources"]),
                "Original engine-source list changed")
        return {"engine_sources": len(engine), "target_specific_sources": len(action["sources"]),
                "unique_source_union": len(expected_sources)}

    check("manifest retains original schema and app/engine/target metadata", target_manifest)

    def original_identity():
        r5 = json.loads(original(MANIFEST, R5_IDENTITY))
        original_share = next(t for t in r5["targets"] if t["name"] == "MaktabahShare")
        keys = ["name", "kind", "bundleIdentifier", "profileKey", "entitlements", "swiftObjCInteropMode"]
        require(share is not None and all(share[k] == original_share[k] for k in keys),
                "Share identity is not the existing original identity")
        return {k: share[k] for k in keys}

    check("existing Share bundle and profile identity reused", original_identity)

    def original_activation():
        require(current(SHARE_PLIST) == original(SHARE_PLIST), "Original Share plist was changed")
        value = plistlib.loads(current(SHARE_PLIST))
        extension = value["NSExtension"]
        require(extension["NSExtensionPointIdentifier"] == "com.apple.share-services", "Wrong extension point")
        require(extension["NSExtensionPrincipalClass"] == "$(PRODUCT_MODULE_NAME).MaktabahShareViewController",
                "Read Share principal was replaced by another capability")
        attributes = extension["NSExtensionAttributes"]
        require(attributes["NSExtensionActivationRule"] == {
            "NSExtensionActivationSupportsText": True,
            "NSExtensionActivationSupportsWebURLWithMaxCount": 1,
            "NSExtensionActivationSupportsWebPageWithMaxCount": 1}, "Original activation rule changed")
        require(attributes["NSExtensionJavaScriptPreprocessingFile"] == "SharePreprocessing", "Missing Safari preprocessing")
        require(value["CFBundleDisplayName"] == "Otzaria", "Wrong original read Share name")
        return extension

    check("original Share activation and read-only principal retained", original_activation)

    def original_groups():
        require(current(ENTITLEMENTS) == original(ENTITLEMENTS), "Entitlements changed")
        value = plistlib.loads(current(ENTITLEMENTS))
        require(value["com.apple.security.application-groups"] == [
            "group.com.davidpovarsky.chavrusatext", "group.com.davidpovarsky.itorah", "group.com.itorah.shared"],
            "Original App Groups differ")
        return {"sha256": sha(current(ENTITLEMENTS)), "registry_operations": 0}

    check("three original App Groups preserved without registration changes", original_groups)

    def original_localization():
        require(current(COMMON) == original(COMMON), "Common translations changed")
        title = json.loads(original(COMMON))["strings"]["share.title"]
        value = json.loads(current(READ_CATALOG))
        require(value == {"sourceLanguage": "en", "strings": {"CFBundleDisplayName": title}, "version": "1.0"},
                "Display-name table is not the exact original share.title entry")
        require(current(ACTION_CATALOG) == original(ACTION_CATALOG), "Action display-name catalog changed")
        require(value != json.loads(original(ACTION_CATALOG)), "Share incorrectly uses the Action display name")
        return {key: entry["stringUnit"]["value"] for key, entry in title["localizations"].items()}

    check("read Share display names reuse exact original translations", original_localization)

    def unchanged_generator():
        paths = [GENERATOR, HELPER, "Scripts/CI/system-extension-pods.rb"]
        require(all(current(p) == original(p) for p in paths), "Original generation/Pods code changed")
        return {p: sha(current(p)) for p in paths}

    check("original generator, project helper and Pods integration unchanged", unchanged_generator)

    def source_closure():
        actual = phase_members("MaktabahShare", "Sources")
        action_members = phase_members("MaktabahAction", "Sources")
        require(sorted(actual) == expected_sources, "Generated Share source closure differs from original Action")
        require(sorted(action_members) == expected_sources, "Existing Action source membership changed")
        for path in expected_sources:
            require(current(path) == original(path), "Original source bytes changed: " + path)
            kind = git("cat-file", "-t", BASE + ":" + path).decode().strip()
            require(kind == "blob", "Source is not an original Git blob: " + path)
            inventory.append({"role": "source", "path": path, "git_type": kind,
                              "git_object": git("rev-parse", BASE + ":" + path).decode().strip(),
                              "sha256": sha(original(path))})
        require(CONTROLLER in actual and LOADER in actual, "Original principal/input loader missing")
        require(not any("MaktabahSaveShare" in p or "/Share/Writes/" in p for p in actual),
                "R5 write principal/closure imported")
        return {"source_count": len(actual), "original_action_equal": True, "native_compilation": "NOT_RUN"}

    check("actual generated sources equal original read-only Action closure", source_closure)

    def resource_closure():
        actual = phase_members("MaktabahShare", "Resources")
        require(sorted(actual) == expected_resources, "Generated resource closure mismatch")
        require(sorted(phase_members("MaktabahAction", "Resources")) == sorted(set(action["resources"])),
                "Existing Action resources changed")
        for path in expected_resources:
            if path == READ_CATALOG:
                inventory.append({"role": "resource", "path": path, "git_type": "new_blob",
                                  "sha256": sha(current(path))})
                continue
            kind = git("cat-file", "-t", BASE + ":" + path).decode().strip()
            oid = git("rev-parse", BASE + ":" + path).decode().strip()
            require(git("rev-parse", "HEAD:" + path).decode().strip() == oid, "Original resource Git object changed")
            row = {"role": "resource", "path": path, "git_type": kind, "git_object": oid}
            if kind == "blob":
                require(current(path) == original(path), "Original resource bytes changed: " + path)
                row["sha256"] = sha(original(path))
            else:
                require(kind == "tree", "Unexpected original resource object type")
            inventory.append(row)
        return {"resource_count": len(actual), "asset_catalog_identity": "original Git tree; no fabricated file SHA"}

    check("actual resources preserve original assets, fonts and Safari preprocessing", resource_closure)

    def frameworks():
        target_id, target = project.target("MaktabahShare")
        product_ids = ids_in_array(target, "packageProductDependencies")
        names = []
        for product in product_ids:
            name = re.search(r'\bproductName = ("[^"\n]*");', block(product))
            require(name is not None, "Package product name missing")
            names.append(json.loads(name.group(1)))
        require(sorted(names) == sorted(action["packages"]), "Original package closure changed")
        phase = block(ident("phase:MaktabahShare:Frameworks"))
        builds = ids_in_array(phase, "files")
        expected_builds = [ident("package-build:" + target_id + ":" + p) for p in action["packages"]]
        expected_builds.append(ident("engine-build:MaktabahShare"))
        require(sorted(builds) == sorted(expected_builds), "Framework membership mismatch")
        engine_build = block(ident("engine-build:MaktabahShare"))
        require("fileRef = A66D97DEDCA91106E55F05E3" in engine_build, "Original search-engine framework changed")
        action_copy = block(ident("phase:MaktabahAction:original-sefaria-resources"))
        share_copy = block(ident("phase:MaktabahShare:original-sefaria-resources"))
        require(share_copy.replace(ident("phase:MaktabahShare:original-sefaria-resources"),
                                  ident("phase:MaktabahAction:original-sefaria-resources"), 1) == action_copy,
                "Original Sefaria copy phase changed")
        return {"packages": names, "original_engine_framework": "A66D97DEDCA91106E55F05E3"}

    check("actual packages, engine framework and Sefaria resource phase retained", frameworks)

    def configuration():
        values = {}
        for mode in ["Debug", "Release"]:
            def settings(name):
                text = block(ident("config:" + name + ":" + mode))
                return dict((k, json.loads(v)) for k, v in re.findall(r'^\t{4}([A-Z0-9_]+) = ("(?:[^"\\]|\\.)*");$', text, re.M))
            action_settings = settings("MaktabahAction")
            desired = dict(action_settings)
            desired.update(PRODUCT_BUNDLE_IDENTIFIER=expected["bundleIdentifier"], INFOPLIST_FILE=SHARE_PLIST,
                           PROVISIONING_PROFILE_SPECIFIER="$(MAKTABAH_SHARE_PROFILE_SPECIFIER)")
            actual = settings("MaktabahShare")
            require(actual == desired, "Share " + mode + " settings differ beyond original identity")
            require(actual["APPLICATION_EXTENSION_API_ONLY"] == "YES", "Extension-only API enforcement missing")
            require(actual["TARGETED_DEVICE_FAMILY"] == "1,2", "iPhone/iPad device families missing")
            require(actual["SWIFT_OBJC_INTEROP_MODE"] == "objc", "Original interoperability mode changed")
            values[mode] = {key: actual[key] for key in ["INFOPLIST_FILE", "PRODUCT_BUNDLE_IDENTIFIER",
                "PROVISIONING_PROFILE_SPECIFIER", "CODE_SIGN_ENTITLEMENTS", "TARGETED_DEVICE_FAMILY"]}
        return values

    check("Debug and Release use original extension settings and Share identity", configuration)

    def embedding_and_scheme():
        target_id, target = project.target("MaktabahShare")
        require(target_id == ident("target:MaktabahShare"), "Unexpected target identity")
        require('productType = "com.apple.product-type.app-extension";' in target, "Wrong target kind")
        app_id, app = project.target("Maktabah-iOS")
        dependency_id = ident("dependency:MaktabahShare")
        require(dependency_id in ids_in_array(app, "dependencies"), "App does not depend on Share")
        require("target = " + target_id + ";" in block(dependency_id), "Wrong Share dependency target")
        embed = ident("embed:app-extension")
        require(embed in ids_in_array(app, "buildPhases"), "App does not embed system extensions")
        embed_build = ident("embed-build:MaktabahShare")
        require(embed_build in ids_in_array(block(embed), "files"), "Share product is not embedded")
        require("fileRef = " + ident("product:MaktabahShare") + ";" in block(embed_build), "Wrong embedded product")
        require("dstSubfolderSpec = 13;" in block(embed), "Wrong app-extension destination")
        tree = ET.fromstring(current(SCHEMES + "MaktabahShare.xcscheme"))
        refs = tree.findall("./BuildAction/BuildActionEntries/BuildActionEntry/BuildableReference")
        require(len(refs) == 1 and refs[0].attrib == {
            "BuildableIdentifier": "primary", "BlueprintIdentifier": target_id,
            "BuildableName": "MaktabahShare.appex", "BlueprintName": "MaktabahShare",
            "ReferencedContainer": "container:Maktabah.xcodeproj"}, "Shared scheme binds the wrong product")
        return {"target_id": target_id, "app_id": app_id, "embedded": True}

    check("real app dependency, product embedding and shared scheme registered", embedding_and_scheme)

    def preexisting_graph():
        before = original(PROJECT).decode()
        after = current(PROJECT).decode()
        old_matches = list(OBJECT.finditer(before))
        new_matches = list(OBJECT.finditer(after))
        old_counts = collections.Counter(m.group(1) for m in old_matches)
        new_counts = collections.Counter(m.group(1) for m in new_matches)
        old_ids, new_ids = set(old_counts), set(new_counts)
        require(old_ids <= new_ids, "Original project objects removed")
        # Original R3 has five byte-identical duplicate object pairs. This
        # additive target must preserve their exact multiplicity and bytes;
        # it must not introduce any additional duplicate or normalize them.
        require(all(new_counts[key] == count for key, count in old_counts.items()),
                "Preexisting PBX object multiplicity changed")
        require(all(new_counts[key] == 1 for key in new_ids - old_ids),
                "A newly added PBX object has a duplicate identifier")
        share_id = ident("target:MaktabahShare")
        expected_added = {ident(k + ":MaktabahShare") for k in ["target", "product", "config-list", "proxy", "dependency", "embed-build", "engine-build"]}
        expected_added.update(ident("phase:MaktabahShare:" + r) for r in ["Sources", "Frameworks", "Resources", "original-sefaria-resources"])
        expected_added.update(ident("config:MaktabahShare:" + c) for c in ["Debug", "Release"])
        expected_added.update(ident(k + ":" + share_id + ":" + p) for k in ["package-product", "package-build"] for p in action["packages"])
        expected_added.update(ident("build:" + share_id + ":" + p) for p in expected_sources + expected_resources)
        expected_added.add(ident("file:" + READ_CATALOG))
        require(new_ids - old_ids == expected_added, "Unexpected generated object additions")
        normalized = after
        for match in reversed(new_matches):
            if match.group(1) not in old_ids:
                require(normalized[match.end():match.end() + 1] == "\n", "Unexpected generated object terminator")
                normalized = normalized[:match.start()] + normalized[match.end() + 1:]
        additions = [
            share_id + " /* MaktabahShare */,",
            ident("product:MaktabahShare") + " /* MaktabahShare.appex */,",
            ident("dependency:MaktabahShare") + " /* MaktabahShare */,",
            ident("embed-build:MaktabahShare") + " /* MaktabahShare.appex */,",
            ident("file:" + READ_CATALOG) + " /* InfoPlist.xcstrings */,",
        ]
        for addition in additions:
            line = "\t\t\t\t" + addition + "\n"
            require(normalized.count(line) == 1, "Expected exactly one additive parent membership")
            normalized = normalized.replace(line, "", 1)
        require(normalized == before, "Preexisting PBX bytes changed outside five additive parent memberships")
        for name in ["MaktabahAction", "MaktabahSystemIntents"]:
            path = SCHEMES + name + ".xcscheme"
            require(current(path) == original(path), "Existing scheme changed: " + name)
        return {"added_objects": len(expected_added), "additive_parent_memberships": 5,
                "all_preexisting_bytes_preserved": True, "original_schemes_unchanged": True,
                "preserved_original_duplicate_ids": {key: count for key, count in old_counts.items() if count > 1}}

    check("all existing project objects and schemes preserved byte-for-byte", preexisting_graph)

    product_paths = [MANIFEST, PROJECT, READ_CATALOG, SCHEMES + "MaktabahShare.xcscheme"]
    report = {
        "scope": "portable original target metadata and generated source closure only",
        "started_at": started,
        "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "base_commit": BASE,
        "head_commit_at_validation": git("rev-parse", "HEAD").decode().strip(),
        "identity_reference_commit": R5_IDENTITY,
        "validator_sha256": sha(pathlib.Path(__file__).read_bytes()),
        "product_sha256": {p: sha(current(p)) for p in product_paths},
        "original_bindings_sha256": {p: sha(original(p)) for p in [MANIFEST, PROJECT, GENERATOR, HELPER, SHARE_PLIST, CONTROLLER, LOADER, ENTITLEMENTS]},
        "checks": checks,
        "passed": sum(row["outcome"] == "PASS" for row in checks),
        "failed": sum(row["outcome"] == "FAIL" for row in checks),
        "source_and_resource_inventory": inventory,
        "native_tests_executed": 0,
        "native_builds_executed": 0,
        "signing_or_registry_operations": 0,
        "remaining": ["source-bound Apple target build and Pods closure", "read-versus-save runtime admission owned separately",
                      "real Safari Action and read Share journeys", "actual Notes activation payload and accessibility observation",
                      "real Notes Action and read Share journeys", "App Groups/profile acceptance on authorized Apple environment"],
    }
    report["outcome"] = "PASS" if report["failed"] == 0 else "FAIL"
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({k: report[k] for k in ["outcome", "passed", "failed", "native_tests_executed", "native_builds_executed"]}))
    for row in checks:
        if row["outcome"] == "FAIL":
            print(row["name"] + ": " + row["error"])
    return 0 if report["outcome"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
