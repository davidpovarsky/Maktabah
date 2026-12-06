"""Compose an admitted SDK's Clang declarations with the real host build.

The original export and its 19-map admission remain immutable. A shared SwiftPM
module may use the host's map only after every exported declaration in that
include root matches byte for byte. CocoaPods name collisions are reported;
they are never silently resolved by choosing one unrelated binary version.
"""
from pathlib import Path
import hashlib
import re

# These are the shared package modules from the actual Stage B compiler command.
SHARED_PACKAGES = {
    "Clang/Packages/swift-cmark/src/include/module.modulemap": "swift-cmark",
    "Clang/Packages/swift-cmark/extensions/include/module.modulemap": "swift-cmark",
    "Clang/Packages/swift-markdown/Sources/CAtomic/include/module.modulemap": "swift-markdown",
    "Clang/Packages/iosMath/iosMath/module.modulemap": "iosmath",
}
MODULE = re.compile(r"(?m)^\s*(?:explicit\s+)?(?:framework\s+)?module\s+([A-Za-z_][A-Za-z0-9_]*)\b")


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def bounded_file(path, root):
    path, root = Path(path), Path(root).resolve(strict=True)
    actual = path.resolve(strict=True)
    require(actual.is_relative_to(root) and actual.is_file()
            and actual.stat().st_size <= 8 * 1024 * 1024,
            "Missing, escaping or oversized host Clang declaration: " + str(path))
    return actual


def modules(path):
    text = Path(path).read_text()
    names = MODULE.findall(text)
    require(names and len(names) == len(set(names)),
            "Missing or ambiguous Clang module names: " + str(path))
    return names


def host_module_inventory(root):
    root = Path(root).resolve(strict=True)
    base = root / "Pods/Headers/Public"
    found = {}
    if not base.exists():
        return found
    for path in sorted(base.rglob("*.modulemap")):
        actual = bounded_file(path, root)
        for name in modules(actual):
            previous = found.get(name)
            require(previous is None or Path(previous).resolve() == actual,
                    "Multiple CocoaPods maps define host module " + name)
            found[name] = str(path.relative_to(root))
    return found


def project_host_context(root, distribution, context, identical_revisions):
    root = Path(root).resolve(strict=True)
    distribution = Path(distribution).resolve(strict=True)
    require(distribution.is_relative_to(root / "build"),
            "SDK distribution escapes the owned build")
    maps = context["module_maps"]
    headers = context["header_search_paths"]
    require(len(maps) == len(set(maps)) == 19
            and len(headers) == len(set(headers)) == 19,
            "Original admitted Clang closure differs")
    host_pods = host_module_inventory(root)
    result_maps, result_headers, reused, conflicts = [], [], [], []
    for relative in maps:
        original = bounded_file(distribution / relative, distribution)
        names = modules(original)
        package = SHARED_PACKAGES.get(relative)
        if package is None:
            for name in names:
                if name in host_pods:
                    host = bounded_file(root / host_pods[name], root)
                    conflicts.append({
                        "module": name, "sdk_map": relative,
                        "sdk_map_sha256": digest(original),
                        "host_map": host_pods[name], "host_map_sha256": digest(host),
                        "reason": "SEPARATE_COCOAPODS_RUNTIME_REQUIRES_SHARED_PRODUCT",
                    })
            result_maps.append(str(original.relative_to(root)))
            continue
        require(package in identical_revisions,
                "Shared Clang package revisions differ: " + package)
        package_relative = Path(relative).relative_to("Clang/Packages")
        host = bounded_file(root / "build/SourcePackages/checkouts" / package_relative, root)
        require(digest(original) == digest(host),
                "Shared Clang module-map bytes differ: " + relative)
        original_root = Path(relative).parent.as_posix()
        require(original_root in headers, "Shared module has no admitted header root")
        observed = {}
        # Check the complete exported declaration root, not just its umbrella header.
        for exported in sorted(original.parent.rglob("*")):
            if exported.is_dir():
                continue
            exported = bounded_file(exported, distribution)
            counterpart = bounded_file(host.parent / exported.relative_to(original.parent), root)
            require(digest(exported) == digest(counterpart),
                    "Shared Clang declaration bytes differ: " + str(exported.relative_to(distribution)))
            observed[str(exported.relative_to(original.parent))] = digest(exported)
        require(observed, "Shared Clang declaration root is empty")
        result_maps.append(str(host.relative_to(root)))
        reused.append({
            "modules": names, "package": package, "sdk_map": relative,
            "host_map": str(host.relative_to(root)),
            "sdk_header_root": original_root,
            "host_header_root": str(host.parent.relative_to(root)),
            "declaration_sha256": observed,
        })
    replacements = {item["sdk_header_root"]: item["host_header_root"] for item in reused}
    for relative in headers:
        if relative in replacements:
            result_headers.append(replacements[relative])
        else:
            path = distribution / relative
            require(path.is_dir() and not path.is_symlink(),
                    "Missing or aliased admitted SDK header root")
            result_headers.append(str(path.relative_to(root)))
    return {
        "schema": 1,
        "status": "HOST_RUNTIME_COLLISIONS" if conflicts else "HOST_CLANG_CONTEXT_COMPOSED",
        "producer_identity": context["producer_identity"],
        "module_maps": result_maps,
        "header_search_paths": result_headers,
        "reused_identical_host_modules": reused,
        "runtime_collisions": conflicts,
        "original_export_modified": False,
        "native_build_or_runtime_qualified": False,
    }


# Full Application source admission has a larger Clang closure than the legacy
# nineteen-map package route. These fifteen maps are the observed shared host
# targets; the five CocoaPods projections remain owned by shared_runtime.
APPLICATION_MAPS = (
    ("CAtomic", "swift-markdown", "Sources/CAtomic/include", True),
    ("iosMath", "iosMath", "iosMath", True),
    ("CYaml", "Yams", "Sources/CYaml/include", True),
    ("HanlinExpoWorklets", "hanlin-ai-prepared", "Packages/HanlinExpoNativeAPI/Sources/HanlinExpoWorklets/include", True),
    ("HanlinExpoNativeAPICore", "hanlin-ai-prepared", "Packages/HanlinExpoNativeAPI/Sources/HanlinExpoNativeAPICore/include", True),
    ("TreeSitter", "tree-sitter", "lib/include", False),
    ("TreeSitterBash", "tree-sitter-bash", "bindings/swift", False),
    ("CSystem", "swift-system", "Sources/CSystem/include", True),
    ("cmark_gfm", "swift-cmark", "src/include", True),
    ("cmark_gfm_extensions", "swift-cmark", "extensions/include", True),
    ("HanlinNodeBridge", "hanlin-ai-prepared", "AI_HLY/Downstream/RuntimeCore/Node/Native", True),
    ("HanlinPythonBridge", "hanlin-ai-prepared", "AI_HLY/Downstream/RuntimeCore/Python/Native", True),
    ("IOSSystemStreamBridge", "hanlin-ai-prepared", "Packages/IOSSystemLite/Sources/IOSSystemStreamBridge/include", False),
    ("CQuickJS", "hanlin-ai-prepared", "Packages/HanlinQuickJS/Sources/CQuickJS/include", False),
    ("HanlinNativeScriptCoreSupport", "hanlin-ai-prepared", "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport/include", True),
)
APPLICATION_FIELD = "application_shared_clang"
GENERATED_ROOT = "$(OBJROOT)/GeneratedModuleMaps-$(PLATFORM_NAME)"
NATIVE_SCRIPT_MODULES = [
    "HanlinNativeScriptCoreSupport", "NativeScriptEmbedder", "NativeScriptUtils",
    "UIViewNativeScript", "HanlinNativeServicesBridge", "HanlinNativeScriptCompatibility",
]


def value_digest(value):
    import json
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def exact_umbrella_membership(root, declarations):
    """An automatic umbrella must not discover unadmitted host declarations."""
    suffixes = {".h", ".hh", ".hpp", ".hxx", ".inc", ".def", ".modulemap"}
    observed = set()
    for path in Path(root).rglob("*"):
        require(not path.is_symlink(), "Application umbrella declaration tree contains an alias")
        if path.is_file() and path.suffix.lower() in suffixes:
            observed.add(path.relative_to(root).as_posix())
    require(observed == set(declarations),
            "Application umbrella declaration membership differs: "
            + repr({"extra": sorted(observed - set(declarations)),
                    "missing": sorted(set(declarations) - observed)}))


def project_application_context(root, distribution, context, projected,
                                identical_revisions, source_proof):
    """Select the same original declarations already emitted by the host graph.

    This does not write module maps, build targets, implementations or exports.
    Xcode remains the producer of its four generated maps. The app's native
    embed phase must observe those maps before the build may be accepted.
    """
    import copy
    import json
    import subprocess
    from original_editor_clang_imports import MANIFEST, read_clang_imports

    root, distribution = Path(root).resolve(strict=True), Path(distribution).resolve(strict=True)
    require(distribution.is_relative_to(root / "build"), "Application Clang export escapes owned build")
    require(read_clang_imports(distribution, context["producer_identity"])
            == {key: context[key] for key in ("module_maps", "header_search_paths")},
            "Application original Clang context changed")
    require(len(context["module_maps"]) == 32 and len(context["header_search_paths"]) == 33,
            "Application original Clang closure differs")
    require(projected["producer_identity"] == context["producer_identity"]
            and projected["status"] == "HOST_CLANG_CONTEXT_COMPOSED"
            and projected["runtime_collisions"] == []
            and len(projected["module_maps"]) == 32 and len(projected["header_search_paths"]) == 33
            and APPLICATION_FIELD not in projected,
            "Application requires the complete original Pod projection")
    manifest = json.loads((distribution / MANIFEST).read_bytes())
    hanlin = manifest["prepared_local_hanlin_source"]
    require(source_proof.get("hanlin_source_mode") == "application-v1"
            and source_proof.get("full_producer_and_application_proofs_preserved") is True
            and source_proof.get("host_hanlin_revision") == source_proof.get("hanlin_revision")
            == hanlin["revision"]
            and source_proof.get("application_source_contract")
            and source_proof.get("compiled_source_inventory"),
            "Application Clang maps lack the complete admitted Hanlin source proof")
    lock = root / "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    host_pins = {row["identity"]: row["state"]["revision"]
                 for row in json.loads(lock.read_bytes())["pins"]}
    result = copy.deepcopy(projected)
    rows, observed_revisions = [], {}
    for name, package, tail, tracked in APPLICATION_MAPS:
        sdk_root = distribution / "Clang/Packages" / package / tail
        sdk_relative = ("Clang/Packages/" + package + "/" + tail + "/module.modulemap"
                        if tracked else "Clang/GeneratedModuleMaps/" + name + ".modulemap")
        require(context["module_maps"].count(sdk_relative) == 1
                and context["header_search_paths"].count(sdk_root.relative_to(distribution).as_posix()) == 1,
                "Application shared module has no exact admitted map/header root: " + name)
        sdk_map = bounded_file(distribution / sdk_relative, distribution)
        names = modules(sdk_map)
        require(names == (NATIVE_SCRIPT_MODULES if name == NATIVE_SCRIPT_MODULES[0] else [name]),
                "Application shared module membership differs: " + name)
        package_source = manifest["packages"][package]
        identity, revision = package_source["identity"], package_source["revision"]
        if package == "hanlin-ai-prepared":
            require(identity == "hanlin-ai" and revision == hanlin["revision"]
                    and package_source["source_kind"] == "PINNED_GIT_PREPARED_LOCAL_HANLIN_DECLARATIONS",
                    "Application shared Hanlin declaration revision differs")
            package_root = root / "Vendor/HanlinSDK"
            original_declarations = hanlin["declarations"]
        else:
            require(identity == package.lower() and identity in identical_revisions
                    and host_pins.get(identity) == revision,
                    "Application shared Clang package revisions differ: " + package)
            package_root = root / "build/SourcePackages/checkouts" / package
            if package not in observed_revisions:
                actual = subprocess.check_output(
                    ["git", "-C", str(package_root), "rev-parse", "HEAD"], text=True).strip()
                require(actual == revision, "Actual shared Clang checkout revision differs: " + package)
                observed_revisions[package] = {"identity": identity, "revision": revision}
            original_declarations = package_source["original_tracked_declarations"]
        require(package_root.resolve(strict=True) == package_root,
                "Application shared package root is aliased")
        host_root = package_root / tail
        require(host_root.is_dir() and host_root.resolve(strict=True) == host_root,
                "Application shared header root is missing or aliased")
        declarations = {}
        for exported in sorted(sdk_root.rglob("*")):
            if exported.is_dir():
                continue
            exported = bounded_file(exported, distribution)
            relative = exported.relative_to(sdk_root).as_posix()
            original = original_declarations.get(tail + "/" + relative)
            checksum = digest(exported)
            require(isinstance(original, dict) and original.get("sha256") == checksum
                    and re.fullmatch(r"[a-f0-9]{40}", original.get("git_blob", "")),
                    "Application declaration lacks its original Git object: " + relative)
            host = bounded_file(host_root / relative, package_root)
            require(digest(host) == checksum, "Application shared declaration bytes differ: " + relative)
            declarations[relative] = {"sha256": checksum, "git_blob": original["git_blob"]}
        require(declarations, "Application shared declaration root is empty")
        if not tracked:
            exact_umbrella_membership(host_root, declarations)
        expected_generated = None
        if tracked:
            host_map = bounded_file(host_root / "module.modulemap", package_root)
            require(host_map.read_bytes() == sdk_map.read_bytes(),
                    "Application shared module-map bytes differ: " + name)
            host_map_name = host_map.relative_to(root).as_posix()
        else:
            # The original exported umbrella is unchanged except for its one
            # relocation to the same source path used by Xcode's target.
            original_text = sdk_map.read_text()
            old_root = "../Packages/" + package + "/" + tail
            require(original_text.count(old_root) == 1,
                    "Application generated module has an ambiguous umbrella: " + name)
            expected_generated = original_text.replace(old_root, str(host_root))
            host_map_name = GENERATED_ROOT + "/" + name + ".modulemap"
        index = context["module_maps"].index(sdk_relative)
        require(result["module_maps"][index] == sdk_map.relative_to(root).as_posix(),
                "Application projection overlaps another original map owner")
        result["module_maps"][index] = host_map_name
        header_index = context["header_search_paths"].index(sdk_root.relative_to(distribution).as_posix())
        require(result["header_search_paths"][header_index] == sdk_root.relative_to(root).as_posix(),
                "Application projection overlaps another header owner")
        result["header_search_paths"][header_index] = host_root.relative_to(root).as_posix()
        rows.append({"module": name, "modules": names, "package": package, "revision": revision,
                     "sdk_map": sdk_relative, "sdk_map_sha256": digest(sdk_map),
                     "host_map": host_map_name, "host_header_root": host_root.relative_to(root).as_posix(),
                     "declarations": declarations, "xcode_generated": not tracked,
                     "expected_generated_utf8": expected_generated})
    require(len(set(result["module_maps"])) == 32
            and len(set(result["header_search_paths"])) == 33,
            "Application projection changed complete map/header membership")
    result[APPLICATION_FIELD] = {
        "schema": "otzaria.application-shared-clang/1",
        "source_contract": source_proof["application_source_contract"],
        "compiled_source_inventory": source_proof["compiled_source_inventory"],
        "hanlin_revision": hanlin["revision"], "remote_revisions": observed_revisions,
        "rows": rows, "map_count": 32, "header_root_count": 33,
        "original_export_modified": False, "native_or_runtime_acceptance": False,
        "generated_maps_producer": "XCODE_ORIGINAL_PACKAGE_TARGETS",
        "actual_generated_map_observation_required": True,
        "existing_single_implementation_symbol_checks_required": True,
    }
    return result


def observe_application_maps(root, context, object_root, platform):
    """Observe Xcode's actual maps and every shared header; never create either."""
    root = Path(root).resolve(strict=True)
    require(platform in {"iphonesimulator", "iphoneos"}, "Unreviewed Application Clang platform")
    field = context[APPLICATION_FIELD]
    require(field["schema"] == "otzaria.application-shared-clang/1"
            and field["map_count"] == len(context["module_maps"]) == 32
            and field["header_root_count"] == len(context["header_search_paths"]) == 33
            and [row["module"] for row in field["rows"]] == [spec[0] for spec in APPLICATION_MAPS],
            "Application Clang observation has an incomplete ownership table")
    object_root = Path(object_root)
    require(object_root.is_absolute() and object_root.is_dir()
            and object_root.resolve(strict=True) == object_root
            and object_root.is_relative_to(root / "build"),
            "Xcode Application object root is missing, aliased or outside its build")
    observed = []
    for row, spec in zip(field["rows"], APPLICATION_MAPS):
        name, package, tail, tracked = spec
        package_root = (root / "Vendor/HanlinSDK" if package == "hanlin-ai-prepared"
                        else root / "build/SourcePackages/checkouts" / package)
        header_root = package_root / tail
        require(row["host_header_root"] == header_root.relative_to(root).as_posix()
                and row["xcode_generated"] is (not tracked),
                "Application declaration owner changed")
        require(isinstance(row["declarations"], dict) and row["declarations"],
                "Application native observation lacks its complete declarations")
        if not tracked:
            exact_umbrella_membership(header_root, row["declarations"])
        for relative, expected in row["declarations"].items():
            require(relative and not Path(relative).is_absolute() and ".." not in Path(relative).parts,
                    "Unsafe Application declaration observation")
            require(digest(bounded_file(header_root / relative, package_root)) == expected["sha256"],
                    "Application declaration changed before native observation: " + name + "/" + relative)
        if tracked:
            path = bounded_file(header_root / "module.modulemap", package_root)
            require(row["host_map"] == path.relative_to(root).as_posix()
                    and digest(path) == row["sdk_map_sha256"],
                    "Application tracked map changed before native observation")
        else:
            require(row["host_map"] == GENERATED_ROOT + "/" + name + ".modulemap",
                    "Application generated map setting changed")
            generated = object_root / ("GeneratedModuleMaps-" + platform) / (name + ".modulemap")
            path = bounded_file(generated, object_root)
            require(path == generated, "Actual Xcode generated module map is aliased")
            require(path.read_text() == row["expected_generated_utf8"],
                    "Actual Xcode generated map differs from the original source umbrella: " + name)
        require(modules(path) == row["modules"], "Actual Application module membership differs")
        observed.append({"module": name, "path": str(path), "sha256": digest(path),
                         "header_declarations": len(row["declarations"]), "xcode_generated": not tracked})
    return {"schema": "otzaria.application-clang-observation/1",
            "status": "ACTUAL_XCODE_MAPS_AND_ORIGINAL_DECLARATIONS_MATCH",
            "context_sha256": value_digest(context), "object_root": str(object_root),
            "platform": platform, "maps": observed, "generated_map_count": 4,
            "native_or_runtime_acceptance": False, "single_implementation_verification_required": True}
