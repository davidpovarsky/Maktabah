"""Exact native-host inputs for R27; these are separate from UI acceptance."""
import copy
import hashlib
import json
import os
from pathlib import Path
import plistlib
import uuid

from original_editor_device_signature import macho_identity

BUNDLE = "com.davidpovarsky.chavrusatext"
TARGET = "Maktabah-iOSNativeTests"
MENU_CASES = (
    "SystemMenuNativeAcceptanceTests/testEveryOriginalCatalogNodeSurvivesProductionLazyExpansion",
    "SystemMenuNativeAcceptanceTests/testOriginalReaderTOCRebuildsAndRejectsRetiredTabLease",
    "SystemMenuNativeAcceptanceTests/testTwoRealScenesRouteNativeCommandsOnlyToFocusedReader",
    "SystemMenuNativeAcceptanceTests/testActualReaderAbsenceDisablesReaderAndTabCommands",
)
ORACLE_CASE = "StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle"
V40_RELEASE = 455390662
V40_DATABASE_SHA256 = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"


def require(value, message):
    if not value:
        raise ValueError(message)


def digest(path):
    with Path(path).open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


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


def projected_test_run(original, destination, products, app, namespace):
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
    require("OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE" not in environment,
            "Unexpected inherited native acceptance override")
    environment["OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE"] = "1"
    projected["EnvironmentVariables"] = environment
    projected["CommandLineArguments"] = [
        "-studyWorkspaceTestingNamespace", namespace, "-OtzariaDataProfile", "production",
        "-AppleLanguages", "(he)", "-AppleLocale", "he_IL",
    ]
    destination.write_bytes(plistlib.dumps(adjusted, sort_keys=True))
    require(original.read_bytes() == raw, "Original generated native test run changed")
    return {"original_sha256": hashlib.sha256(raw).hexdigest(), "projected_sha256": digest(destination),
            "namespace": namespace, "only_changed_keys": ["EnvironmentVariables", "CommandLineArguments"],
            "target": TARGET, "host": str(app), "ui_acceptance": False}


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
