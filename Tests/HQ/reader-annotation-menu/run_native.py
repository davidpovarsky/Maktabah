#!/usr/bin/env python3
"""Original forty annotation-menu cases plus four MiniApps menu-owner controls."""
from pathlib import Path
import argparse, datetime, hashlib, importlib.util, json, os, platform, shutil, subprocess, sys, time
ROOT = Path(__file__).resolve().parents[3]
BASE = "d7c032f6000baca5e8e10e43968d4dca222bd231"
PREFIX = "Source/ChavrusaText/Annotations/LocalEditor/"
WRAPPER = "Source/UI/iOS/Wrappers/iOSIbarotTextView.swift"
ANNOTATION = "Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift"
BINDING = "Source/ChavrusaText/UIRoutingHost/Integration/MaayanotNativeComponentBinding.swift"
COORDINATOR = "Source/Features/Annotations/Coordinator/AnnotationCoordinator.swift"
ENVIRONMENT = "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaayanotUserDataEnvironment.swift"
FIXTURE = "Tests/HQ/local-annotation-editor/LocalAnnotationEditorAcceptance.swift"
FIXTURE_DIR = "Tests/HQ/reader-annotation-menu/"
VIEW_WITNESS = "Source/Otzaria/Reading/OtzariaReaderStudyViewWitness.swift"
INITIAL_OBSERVATION = "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift"
SOURCES = [
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/Features/Annotations/Models/AnnotationNode.swift",
    "Source/Features/Annotations/Models/AnnotationChangeTypes.swift",
    "Source/Features/Annotations/Models/AnnotationEvent.swift",
    "Source/ChavrusaText/NotesSync/AnnotationSyncQueue.swift",
    "Source/Features/Annotations/Database/AnnotationRepository.swift",
    "Source/ChavrusaText/Annotations/AnnotationCloudImportIdentity.swift",
    "Source/Features/Annotations/Database/AnnotationStore.swift",
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaayanotUserDataStorage.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaayanotUserDataFileLease.swift",
    "Source/Otzaria/Storage/ITorahAppGroupIdentifiers.swift",
    "Source/Core/CloudKit/SyncPendingStore.swift",
    "Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift",
    PREFIX + "AnnotationLocalEditorModels.swift",
    PREFIX + "AnnotationLocalEditorPersistence.swift",
    PREFIX + "AnnotationLocalEditorSession.swift",
    PREFIX + "AnnotationLocalEditorCloudOwnership.swift",
    PREFIX + "AnnotationLocalEditorCloudKit.swift",
    PREFIX + "AnnotationCloudEnvelope.swift",
    PREFIX + "AnnotationCloudEnvelopeStore.swift",
    PREFIX + "AnnotationCloudEnvelopeCloudKit.swift",
    "Source/Core/CloudKit/CloudKitCoreManager.swift",
    "Source/Core/CloudKit/CloudKitUploadDebouncer.swift",
    "Source/Core/CloudKit/CloudKitSyncable.swift",
    "Source/Core/CloudKit/AnnotationSyncHandler.swift",
    "Tests/HQ/local-annotation-cloud/LocalAnnotationCloudBoundary.swift",
    "Tests/HQ/sqlite/UnusedZstdBoundary.swift",
    "Tests/HQ/local-annotation-editor/LocalAnnotationEditorBoundary.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/SourceTextIdentity.swift",
    "Source/ChavrusaText/ReaderRendering/ReaderSelectionRangeMapper.swift",
    "Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeComponentSourceObservation.swift",
    FIXTURE_DIR + "MenuPorts.swift",
    FIXTURE_DIR + "CurrentSourcePorts.swift",
    FIXTURE_DIR + "MenuControls.swift",
]
EXTRA = [WRAPPER, ANNOTATION, BINDING, COORDINATOR, ENVIRONMENT, FIXTURE,
         VIEW_WITNESS, INITIAL_OBSERVATION,
         FIXTURE_DIR + "source_shell.py", FIXTURE_DIR + "scoped_environment.py",
         FIXTURE_DIR + "run_native.py", FIXTURE_DIR + "CASE-ORACLE.json"]

def sha(raw): return hashlib.sha256(raw).hexdigest()
def dump(path, value): Path(path).write_text(json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
def git(*args): return subprocess.check_output(["git", "-C", str(ROOT), *args], timeout=90)
def original(path, revision=None):
    if revision is None and (ROOT / path).is_file(): return (ROOT / path).read_bytes()
    return git("show", (revision or "HEAD") + ":" + path)
def module(name):
    spec = importlib.util.spec_from_file_location("menu_" + name, Path(__file__).with_name(name + ".py"))
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod); return mod

def command(args, cwd, out, label, report, timeout=300, allowed=(0,)):
    row = {"label": label, "command": [str(x) for x in args],
           "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat()}
    report["commands"].append(row); started = time.monotonic()
    try:
        result = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=timeout)
        row["returncode"] = result.returncode
        (out / (label + ".log")).write_text(result.stdout + result.stderr)
        if result.returncode not in allowed: raise RuntimeError(label + " exit " + str(result.returncode))
        return result.stdout
    except subprocess.TimeoutExpired as error:
        row["timed_out"] = True
        def decode(value): return value.decode("utf-8", "replace") if isinstance(value, bytes) else value or ""
        (out / (label + ".log")).write_text(decode(error.stdout) + decode(error.stderr))
        raise
    finally:
        row["elapsed_seconds"] = time.monotonic() - started
        dump(out / "COMMANDS.json", report["commands"])

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    out = args.output.resolve()
    if out.exists(): raise RuntimeError("Preserve prior output; exact new directory required")
    if not str(out).startswith("/Users/m1/builds/otz-reader-menu-source"):
        raise RuntimeError("Owned menu namespace only")
    out.mkdir(parents=True)
    report = {"status": "NOT_RUN", "scope": "ORIGINAL_READER_ANNOTATION_MENU_FOUNDATION_COMPONENT_WITH_HEADLESS_UI_PORTS",
              "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "host": platform.node(), "platform": platform.platform(),
              "commands": [], "source_inputs": {}, "source_after": {},
              "baseline_source_commit": BASE, "baseline_wrapper": WRAPPER,
              "original_accepted_cases_replayed": 40, "native_ui_executed": 0,
              "original_renderer_executed": 0, "signed_app_group_acceptance_claimed": False,
              "native_sdk_editor_executed": 0, "cloud_transport_executed": 0,
              "full_app_acceptance_claimed": False}
    captured = {}
    try:
        if sys.platform != "darwin": raise RuntimeError("Existing Apple SDK required")
        report["source_commit"] = git("rev-parse", "HEAD").decode().strip()
        report["git_status_before"] = git("status", "--porcelain", "--untracked-files=all").decode()
        if report["git_status_before"]: raise RuntimeError("Immutable clean source required")
        all_inputs = SOURCES + EXTRA
        for package in ["Source/Otzaria/Actions", "Source/Otzaria/UIRouting"]:
            paths = git("ls-tree", "-r", "--name-only", "HEAD", "--", package).decode().splitlines()
            if not paths or package + "/Package.swift" not in paths: raise RuntimeError("Original local package absent")
            all_inputs += paths
        for path in dict.fromkeys(all_inputs):
            captured[path] = original(path)
            if captured[path] != git("show", "HEAD:" + path): raise RuntimeError("Working source/index differs: " + path)
        for path, raw in captured.items(): report["source_inputs"][path] = {"bytes": len(raw), "sha256": sha(raw)}
        dump(out / "SOURCE-INPUTS.json", report["source_inputs"])
        oracle = json.loads(captured[FIXTURE_DIR + "CASE-ORACLE.json"])
        if len(oracle["cases"]) != 44 or len(set(oracle["cases"])) != 44: raise RuntimeError("Frozen forty-four-case oracle required")
        package = out / "owned-package"
        target = package / "Sources/ReaderAnnotationMenu"
        target.mkdir(parents=True)
        if len({Path(p).name for p in SOURCES}) != len(SOURCES): raise RuntimeError("Source basename collision")
        for path in SOURCES: (target / Path(path).name).write_bytes(captured[path])
        marker = b"// The actual original SQLite driver calls this synchronous function"
        if captured[FIXTURE].count(marker) != 1: raise RuntimeError("Original prefix marker changed")
        prefix = captured[FIXTURE].split(marker, 1)[0]
        if b"final class LocalCases" in prefix or b"@main" in prefix: raise RuntimeError("Accepted cases must not be selected")
        (target / "OriginalLocalFixturePrefix.swift").write_bytes(prefix)
        report["fixture_prefix"] = {"sha256": sha(prefix), "bytes": len(prefix), "original_cases_selected": 0}
        environment = out / "original-MaayanotUserDataEnvironment.swift"
        environment.write_bytes(captured[ENVIRONMENT])
        report["owned_group_boundary"] = module("scoped_environment").make_environment(
            environment, target / "OwnedUserDataEnvironment.swift", out / "FIXTURE-ENVIRONMENT-BINDING.json")
        shell = module("source_shell")
        baseline = original(WRAPPER, BASE)
        (out / "baseline-iOSIbarotTextView.swift").write_bytes(baseline)
        (out / "candidate-iOSIbarotTextView.swift").write_bytes(captured[WRAPPER])
        report["shells"] = {}
        for phase, raw in [("baseline", baseline), ("candidate", captured[WRAPPER])]:
            report["shells"][phase] = shell.make_shell(raw, captured[ANNOTATION], captured[BINDING],
                target / (phase + "-menu.swift"), out / (phase + "-BINDING.json"), phase)
        report["owners"] = shell.make_owners(captured[ANNOTATION], captured[BINDING], captured[COORDINATOR],
            target / "OriginalSourceOwners.swift", out / "OWNER-BINDINGS.json")
        report["current_source_helpers"] = shell.make_current_helpers(captured[VIEW_WITNESS], captured[INITIAL_OBSERVATION],
            target / "OriginalCurrentMenuWitness.swift", out / "CURRENT-CLOSURE-BINDINGS.json")
        core = ROOT / "Source/Otzaria/Actions"
        routing = ROOT / "Source/Otzaria/UIRouting"
        for path in all_inputs:
            if path.startswith(("Source/Otzaria/Actions/", "Source/Otzaria/UIRouting/")):
                if not (ROOT / path).is_file() or (ROOT / path).read_bytes() != captured[path]:
                    raise RuntimeError("Original local package not materialized exactly: " + path)
        manifest = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "ReaderAnnotationMenu", platforms: [.macOS(.v15)],
    dependencies: [.package(path: CORE), .package(path: ROUTING)],
    targets: [.executableTarget(name: "ReaderAnnotationMenu", dependencies: [
        .product(name: "OtzariaActionCore", package: "Actions"),
        .product(name: "OtzariaUIRouting", package: "UIRouting")],
        swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])],
        linkerSettings: [.linkedLibrary("sqlite3")])], swiftLanguageModes: [.v6])
""".replace("CORE", json.dumps(str(core))).replace("ROUTING", json.dumps(str(routing)))
        (package / "Package.swift").write_text(manifest)
        if args.prepare_only:
            report["status"] = "PREPARED_NO_NATIVE_EXECUTION"
        else:
            swift = shutil.which("swift")
            if not swift: raise RuntimeError("Existing Swift required")
            report["developer_dir"] = os.environ.get("DEVELOPER_DIR")
            report["swift"] = subprocess.check_output([swift, "--version"], text=True).strip()
            report["sdk"] = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
            report["component_target"] = "arm64-apple-macos15.0"
            report["deployment_context"] = "Explicit existing host floor for every Swift module; original iOS package manifests unchanged"
            cmd = [swift, "build", "--build-system", "native", "--package-path", str(package), "--scratch-path", str(out / "swift-build"), "-j", "1",
                   "--triple", report["component_target"], "-Xswiftc", "-target", "-Xswiftc", report["component_target"]]
            command(cmd, ROOT, out, "compile", report, timeout=600)
            binary_dir = command(cmd + ["--show-bin-path"], ROOT, out, "binary-path", report, timeout=30).strip()
            binary = Path(binary_dir) / "ReaderAnnotationMenu"
            report["binary_sha256"] = sha(binary.read_bytes())
            fixtures = out / "owned-fixtures"
            command([str(binary), str(fixtures)], ROOT, out, "menu-cases", report, timeout=150, allowed=(0, 1))
            rows = json.loads((fixtures / "CASES.json").read_text())
            report["cases"] = rows
            report["summary"] = json.loads((fixtures / "SUMMARY.json").read_text())
            for phase in ["baseline", "candidate"]:
                selected = [row for row in rows if row["phase"] == phase]
                if [row["name"] for row in selected] != oracle["cases"]: raise RuntimeError("Frozen case order changed")
                passed = [row["name"] for row in selected if row["status"] == "PASS"]
                failed = [row["name"] for row in selected if row["status"] != "PASS"]
                if phase == "baseline" and (passed != oracle["expected_baseline_pass"] or failed != oracle["expected_baseline_fail"]):
                    raise RuntimeError("Baseline differs from source-backed defect/positive oracle")
                if phase == "candidate" and failed: raise RuntimeError("Candidate did not pass all forty-four controls")
            report["status"] = "PASS_ORIGINAL_MENU_SOURCE_OWNERSHIP_COMPONENT"
    except Exception as error:
        report["status"] = "FAILED"; report["error"] = repr(error)
    finally:
        for path in captured:
            try:
                raw = original(path)
                report["source_after"][path] = {"bytes": len(raw), "sha256": sha(raw)}
            except Exception as error: report["source_after"][path] = {"error": repr(error)}
        report["source_unchanged"] = report["source_inputs"] == report["source_after"]
        if not report["source_unchanged"]: report["status"] = "FAILED"
        report["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        dump(out / "RESULT.json", report)
        print(json.dumps({key: report.get(key) for key in ["status", "source_commit", "source_unchanged", "error", "summary"]}))
    return 0 if report["status"].startswith(("PASS_", "PREPARED_")) else 1
if __name__ == "__main__": raise SystemExit(main())
