"""Exact original Expo target producers and their target-bound entitlement literals.

The provider registry is compared byte for byte. Only the one original
AppCodeSignEntitlements JSON literal is projected, after verifying it against
that target's tracked entitlement source. Captured complete bytes remain strict.
"""
import base64
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import shlex
import subprocess

SCHEMA = "otzaria.original-expo-target-provider-generation/1"
# Exact observed original resolver output, not a set of optional modules.
ORIGINAL_PACKAGES = ["@expo/dom-webview", "@expo/log-box", "@react-native-google-signin/google-signin",
                     "expo", "expo-asset", "expo-constants", "expo-file-system", "expo-font",
                     "expo-keep-awake", "expo-modules-core", "expo-modules-jsi"]
ORIGINAL_PRELUDE = "2d20a0a8a2f91e3d1cd9df15130c7bbd94397632eb3d1a53d5b1f64d1348721a"
GENERATOR = "Vendor/SefariaMobile/Upstream/node_modules/expo-modules-autolinking/build/platforms/apple/apple.js"
GENERATOR_SHA256 = "569139f2b7f6f6308f2126c1c35f4d7212314dbb40455ab701e1d866af535e19"
PREFIX = b'  public override func getAppCodeSignEntitlements() -> AppCodeSignEntitlements {\n    return AppCodeSignEntitlements.from(json: #"'
SUFFIX = b'"#)\n  }\n'
TARGETS = {"Maktabah-iOS", "Maktabah-iOSNativeTests", "MaktabahAction", "MaktabahShare",
           "MaktabahSpotlightPreview", "MaktabahSystemIntents"}

def require(value, reason):
    if not value:
        raise RuntimeError(reason)

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def owned(root, relative):
    name = PurePosixPath(relative)
    require(name.as_posix() == relative and not name.is_absolute() and name.parts\
            and "\\" not in relative and all(x not in ("", ".", "..") for x in name.parts),
            "Invalid original Expo input path")
    path = Path(root) / relative
    require(path.is_file() and not path.is_symlink() and path.resolve(strict=True) == path,
            "Original Expo input is missing or aliased: " + relative)
    return path

def registry_bytes(raw, prescribed):
    require(type(prescribed) is dict and set(prescribed).issubset({"appGroups"}),
            "Unsupported prescribed Expo entitlement")
    require(raw.count(PREFIX) == 1, "Missing or duplicated original Expo entitlement method")
    start = raw.index(PREFIX) + len(PREFIX)
    end = raw.find(SUFFIX, start)
    require(end >= start, "Malformed original Expo entitlement method")
    literal = raw[start:end]
    require(literal == json.dumps(prescribed, ensure_ascii=False, separators=(",", ":")).encode(),
            "Expo entitlement literal differs from its actual target source")
    # Every other byte, including imports, module list, handlers and method
    # boundaries, is retained in the equality check.
    return raw[:start] + b"{}" + raw[end:]

def inputs(root, graph, member, source):
    root = Path(root).resolve(strict=True)
    objects = graph["objects"]
    target = objects[member["target_id"]]
    require(target.get("isa") == "PBXNativeTarget" and target.get("name") == member["target"]
            and member["target"] in TARGETS, "Original Expo target identity changed")
    configurations = []
    for key in objects[target["buildConfigurationList"]]["buildConfigurations"]:
        item = objects[key]
        configurations.append({"id": key, "name": item["name"],
                               "entitlements": item["buildSettings"].get("CODE_SIGN_ENTITLEMENTS")})
    configurations.sort(key=lambda row: row["name"])
    require(len(configurations) == 2 and [row["name"] for row in configurations] == ["Debug", "Release"]
            and configurations[0]["entitlements"] == configurations[1]["entitlements"],
            "Original Expo target configuration inputs differ")
    entitlement = configurations[0]["entitlements"]
    require(entitlement is None if member["target"] == "Maktabah-iOSNativeTests" else isinstance(entitlement, str),
            "Original Expo target entitlement assignment changed")
    expected_path = ("Source/ChavrusaText-iOS.entitlements" if member["target"] == "Maktabah-iOS"
                     else "Source/ChavrusaText/SystemIntegration/Targets/SystemExtension.entitlements")
    prescribed, source_input = {}, None
    if entitlement is not None:
        require(entitlement == expected_path, "Expo entitlement belongs to another native target")
        path = owned(root, entitlement)
        frozen = subprocess.check_output(["git", "show", source + ":" + entitlement], cwd=root)
        require(path.read_bytes() == frozen, "Tracked original Expo entitlement source changed")
        value = plistlib.loads(frozen)
        groups = value.get("com.apple.security.application-groups")
        require(isinstance(groups, list) and groups and all(isinstance(x, str) and x for x in groups)
                and len(set(groups)) == len(groups), "Original Expo App Groups source is invalid")
        prescribed = {"appGroups": groups}
        source_input = {"path": entitlement, "sha256": digest(frozen)}
    provider = owned(root, member["path"])
    script_relative = str(PurePosixPath(member["path"]).parent / "expo-configure-project.sh")
    script = owned(root, script_relative)
    raw = script.read_bytes()
    marker = b"\nwith_node \\\n"
    require(raw.count(marker) == 1, "Original Expo producer invocation is missing or ambiguous")
    prelude, body = raw.split(marker, 1)
    require(digest(prelude) == ORIGINAL_PRELUDE, "Original Expo shell producer prelude changed")
    generator = owned(root, GENERATOR)
    require(digest(generator.read_bytes()) == GENERATOR_SHA256,
            "Original Expo entitlement generator implementation changed")
    argv = shlex.split(("with_node " + body.decode()).replace("\\\n", ""))
    react = str(root / "Vendor/SefariaMobile/Upstream")
    properties_relative = "Podfile.properties.json"
    properties_path = root / properties_relative
    tracked_properties = subprocess.check_output(
        ["git", "ls-tree", "-z", source, "--", properties_relative], cwd=root)
    if tracked_properties:
        properties = owned(root, properties_relative)
        frozen = subprocess.check_output(["git", "show", source + ":" + properties_relative], cwd=root)
        require(properties.read_bytes() == frozen and isinstance(json.loads(frozen), dict),
                "Original Expo provider properties changed or are not an object")
        properties_input = {"path": properties_relative, "sha256": digest(frozen)}
    else:
        require(not os.path.lexists(properties_path), "Untracked Expo provider properties are not admitted")
        properties_input = {"path": properties_relative, "absent": True}
    command = ["with_node", "--no-warnings", "--eval", "require('expo/bin/autolinking')",
               "expo-modules-autolinking", "generate-modules-provider", react,
               "--project-root", react, "--target", str(provider), "--target-name", member["target"]]
    if entitlement is not None:
        command += ["--entitlement", str(root / entitlement)]
    command += ["--app-root", react, "--podfile-properties-file-path", str(properties_path),
                "--platform", "apple", "--target-platform", "ios", "--packages"]
    require(argv[:len(command)] == command, "Original Expo command or target input changed")
    packages = argv[len(command):]
    require(packages == ORIGINAL_PACKAGES, "Original Expo package invocation changed")
    phases = target["buildPhases"]
    selected = [key for key in phases if objects[key].get("isa") == "PBXShellScriptBuildPhase"
                and objects[key].get("name") == "[Expo] Configure project"]
    require(len(selected) == 1 and member["phase_id"] in phases
            and phases.index(selected[0]) < phases.index(member["phase_id"]),
            "Original Expo producer must precede its exact target source")
    phase = objects[selected[0]]
    shell = '# This script configures Expo modules and generates the modules provider file.\n' + \
            'bash -l -c "./' + script_relative.replace(" ", "\\ ") + '"\n'
    require(phase.get("shellPath") == "/bin/sh" and phase.get("shellScript") == shell
            and phase.get("outputPaths") == ["$(SRCROOT)/" + member["path"]]
            and "$(SRCROOT)/" + script_relative in phase.get("inputPaths", [])
            and (entitlement is None or "$(SRCROOT)/" + entitlement in phase.get("inputPaths", [])),
            "Original Expo PBX producer command or inputs changed")
    return {"target": member["target"], "target_id": member["target_id"], "provider_path": member["path"],
            "configuration_list": target["buildConfigurationList"], "configurations": configurations,
            "phase_id": selected[0], "phase_sha256": digest(json.dumps(phase, sort_keys=True).encode()),
            "phase_invocation": [phase["shellPath"], "-c", phase["shellScript"]],
            "script_path": script_relative, "script_sha256": digest(raw), "prelude_sha256": digest(prelude),
            "argv": argv, "packages": packages,
            "generator": {"path": GENERATOR, "sha256": GENERATOR_SHA256},
            "podfile_properties": properties_input,
            "entitlement_source": source_input,
            "prescribed_entitlements": prescribed}

def validate_members(members):
    require(len(members) == len(TARGETS) and {m["target"] for m in members} == TARGETS
            and len({m["target_id"] for m in members}) == len(members)
            and len({m["path"] for m in members}) == len(members),
            "Every original Expo target needs one distinct provider")

def prepare(root, graph, members, source, invoke):
    root = Path(root).resolve(strict=True)
    validate_members(members)
    members = sorted(members, key=lambda row: row["target"])
    contracts = [inputs(root, graph, m, source) for m in members]
    require(len({json.dumps(row["packages"]) for row in contracts}) == 1
            and len({row["prelude_sha256"] for row in contracts}) == 1,
            "Original Expo targets use different producer packages or script prelude")
    before = {m["path"]: owned(root, m["path"]).read_bytes() for m in members}
    # The authenticated original pod installation emits the bootstrap providers
    # without target entitlements. Their complete registry bytes must agree.
    registries = {digest(registry_bytes(raw, {})) for raw in before.values()}
    require(len(registries) == 1, "Original Pod-generated Expo registries differ")
    registry = next(iter(registries))
    rows = []
    environment = {"PODS_ROOT": str(root / "Pods"), "SRCROOT": str(root)}
    for member, contract in zip(members, contracts):
        current = {m["path"]: digest(owned(root, m["path"]).read_bytes()) for m in members}
        command = contract["phase_invocation"]
        label = "expo-provider-" + member["target"] + ".log"
        require(invoke(command, label, {**os.environ, **environment}) == 0,
                "Original Expo target producer failed")
        require(inputs(root, graph, member, source) == contract, "Original Expo inputs changed during generation")
        for other in members:
            if other["path"] != member["path"]:
                require(digest(owned(root, other["path"]).read_bytes()) == current[other["path"]],
                        "Original Expo producer changed another target")
        raw = owned(root, member["path"]).read_bytes()
        require(digest(registry_bytes(raw, contract["prescribed_entitlements"])) == registry,
                "Original Expo producer changed non-entitlement source bytes")
        rows.append({**contract, "before_sha256": digest(before[member["path"]]),
                     "before_base64": base64.b64encode(before[member["path"]]).decode(),
                     "after_sha256": digest(raw), "after_base64": base64.b64encode(raw).decode(),
                     "registry_sha256": registry,
                     "invocation": command, "working_directory": str(root),
                     "environment": environment, "log": label, "exit_code": 0})
    result = {"schema": SCHEMA, "application_source_sha": source, "registry_sha256": registry, "targets": rows}
    verify(root, graph, members, source, result)
    return result

def verify(root, graph, members, source, witness):
    root = Path(root).resolve(strict=True)
    validate_members(members)
    require(witness.get("schema") == SCHEMA and witness.get("application_source_sha") == source,
            "Original Expo witness belongs to another source")
    rows = witness.get("targets", [])
    require(len(rows) == len(members) and {r.get("target") for r in rows} == TARGETS,
            "Original Expo witness lost a target")
    by_name = {r["target"]: r for r in rows}
    full = {}
    for member in members:
        row = by_name[member["target"]]
        actual = inputs(root, graph, member, source)
        require(all(row.get(k) == v for k, v in actual.items()), "Original Expo captured producer/input changed")
        require(row.get("exit_code") == 0
                and row.get("invocation") == actual["phase_invocation"]
                and row.get("working_directory") == str(root)
                and row.get("environment") == {"PODS_ROOT": str(root / "Pods"), "SRCROOT": str(root)}
                and row.get("log") == "expo-provider-" + member["target"] + ".log",
                "Original Expo producer execution witness differs")
        raw = owned(root, member["path"]).read_bytes()
        require(digest(raw) == row.get("after_sha256"), "Original Expo complete provider changed after capture")
        projected = registry_bytes(raw, actual["prescribed_entitlements"])
        require(base64.b64decode(row.get("before_base64", ""), validate=True) == projected
                and base64.b64decode(row.get("after_base64", ""), validate=True) == raw,
                "Original Expo complete captured output bytes differ")
        require(digest(projected) == row.get("registry_sha256") == witness.get("registry_sha256")
                and row.get("before_sha256") == digest(projected),
                "Original Expo complete non-entitlement registry changed")
        full[member["path"]] = digest(raw)
    require(len({r["prelude_sha256"] for r in rows}) == 1
            and len({json.dumps(r["packages"]) for r in rows}) == 1,
            "Original Expo cross-target producer identity changed")
    return full
