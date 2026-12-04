"""Exact native-host inputs for R27; these are separate from UI acceptance."""
import copy
import hashlib
import json
import os
import re
from pathlib import Path
import plistlib
import uuid

from original_editor_device_signature import macho_identity

BUNDLE = "com.davidpovarsky.chavrusatext"
TARGET = "Maktabah-iOSNativeTests"
MENU_COMMENTARY_CASE = "SystemMenuNativeAcceptanceTests/testOriginalCommentaryMenuRetiresAfterSameTabPassageABA"
MENU_COMMENTARY_ENV = "OTZARIA_MENU_COMMENTARY_LOCATOR_JSON"
MENU_HANDOFF = "Tests/HQ/study-layout/full-v40-preparation/BOUNDED-DATA-HANDOFF.json"
MENU_DISCOVERY = "docs/hq-integration/wave2-20261127/reader/perf-natural-target-batch01-recovered-v40/DISCOVERY.json"
MENU_SOURCE_INPUTS = {
    MENU_HANDOFF: "21dbf54db6362c3d93aa81cfdb57c1fc480ecdb6694079fcdb3ba1e4676f8224",
    MENU_DISCOVERY: "efd18aad0afa12b31355c5b449bc96cec3c2a0249bfa48e6286935859a73c01e",
}
MENU_CASES = (
    "SystemMenuNativeAcceptanceTests/testEveryOriginalCatalogNodeSurvivesProductionLazyExpansion",
    "SystemMenuNativeAcceptanceTests/testOriginalReaderTOCRebuildsAndRejectsRetiredTabLease",
    "SystemMenuNativeAcceptanceTests/testTwoRealScenesRouteNativeCommandsOnlyToFocusedReader",
    "SystemMenuNativeAcceptanceTests/testActualReaderAbsenceDisablesReaderAndTabCommands",
    "SystemMenuNativeAcceptanceTests/testOriginalSavedPositionsRemainDistinctAndDeletedBookmarkCannotNavigate",
    MENU_COMMENTARY_CASE,
)
ORACLE_CASE = "StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle"
V40_RELEASE = 455390662
V40_DATABASE_BYTES = 4_355_063_808
V40_DATABASE_SHA256 = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"


def require(value, message):
    if not value:
        raise ValueError(message)


def digest(path):
    with Path(path).open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def original_menu_commentary_input(root, installed_corpus):
    """Select a real passage from retained original SQL witnesses, never the app.

    The original producer has already hash-admitted its actual native full-v40
    installation. These independent, older witnesses supply only input identity;
    the hosted test must still prove current relationships and real page A-B-A.
    """
    require(installed_corpus.get("release_id") == V40_RELEASE
            and installed_corpus.get("bytes") == V40_DATABASE_BYTES
            and installed_corpus.get("sha256") == V40_DATABASE_SHA256
            and installed_corpus.get("book_count") == 8259
            and installed_corpus.get("native_installation"),
            "Commentary input requires the original actual full-v40 installation")
    documents, evidence = {}, []
    root = Path(root)
    for name, expected in MENU_SOURCE_INPUTS.items():
        raw = (root / name).read_bytes()
        require(hashlib.sha256(raw).hexdigest() == expected,
                "Original menu source witness changed: " + name)
        documents[name] = json.loads(raw)
        evidence.append({"path": name, "bytes": len(raw), "sha256": expected})
    handoff = documents[MENU_HANDOFF]
    discovery = documents[MENU_DISCOVERY]
    require(handoff.get("status") == "COMPLETE_BOUNDED_READ_ONLY_DATA_PREPARATION"
            and handoff["database"]["sha256"] == V40_DATABASE_SHA256
            and discovery["database"]["sha256FromCompletedRecovery"] == V40_DATABASE_SHA256,
            "Original commentary witnesses belong to a different corpus")

    # This is the first already retained real linked source, not a candidate
    # app observation or a new corpus discovery sweep.
    target = handoff["longTargetObservation"]["targets"][0]
    witness = target["sourceWitnesses"][0]
    book_id, line = witness["sourceBookID"], witness["sourceLineIndex"]
    locator = {"backend": "otzaria", "workKey": "book:" + str(book_id),
               "position": {"kind": "legacyLine", "integer": line}}
    raw_locator = json.dumps(locator, sort_keys=True, separators=(",", ":"))
    validate_commentary_locator(raw_locator)
    require(witness["sourceLocator"] == f"otzaria|book:{book_id}|line:{line}"
            and witness["rawConnectionType"] == "COMMENTARY"
            and type(witness["linkID"]) is int and witness["linkID"] > 0
            and witness["targetLocator"] == f"otzaria|book:{target['bookID']}|line:{target['lineIndex']}",
            "Original exact-line commentary witness is inconsistent")
    books = [book for book in discovery["books"] if book["bookID"] == book_id]
    require(len(books) == 1, "Original commentary book is not unique")
    units = sorted(books[0]["units"], key=lambda unit: unit["unitStartLineIndex"])
    positions = [index for index, unit in enumerate(units)
                 if unit["unitID"] == witness["sourceUnitID"]]
    require(len(positions) == 1 and positions[0] + 1 < len(units),
            "Original commentary passage has no independently observed next unit")
    current, following = units[positions[0]:positions[0] + 2]
    require(current["bookID"] == following["bookID"] == book_id
            and current["mode"] == following["mode"] == "chapter"
            and line in current["sourceLineIndices"]
            and following["unitStartLineIndex"] == current["unitEndLineIndex"] + 1
            and following["sourceLineIndices"]
            and following["sourceLineIndices"][0] == following["unitStartLineIndex"],
            "Original next reading unit is not the recorded adjacent source")
    return {"schema": "otzaria.system-menu.original-runtime-input/1",
            "locator_json": raw_locator, "recorded_relationship": witness,
            "reading_unit": {key: current[key] for key in
                             ("unitID", "unitStartLineIndex", "unitEndLineIndex")},
            "next_reading_unit": {key: following[key] for key in
                                  ("unitID", "unitStartLineIndex", "unitEndLineIndex")},
            "source_evidence": evidence, "installed_corpus": dict(installed_corpus),
            "native_acceptance": False,
            "scope": "Independent original source identity; real hosted links/page navigation still required"}


def validate_commentary_locator(raw):
    """Validate transport shape only; the original installed provider proves it."""
    require(isinstance(raw, str) and 0 < len(raw.encode("utf-8")) <= 4096,
            "Invalid original commentary locator input")
    locator = json.loads(raw)
    require(isinstance(locator, dict) and set(locator) == {"backend", "workKey", "position"}
            and locator["backend"] == "otzaria"
            and isinstance(locator["workKey"], str)
            and re.fullmatch(r"book:[1-9][0-9]*", locator["workKey"])
            and int(locator["workKey"].split(":")[1]) <= (1 << 63) - 1,
            "Commentary input must be an exact Otzaria work")
    position = locator["position"]
    require(isinstance(position, dict) and set(position) == {"kind", "integer"}
            and position["kind"] == "legacyLine" and type(position["integer"]) is int
            and 0 < position["integer"] <= (1 << 63) - 1,
            "Commentary input must be an exact non-root original line")
    return locator


def publish_projection(project, before, altered, receipt_path, receipt):
    """Publish only verified bytes, with preallocated rollback on receipt failure."""
    project, receipt_path = Path(project), Path(receipt_path)
    candidate = project.with_name(".otzaria-hosted-tests-pbx.tmp")
    rollback = project.with_name(".otzaria-hosted-tests-rollback-pbx.tmp")
    pending = receipt_path.with_name("projection.pending.json")
    require(not any(path.exists() or path.is_symlink()
                    for path in (candidate, rollback, pending, receipt_path)),
            "A prior project transaction or receipt already exists")
    require(project.read_bytes() == before, "Another actor changed the generated project")
    mutated = False
    try:
        for path, raw in ((candidate, altered), (rollback, before),
                          (pending, (json.dumps(receipt, sort_keys=True, indent=2) + "\n").encode())):
            with path.open("xb") as stream:
                stream.write(raw)
        require(project.read_bytes() == before, "Project changed before atomic publication")
        os.replace(candidate, project)
        mutated = True
        os.replace(pending, receipt_path)
    except BaseException:
        if mutated:
            require(project.read_bytes() == altered,
                    "Refusing to overwrite another actor during failed project publication")
            require(rollback.read_bytes() == before, "Original rollback bytes changed")
            os.replace(rollback, project)
            require(project.read_bytes() == before, "Original project rollback was not exact")
        raise
    finally:
        for path, raw in ((candidate, altered), (rollback, before)):
            if path.is_file() and not path.is_symlink() and path.read_bytes() == raw:
                path.unlink()


def native_target(document):
    version = document.get("__xctestrun_metadata__", {}).get("FormatVersion")
    if version == 1:
        require(set(document) == {TARGET, "__xctestrun_metadata__"},
                "Expected only the genuine original hosted target")
        target = document[TARGET]
    elif version == 2:
        configurations = document.get("TestConfigurations", [])
        require(len(configurations) == 1 and configurations[0].get("IsEnabled", True) is True,
                "Require exactly one enabled native configuration")
        targets = configurations[0].get("TestTargets", [])
        require(len(targets) == 1 and targets[0].get("BlueprintName") == TARGET,
                "Unexpected generated native test target")
        target = targets[0]
    else:
        raise ValueError("Unreviewed generated native xctestrun format")
    require(target.get("IsUITestBundle", False) is False
            and not target.get("SkipTestIdentifiers") and not target.get("OnlyTestIdentifiers"),
            "Hosted input cannot be a UI bundle or inherit filtered/skipped cases")
    return target


def projected_test_run(original, destination, products, app, namespace, *, commentary_locator_json=None,
                       core_bridge_run_id=None, core_bridge_source_sha=None):
    original, destination, products, app = map(Path, (original, destination, products, app))
    require(str(uuid.UUID(namespace)) == namespace, "Require an exact fresh workspace namespace")
    require(original.parent == destination.parent == products and not destination.exists(),
            "Keep generated __TESTROOT__ semantics and retain every earlier attempt")
    raw = original.read_bytes()
    document = plistlib.loads(raw)
    target = native_target(document)
    info = plistlib.loads((app / "Info.plist").read_bytes())
    require(info.get("CFBundleIdentifier") == BUNDLE, "Wrong actual host application")
    host = target.get("TestHostPath", "").replace("__TESTROOT__", str(products))
    require(Path(host).resolve() in {app.resolve(), (app / info["CFBundleExecutable"]).resolve()},
            "Native tests must execute inside this exact original app")
    test = target.get("TestBundlePath", "").replace("__TESTROOT__", str(products)).replace("__TESTHOST__", str(app))
    expected_bundle = app / "PlugIns" / (TARGET + ".xctest")
    require(Path(test).resolve() == expected_bundle.resolve() and expected_bundle.is_dir(),
            "Require the genuine native XCTest bundle inside its original app host")
    require(not target.get("CommandLineArguments"), "Do not silently replace existing host arguments")
    adjusted = copy.deepcopy(document)
    projected = native_target(adjusted)
    environment = dict(projected.get("EnvironmentVariables", {}))
    require("OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE" not in environment
            and MENU_COMMENTARY_ENV not in environment,
            "Unexpected inherited native acceptance override")
    if core_bridge_run_id is not None or core_bridge_source_sha is not None:
        require(isinstance(core_bridge_run_id, str) and str(uuid.UUID(core_bridge_run_id)) == core_bridge_run_id
                and isinstance(core_bridge_source_sha, str)
                and re.fullmatch("[a-f0-9]{40}", core_bridge_source_sha),
                "Core bridge projection requires both the exact run UUID and admitted source SHA")
        require(commentary_locator_json is None
                and not any(key.startswith("SYSTEM_SURFACE_") for key in environment),
                "Core bridge input cannot inherit or mix another system-surface invocation")
        environment["SYSTEM_SURFACE_INPUT_RUN_ID"] = core_bridge_run_id
        environment["SYSTEM_SURFACE_SOURCE_REVISION"] = core_bridge_source_sha
    environment["OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE"] = "1"
    if commentary_locator_json is not None:
        validate_commentary_locator(commentary_locator_json)
        environment[MENU_COMMENTARY_ENV] = commentary_locator_json
    projected["EnvironmentVariables"] = environment
    projected["CommandLineArguments"] = [
        "-studyWorkspaceTestingNamespace", namespace, "-OtzariaDataProfile", "production",
        "-AppleLanguages", "(he)", "-AppleLocale", "he_IL",
    ]
    destination.write_bytes(plistlib.dumps(adjusted, sort_keys=True))
    require(original.read_bytes() == raw, "Original generated native test run changed")
    result = {"original_sha256": hashlib.sha256(raw).hexdigest(), "projected_sha256": digest(destination),
              "namespace": namespace, "only_changed_keys": ["EnvironmentVariables", "CommandLineArguments"],
              "target": TARGET, "host": str(app), "ui_acceptance": False}
    if core_bridge_run_id is not None:
        result["core_bridge_input"] = {"run_id": core_bridge_run_id, "source_sha": core_bridge_source_sha}
    if commentary_locator_json is not None:
        result["commentary_locator_sha256"] = hashlib.sha256(commentary_locator_json.encode()).hexdigest()
    return result


def immutable_app_inputs(app):
    """Unit-test building may add its actual plug-in and update CodeResources.

    Every original code/load-command/resource/Info byte remains bound. Only the
    main executable uses the existing strict signature-storage normalization;
    all SDK frameworks and other executable files remain byte exact. The actual
    signature validity is checked independently after the genuine Xcode build.
    """
    app = Path(app)
    info = plistlib.loads((app / "Info.plist").read_bytes())
    executable = info["CFBundleExecutable"]
    require(Path(executable).name == executable, "Invalid original application executable")
    rows = {}
    excluded = ("_CodeSignature", "PlugIns/" + TARGET + ".xctest")
    for path in sorted(app.rglob("*")):
        relative = path.relative_to(app).as_posix()
        if any(relative == base or relative.startswith(base + "/") for base in excluded):
            continue
        if path.is_symlink():
            rows[relative] = {"link": str(path.readlink())}
        elif path.is_file() and relative == executable:
            rows[relative] = {"code": macho_identity(path, expected_platform=7, expected_filetype=2),
                              "mode": path.stat().st_mode & 0o777}
        elif path.is_file():
            rows[relative] = {"bytes": path.stat().st_size, "sha256": digest(path),
                              "mode": path.stat().st_mode & 0o777}
    require(rows and "Info.plist" in rows and "main.jsbundle" in rows,
            "Missing genuine app executable/resource inventory")
    return rows
