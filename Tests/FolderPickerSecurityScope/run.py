#!/usr/bin/env python3
"""Source-bound Foundation component; explicit recorder/ports, no App or DB."""
import argparse, datetime, hashlib, json, os, pathlib, platform, shutil, subprocess, sys, time

MODES = [
    "delegate-success", "delegate-multiple", "delegate-repeated", "delegate-denied",
    "delegate-empty", "delegate-cancel", "reentrant-same", "reentrant-distinct",
    "independent-owner", "callback-helper-success", "retained-keep", "retained-overwrite",
    "chooser-cancel", "helper-success", "helper-denied", "helper-invalid",
    "helper-denied-invalid", "helper-file", "helper-bootstrap-failure", "helper-same-folder",
    "helper-migration", "helper-migration-failure",
]
PRODUCT = "Source/Core/Configuration/SettingsActions.swift"
STORAGE = "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataStorage.swift"
TEST = "Tests/FolderPickerSecurityScope"

def sha(data): return hashlib.sha256(data).hexdigest()
def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")
def member(text, start, end):
    begin = text.index(start)
    finish = text.index(end, begin + len(start))
    return text[begin:finish]
def run(command, cwd, prefix, timeout=90):
    started = time.monotonic()
    try:
        p = subprocess.run(command, cwd=cwd, capture_output=True, timeout=timeout)
        code, out, err = p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as error:
        code, out, err = 124, error.stdout or b"", error.stderr or b""
    except OSError as error:
        code, out, err = 126, b"", str(error).encode()
    prefix.with_suffix(".stdout").write_bytes(out)
    prefix.with_suffix(".stderr").write_bytes(err)
    value = {"command":command, "returncode":code, "elapsed_seconds":round(time.monotonic()-started,6),
             "stdout_sha256":sha(out), "stderr_sha256":sha(err)}
    write_json(prefix.with_suffix(".json"), value)
    return value

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", type=pathlib.Path, required=True)
    ap.add_argument("--output", type=pathlib.Path, required=True)
    args = ap.parse_args()
    root, out = args.root.absolute(), args.output.absolute()
    assert not out.exists(), "Immutable result directory already exists"
    out.mkdir(parents=True)
    paths = [PRODUCT, "Source/Core/Configuration/StorageError.swift",
             "Source/Core/Configuration/AppConfig.swift", STORAGE,
             TEST+"/ScopeRecorder.h", TEST+"/ScopeRecorder.m",
             TEST+"/ComponentBoundaries.swift", TEST+"/Cases.swift", TEST+"/run.py"]
    inputs = []
    for name in paths:
        data = (root/name).read_bytes()
        target = out/"inputs"/name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        inputs.append({"path":name, "bytes":len(data), "sha256":sha(data)})
    write_json(out/"INPUTS.json", inputs)
    actions = (out/"inputs"/PRODUCT).read_text()
    appconfig = (out/"inputs"/"Source/Core/Configuration/AppConfig.swift").read_text()
    storage = (out/"inputs"/STORAGE).read_text()
    parts = {
        "chooseAnnotationsAndResultsFolder": member(actions, "    static func chooseAnnotationsAndResultsFolder(", "    @discardableResult"),
        "changeAnnotationsBaseUrl": member(actions, "    private static func changeAnnotationsBaseUrl(", "    private static func validateNewDirectoryURL("),
        "validateNewDirectoryURL": member(actions, "    private static func validateNewDirectoryURL(", "    private static func migrateDatabaseFiles("),
        "DocumentPickerCoordinator": member(actions, "class DocumentPickerCoordinator:", "\n#endif"),
        "MigrationResolution": member(appconfig, "    enum MigrationResolution {", "\n    }") + "\n    }",
        "databaseNames": member(storage, "    static let databaseNames =", "\n\n    let root:"),
    }
    sources = {
        "chooseAnnotationsAndResultsFolder":PRODUCT, "changeAnnotationsBaseUrl":PRODUCT,
        "validateNewDirectoryURL":PRODUCT, "DocumentPickerCoordinator":PRODUCT,
        "MigrationResolution":"Source/Core/Configuration/AppConfig.swift", "databaseNames":STORAGE,
    }
    generated = out/"generated"
    generated.mkdir()
    for name, data in parts.items(): (generated/(name+".txt")).write_text(data)
    write_json(out/"EXTRACTIONS.json", [
        {"name":name, "source":sources[name], "bytes":len(data.encode()), "sha256":sha(data.encode())}
        for name, data in parts.items()
    ])
    shell_ports = """
    private static func presentFolderOpenPanel() -> URL? {
        Ports.panelCalls += 1
        return nil
    }
    private static func migrateDatabaseFiles(from oldURL: URL, to newURL: URL,
                                            resolution: AppConfig.MigrationResolution, fm: FileManager) throws {
        Ports.migrationCalls += 1
        Ports.migrations.append((oldURL, newURL, resolution))
        Ports.observe("migration-port", newURL)
        if Ports.migrationFailure { throw FixtureFailure.migration }
    }
"""
    original = "import Foundation\n\n@MainActor\nenum SettingsActions {\n"
    original += parts["chooseAnnotationsAndResultsFolder"] + parts["changeAnnotationsBaseUrl"] + parts["validateNewDirectoryURL"]
    original += shell_ports + "}\n\n" + parts["DocumentPickerCoordinator"] + "\n"
    (generated/"OriginalComponents.swift").write_text(original)
    boundaries = (out/"inputs"/TEST/"ComponentBoundaries.swift").read_text()
    boundaries = boundaries.replace("    // ORIGINAL_MIGRATION_RESOLUTION", parts["MigrationResolution"])
    boundaries = boundaries.replace("    // ORIGINAL_DATABASE_NAME_DECLARATIONS", parts["databaseNames"])
    (generated/"Boundaries.swift").write_text(boundaries)
    (generated/"DeclaredSettingsPorts.swift.txt").write_text(shell_ports)
    swift = subprocess.check_output(["xcrun","--find","swiftc"], text=True).strip()
    clang = subprocess.check_output(["xcrun","--find","clang"], text=True).strip()
    sdk = subprocess.check_output(["xcrun","--sdk","macosx","--show-sdk-path"], text=True).strip()
    target = platform.machine()+"-apple-macosx14.0"
    tools = {"swift_invocation":swift, "swift_realpath":os.path.realpath(swift),
             "swift_binary_sha256":sha(pathlib.Path(os.path.realpath(swift)).read_bytes()),
             "clang_invocation":clang, "clang_realpath":os.path.realpath(clang),
             "clang_binary_sha256":sha(pathlib.Path(os.path.realpath(clang)).read_bytes()),
             "sdk":sdk, "target":target,
             "swift_version":subprocess.check_output([swift,"--version"],stderr=subprocess.STDOUT,text=True),
             "xcode_version":subprocess.check_output(["xcodebuild","-version"],text=True),
             "os":platform.platform(), "utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),
             "framework_hash_limit":"OS/Foundation system images not independently hashed"}
    write_json(out/"TOOLCHAIN.json", tools)
    cache = out/"module-cache"; cache.mkdir()
    recorder = out/"ScopeRecorder.o"
    ccommand = ["nice","-n","10",clang,"-fobjc-arc","-fmodules","-isysroot",sdk,
                "-target",target,"-fmodules-cache-path="+str(cache),
                "-c",str(out/"inputs"/TEST/"ScopeRecorder.m"),"-o",str(recorder)]
    cresult = run(ccommand, root, out/"compile-objc")
    if cresult["returncode"]:
        write_json(out/"RESULT.json", {"setup_error":"Objective-C recorder compile", "compile":cresult})
        return cresult["returncode"]
    executable = out/"FolderPickerScopeControls"
    command = ["nice","-n","10",swift,"-j","1","-swift-version","5","-parse-as-library",
               "-sdk",sdk,"-target",target,"-module-cache-path",str(cache),
               "-import-objc-header",str(out/"inputs"/TEST/"ScopeRecorder.h"),
               str(generated/"OriginalComponents.swift"),str(generated/"Boundaries.swift"),
               str(out/"inputs"/"Source/Core/Configuration/StorageError.swift"),
               str(out/"inputs"/TEST/"Cases.swift"),str(recorder),"-framework","Foundation","-o",str(executable)]
    compilation = run(command, root, out/"compile-swift")
    result = {"compile_objc":cresult, "compile_swift":compilation, "modes":[], "passed":0, "failed":0}
    if compilation["returncode"]:
        result["setup_error"]="Swift component compile"; write_json(out/"RESULT.json", result)
        return compilation["returncode"]
    all_rows = []
    for mode in ["qualify"] + MODES:
        directory = out/"modes"/mode
        directory.mkdir(parents=True)
        cases = directory/"CASES.json"
        execution = run([str(executable),mode,str(cases),str(directory/"disposable-directories")],
                        root,directory/"runtime",timeout=30)
        if not cases.exists():
            result["setup_error"]="missing CASES for "+mode
            result["modes"].append({"mode":mode,"execution":execution})
            write_json(out/"RESULT.json",result)
            return execution["returncode"] or 2
        value = json.loads(cases.read_text())
        if "setup_error" in value:
            result["setup_error"]=value["setup_error"]
            result["modes"].append({"mode":mode,"execution":execution})
            write_json(out/"RESULT.json",result)
            return 2
        rows = value["checks"]
        assert rows and len({x["name"] for x in rows}) == len(rows)
        assert value["passed"] == sum(x["passed"] is True for x in rows)
        assert value["failed"] == sum(x["passed"] is False for x in rows)
        expected_exit = 0 if value["failed"] == 0 else 1
        assert execution["returncode"] == expected_exit, (mode,execution)
        summary = {"mode":mode,"execution":execution,"passed":value["passed"],"failed":value["failed"]}
        if mode == "qualify":
            result["recorder_qualification"]=summary
            if value["failed"]:
                result["setup_error"]="Foundation recorder qualification failed before product checks"
                write_json(out/"RESULT.json",result)
                return 2
        else:
            result["modes"].append(summary)
            result["passed"] += value["passed"]; result["failed"] += value["failed"]
            all_rows.extend({"mode":mode,**x} for x in rows)
    assert len({(x["mode"],x["name"]) for x in all_rows}) == len(all_rows)
    write_json(out/"CASES.json",all_rows)
    result["case_count"]=len(all_rows)
    result["modes_expected"]=MODES
    result["wrapper_returncode"]=0 if result["failed"]==0 else 1
    write_json(out/"RESULT.json",result)
    print(json.dumps({k:result[k] for k in ["passed","failed","case_count","wrapper_returncode"]}))
    return result["wrapper_returncode"]

if __name__ == "__main__":
    sys.exit(main())
