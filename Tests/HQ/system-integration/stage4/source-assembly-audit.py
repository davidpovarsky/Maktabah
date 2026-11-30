"""One-time exact-source R4 assembly audit. Does not build or run an app."""
import hashlib
import importlib.util
import json
import plistlib
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

root = Path(sys.argv[1]).resolve()
base = "591f6bdf4995890ecaef78c80feda2c19e9f5048"
reference = "903b53ba936dff2b9db677769d34e930d426cd72"
manifest_path = "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
prefix = "Source/ChavrusaText/SystemIntegration/Spotlight/"
category = "Source/LibraryBackend/LibraryCatalogCategoryIdentity.swift"

def git(*args):
    return subprocess.check_output(["git", "-C", str(root), *args])

tree_cache = {}
blob_cache = {}
batch = subprocess.Popen(["git", "-C", str(root), "cat-file", "--batch"],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE)

def tree(ref):
    if ref not in tree_cache:
        entries = git("ls-tree", "-r", "-t", "-z", "--full-tree", ref).split(b"\0")
        tree_cache[ref] = {entry.split(b"\t", 1)[1].decode(): entry.split(b"\t", 1)[0].split()[2].decode()
                           for entry in entries if entry}
    return tree_cache[ref]

def source(ref, path):
    identity = obj(ref, path)
    if identity not in blob_cache:
        batch.stdin.write((identity + "\n").encode())
        batch.stdin.flush()
        header = batch.stdout.readline().split()
        assert header[1] == b"blob", (ref, path, header)
        blob_cache[identity] = batch.stdout.read(int(header[2]))
        assert batch.stdout.read(1) == b"\n"
    return blob_cache[identity]

def obj(ref, path):
    return tree(ref)[path]

def digest(data):
    return hashlib.sha256(data).hexdigest()

def record(path, ref="HEAD"):
    data = source(ref, path)
    return {"gitBlob": obj(ref, path), "sha256": digest(data), "bytes": len(data)}

head = git("rev-parse", "HEAD").decode().strip()
assert git("rev-parse", "HEAD^").decode().strip() == base
assert not git("status", "--porcelain"), "Freeze source before assembly recording"
manifest = json.loads(source("HEAD", manifest_path))
previous = json.loads(source(base, manifest_path))
assert [x["name"] for x in manifest["targets"]] == [
    "MaktabahSystemIntents", "MaktabahAction", "MaktabahSpotlightPreview"]
assert manifest["targets"][:2] == previous["targets"]
assert all(x["swiftObjCInteropMode"] == "objc" for x in manifest["targets"])
for key in ("schemaVersion", "engineSources", "appResources", "existingTargetSources"):
    assert manifest.get(key) == previous.get(key), key

engine_path = manifest["engineSources"]
def engine(ref):
    return [x for x in source(ref, engine_path).decode().splitlines()
            if x.strip() and not x.startswith("#")]
common = engine("HEAD")
assert len(common) == len(set(common))
assert set(common) - set(engine(base)) == {category}
assert not (set(engine(base)) - set(common))
added_app = [x for x in manifest["appSources"] if x not in previous["appSources"]]
assert len(added_app) == 12
assert all(x.startswith(prefix) or x == category for x in added_app)
assert not (set(previous["appSources"]) - set(manifest["appSources"]))
assert all(x in manifest["inheritMembership"] for x in previous["inheritMembership"])
added_inherit = [x for x in manifest["inheritMembership"] if x not in previous["inheritMembership"]]
assert added_inherit == [
    {"anchorFilename": "MaktabahBackendAdapter.swift", "sources": [category]},
    {"anchorFilename": "OtzariaGenericBackendAdapter.swift", "sources": [category]}]

quick = manifest["targets"][2]
cumulative = json.loads(source(reference, manifest_path))
expected_quick = next(x for x in cumulative["targets"] if x["name"] == quick["name"])
expected_quick["swiftObjCInteropMode"] = "objc"
assert quick == expected_quick
assert quick["kind"] == "app-extension"
assert quick["bundleIdentifier"] == "com.davidpovarsky.chavrusatext.SpotlightPreview"
assert len(quick["sources"]) == 14
assert "CoreSpotlightLibrarySink.swift" not in str(quick)
assert "MaktabahSpotlightRouter.swift" not in str(quick)
closure = set(manifest["appSources"] + common)
for definition in manifest["targets"]:
    closure.update(definition["sources"])
assert not any("/Writes/" in x and "/Writes/Storage/" not in x for x in closure)
assert not any("/Share/Writes/" in x for x in closure)
assert not any("AnnotationEditor" in x for x in closure)

exact = git("ls-tree", "-r", "--name-only", reference, "--", prefix).decode().splitlines()
exact += [
    "Source/ChavrusaText/SystemIntegration/Background/Intents/MaktabahBackgroundEntities.swift",
    "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeLibraryQueryBinding.swift",
    "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift",
    category, "Source/LibraryBackend/MaktabahBackendAdapter.swift",
    "Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift",
]
for path in exact:
    assert obj("HEAD", path) == obj(reference, path), path

preserved = [
    "Vendor", "Podfile", "Scripts", "Source/SefariaEmbedded", "Source/Otzaria/Actions",
    "Source/Otzaria/Bootstrap",
    "Source/ChavrusaText/SystemIntegration/Background/Core",
    "Source/ChavrusaText/SystemIntegration/Background/Integration",
    "Source/ChavrusaText/SystemIntegration/Background/Intents/MaktabahBackgroundIntents.swift",
    "Source/ChavrusaText/SystemIntegration/Background/Intents/MaktabahBackgroundShortcuts.swift",
    "Source/ChavrusaText/SystemIntegration/Share",
    "Source/ChavrusaText/SystemIntegration/Presentation",
    "Source/ChavrusaText/SystemIntegration/Writes",
    "Source/LibraryBackend/StudyLayout/Rendering",
    "Source/UI/iOS/MaktabahAppTheme.swift",
    "Source/UI/iOS/Wrappers/iOSCustomIbarotTextView.swift",
    "Source/Features/Reader/Models",
    "Maktabah-iOSNativeTests", "Maktabah-iOSUITests",
]
changed = git("diff", "--name-only", base, "HEAD").decode().splitlines()
for path in preserved:
    assert not any(x == path or x.startswith(path + "/") for x in changed), path

strings_path = "Source/ChavrusaText/SystemIntegration/Common/SystemIntegration.xcstrings"
strings = json.loads(source("HEAD", strings_path))
old_strings = json.loads(source(base, strings_path))
reference_strings = json.loads(source(reference, strings_path))
new_keys = sorted(set(strings["strings"]) - set(old_strings["strings"]))
assert len(new_keys) == 6
for key, value in old_strings["strings"].items():
    assert strings["strings"][key] == value, key
for key in new_keys:
    assert strings["strings"][key] == reference_strings["strings"][key]
    assert set(strings["strings"][key]["localizations"]) == {"en", "he", "ar", "id"}
preview_locales = json.loads(source("HEAD", prefix + "Resources/InfoPlist.xcstrings"))
assert set(preview_locales["strings"]["CFBundleDisplayName"]["localizations"]) == {"en", "he", "ar", "id"}
info = plistlib.loads(source("HEAD", quick["info"]))
extension = info["NSExtension"]
assert extension["NSExtensionPointIdentifier"] == "com.apple.quicklook.preview"
assert extension["NSExtensionAttributes"]["QLSupportsSearchableItems"] is True
assert extension["NSExtensionAttributes"]["QLIsDataBasedPreview"] is False
uti = extension["NSExtensionAttributes"]["QLSupportedContentTypes"]
assert uti == ["com.davidpovarsky.chavrusatext.library-item"]
app_info = plistlib.loads(source("HEAD", "Source/iOS-Info.plist"))
assert any(x["UTTypeIdentifier"] == uti[0] for x in app_info["UTExportedTypeDeclarations"])

spec = importlib.util.spec_from_file_location("system_project", root / "Scripts/CI/system-integration-project.py")
project_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(project_module)
p = project_module.Project(root / "Maktabah.xcodeproj/project.pbxproj")
spec = importlib.util.spec_from_file_location("system_targets", root / "Scripts/CI/system-integration-targets.py")
targets_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(targets_module)
identifier = p.identifier

def members(target, role):
    _, value = p.target(target)
    phase = re.search(r"([A-F0-9]{24}) /\* " + role + r" \*/", value).group(1)
    return re.findall(r"(?m)^\s+([A-F0-9]{24}) /\*[^\n]*\*/,", p.block(phase).group())

target_rows = []
for definition in manifest["targets"]:
    name = definition["name"]
    target_id, target_text = p.target(name)
    expected = sorted(set(common + definition["sources"]))
    build_ids = [identifier("build:" + target_id + ":" + x) for x in expected]
    actual = members(name, "Sources")
    assert len(actual) == len(set(actual)) == len(expected), name
    assert set(actual) == set(build_ids), name
    resources = members(name, "Resources")
    expected_resources = set(definition["resources"])
    assert len(resources) == len(expected_resources)
    assert set(resources) == {identifier("build:" + target_id + ":" + x) for x in expected_resources}
    settings = {}
    for config in ("Debug", "Release"):
        block = p.block(identifier("config:" + name + ":" + config)).group()
        assert 'SWIFT_OBJC_INTEROP_MODE = "objc";' in block
        assert 'APPLICATION_EXTENSION_API_ONLY = "YES";' in block
        assert 'MAKTABAH_EXTENSION' in block
        settings[config] = digest(block.encode())
    scheme_path = "Maktabah.xcodeproj/xcshareddata/xcschemes/" + name + ".xcscheme"
    assert target_id in source("HEAD", scheme_path).decode()
    target_rows.append({"name": name, "bundleIdentifier": definition["bundleIdentifier"],
                        "sources": len(expected), "resources": len(resources),
                        "swiftObjCInteropMode": "objc", "extensionAPIOnly": True,
                        "packages": definition["packages"], "configurationSHA256": settings,
                        "sourceFiles": {x: obj("HEAD", x) for x in expected}})

inherited = {}
for anchor, extracted in (
    ("MaktabahBackendAdapter.swift", "LibraryCatalogCategoryIdentity.swift"),
    ("OtzariaGenericBackendAdapter.swift", "LibraryCatalogCategoryIdentity.swift"),
    ("ReaderState.swift", "CleanedTextResult.swift"),
    ("OtzariaDatabaseInstaller.swift", "OtzariaDatabaseStorage.swift"),
):
    owners = targets_module.targets_compiling(p, anchor)
    consumers = targets_module.targets_compiling(p, extracted)
    assert set(owners).issubset(consumers), (anchor, owners, consumers)
    inherited[anchor] = {"originalOwners": owners, "extracted": extracted, "compiledBy": consumers}

base_pbx = source(base, "Maktabah.xcodeproj/project.pbxproj").decode()
_, app_target = p.target("Maktabah-iOS")
app_config = re.search(r"buildConfigurationList = ([A-F0-9]{24})", app_target).group(1)
config_ids = re.findall(r"(?m)^\s+([A-F0-9]{24}) /\* (?:Debug|Release)[^\n]*\*/,", p.block(app_config).group())
assert len(config_ids) == 2
app_configs = {}
for config_id in config_ids:
    block = p.block(config_id).group()
    assert block in base_pbx, "Original app configuration changed"
    assert re.search(r'SWIFT_OBJC_INTEROP_MODE = "?objcxx"?;', block)
    app_configs[config_id] = digest(block.encode())

hooks = {}
for path in ("Source/UI/iOS/MaktabahApp.swift", "Source/UI/iOS/Views/iOSMainView.swift", "Source/iOS-Info.plist"):
    patch = git("diff", "--no-ext-diff", "--unified=3", base, "HEAD", "--", path).decode()
    hooks[path] = {"source": record(path), "patch": patch, "patchSHA256": digest(patch.encode())}
app_additions = [line[1:].strip() for line in hooks["Source/UI/iOS/MaktabahApp.swift"]["patch"].splitlines()
                 if line.startswith("+") and not line.startswith("+++")]
assert set(app_additions) == {"MaktabahSpotlightLifecycle.shared.start()",
                              "MaktabahSpotlightLifecycle.shared.activate()",
                              "MaktabahSpotlightLifecycle.shared.suspend()"}
assert len(app_additions) == 3

routing_receipt_path = "Tests/HQ/system-integration/spotlight/routing/VALIDATION-714644899.json"
routing_history = json.loads(source("HEAD", routing_receipt_path))
routing_component = routing_history["acceptance"]["component"]
assert routing_component["status"] == "PASS_COMPONENT_ONLY"
assert routing_history["acceptance"]["actualSourceGroups"] == 11
for path, expected_hash in routing_component["sourceSHA256"].items():
    assert digest(source("HEAD", path)) == expected_hash, path

component_path = root / "build/system-stage4/projection-29d99ad41/RESULT.json"
component = json.loads(component_path.read_text(encoding="utf-8"))
assert component["sourceCommit"] == head
assert component["status"] == "PASS_COMPONENT_ONLY"
assert component["exitCode"] == 0 and component["componentResult"]["count"] == 14
for path, expected_hash in component["sourceSHA256"].items():
    assert digest(source("HEAD", path)) == expected_hash, path
generation = json.loads((root / "build/system-stage4/generator-591f/RESULT.json").read_text(encoding="utf-8"))
assert generation["base"] == base and generation["exitCode"] == 0
assert generation["nativeBuildExecuted"] is False
assert generation["afterSHA256"] == digest(source("HEAD", "Maktabah.xcodeproj/project.pbxproj"))

receipt = {
    "schema": "maktabah.system-stage4-source-assembly/1",
    "status": "PASS_SOURCE_ASSEMBLY_ONLY",
    "recordedUTC": datetime.now(timezone.utc).isoformat(),
    "sourceCommit": head, "stage3Base": base, "cumulativeR4Reference": reference,
    "upstreamReference": "4203de5fd77beb119e5826e039be1a61325f7be0",
    "sharedCompilerCorrectionsInherited": ["4c3aea0f6b6904ce4502976051964a8ee988819d",
                                           "38ea83e3fbc60bc232abd88807f6d35ff959add8"],
    "generator": {path: record(path) for path in (
        "Scripts/CI/system-integration-targets.py", "Scripts/CI/system-integration-project.py")},
    "generatorExecution": generation,
    "auditScriptSHA256": digest(Path(__file__).read_bytes()),
    "manifest": record(manifest_path), "engineSources": record(engine_path),
    "commonSourceCount": len(common), "commonDelta": [category],
    "priorTargetDefinitionsUnchanged": True, "appSourcesAdded": added_app,
    "appResourcesUnchanged": True, "existingUITestMembershipUnchanged": True,
    "targets": target_rows, "inheritedOriginalMembership": inherited,
    "originalAppConfigurationSHA256": app_configs,
    "exactR4ReferenceFiles": {x: record(x) for x in exact},
    "unchangedStage3Inputs": {x: obj(base, x) for x in preserved},
    "newLocalizationKeys": new_keys, "locales": ["en", "he", "ar", "id"],
    "reusedRoutingComponentEvidence": {
        "originalSourceCommit": routing_history["sourceSHA"],
        "receipt": routing_receipt_path, "receiptRecord": record(routing_receipt_path),
        "actualSourceGroups": 11, "allSixComponentInputHashesEqual": True,
        "componentInputHashes": routing_component["sourceSHA256"],
        "scope": "Reuse of the exact six original component inputs only. No new execution or native/SDK/app-owner credit.",
    },
    "projectionComponentEvidence": {
        "executedSourceCommit": component["sourceCommit"],
        "receipt": "Tests/HQ/system-integration/stage4/projection-29d99ad41/RESULT.json",
        "receiptSHA256": digest(component_path.read_bytes()),
        "componentGroupsPassed": 14, "elapsedSeconds": component["elapsedSeconds"],
        "allEightInputsEqualFinalSource": True, "componentInputHashes": component["sourceSHA256"],
        "scope": "Real Mac execution of all eight canonical Git blobs from this final source. Recording OS sink; no native app/system execution.",
    },
    "originalLifecycleAndReceivingSceneHooks": hooks,
    "project": record("Maktabah.xcodeproj/project.pbxproj"),
    "nativeTestsExecuted": 0, "nativeBuildExecuted": False,
    "notProved": ["App or extension linking", "Real source corpus indexing/update/delete",
                  "OS-hosted Quick Look or long-press preview", "Receiving-window Spotlight activity",
                  "Native provider/renderer runtime", "Language or RTL UI behavior",
                  "Signing, App Group provisioning, archive or TestFlight processing"],
}
out = root / "Tests/HQ/system-integration/stage4/source-assembly.json"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(json.dumps(receipt, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
batch.stdin.close()
batch.wait(timeout=5)
print(json.dumps({"status": receipt["status"], "sourceCommit": head,
                  "commonSourceCount": len(common), "targets": [{"name": x["name"], "sources": x["sources"]} for x in target_rows],
                  "exactR4Files": len(exact), "localizedKeys": len(new_keys),
                  "receipt": str(out), "receiptSHA256": digest(out.read_bytes())}, indent=2))
