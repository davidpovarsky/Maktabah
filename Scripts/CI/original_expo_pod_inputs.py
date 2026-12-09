"""Compose the original CocoaPods inputs from the admitted, normalized SDK.

No binary is compiled, thinned, signed, or rewritten here. The original Hanlin
catalog and SDK admission remain the authorities; this only packs their exact
bytes into the local archive layouts supported by Expo and React Native.
"""
from __future__ import annotations

import argparse
import contextlib
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import runpy
import stat
import subprocess
import tarfile
import zipfile

SCHEMA = "otzaria.original-expo-pod-inputs/1"
FRAMEWORKS = ["ExpoModulesCore", "ExpoModulesJSI", "ExpoModulesWorklets",
              "ExpoBrownfield", "React", "ReactNativeDependencies", "hermesvm"]
STATIC_FRAMEWORKS = ["ExpoUI", "ExpoAsset"]
STATIC_OWNER_FIELD = "original_expo_static_ownership"
ASSET_PREFIXES = ("_$s9ExpoAsset", "_$S9ExpoAsset")
ASSET_ENTRY = "_$s9ExpoAsset0B6ModuleCMa"
LOCK_SHA256 = "c9b941a7586191bc25a172b8033816928a3d010cec7e94ec3c0613e938b76cc4"
HERMES_TAR_SHA256 = "e1d6893d15d3c94782a12a694878ae703c11fc25e4d80a94ae808c56d5de0916"
HERMESC_SHA256 = "692d632cd4093b5225ed9194de0c223a9129b1f852515a0d86907e834c57950e"
HERMES_VERSION = "260318099.0.5"
JSI_FACADE_SOURCE = "Scripts/Expo/original-jsi-pod-input.rb"


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def write_json(path, value):
    Path(path).write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def file_record(path):
    path = Path(path)
    return {"path": str(path.resolve()), "bytes": path.stat().st_size, "sha256": digest(path)}


def original_jsi_facade_bytes(native, catalog, hanlin_root, revision):
    # The original selected SDK is sparse. Its manufacturer helper is still
    # authenticated by the original catalog and exact Git input reader.
    actual, files = native["pinned_files"](hanlin_root, (JSI_FACADE_SOURCE,), revision)
    require(actual == revision and set(files) == {JSI_FACADE_SOURCE},
            "Original JSI facade source inventory changed")
    raw = files[JSI_FACADE_SOURCE]
    require(hashlib.sha256(raw).hexdigest() == catalog["inputSHA256"][JSI_FACADE_SOURCE],
            "Original JSI facade differs from the published catalog")
    return raw


def tree_inventory(root):
    """Complete files and internal symlinks, without following directory links."""
    root = Path(root)
    result = {}
    require(root.is_dir() and not root.is_symlink(), f"Missing regular framework tree: {root}")

    def visit(directory):
        for path in sorted(directory.iterdir()):
            relative = path.relative_to(root).as_posix()
            mode = path.lstat().st_mode
            if stat.S_ISLNK(mode):
                require(path.resolve().is_relative_to(root.resolve()), f"Escaping framework link: {path}")
                result[relative] = {"symlink": os.readlink(path)}
            elif path.is_dir():
                visit(path)
            else:
                require(stat.S_ISREG(mode), f"Special framework member: {path}")
                result[relative] = {"bytes": path.stat().st_size, "sha256": digest(path)}
    visit(root)
    require(result, f"Empty framework tree: {root}")
    return result


def zip_inventory(archive, prefix):
    prefix = prefix.rstrip("/") + "/"
    result = {}
    for member in archive.infolist():
        if member.is_dir() or not member.filename.startswith(prefix):
            continue
        name = member.filename[len(prefix):]
        require(name and name not in result, "Duplicate or empty normalized archive member")
        if stat.S_ISLNK(member.external_attr >> 16):
            result[name] = {"symlink": archive.read(member).decode()}
        else:
            with archive.open(member) as stream:
                result[name] = {"bytes": member.file_size,
                                "sha256": hashlib.file_digest(stream, "sha256").hexdigest()}
    return result


def validate_installed_framework(record, assets, normalized_root, native):
    framework = normalized_root / record["installPath"]
    with zipfile.ZipFile(assets / record["archive"]) as archive:
        native["archive_members"](archive, record["root"])
        expected = zip_inventory(archive, record["root"])
    require(tree_inventory(framework) == expected,
            "Installed complete normalized framework differs: " + record["target"])
    require(native["framework_libraries"](framework, record["target"]) == record["libraries"],
            "Installed normalized native slices differ: " + record["target"])
    return framework


def selected_framework(xcframework, platform):
    info = plistlib.loads((xcframework / "Info.plist").read_bytes())
    selected = [item for item in info["AvailableLibraries"]
                if item["SupportedPlatform"] == "ios"
                and item.get("SupportedPlatformVariant") == ("simulator" if platform == "iphonesimulator" else None)]
    require(len(selected) == 1, "Missing or ambiguous normalized iOS slice")
    item = selected[0]
    require("arm64" in item["SupportedArchitectures"], "No native arm64 slice")
    return xcframework / item["LibraryIdentifier"] / item["LibraryPath"]


REACT_HEADER_PRODUCER = "Scripts/Expo/prepare-ios-dependencies.mjs"
REACT_HEADER_MAP = ".original-header-modulemaps.json"


def original_react_header_map(native, catalog, hanlin_root, revision):
    """Recover the manufacturer's sealed map for the separate CocoaPods headers.

    The SDK intentionally removes discoverable maps when composing its SwiftPM
    projection. Its signed sidecar preserves the original bytes. Never add a
    file to that qualified XCFramework or change its signature.
    """
    records = [item for item in catalog["artifacts"] if item["target"] == "ReactNativeHeaders"]
    require(len(records) == 1, "Missing unique original ReactNativeHeaders catalog owner")
    record = records[0]
    framework = hanlin_root / record["installPath"]
    require(framework.is_dir() and not framework.is_symlink()
            and framework.resolve().is_relative_to(hanlin_root.resolve()),
            "Original React header framework escaped its installed owner")
    actual, files = native["pinned_files"](hanlin_root, (REACT_HEADER_PRODUCER,), revision)
    require(actual == revision and set(files) == {REACT_HEADER_PRODUCER},
            "Original React header map producer inventory changed")
    producer_sha = hashlib.sha256(files[REACT_HEADER_PRODUCER]).hexdigest()
    require(producer_sha == catalog["inputSHA256"][REACT_HEADER_PRODUCER],
            "Original React header map producer differs from its catalog")
    paths = [framework / name for name in
             (REACT_HEADER_MAP, ".artifact-manifest.json", "Info.plist")]
    require(all(path.is_file() and not path.is_symlink() for path in paths),
            "Original React header map authority must be regular sealed files")
    saved = json.loads(paths[0].read_text())
    manifest = json.loads(paths[1].read_text())
    require(saved.get("schemaVersion") == 1 and manifest.get("name") == "ReactNativeHeaders"
            and re.fullmatch(r"[a-f0-9]{64}", saved.get("artifactSHA256", ""))
            and saved["artifactSHA256"] == manifest.get("sha256"),
            "Original React header map belongs to another native artifact")
    libraries = plistlib.loads(paths[2].read_bytes())["AvailableLibraries"]
    require(len(libraries) == 2
            and {item.get("SupportedPlatformVariant") for item in libraries} == {None, "simulator"}
            and all(item["SupportedPlatform"] == "ios"
                    and "arm64" in item["SupportedArchitectures"] for item in libraries),
            "Original React header map needs both genuine iOS slices")
    identifiers = [item["LibraryIdentifier"] for item in libraries]
    require(len(set(identifiers)) == 2 and set(saved["slices"]) == set(identifiers),
            "Original React header map slice ownership changed")
    maps, inventories, slices = [], [], []
    for item in sorted(libraries, key=lambda row: row["LibraryIdentifier"]):
        identifier, headers_path = item["LibraryIdentifier"], item["HeadersPath"]
        require(all(isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]+", value)
                    for value in (identifier, headers_path)),
                "Unsafe original React header slice path")
        headers = framework / identifier / headers_path
        require(headers.is_dir() and not headers.is_symlink()
                and headers.resolve().is_relative_to(framework.resolve()),
                "Original React headers escaped their slice")
        source = saved["slices"][identifier]
        require(source.get("headersPath") == headers_path and isinstance(source.get("content"), str),
                "Original React header map source path changed")
        raw = source["content"].encode("utf-8")
        require(hashlib.sha256(raw).hexdigest() == source.get("sha256"),
                "Original React header map content changed")
        modules = re.findall(r"(?m)^module ([A-Za-z0-9_]+) \{$", source["content"])
        require(len(modules) == len(set(modules))
                and {"yoga", "RCTDeprecation", "ReactNativeHeaders_react"} <= set(modules),
                "Original React header map lost required namespace ownership")
        referenced = re.findall(r'\bheader\s+"([^"]+)"', source["content"])
        require(referenced, "Original React header map has no headers")
        for name in referenced:
            path = PurePosixPath(name)
            require(not path.is_absolute() and path.as_posix() == name
                    and not any(part in {"", ".", ".."} for part in path.parts),
                    "Unsafe original React header reference")
            header = headers / name
            require(header.is_file() and header.resolve().is_relative_to(headers.resolve()),
                    "Original React header map references a missing or foreign header: " + name)
        inventory = tree_inventory(headers)
        require("module.modulemap" not in inventory,
                "Expected the manufacturer's normalized SwiftPM header projection")
        maps.append(raw)
        inventories.append(inventory)
        slices.append({"identifier": identifier, "headersPath": headers_path,
                       "sha256": source["sha256"], "bytes": len(raw), "modules": modules})
    require(maps[0] == maps[1] and inventories[0] == inventories[1],
            "Original CocoaPods header slices are not identical")
    return maps[0], {
        "schema": "otzaria.original-react-native-header-map/1",
        "catalogArtifact": record,
        "producer": {"path": REACT_HEADER_PRODUCER, "sourceCommit": revision, "sha256": producer_sha},
        "sourceRecord": file_record(paths[0]), "artifactManifest": file_record(paths[1]),
        "frameworkInfo": file_record(paths[2]), "normalizedInventory": tree_inventory(framework),
        "headersInventory": inventories[0], "slices": slices,
        "qualifiedFrameworkModified": False,
    }


def archive_trees(destination, roots, extra_files=()):
    """Packing changes only archive metadata; each source member stays exact."""
    destination.parent.mkdir(parents=True, exist_ok=True)
    require(not destination.exists(), "Refusing to replace a prepared native archive")
    with tarfile.open(destination, "w:gz", format=tarfile.PAX_FORMAT, dereference=False) as archive:
        for source, name in roots:
            archive.add(source, arcname=name)
        for name, raw, mode in extra_files:
            member = tarfile.TarInfo(name)
            member.mode, member.size = mode, len(raw)
            archive.addfile(member, io.BytesIO(raw))
    return file_record(destination)


def original_asset_public_symbols(output):
    """Keep the genuine archive's public ABI; private externs are not exports."""
    public = set()
    expression = re.compile(
        r"^[0-9a-fA-F]+ \([^)]+\) (?:weak )?(private external|external)(?: \[[^\]]+\])* (\S+)$")
    for line in output.splitlines():
        found = expression.fullmatch(line.strip())
        if found and found[1] == "external" and found[2].startswith(ASSET_PREFIXES):
            public.add(found[2])
    require(ASSET_ENTRY in public, "Genuine static AssetModule public metadata accessor is absent")
    return sorted(public)


def observe_static_asset_owner(root, admitted, platform):
    """No link projection exists until the sealed real SDK exports the Asset ABI."""
    distribution = Path(root) / admitted["distribution_root"]
    owner = "AnytypeOriginalEditor.framework"
    require(owner in admitted["dynamic_frameworks"]
            and all(name + ".framework" not in admitted["dynamic_frameworks"] for name in STATIC_FRAMEWORKS),
            "Original UI/Asset static ownership or editor dynamic owner changed")
    archive = distribution / "Frameworks/ExpoAsset.framework/ExpoAsset"
    binary = distribution / "Frameworks" / owner / "AnytypeOriginalEditor"
    exported = subprocess.check_output(
        ["xcrun", "nm", "-arch", "arm64", "-m", "-g", "-U", str(archive)], text=True, timeout=60)
    symbols = original_asset_public_symbols(exported)
    owner_output = subprocess.check_output(
        ["xcrun", "nm", "-arch", "arm64", "-g", "-j", "-U", str(binary)], text=True, timeout=60)
    owner_symbols = {line.strip() for line in owner_output.splitlines() if line.startswith("_")}
    require(set(symbols) <= owner_symbols, "Original SDK does not export the complete genuine Asset public ABI")
    return {"schema": "otzaria.original-expo-static-owner/1", "module": "ExpoAsset", "platform": platform,
            "admissionPath": admitted["admission_path"], "admissionSHA256": admitted["admission_sha256"],
            "owner": owner, "ownerBinary": file_record(binary), "staticBinary": file_record(archive),
            "publicSymbols": symbols, "nativeBuildAcceptance": False}


def static_ownership_for_admission(root, admitted):
    """Current original Podfile activates this route; historical fixtures retain theirs."""
    root = Path(root).resolve()
    podfile = root / "Podfile"
    if not podfile.is_file() or b"MaktabahOriginalExpoPods.configure!(__dir__)" not in podfile.read_bytes():
        return None
    receipt_path = Path(os.environ.get("OTZARIA_ORIGINAL_EXPO_POD_INPUTS",
                                      str(root / ".build/ci/original-expo-pods/pod-inputs.json")))
    if not receipt_path.is_absolute():
        receipt_path = root / receipt_path
    receipt = verify(root, receipt_path)
    matches = [proof for proof in receipt["staticOwners"]
               if proof["admissionPath"] == admitted["admission_path"]
               and proof["admissionSHA256"] == admitted["admission_sha256"]]
    require(len(matches) == 1, "No unique actual SDK static owner for this admission")
    proof = matches[0]
    require(proof == observe_static_asset_owner(root, admitted, proof["platform"]),
            "Original static SDK ownership changed")
    return proof


def verify_app_static_owner(proof, symbols):
    require(proof["schema"] == "otzaria.original-expo-static-owner/1"
            and proof["module"] == "ExpoAsset" and proof["owner"] == "AnytypeOriginalEditor.framework",
            "Unreviewed shared static module owner")
    required = set(proof["publicSymbols"])
    require(ASSET_ENTRY in required and required <= symbols.get(proof["owner"], set()),
            "Built SDK lost genuine Asset public definitions")
    for name, defined in symbols.items():
        if name != proof["owner"]:
            require(not any(symbol.startswith(ASSET_PREFIXES) for symbol in defined),
                    "Built app has another ExpoAsset implementation: " + name)
    return {"owner": proof["owner"], "module": "ExpoAsset", "publicSymbols": sorted(required),
            "ownerBinarySHA256": proof["ownerBinary"]["sha256"], "duplicateDefinitions": False}


def admission_comparison_identity(admitted, config):
    configuration, platform = config.get("configuration"), config.get("platform", "iphonesimulator")
    require((configuration, platform) in {("Debug", "iphonesimulator"),
                                         ("Release", "iphonesimulator"), ("Release", "iphoneos")},
            "Unsupported original SDK configuration/platform")
    return {"configuration": configuration, "platform": platform,
            "admissionPath": admitted["admission_path"], "admissionSHA256": admitted["admission_sha256"]}


def comparison_key(comparison):
    return tuple(comparison[name] for name in
                 ("framework", "configuration", "platform", "admissionPath", "admissionSHA256"))


def prepare(root, hanlin_root, catalog_path, assets, admission_paths, hermes_tar, output):
    root, hanlin_root, catalog_path, assets = map(lambda p: Path(p).resolve(strict=True),
                                               [root, hanlin_root, catalog_path, assets])
    output = Path(output).resolve()
    require(output.is_relative_to(root / ".build") and not output.exists(),
            "New native Pod staging must be owned by this application's .build")
    output.mkdir(parents=True)
    (output / ".storage-pin").write_text("Original normalized native CocoaPods inputs; retain with SDK evidence.\n")
    upstream = root / "Vendor/SefariaMobile/Upstream"
    require(digest(upstream / "package-lock.json") == LOCK_SHA256, "Original Expo58 host lock differs")
    helper = hanlin_root / "Scripts/SDK/native_artifacts.py"
    expected_helper = subprocess.check_output(["git", "show", "HEAD:Scripts/SDK/native_artifacts.py"], cwd=hanlin_root)
    require(helper.read_bytes() == expected_helper, "Original Hanlin catalog implementation changed")
    native = runpy.run_path(str(helper))
    catalog = native["load_catalog"](catalog_path)
    require(catalog["state"] == "published", "Use the original published and readback verified catalog")
    require({r["target"] for r in catalog["artifacts"]} == set(native["TARGETS"])
            and {r["target"] for r in catalog["supportArtifacts"]} == set(native["SUPPORT_GROUPS"]),
            "Complete original fifteen frameworks and five support groups are required")
    with contextlib.redirect_stdout(io.StringIO()):
        native["verify"](catalog, assets)
        source = native["verify_installed_source"](catalog, hanlin_root, None, True)
    # Original publication commits the catalog after the manufacturer commit.
    # verify_installed_source authenticates every declared preparation input and
    # returns the actual installed Git revision; that is the SDK gitlink owner.
    require(source["sourceCommit"] == subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=hanlin_root, text=True).strip(),
        "Original verified installed-source revision differs")
    jsi_helper = output / "original-jsi-pod-input.rb"
    with jsi_helper.open("xb") as stream:
        stream.write(original_jsi_facade_bytes(
            native, catalog, hanlin_root, source["sourceCommit"]))
    records = {r["target"]: r for r in catalog["artifacts"]}
    frameworks = {name: validate_installed_framework(records[name], assets, hanlin_root, native)
                  for name in [*FRAMEWORKS, *STATIC_FRAMEWORKS, "ReactNativeHeaders"]}

    sdk = runpy.run_path(str(root / "Scripts/CI/hq-original-editor-distribution.py"))
    admissions, comparisons, static_owners = [], [], []
    for index, path in enumerate(admission_paths):
        evidence = output / ("sdk-admission-" + str(index))
        evidence.mkdir()
        admitted = sdk["admit"](root, Path(path), evidence)
        config = json.loads((root / admitted["admission_path"]).read_text())
        identity = admission_comparison_identity(admitted, config)
        platform = identity["platform"]
        require(admitted["hanlin_source"]["revision"] == source["sourceCommit"],
                "SDK and normalized native catalog use different Hanlin sources")
        require(all(name + ".framework" in admitted["dynamic_frameworks"] for name in FRAMEWORKS),
                "The original SDK does not own the complete shared dynamic framework set")
        for name in [*FRAMEWORKS, *STATIC_FRAMEWORKS]:
            normalized = selected_framework(frameworks[name], platform)
            actual = root / admitted["distribution_root"] / "Frameworks" / (name + ".framework")
            expected, observed = tree_inventory(normalized), tree_inventory(actual)
            require(observed == expected, "Whole normalized SDK framework differs: " + name + "/" + platform)
            comparisons.append({"framework": name, **identity,
                                "normalized": str(normalized), "sdk": str(actual), "inventory": expected})
        admissions.append({"result": admitted, "evidence": file_record(evidence / "distribution-admission.json")})
        static_owners.append(observe_static_asset_owner(root, admitted, platform))
    require(admissions, "At least one actual original SDK platform admission is required")
    require(len({(c["configuration"], c["platform"]) for c in comparisons}) == len(admissions),
            "Duplicate SDK configuration/platform admission")

    react_map, react_map_proof = original_react_header_map(native, catalog, hanlin_root, source["sourceCommit"])
    react_map_path = output / "react-native-headers.modulemap"
    with react_map_path.open("xb") as stream:
        stream.write(react_map)
    react_map_proof["stagedModulemap"] = file_record(react_map_path)

    # React Native's original local-tar consumers keep their original prepare
    # scripts, headers and dependencies. Only the normalized framework bytes vary.
    archive_records = {}
    archive_records["react"] = archive_trees(output / "react-native.tar.gz",
        [(frameworks["React"], "React.xcframework"), (frameworks["ReactNativeHeaders"], "ReactNativeHeaders.xcframework")])
    archive_records["dependencies"] = archive_trees(output / "react-native-dependencies.tar.gz",
        [(frameworks["ReactNativeDependencies"], "packages/react-native/third-party/ReactNativeDependencies.xcframework")])
    require(digest(hermes_tar) == HERMES_TAR_SHA256, "Original Hermes header archive changed")
    headers = []
    with tarfile.open(hermes_tar) as archive:
        for item in archive:
            if item.name.startswith("destroot/include/") and item.isfile():
                require(".." not in PurePosixPath(item.name).parts, "Unsafe Hermes header path")
                headers.append((item.name, archive.extractfile(item).read(), item.mode))
    require({"destroot/include/hermes/hermes.h", "destroot/include/jsi/jsi.h"}
            .issubset({name for name, _, _ in headers}), "Original Hermes public header roots are absent")
    compiler = upstream / "node_modules/hermes-compiler/hermesc/osx-bin/hermesc"
    package = upstream / "node_modules/hermes-compiler/package.json"
    require(json.loads(package.read_text())["version"] == HERMES_VERSION
            and digest(compiler) == HERMESC_SHA256, "Original locked Hermes host compiler changed")
    version = subprocess.check_output([str(compiler), "-version"], text=True, timeout=20)
    require("Hermes release version: " + HERMES_VERSION in version, "Hermes compiler/VM version differs")
    archive_records["hermes"] = archive_trees(output / "hermes.tar.gz",
        [(frameworks["hermesvm"], "hermes/destroot/Library/Frameworks/universal/hermesvm.xcframework")],
        [("hermes/" + name, raw, mode) for name, raw, mode in headers] +
        [("hermes/destroot/bin/hermesc", compiler.read_bytes(), stat.S_IMODE(compiler.stat().st_mode))])
    precompiled = output / "expo-precompiled"
    for name, package in [("ExpoModulesCore", "expo-modules-core"),
                          ("ExpoModulesWorklets", "expo-modules-core"), ("ExpoAsset", "expo-asset")]:
        archive_records[name] = archive_trees(precompiled / package / "output/release/xcframeworks" / (name + ".tar.gz"),
                                             [(frameworks[name], name + ".xcframework")])
    archive_records["ExpoModulesJSI"] = archive_trees(output / "ExpoModulesJSI.tar.gz",
        [(frameworks["ExpoModulesJSI"], "Products/ExpoModulesJSI.xcframework")])
    # JSI's original npm pod always compiles from source. A vendored facade is
    # generated from that real podspec by the Ruby adapter, retaining metadata
    # and every dependency while transferring native production to this SDK.
    original_jsi_spec = upstream / "node_modules/expo-modules-jsi/apple/ExpoModulesJSI.podspec"
    environment = {"EXPO_USE_PRECOMPILED_MODULES": "1", "EXPO_PRECOMPILED_FLAVOR": "release",
                   "EXPO_PRECOMPILED_MODULES_PATH": str(precompiled), "RCT_USE_PREBUILT_RNCORE": "1",
                   "RCT_USE_RN_DEP": "1", "RCT_TESTONLY_RNCORE_TARBALL_PATH": archive_records["react"]["path"],
                   "RCT_USE_LOCAL_RN_DEP": archive_records["dependencies"]["path"],
                   "HERMES_ENGINE_TARBALL_PATH": archive_records["hermes"]["path"]}
    receipt = {"schema": SCHEMA, "applicationRoot": str(root), "applicationSource": subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(), "normalizer": file_record(helper),
        "catalog": file_record(catalog_path), "hanlinRoot": str(hanlin_root),
        "catalogSource": source, "catalogProducerSource": catalog["sourceCommit"],
        "catalogReleaseTag": catalog["releaseTag"],
        "sdkAdmissions": admissions, "wholeFrameworkComparisons": comparisons,
        "staticOwners": static_owners, "staticSDKOnly": ["ExpoUI"],
        "assetNormalizedInventory": tree_inventory(frameworks["ExpoAsset"]),
        "archives": archive_records, "environment": environment, "originalJSIPodspec": file_record(original_jsi_spec),
        "jsiFacadeHelper": file_record(jsi_helper), "reactHeaderModulemap": react_map_proof,
        "jsiNormalizedInventory": tree_inventory(frameworks["ExpoModulesJSI"]),
        "hermesOriginalHeaders": file_record(hermes_tar), "hermesCompiler": {**file_record(compiler), "versionOutput": version},
        "generator": file_record(__file__), "nativeCompilationPerformed": False,
        "frameworkBytesModified": False, "wholeNormalizedInventoryEqual": True,
        "embedOwner": {"ownerTarget": "Maktabah-iOS", "frameworks": FRAMEWORKS,
            "actualNativeConfiguration": "Release", "sdkAdmissionSHA256": admissions[0]["evidence"]["sha256"],
            "normalizedCatalogSHA256": digest(catalog_path), "wholeNormalizedInventoryEqual": True}}
    write_json(output / "pod-inputs.json", receipt)
    verify(root, output / "pod-inputs.json")
    return receipt


def verify(root, receipt_path):
    root, receipt_path = Path(root).resolve(), Path(receipt_path).resolve()
    receipt = json.loads(receipt_path.read_text())
    require(receipt["schema"] == SCHEMA and receipt["applicationRoot"] == str(root)
            and receipt_path.is_relative_to(root / ".build"), "Native Pod receipt belongs to another application")
    require(subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
            == receipt["applicationSource"], "Native Pod receipt belongs to another source")
    require(receipt["generator"]["path"] == str(Path(__file__).resolve())
            and receipt["originalJSIPodspec"]["path"] == str(root /
                "Vendor/SefariaMobile/Upstream/node_modules/expo-modules-jsi/apple/ExpoModulesJSI.podspec"),
            "Native input verifier or original JSI producer was substituted")
    for item in [receipt["generator"], receipt["normalizer"], receipt["catalog"],
                 receipt["originalJSIPodspec"], receipt["jsiFacadeHelper"], receipt["hermesCompiler"],
                 receipt["reactHeaderModulemap"]["stagedModulemap"],
                 *receipt["archives"].values()]:
        require(file_record(item["path"]) == {k: item[k] for k in ("path", "bytes", "sha256")},
                "Prepared original native input changed: " + item["path"])
    hanlin_root = Path(receipt["hanlinRoot"])
    require(receipt["normalizer"]["path"] == str(hanlin_root / "Scripts/SDK/native_artifacts.py")
            and receipt["jsiFacadeHelper"]["path"] == str(receipt_path.parent / "original-jsi-pod-input.rb"),
            "Original manufacturer consumer paths changed")
    native = runpy.run_path(receipt["normalizer"]["path"])
    catalog = native["load_catalog"](Path(receipt["catalog"]["path"]))
    require(native["verify_installed_source"](catalog, hanlin_root, None, True) == receipt["catalogSource"],
            "Original native preparation source changed")
    require(Path(receipt["jsiFacadeHelper"]["path"]).read_bytes() == original_jsi_facade_bytes(
        native, catalog, hanlin_root, receipt["catalogSource"]["sourceCommit"]),
        "Staged original JSI facade no longer matches its source/catalog")
    require(receipt["catalogProducerSource"] == catalog["sourceCommit"], "Original catalog producer changed")
    react_map, react_map_proof = original_react_header_map(
        native, catalog, hanlin_root, receipt["catalogSource"]["sourceCommit"])
    react_map_path = receipt_path.parent / "react-native-headers.modulemap"
    require(react_map_path.is_file() and not react_map_path.is_symlink()
            and react_map_path.read_bytes() == react_map,
            "Staged CocoaPods map differs from the original sealed React header map")
    react_map_proof["stagedModulemap"] = file_record(react_map_path)
    require(receipt["reactHeaderModulemap"] == react_map_proof,
            "Original React header projection provenance changed")
    sdk = runpy.run_path(str(root / "Scripts/CI/hq-original-editor-distribution.py"))
    require(receipt["sdkAdmissions"], "No original SDK admission")
    expected_comparisons, expected_static_owners, variants = {}, [], set()
    records = {record["target"]: record for record in catalog["artifacts"]}
    for admission in receipt["sdkAdmissions"]:
        require(file_record(admission["evidence"]["path"]) == admission["evidence"], "Original SDK receipt changed")
        admitted = admission["result"]
        require(json.loads(Path(admission["evidence"]["path"]).read_text()) == admitted,
                "Original SDK admission result was substituted")
        config_path = root / admitted["admission_path"]
        require(config_path.read_bytes() == subprocess.check_output(
            ["git", "show", "HEAD:" + admitted["admission_path"]], cwd=root), "Reviewed SDK input changed")
        config = json.loads(config_path.read_text())
        require(admitted["hanlin_source"]["revision"] == receipt["catalogSource"]["sourceCommit"],
                "Shared verified installed Hanlin source changed")
        sdk["require_unchanged"](root, admitted)
        identity = admission_comparison_identity(admitted, config)
        platform = identity["platform"]
        variant = (identity["configuration"], platform)
        require(variant not in variants, "Duplicate SDK configuration/platform admission")
        variants.add(variant)
        for name in [*FRAMEWORKS, *STATIC_FRAMEWORKS]:
            key = comparison_key({"framework": name, **identity})
            require(key not in expected_comparisons, "Duplicate shared native ownership")
            expected_comparisons[key] = (str(selected_framework(hanlin_root / records[name]["installPath"], platform)),
                str(root / admitted["distribution_root"] / "Frameworks" / (name + ".framework")))
        expected_static_owners.append(observe_static_asset_owner(root, admitted, platform))
    require(receipt["staticOwners"] == expected_static_owners and receipt["staticSDKOnly"] == ["ExpoUI"],
            "Original static SDK module ownership differs")
    require(receipt["assetNormalizedInventory"] == tree_inventory(hanlin_root / records["ExpoAsset"]["installPath"]),
            "Original static Asset native input changed")
    require(len(receipt["wholeFrameworkComparisons"]) == len(expected_comparisons)
            and {comparison_key(item) for item in receipt["wholeFrameworkComparisons"]}
                == set(expected_comparisons), "Incomplete normalized framework ownership proof")
    for comparison in receipt["wholeFrameworkComparisons"]:
        require((comparison["normalized"], comparison["sdk"]) == expected_comparisons[
            comparison_key(comparison)], "Shared framework owner paths changed")
        require(tree_inventory(comparison["normalized"]) == comparison["inventory"]
                == tree_inventory(comparison["sdk"]), "Normalized shared framework ownership changed")
    require(receipt["embedOwner"] == {"ownerTarget": "Maktabah-iOS", "frameworks": FRAMEWORKS,
        "actualNativeConfiguration": "Release", "sdkAdmissionSHA256": receipt["sdkAdmissions"][0]["evidence"]["sha256"],
        "normalizedCatalogSHA256": receipt["catalog"]["sha256"], "wholeNormalizedInventoryEqual": True},
        "Original embedding delegation is not bound to its actual SDK/catalog admission")
    return receipt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True)
    parser.add_argument("--verify")
    for name in ("hanlin-root", "catalog", "assets", "hermes-tar", "output"):
        parser.add_argument("--" + name)
    parser.add_argument("--admission", action="append")
    args = parser.parse_args()
    if args.verify:
        verify(args.root, args.verify)
        print("Original SDK, complete normalized frameworks and native Pod archives remain exact.")
    else:
        require(all(getattr(args, name) for name in ("hanlin_root", "catalog", "assets", "admission", "hermes_tar", "output")),
                "Preparation requires original catalog, assets, SDK admission and Hermes header input")
        prepare(args.root, args.hanlin_root, args.catalog, args.assets, args.admission, args.hermes_tar, args.output)
        print(str(Path(args.output).resolve() / "pod-inputs.json"))


if __name__ == "__main__":
    main()
