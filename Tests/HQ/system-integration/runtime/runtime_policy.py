"""Phase/source/evidence rules for genuine system-surface execution.

This module never creates an execution result. The original native/UI XCTest
verifiers alone establish actual cases; this joins them to their admitted inputs.
"""
import base64
import hashlib
import json
from pathlib import Path
import plistlib
import re
import runpy

MANIFEST = "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
SELECTION = "Tests/HQ/system-integration/runtime/selected-methods.json"
BUNDLE = "com.davidpovarsky.chavrusatext"
BACKENDS = ("otzaria", "sefaria", "sefariaEmbedded")
READ_ACTION_SELECTORS = (
    "SystemIntegrationIntentAcceptanceTests/testBackgroundSystemIntentsListContentsAndReadOriginalTextWithAppTerminated",
    "SystemIntegrationIntentAcceptanceTests/testBackgroundSystemIntentsResolveRelatedAndReadOriginalTextWithAppTerminated",
)
READ_SHARE_CASES = (
    ("SystemIntegrationShareAcceptanceTests/testReadShareReadsOriginalContentsAndReturnsSourceToSafariWithoutOpeningApp", 300),
    ("SystemIntegrationShareAcceptanceTests/testReadShareReadsOriginalRelatedSourceAndReturnsItToSafariWithoutOpeningApp", 300),
    ("SystemIntegrationShareAcceptanceTests/testReadShareCancelPreservesForeignHostWithoutOpeningApp", 240),
)
PHASE_TARGETS = {
    "R2": ("MaktabahSystemIntents",),
    "R3": ("MaktabahSystemIntents", "MaktabahAction", "MaktabahShare"),
    "R4": ("MaktabahSystemIntents", "MaktabahAction", "MaktabahSpotlightPreview", "MaktabahShare"),
    "R5": ("MaktabahSystemIntents", "MaktabahAction", "MaktabahSpotlightPreview", "MaktabahShare"),
    "R6": ("MaktabahSystemIntents", "MaktabahAction", "MaktabahSpotlightPreview", "MaktabahShare"),
}
OUTPUT = "artifacts/system-surfaces"
NATIVE_CASE = "SystemIntegrationRuntimeInputTests/testExportOriginalBackendInputsForSystemSurfaces"
V40_SHA = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
SYSTEM_CATALOG = "Source/ChavrusaText/SystemIntegration/Common/SystemIntegration.xcstrings"
ANNOTATION_CATALOG = "Source/Features/Annotations/Models/Annotation.xcstrings"
APP_LABEL_KEYS = ("Annotations", "Edit Annotation", "tag1, tag2...", "History", "History & Favorites")
# The original runner keeps its actual XCTest deadline and its existing host,
# verifier and export bounds. Sum those bounds for orchestration only; this is
# not a new per-case allowance or a prediction of normal execution duration.
HOSTED_INPUT_SECONDS = 2_100
HOSTED_VERIFICATION_SECONDS = 300
ORIGINAL_UI_HOST_OVERHEAD_SECONDS = 600
ORIGINAL_UI_VERIFICATION_SECONDS = 180
ORIGINAL_UI_ATTACHMENT_EXPORT_SECONDS = 300
SHARED_SETUP_CLEANUP_SECONDS = 1_800
# Only the newly declared phase provisions a disposable HTTPS trust root and
# fixture. Earlier phases keep their exact reviewed orchestration envelopes.
R6_TRANSPORT_SETUP_CLEANUP_SECONDS = 600
R6_SOURCE_PREFIXES = ("Source/ChavrusaText/SystemIntegration/Hanlin/",
                      "Source/ChavrusaText/SystemIntegration/Snippets/")
R6_RUNTIME_SOURCES = (
    "Tests/HQ/system-integration/runtime/hanlin_https_fixture.py",
    "Tests/HQ/system-integration/runtime/hanlin_runtime_evidence.py",
    "Maktabah-iOSUITests/SystemIntegrationHanlinAcceptanceTests.swift",
    "Maktabah-iOSUITests/SystemIntegrationHanlinSupport.swift",
    "Maktabah-iOSUITests/SystemIntegrationHanlinShortcuts.swift",
    "Scripts/CI/run-faithful-production-release.py",
)
R6_RULES = "Tests/HQ/system-integration/runtime/hanlin_runtime_evidence.py"
RUNTIME_SOURCES = (
    "Tests/HQ/system-integration/runtime/runtime_policy.py",
    "Tests/HQ/system-integration/runtime/run_phase.py",
    "Tests/HQ/system-integration/runtime/foreign_host.py",
    "Tests/HQ/system-integration/runtime/selected-methods.json",
    "Maktabah-iOSNativeTests/SystemIntegrationRuntimeInputTests.swift",
    "Maktabah-iOSUITests/SystemIntegrationIntentAcceptanceTests.swift",
    "Maktabah-iOSUITests/SystemIntegrationRuntimeSupport.swift",
    "Maktabah-iOSUITests/SystemIntegrationOriginalStore.swift",
    "Maktabah-iOSUITests/SystemIntegrationShareAcceptanceTests.swift",
    "Maktabah-iOSUITests/SystemIntegrationSpotlightAcceptanceTests.swift",
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    with Path(path).open("rb") as source:
        value = hashlib.sha256()
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            value.update(chunk)
        return value.hexdigest()


SHARE_INFO = "Source/ChavrusaText/SystemIntegration/Share/Configuration/Share-Info.plist"
SHARE_RESOURCE_ROOT = "Source/ChavrusaText/SystemIntegration/Share/Resources/"
SHARE_ROLES = {
    "MaktabahShareViewController": {
        "role": "Read", "label": "readTitle",
        "sources": (
            "Source/ChavrusaText/SystemIntegration/Share/Integration/MaktabahShareViewController.swift",
            "Source/ChavrusaText/SystemIntegration/Share/UI/MaktabahCompactShareModel.swift",
            "Source/ChavrusaText/SystemIntegration/Share/UI/MaktabahCompactShareView.swift",
        ),
    },
    "MaktabahSaveShareViewController": {
        "role": "Save", "label": "saveTitle",
        "sources": (
            "Source/ChavrusaText/SystemIntegration/Share/Writes/MaktabahSaveShareViewController.swift",
            "Source/ChavrusaText/SystemIntegration/Share/Writes/MaktabahSaveShareView.swift",
            "Source/ChavrusaText/SystemIntegration/Share/Writes/MaktabahShareWriteSession.swift",
            "Source/ChavrusaText/SystemIntegration/Writes/Integration/MaktabahOriginalNoteCommit.swift",
            "Source/ChavrusaText/SystemIntegration/Writes/Presentation/MaktabahCompactNoteEditor.swift",
        ),
    },
}


def share_surface_contract(repo, document, additional_sources=()):
    """Read shipping source metadata; no test fixture or selector determines role."""
    if document is None:
        return None
    targets = [row for row in document.get("targets", []) if row.get("name") == "MaktabahShare"]
    require(len(targets) <= 1, "Duplicate shipping Share target")
    if not targets:
        return None
    target = targets[0]
    require(target.get("kind") == "app-extension" and target.get("profileKey") == "SHARE"
            and target.get("bundleIdentifier") == BUNDLE + ".Share" and target.get("info") == SHARE_INFO,
            "Share surface must retain its original target, profile and source Info.plist")
    repo = Path(repo)

    def source_file(name):
        require(isinstance(name, str) and not Path(name).is_absolute()
                and ".." not in Path(name).parts and "\\" not in name, "Unsafe Share source path")
        path = repo / name
        require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(repo.resolve()),
                "Missing or redirected shipping Share source: " + name)
        return path

    info_path = source_file(SHARE_INFO)
    info = plistlib.loads(info_path.read_bytes())
    require(isinstance(info, dict) and isinstance(info.get("NSExtension"), dict),
            "Malformed original Share extension metadata")
    extension = info["NSExtension"]
    require(extension.get("NSExtensionPointIdentifier") == "com.apple.share-services",
            "Share source must declare the original system extension point")
    principal = extension.get("NSExtensionPrincipalClass")
    require(isinstance(principal, str) and principal.startswith("$(PRODUCT_MODULE_NAME)."),
            "Share source requires its actual module-qualified principal")
    principal = principal.removeprefix("$(PRODUCT_MODULE_NAME).")
    require(principal in SHARE_ROLES, "Unreviewed Share source principal")
    role = SHARE_ROLES[principal]
    attributes = extension.get("NSExtensionAttributes")
    require(isinstance(attributes, dict)
            and set(attributes) == {"NSExtensionActivationRule", "NSExtensionJavaScriptPreprocessingFile"}
            and attributes.get("NSExtensionJavaScriptPreprocessingFile") == "SharePreprocessing",
            "Share source changed the original preprocessing capability")
    activation = attributes.get("NSExtensionActivationRule")
    require(isinstance(activation, dict) and set(activation) == {
                "NSExtensionActivationSupportsText", "NSExtensionActivationSupportsWebURLWithMaxCount",
                "NSExtensionActivationSupportsWebPageWithMaxCount"}
            and activation.get("NSExtensionActivationSupportsText") is True
            and type(activation.get("NSExtensionActivationSupportsWebURLWithMaxCount")) is int
            and activation["NSExtensionActivationSupportsWebURLWithMaxCount"] == 1
            and type(activation.get("NSExtensionActivationSupportsWebPageWithMaxCount")) is int
            and activation["NSExtensionActivationSupportsWebPageWithMaxCount"] == 1,
            "Share source changed its original text, URL or webpage activation")
    sources = target.get("sources", [])
    require(isinstance(sources, list) and all(isinstance(value, str) for value in sources)
            and len(sources) == len(set(sources)), "Invalid or duplicate Share source membership")
    require(set(role["sources"]) <= set(sources),
            "Share principal is missing its original read/write source capability")
    if role["role"] == "Read":
        # The original shared identity/environment/lease storage is also used
        # by Read. Only the actual write execution/presentation closure is Save.
        require(not any(name.startswith(("Source/ChavrusaText/SystemIntegration/Share/Writes/",
                                        "Source/ChavrusaText/SystemIntegration/Writes/Integration/",
                                        "Source/ChavrusaText/SystemIntegration/Writes/Presentation/",
                                        "Source/ChavrusaText/SystemIntegration/Writes/Refresh/"))
                        for name in [*sources, *additional_sources]),
                "Read Share cannot ship the Save/write capability under a read principal")
    else:
        require(SHARE_ROLES["MaktabahShareViewController"]["sources"][0] not in sources,
                "Save Share cannot also declare the alternative Read principal source")
    catalog = SHARE_RESOURCE_ROOT + role["role"] + "/InfoPlist.xcstrings"
    resources = target.get("resources", [])
    require(isinstance(resources, list) and resources.count(catalog) == 1
            and [name for name in resources if isinstance(name, str) and name.endswith("/InfoPlist.xcstrings")] == [catalog],
            "Share principal and display-name catalog describe different capabilities")
    bindings = {name: digest(source_file(name)) for name in (SHARE_INFO, catalog, *role["sources"])}
    return {"version": 1, "target": "MaktabahShare", "bundleIdentifier": BUNDLE + ".Share",
            "role": role["role"], "principalClass": principal, "extensionPoint": "com.apple.share-services",
            "attributes": attributes, "catalog": catalog, "label": role["label"],
            "sourceBindings": bindings}


def verify_share_surface_admission(admission, expected):
    """Bind retained compiled Info bytes to the exact installed/built image and source."""
    contract = expected.get("shareSurface")
    observed = admission.get("shareSurface")
    if contract is None:
        require(observed is None, "Unexpected Share capability in a phase without Share")
        return
    require(isinstance(observed, dict) and observed.get("source") == contract,
            "Installed Share surface lost its source principal/capability binding")
    encoded = observed.get("infoBase64")
    require(isinstance(encoded, str) and 0 < len(encoded) <= 1_398_104,
            "Missing or unbounded retained installed Share Info.plist")
    try:
        raw = base64.b64decode(encoded, validate=True)
    except (ValueError, TypeError) as error:
        raise ValueError("Malformed retained installed Share Info.plist") from error
    require(0 < len(raw) <= 1_048_576 and observed.get("bytes") == len(raw)
            and observed.get("sha256") == hashlib.sha256(raw).hexdigest(),
            "Installed Share Info.plist bytes changed")
    image_path = observed.get("imagePath")
    require(image_path in {"PlugIns/MaktabahShare.appex/Info.plist", "Extensions/MaktabahShare.appex/Info.plist"},
            "Share metadata came from a different installed product")
    image = {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}
    require(admission.get("builtProducts", {}).get(image_path) == image
            and admission.get("installedProducts", {}).get(image_path) == image,
            "Retained Share metadata differs from the actual built/installed image")
    info = plistlib.loads(raw)
    require(isinstance(info, dict) and isinstance(info.get("NSExtension"), dict),
            "Malformed installed Share extension metadata")
    extension = info["NSExtension"]
    require(info.get("CFBundleIdentifier") == contract["bundleIdentifier"]
            and extension.get("NSExtensionPointIdentifier") == contract["extensionPoint"]
            and extension.get("NSExtensionPrincipalClass") == "MaktabahShare." + contract["principalClass"]
            and json.dumps(extension.get("NSExtensionAttributes"), sort_keys=True)
            == json.dumps(contract["attributes"], sort_keys=True),
            "Installed Share principal or activation differs from its actual source")


def runtime_sources(repo):
    selected = plan(repo)
    share = selected.get("shareSurface") if selected else None
    return RUNTIME_SOURCES + (R6_RUNTIME_SOURCES if selected and selected["phase"] == "R6" else ()) + (
        tuple(share["sourceBindings"]) if share else ())


def source_bindings(repo):
    return {path: digest(Path(repo) / path) for path in runtime_sources(repo)}


def phase_from_manifest(document, additional_sources=(), share_surface=None):
    if document is None:
        return None  # Original main-only R1 behavior.
    require(document.get("schemaVersion") == 1, "Unsupported system target manifest")
    targets = document.get("targets", [])
    names = [row.get("name") for row in targets]
    require(len(names) == len(set(names)), "Duplicate shipping system target")
    sources = list(document.get("appSources", [])) + list(additional_sources)
    for row in [*targets, *document.get("inheritMembership", [])]:
        sources.extend(row.get("sources", []))
    require(all(isinstance(path, str) for path in sources), "Invalid shipping source membership")
    features = {prefix for prefix in R6_SOURCE_PREFIXES
                if any(path.startswith(prefix) for path in sources)}
    declared = document.get("releasePhase")
    require(declared is None or declared in PHASE_TARGETS, "Unknown declared system release phase")
    require(not features or declared == "R6", "Shipping Hanlin/snippets require explicit releasePhase R6")
    if declared == "R6":
        require(features == set(R6_SOURCE_PREFIXES), "R6 requires both original Hanlin and native snippet sources")
    candidates = [(declared, PHASE_TARGETS[declared])] if declared else [
        (phase, expected) for phase, expected in PHASE_TARGETS.items() if phase != "R6"]
    for phase, expected in candidates:
        required_share = {"R2": None, "R3": "Read", "R4": "Read", "R5": "Save", "R6": "Save"}[phase]
        actual_share = share_surface["role"] if share_surface is not None else None
        if set(names) == set(expected) and actual_share == required_share:
            for row in targets:
                suffix = {"MaktabahSystemIntents": "SystemIntents", "MaktabahAction": "Action",
                          "MaktabahSpotlightPreview": "SpotlightPreview", "MaktabahShare": "Share"}[row["name"]]
                require(row.get("bundleIdentifier") == BUNDLE + "." + suffix,
                        "Unexpected shipping system bundle identity")
            return phase
    raise ValueError("Unsupported or incomplete shipping system phase")


def plan(repo):
    repo = Path(repo)
    path = repo / MANIFEST
    document = json.loads(path.read_bytes()) if path.exists() else None
    shared_sources = []
    if document is not None and document.get("engineSources"):
        name = document["engineSources"]
        require(isinstance(name, str) and not Path(name).is_absolute()
                and ".." not in Path(name).parts and "\\" not in name, "Unsafe shared engine source manifest")
        shared = repo / name
        require(shared.is_file() and not shared.is_symlink()
                and shared.resolve().is_relative_to(repo.resolve()), "Missing shared engine source manifest")
        shared_sources = [line.strip() for line in shared.read_text(encoding="utf-8").splitlines()
                          if line.strip() and not line.lstrip().startswith("#")]
    share = share_surface_contract(repo, document, shared_sources)
    phase = phase_from_manifest(document, shared_sources, share_surface=share)
    if phase is None:
        return None
    selection = json.loads((repo / SELECTION).read_bytes())
    require(selection.get("version") == 2 and selection.get("target") == "Maktabah-iOSUITests"
            and selection.get("language") == "he" and selection.get("locale") == "he_IL",
            "Require the reviewed Hebrew phase selection")
    if phase == "R6":
        runpy.run_path(str(repo / R6_RULES))["validate_selection"](selection)
    seen, cases = set(), []
    for row in selection["cases"]:
        require(row.get("phase") in PHASE_TARGETS and re.fullmatch(r"SystemIntegration\w+/test\w+", row.get("selector", "")),
                "Unreviewed system selector")
        require(row["selector"] not in seen, "Duplicate selector declaration")
        seen.add(row["selector"])
        require(type(row.get("allowanceSeconds")) is int and 60 <= row["allowanceSeconds"] <= 600,
                "Invalid genuine XCTest allowance")
        backends = row.get("backends", [])
        require(backends and len(backends) == len(set(backends)) and set(backends) <= set(BACKENDS),
                "Invalid or duplicate required backend")
        if int(row["phase"][1:]) <= int(phase[1:]):
            for backend in backends:
                cases.append({**row, "backend": backend, "language": "he", "locale": "he_IL",
                              "id": row["selector"] + "@" + backend + "@he"})
    for selector in ["testBackgroundSystemIntentsFindSearchAndReadOriginalTextWithAppTerminated",
                     "testBackgroundInvalidReadEntityFailsWithoutOriginalStoreMutation"]:
        require({c["backend"] for c in cases if c["selector"].endswith("/" + selector)} == set(BACKENDS),
                "R2 must actually exercise all three original engines")
    for selector in READ_ACTION_SELECTORS:
        rows = [row for row in selection["cases"] if row.get("selector") == selector]
        require(rows == [{"phase": "R2", "selector": selector, "allowanceSeconds": 240,
                          "backends": list(BACKENDS)}],
                "R2 requires both original read-action journeys on all three engines")
    for selector, allowance in READ_SHARE_CASES:
        rows = [row for row in selection["cases"] if row.get("selector") == selector]
        require(rows == [{"phase": "R3", "selector": selector, "allowanceSeconds": allowance,
                          "backends": list(BACKENDS)}],
                "R3 requires all original Read Share journeys on all three engines")
    require(cases, "No required system surface cases")
    return {"version": 2, "phase": phase, "language": "he", "locale": "he_IL",
            "targets": list(PHASE_TARGETS[phase]), "targetManifestSHA256": digest(path),
            "selectionSHA256": digest(repo / SELECTION), "shareSurface": share, "cases": cases}


def orchestration_budget(repo):
    selected = plan(repo)
    if selected is None:
        return {"phase": None, "additionalSeconds": 0}
    ui = sum(case["allowanceSeconds"] + ORIGINAL_UI_HOST_OVERHEAD_SECONDS
             + ORIGINAL_UI_VERIFICATION_SECONDS + ORIGINAL_UI_ATTACHMENT_EXPORT_SECONDS
             for case in selected["cases"])
    hosted = len(BACKENDS) * (HOSTED_INPUT_SECONDS + HOSTED_VERIFICATION_SECONDS)
    setup = SHARED_SETUP_CLEANUP_SECONDS + (
        R6_TRANSPORT_SETUP_CLEANUP_SECONDS if selected["phase"] == "R6" else 0)
    return {"phase": selected["phase"], "caseCount": len(selected["cases"]),
            "uiSeconds": ui, "hostedInputSeconds": hosted,
            "setupCleanupSeconds": setup,
            "additionalSeconds": ui + hosted + setup,
            "scope": "Summed existing native bounds plus shared setup/cleanup; original Release budget is separate"}


def record(path, root):
    path, root = Path(path), Path(root)
    relative = path.relative_to(root).as_posix()
    require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(root.resolve()),
            "Evidence must be an owned regular file")
    return {"path": relative, "sha256": digest(path), "bytes": path.stat().st_size}


def read_record(root, value, maximum=64 * 1024 * 1024):
    name = value.get("path", "")
    require(name and not Path(name).is_absolute() and ".." not in Path(name).parts and "\\" not in name,
            "Unsafe system evidence path")
    path, root = Path(root) / name, Path(root)
    require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(root.resolve()),
            "Missing or redirected actual system evidence")
    require(0 <= path.stat().st_size <= maximum and path.stat().st_size == value.get("bytes")
            and digest(path) == value.get("sha256"), "Actual system evidence bytes changed")
    return path.read_bytes()


def localized_value(repo, bundle, catalog, table, key, language="he"):
    """Require exact current catalog translation in the actual compiled bundle."""
    source = Path(repo) / catalog
    entry = json.loads(source.read_bytes())["strings"][key]
    unit = entry.get("localizations", {}).get(language, {}).get("stringUnit", {})
    require(unit.get("state") == "translated" and isinstance(unit.get("value"), str) and unit["value"],
            "Missing explicit current Hebrew translation: " + catalog + ":" + key)
    compiled = Path(bundle) / (language + ".lproj") / (table + ".strings")
    require(compiled.is_file() and not compiled.is_symlink(), "Missing compiled Hebrew resource: " + str(compiled))
    actual = plistlib.loads(compiled.read_bytes())
    require(actual.get(key) == unit["value"], "Installed Hebrew catalog differs from frozen source: " + key)
    return unit["value"], compiled


def required_catalogs(repo):
    """Exact shipping resources for this phase, independently checked at the gate."""
    repo = Path(repo)
    manifest = json.loads((repo / MANIFEST).read_bytes())
    requirements = [(BUNDLE, SYSTEM_CATALOG, None), (BUNDLE, "Source/Localizable.xcstrings", APP_LABEL_KEYS)]
    for target in manifest["targets"]:
        for source in target.get("resources", []):
            if source in {SYSTEM_CATALOG, ANNOTATION_CATALOG} or source.endswith("/InfoPlist.xcstrings"):
                requirements.append((target["bundleIdentifier"], source, None))
    result = {}
    for bundle, catalog, subset in requirements:
        source = repo / catalog
        strings = json.loads(source.read_bytes())["strings"]
        translated = {}
        for key in subset if subset is not None else strings:
            unit = strings[key].get("localizations", {}).get("he", {}).get("stringUnit", {})
            require(unit.get("state") == "translated" and isinstance(unit.get("value"), str) and unit["value"],
                    "Missing shipping Hebrew translation: " + catalog + ":" + key)
            translated[key] = unit["value"]
        identifier = bundle + ":" + source.stem
        require(identifier not in result, "Duplicate shipping localization table")
        result[identifier] = {"bundleIdentifier": bundle, "catalog": catalog,
            "sourceSHA256": digest(source), "table": source.stem, "values": translated}
    return result


def validate_read_action_inputs(original, *, require_compact=False):
    """Bind useful read-action expectations to one retained original-host export.

    This validates provenance and identity relationships. Only the original
    hosted test obtains provider data and performs native text presentation;
    these checks cannot turn synthetic data into an execution receipt.
    """
    source = original.get("source")
    require(isinstance(source, dict) and source.get("backend") in BACKENDS,
            "Missing original read-action source")
    backend, work_key = source["backend"], source.get("workKey")
    actions = original.get("readActions")
    require(isinstance(actions, dict) and actions.get("version") == 1,
            "Missing or unsupported original read-action witnesses")

    def bounded_string(value, maximum, label):
        require(isinstance(value, str) and 0 < len(value.encode()) <= maximum,
                "Missing or unbounded original " + label)
        return value

    def scalar_identity(value):
        require(isinstance(value, dict) and value.get("backend") == backend,
                "Read-action witness has a foreign backend")
        key = bounded_string(value.get("workKey"), 2_048, "work key")
        locator = bounded_string(value.get("locator"), 8_192, "locator")
        prefix = backend + "|" + key + "|"
        require(locator.startswith(prefix), "Read-action locator does not own its work key")
        position = locator[len(prefix):]
        require((backend == "otzaria" and re.fullmatch(r"line:[0-9]+", position))
                or (backend != "otzaria" and position.startswith("ref:") and len(position) > 4),
                "Read-action locator has an invalid original position")
        return {"backend": backend, "workKey": key, "locator": locator}

    def raw_identity(value):
        require(isinstance(value, dict) and isinstance(value.get("position"), dict),
                "Missing original encoded locator")
        position = value["position"]
        if position.get("kind") == "legacyLine":
            require(type(position.get("integer")) is int and position["integer"] >= 0,
                    "Invalid original encoded line")
            suffix = "line:" + str(position["integer"])
        else:
            require(position.get("kind") == "canonicalRef", "Unknown original encoded position")
            suffix = "ref:" + bounded_string(position.get("string"), 4_096, "reference")
        return scalar_identity({"backend": value.get("backend"), "workKey": value.get("workKey"),
            "locator": str(value.get("backend")) + "|" + str(value.get("workKey")) + "|" + suffix})

    source_identity = scalar_identity(source)
    require(source_identity["workKey"] == work_key, "Original read-action work changed")
    require(isinstance(original.get("originalWork"), dict) and isinstance(original.get("originalSegment"), dict),
            "Missing original work or segment record")
    raw_text = bounded_string(actions.get("rawWitnessJSON"), 16_777_216, "read-action witness bytes")
    require(hashlib.sha256(raw_text.encode()).hexdigest() == actions.get("rawWitnessSHA256"),
            "Original read-action witness bytes changed")
    raw = json.loads(raw_text)
    require(isinstance(raw, dict) and re.fullmatch(r"[0-9a-f]{64}", str(original.get("catalogSHA256", "")))
            and raw.get("catalogSHA256") == original["catalogSHA256"],
            "Read-action witness has a different original catalog")

    proofs = raw.get("identityProofs")
    require(isinstance(proofs, list) and len(proofs) <= 6,
            "Missing or unbounded original public identity proofs")
    if backend == "otzaria":
        require(raw.get("publicIdentityContract") == "otzaria-original-book-id-v1",
                "Missing original numeric public identity contract")
    else:
        require(not proofs and "publicIdentityContract" not in raw,
                "A different backend cannot borrow Otzaria identity proofs")
    by_input, by_public, by_canonical = {}, {}, {}
    used_inputs = set()
    proof_fields = {
        "suppliedWorkKey", "expectedBookIdArgument", "bookID", "canonicalWorkKey",
        "canonicalRoot", "roundTripBookID", "roundTripRoot", "publicWorkKey",
        "publicRoot", "numericRoundTripBookID", "numericRoundTripRoot",
    }
    # Foundation whitespacesAndNewlines includes U+200B but excludes the
    # U+001C..U+001F controls that Python strip() removes. Preserve original
    # private path bytes when interpreting numeric aliases in the owner.
    original_owner_whitespace = "\t\n\u000b\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u200b\u2028\u2029\u202f\u205f\u3000"
    for proof in proofs:
        require(backend == "otzaria" and isinstance(proof, dict) and set(proof) == proof_fields,
                "Malformed original public identity proof")
        require(type(proof["expectedBookIdArgument"]) is int and proof["expectedBookIdArgument"] == 0
                and all(type(proof[key]) is int and 0 < proof[key] <= 9_223_372_036_854_775_807
                        for key in ("bookID", "roundTripBookID", "numericRoundTripBookID"))
                and proof["bookID"] == proof["roundTripBookID"] == proof["numericRoundTripBookID"],
                "Original book identity lookup or either owner round trip changed")
        supplied = bounded_string(proof["suppliedWorkKey"], 2_048, "identity lookup key")
        canonical = bounded_string(proof["canonicalWorkKey"], 2_048, "private canonical work key")
        public_key = "book:" + str(proof["bookID"])
        canonical_root = "otzaria|" + canonical + "|line:0"
        require(proof["canonicalRoot"] == proof["roundTripRoot"]
                == proof["numericRoundTripRoot"] == canonical_root
                and proof["publicWorkKey"] == public_key
                and proof["publicRoot"] == "otzaria|" + public_key + "|line:0"
                and (not supplied.startswith("book:") or supplied == public_key),
                "Original numeric and private canonical identities are not independently joined")
        # Original resolveBook trims the supplied key, then parses either the
        # book: suffix or the complete key as Swift Int. This applies to BOTH
        # owner lookups. A leading slash is only removed for the SQL path
        # comparison; overflow and nonnumeric keys remain private path lookups.
        for original_key in (supplied, canonical):
            clean = original_key.strip(original_owner_whitespace)
            integer_input = clean[5:] if clean.startswith("book:") else clean
            if re.fullmatch(r"[+-]?[0-9]+", integer_input):
                number = int(integer_input)
                if -9_223_372_036_854_775_808 <= number <= 9_223_372_036_854_775_807:
                    require(number == proof["bookID"], "Original numeric alias names a different book")
        require(supplied not in by_input, "Duplicate original supplied-key proof")
        require(by_public.get(public_key, canonical) == canonical
                and by_canonical.get(canonical, public_key) == public_key,
                "Conflicting original public/private book identities")
        by_input[supplied] = proof
        by_public[public_key] = canonical
        by_canonical[canonical] = public_key

    def public_identity(value):
        identity = scalar_identity(value)
        if backend == "otzaria":
            key = identity["workKey"]
            match = re.fullmatch(r"book:([1-9][0-9]*)", key)
            require(match is not None and int(match[1]) <= 9_223_372_036_854_775_807
                    and key in by_public, "Public Otzaria identity must be an original numeric book")
        return identity

    def original_identity(value):
        identity = raw_identity(value)
        if backend != "otzaria":
            return identity
        proof = by_input.get(identity["workKey"])
        require(proof is not None, "Missing original book-to-public identity proof")
        used_inputs.add(identity["workKey"])
        suffix = identity["locator"][len(backend + "|" + identity["workKey"] + "|"):]
        return public_identity({"backend": backend, "workKey": proof["publicWorkKey"],
            "locator": backend + "|" + proof["publicWorkKey"] + "|" + suffix})

    source_identity = public_identity(source)
    original_work_identity = raw_identity(original["originalWork"].get("locator"))
    require(original_identity(original["originalWork"]["locator"])["workKey"] == work_key
            and raw_identity(original["originalSegment"].get("locator")) == source_identity,
            "Read-action source lost its independent original work or numeric segment")
    if backend == "otzaria":
        require(original_work_identity["locator"]
                == by_input[original_work_identity["workKey"]]["canonicalRoot"],
                "Original selected work is not its actual private canonical root")

    catalog, contents, reference, related = [actions.get(key) for key in
                                             ("catalog", "contents", "reference", "related")]
    require(all(isinstance(value, dict) for value in (catalog, contents, reference, related)),
            "Missing original read-action journey")
    require(catalog.get("limit") == 2 and type(catalog.get("offset")) is int
            and type(catalog.get("totalWorkCount")) is int
            and 2 <= catalog["totalWorkCount"] <= 100_000
            and 0 <= catalog["offset"] <= catalog["totalWorkCount"] - 2
            and catalog.get("workKey") == work_key,
            "Invalid original bounded catalog window")
    require(isinstance(catalog.get("entries"), list) and len(catalog["entries"]) == 2
            and isinstance(raw.get("catalogWindow"), list) and len(raw["catalogWindow"]) == 2,
            "Need exactly two original catalog records")
    actual_catalog = [public_identity(value) for value in catalog["entries"]]
    require(all(isinstance(value, dict) for value in raw["catalogWindow"])
            and actual_catalog == [original_identity(value.get("locator")) for value in raw["catalogWindow"]]
            and len({value["workKey"] for value in actual_catalog}) == 2
            and sum(value["workKey"] == work_key for value in actual_catalog) == 1,
            "Catalog expectations differ from original owner records")

    if backend == "otzaria":
        require(all(raw_identity(value["locator"])["locator"]
                    == by_input[raw_identity(value["locator"])["workKey"]]["canonicalRoot"]
                    for value in raw["catalogWindow"]),
                "Catalog records are not actual private canonical roots")

    require(contents.get("limit") == 3 and isinstance(contents.get("entries"), list)
            and 1 <= len(contents["entries"]) <= 3 and isinstance(raw.get("originalTOC"), list)
            and raw["originalTOC"], "Missing bounded original contents")
    pending, original_contents = [(value, 0) for value in reversed(raw["originalTOC"])], []
    while pending and len(original_contents) < 3:
        node, depth = pending.pop()
        require(isinstance(node, dict) and isinstance(node.get("children"), list) and depth <= 64
                and len(pending) + len(node["children"]) <= 100_000, "Invalid original contents tree")
        original_node = raw_identity(node.get("locator"))
        require(original_node["workKey"] == original_work_identity["workKey"],
                "Original contents left its private source work")
        identity = original_identity(node["locator"])
        require(identity["workKey"] == work_key, "Original contents left its public work")
        original_contents.append(identity)
        pending.extend((child, depth + 1) for child in reversed(node["children"]))
    require([public_identity(value) for value in contents["entries"]] == original_contents,
            "Contents expectations differ from the original ordered tree")

    normalized = raw_identity(raw.get("originalNormalizedLocator"))
    require(reference.get("normalizedLocator") == normalized["locator"]
            and public_identity(reference.get("expected")) == source_identity,
            "Reference expectation lost its independent original source")
    reference_input = bounded_string(reference.get("input"), 1_000, "reference input")
    if backend == "otzaria":
        require(type(source.get("bookID")) is int and source["bookID"] > 0
                and type(source.get("lineIndex")) is int and 0 <= source["lineIndex"] <= 9_223_372_036_854_775_807
                and work_key == "book:" + str(source["bookID"])
                and source_identity["locator"] == "otzaria|" + work_key + "|line:" + str(source["lineIndex"])
                and normalized == source_identity
                and reference_input == str(source["bookID"]) + "|" + str(source["lineIndex"])
                and original_identity(raw["originalNormalizedLocator"]) == source_identity,
                "Original numeric reference does not resolve to the source catalog identity")
    else:
        require(reference_input == source_identity["locator"].split("|ref:", 1)[1],
                "Reference input differs from the original canonical segment")
        if backend == "sefaria":
            require(normalized == source_identity, "Original resolver disagrees with the source")
        else:
            # The original embedded normalizer only trims. Its actual source
            # work/segment above, not this unqualified normalization, owns identity.
            require(normalized["locator"].split("|ref:", 1)[1] == reference_input.strip(),
                    "Original embedded normalizer changed its reference bytes")

    require(related.get("limit") == 3 and isinstance(related.get("entries"), list)
            and 1 <= len(related["entries"]) <= 3
            and related.get("sourceLocator") == source_identity["locator"]
            and related.get("originalProviderInput") == raw.get("originalProviderInput")
            == (normalized["locator"] if backend == "otzaria" else source_identity["locator"]),
            "Related-source input lost the original provider identity")
    links = raw.get("originalRelationships")
    require(isinstance(links, list) and 1 <= len(links) <= 10_000 and all(isinstance(row, dict) for row in links),
            "Missing bounded genuine original relationships")
    require([public_identity(value) for value in related["entries"]]
            == [original_identity(value.get("locator")) for value in links[:3]],
            "Related expectations differ from original relationship records")

    if backend == "otzaria":
        require(all(raw_identity(value["locator"]) == original_identity(value["locator"])
                    for value in links[:3]),
                "Original Otzaria relationships lost their numeric provider identity")

    for name, journey in (("contents", contents), ("related", related)):
        text = journey.get("read")
        require(isinstance(text, dict) and text.get("locator") == journey["entries"][0]["locator"],
                "Read action did not retain the actual preceding entity")
        value = bounded_string(text.get("text"), 65_536, "selected source text")
        require(hashlib.sha256(value.encode()).hexdigest() == text.get("sourceSHA256"),
                "Read-action source text digest changed")
        first = public_identity(journey["entries"][0])
        resolved = public_identity({**first, "locator": text.get("resolvedLocator")})
        is_root = first["locator"] == backend + "|" + first["workKey"] + (
            "|line:0" if backend == "otzaria" else "|ref:" + first["workKey"])
        require(is_root or resolved == first, "Read action changed a non-root source locator")
        section = raw.get(name + "Section")
        require(isinstance(section, dict) and isinstance(section.get("segments"), list)
                and section["segments"], "Missing original section behind the read action")
        section_identity = raw_identity(section.get("locator"))
        require(section_identity["workKey"] == first["workKey"], "Read section belongs to another work")
        segments = section["segments"]
        require(all(isinstance(row, dict) and raw_identity(row.get("locator"))["workKey"] == first["workKey"]
                    for row in segments), "Original section has foreign segments")
        requested_value = raw.get(name + "RequestedLocator")
        resolved_value = raw.get(name + "ResolvedLocator")
        original_requested = raw_identity(requested_value)
        original_resolved = raw_identity(resolved_value)
        requested_record = (raw["originalTOC"][0]["locator"] if name == "contents"
                            else links[0]["locator"])
        require(original_requested == raw_identity(requested_record)
                and original_identity(requested_value) == first
                and original_identity(resolved_value) == resolved,
                "Read resolution lost the actual original preceding source locator")
        navigation = raw.get(name + "Navigation")
        require(isinstance(navigation, list) and len(navigation) <= 100_000
                and all(isinstance(item, dict) for item in navigation),
                "Missing or unbounded original navigation witness")
        original_navigation = [raw_identity(item.get("locator")) for item in navigation]
        require(all(item["workKey"] == original_requested["workKey"] for item in original_navigation),
                "Original navigation left its requested work")
        if backend == "otzaria":
            require(not navigation, "Otzaria root reading must use the original source section")
            if is_root:
                require(original_resolved == section_identity,
                        "Original Otzaria root was replaced with an invented reading unit")
            else:
                require(original_resolved == original_requested,
                        "A non-root original Otzaria request was moved")
            require(len({raw_identity(item["locator"])["locator"] for item in segments}) == len(segments),
                    "Original numeric section has ambiguous duplicate segments")
            for key in ("previous", "next"):
                if section.get(key) is not None:
                    require(raw_identity(section[key])["workKey"] == first["workKey"],
                            "Original adjacent locator left its proved numeric book")
        elif not is_root:
            require(not navigation and original_resolved == original_requested,
                    "A non-root original request was re-resolved")
        else:
            root_locator = backend + "|" + first["workKey"] + "|ref:" + first["workKey"]
            bounded = next((item for item in original_navigation if item["locator"] != root_locator), None)
            require(bounded is not None and original_resolved == bounded,
                    "Read root differs from the first original bounded navigation item")

        selected = segments[0] if section_identity == resolved else next(
            (row for row in segments if raw_identity(row["locator"]) == resolved), None)
        require(selected is not None and isinstance(selected.get("primaryText"), str)
                and selected["primaryText"], "Read action has no actual original focused segment")

        compact = text.get("compact")
        if compact is None:
            require(not require_compact and "compact" not in text,
                    "Missing required original compact presentation witness")
            continue  # A preceding R2 exporter may omit the newer Share witness.
        require(isinstance(compact, dict) and set(compact) == {
                    "locator", "mode", "rawSourceSHA256", "text", "sourceSHA256",
                    "projectedText", "projectedSHA256"},
                "Malformed original compact presentation witness")
        focused = raw_identity(selected["locator"])
        require(compact["locator"] == focused["locator"]
                and sum(raw_identity(row["locator"]) == focused for row in segments) == 1,
                "Original compact identity must name the exact unique focused segment")
        require(compact["mode"] == "source"
                and compact["rawSourceSHA256"] == hashlib.sha256(selected["primaryText"].encode()).hexdigest(),
                "Original compact mode or raw source bytes differ from the focused segment")
        presented = bounded_string(compact["text"], 65_536, "compact presented text")
        projected = bounded_string(compact["projectedText"], 65_536, "compact projected text")
        require(hashlib.sha256(presented.encode()).hexdigest() == compact["sourceSHA256"]
                and hashlib.sha256(projected.encode()).hexdigest() == compact["projectedSHA256"],
                "Original compact native presentation or projection digest changed")
        # Only the source-bound original hosted exporter runs the native
        # presentation/projection policies. The full witness is carried unchanged
        # into every UI case and compared to that retained original export.
    if backend == "otzaria":
        require(used_inputs == set(by_input), "Unconsumed original identity proof")
    return actions


def required_case_bindings(cases, expected):
    """Require complete case identity coverage; native execution is checked separately."""
    require(isinstance(cases, list) and len(cases) == len(expected["cases"])
            and {c.get("id") for c in cases} == {c["id"] for c in expected["cases"]},
            "An expected phase/backend/locale system case is absent or duplicated")
    return {c["id"]: c for c in expected["cases"]}

def verify_result(build_root, repo, expected_sha, ui_guard, hosted_guard):
    expected = plan(repo)
    if expected is None:
        return {"status": "NOT_APPLICABLE_MAIN_ONLY", "additional_ui_executed": 0}
    root = Path(build_root)
    result = json.loads((root / OUTPUT / "RESULT.json").read_bytes())
    require(result.get("status") == "SYSTEM_SURFACES_EXECUTED_PASS" and result.get("version") == 2,
            "Required native system surfaces have not passed")
    require(not any(result.get(key) for key in ("unavailableOriginalInputs", "unexecutedCases", "failedCases",
                                               "error", "cleanupError", "verificationError")),
            "A failed or blocked system invocation cannot be hidden by a later PASS")
    require(result.get("sourceRevision") == expected_sha and result.get("plan") == expected,
            "System surface evidence has a stale source, phase, backend or language scope")
    require(result.get("nativeUIAcceptance") is True and result.get("fullReleaseAcceptance") is False,
            "System evidence must remain additional to all original release gates")
    require(re.fullmatch(r"[0-9A-Fa-f-]{36}", result.get("simulatorUDID", ""))
            and str(result.get("osVersion", "")).split(".")[0] == "27", "Missing actual system test device")
    udid = result["simulatorUDID"]
    admission = json.loads(read_record(root, result["admission"]))
    require(admission.get("sourceRevision") == expected_sha and admission.get("simulatorUDID") == udid
            and bool(admission.get("builtProducts"))
            and admission.get("installedProducts") == admission.get("builtProducts")
            and admission.get("originalBuildStatus") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS"
            and admission.get("profile") == "production"
            and admission.get("runtimeSources") == source_bindings(repo),
            "Missing exact original installed product/source admission")
    require(set(admission.get("extensionTargets", [])) == set(expected["targets"]), "Wrong embedded native extensions")
    verify_share_surface_admission(admission, expected)
    corpus = admission.get("corpus", {})
    require(corpus.get("databaseSHA256") == V40_SHA and corpus.get("bytes") == 4_355_063_808
            and corpus.get("bookCount") == 8259, "System surfaces require the actual full original v40 corpus")
    language = json.loads(read_record(root, result["language"]))
    require(language.get("identifier") == "he" and language.get("locale") == "he_IL"
            and language.get("direction") == "rightToLeft" and language.get("actualGlobalLanguages", [None])[0] == "he",
            "No actual owned simulator Hebrew language contract")
    catalogs = required_catalogs(repo)
    resources = language.get("resourceEvidence", {})
    require(set(resources) == set(catalogs), "A shipping Hebrew catalog is absent or duplicated")
    for name, expected_catalog in catalogs.items():
        item = resources[name]
        require(item.get("source") == expected_catalog, "Hebrew catalog source identity changed")
        compiled = plistlib.loads(read_record(root, item["compiled"]))
        require(all(compiled.get(key) == value for key, value in expected_catalog["values"].items()),
                "Actual compiled Hebrew differs from its exact original catalog")
    share = expected.get("shareSurface")
    share_label = catalogs[BUNDLE + ".Share:InfoPlist"]["values"]["CFBundleDisplayName"] if share else None
    require(share is None or language.get("labels", {}).get(share["label"]) == share_label,
            "Share display-name label differs from its actual principal catalog")
    require(result.get("originalLanguagePreferencesRestored") is True,
            "Original production worker language ownership was not returned")
    observations = result.get("originalInputs", [])
    require(len(observations) == len(BACKENDS) and {v.get("backend") for v in observations} == set(BACKENDS),
            "Missing or duplicate real original provider input")
    source_inputs = {}
    for observation in observations:
        original = json.loads(read_record(root, observation["input"]))
        require(original.get("status") == "ORIGINAL_OWNER_INPUT_EXPORTED"
                and original.get("sourceRevision") == expected_sha and original.get("backend") == observation["backend"]
                and original.get("profile") == "production" and original.get("preferredLanguages", [""])[0].startswith("he"),
                "Original owner input failed or changed source/language/backend")
        hosted = json.loads(read_record(root, observation["hostedVerification"]))
        raw = observation["hostedRaw"]
        checked = hosted_guard(json.loads(read_record(root, raw["summary"])),
            json.loads(read_record(root, raw["tests"])), read_record(root, raw["log"]).decode(),
            [NATIVE_CASE], expected_device=udid, expected_os_major=27)
        require(checked["status"] == hosted.get("status") == "HOSTED_XCTEST_EXECUTED_PASS"
                and checked["executed_total"] == 1,
                "Original input producer did not really execute")
        validate_read_action_inputs(original, require_compact=expected.get("shareSurface") is not None)
        source_inputs[observation["backend"]] = original
    r6_rules, transport = None, None
    if expected["phase"] == "R6":
        r6_rules = runpy.run_path(str(Path(repo) / R6_RULES))
        transport = r6_rules["verify_transport"](root, repo, expected_sha, udid, result, read_record)
    cases = result.get("cases", [])
    by_id = required_case_bindings(cases, expected)
    for case in cases:
        required = by_id[case["id"]]
        require(case.get("status") == "EXECUTED_PASS" and case.get("xcodebuildExit") == 0,
                "Native system case did not pass")
        incoming = json.loads(read_record(root, case["runtimeInput"]))
        require(incoming.get("sourceRevision") == expected_sha and incoming.get("simulatorUDID") == udid
                and incoming.get("phase") == expected["phase"]
                and incoming.get("source") == source_inputs[required["backend"]]["source"]
                and incoming.get("readActions") == source_inputs[required["backend"]]["readActions"]
                and incoming.get("language", {}).get("identifier") == "he"
                and (share is None or incoming.get("language", {}).get("labels", {}).get(share["label"]) == share_label),
                "Native case consumed a different original input")
        source = incoming["source"]
        require(hashlib.sha256(source["text"].encode()).hexdigest() == source["sourceSHA256"]
                and hashlib.sha256(source["projectedText"].encode()).hexdigest() == source["projectedSHA256"],
                "Native case source bytes do not match the original owner's digests")
        checked = ui_guard(json.loads(read_record(root, case["summary"])), json.loads(read_record(root, case["tests"])),
            read_record(root, case["log"]).decode(), [required["selector"]], 1,
            expected_device=udid, expected_os_major=27)
        require(checked["executed_total"] == 1, "Additional cases/retries cannot mask the selected invocation")
        require(case.get("attachments"), "Missing genuine native captures")
        for attachment in case["attachments"]:
            require(Path(attachment.get("path", "")).suffix.lower() != ".mp4",
                    "Optional recordings belong to the separate original captures artifact")
            read_record(root, attachment, maximum=128 * 1024 * 1024)
        require(case.get("processObservation"), "Missing actual OS process observation")
        process = json.loads(read_record(root, case["processObservation"]))
        require(process.get("version") == 1 and process.get("error") is None and process.get("samples")
                and ("/CoreSimulator/Devices/" + udid + "/data/") in process.get("actualApplicationPath", ""),
                "Missing actual matching simulator process observations")
        if required["phase"] == "R6":
            r6_rules["verify_case"](root, case, required, incoming, transport, read_record)
    return {"status": "SYSTEM_SURFACES_EXECUTED_PASS", "phase": expected["phase"],
            "additional_ui_executed": len(cases), "backends": list(BACKENDS), "language": "he",
            "original_release_matrix_unchanged": True}
