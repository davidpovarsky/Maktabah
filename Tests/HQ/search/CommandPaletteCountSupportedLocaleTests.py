#!/usr/bin/env python3
"""Check the actual palette getter with matched Arabic/Indonesian catalog bundles.

One binary is compiled from five whole original models and the verbatim getter.
Its bytes are reused for both complete catalogs. Separate actual Bundle.main
processes select ar/id. Expected words are independent fixtures; decimal digits
come from a separate NumberFormatter configured for each requested locale.
The existing en/he qualification is reused only after exact getter/model and
compiled en/he resource parity, with the prior receipts retained as inputs.
"""
import argparse
import hashlib
import importlib.util
import json
import pathlib
import plistlib
import shutil
import subprocess
import sys
import time

TEST_PATH = pathlib.Path("Tests/HQ/search/CommandPaletteCountSupportedLocaleTests.py")
ORIGINAL_TEST_PATH = pathlib.Path("Tests/HQ/search/CommandPaletteCountLocalizationTests.py")
HARNESS = r'''
import Foundation

@MainActor private struct CountProbe {
    let selection: CommandPaletteSelection
    func rendered() -> String { countLabel }
__ORIGINAL_GETTER__
}

@main private enum SupportedLocaleChecks {
    @MainActor static func main() throws {
        let args = ProcessInfo.processInfo.arguments
        guard let flag = args.firstIndex(of: "--fixture-language"),
              args.indices.contains(flag + 1),
              ["ar", "id"].contains(args[flag + 1]) else { exit(2) }
        let language = args[flag + 1]
        let region = language == "ar" ? "ar_IL" : "id_ID"
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: region)
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        var checks: [[String: Any]] = []
        var numericOracle: [String: String] = [:]
        func check(_ name: String, actual: String, expected: String,
                   alternative: String? = nil) {
            checks.append(["name": name,
                           "passed": actual == expected || actual == alternative,
                           "actual": actual, "expected": expected])
        }
        check("bundle.preferred-language",
              actual: Bundle.main.preferredLocalizations.joined(separator: ","),
              expected: language)
        check("bundle.existing-delete-key",
              actual: NSLocalizedString("Delete", comment: "Existing catalog witness."),
              expected: language == "ar" ? "حذف" : "Hapus")
        let counts = [0, 1, 2, 3, 12, 100]
        for count in counts {
            guard let digits = formatter.string(from: NSNumber(value: count)) else {
                throw NSError(domain: "CountLocaleFixture", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "Decimal oracle failed."])
            }
            numericOracle[String(count)] = digits
            let rows = (0..<count).map { index in
                CommandPaletteRow.command(CommandPaletteItem(
                    id: "row-\(index)",
                    command: Command("Unexecuted", id: "command-\(index)") {}))
            }
            let actual = CountProbe(selection: CommandPaletteSelection(rows: rows)).rendered()
            let words: String?
            let suffix: String
            if language == "id" {
                words = nil
                suffix = " perintah"
            } else {
                switch count {
                case 0: words = "لا أوامر"; suffix = ""
                case 1: words = "أمر واحد"; suffix = ""
                case 2: words = "أمران"; suffix = ""
                case 3: words = nil; suffix = " أوامر"
                case 12: words = nil; suffix = " أمرًا"
                case 100: words = nil; suffix = " أمر"
                default: preconditionFailure("Undeclared fixture")
                }
            }
            let expected = words ?? digits + suffix
            let isolated = words ?? "\u{2068}" + digits + "\u{2069}" + suffix
            check("count.\(count)", actual: actual, expected: expected, alternative: isolated)
        }
        let failures = checks.filter { ($0["passed"] as? Bool) != true }.count
        let result: [String: Any] = [
            "language": language, "requestedRegion": region,
            "actualLocaleIdentifier": Locale.current.identifier,
            "numberFormatterLocale": formatter.locale.identifier,
            "numeralOracle": numericOracle,
            "preferredLocalizations": Bundle.main.preferredLocalizations,
            "bundlePath": Bundle.main.bundlePath,
            "bundleIdentifier": Bundle.main.bundleIdentifier ?? "",
            "checks": checks, "passed": checks.count - failures, "failed": failures,
            "boundary": "Original getter/models and actual compiled Bundle.main resources only. No UI/actions/engines.",
        ]
        print(String(decoding: try JSONSerialization.data(
            withJSONObject: result, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
        exit(failures == 0 ? 0 : 1)
    }
}
'''

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkout", required=True, type=pathlib.Path)
    parser.add_argument("--baseline-catalog", required=True, type=pathlib.Path)
    parser.add_argument("--prior-receipts", required=True, type=pathlib.Path)
    parser.add_argument("--prior-launch", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--swiftc", required=True, type=pathlib.Path)
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("Actual Apple Foundation and xcstringstool are required.")
    checkout = args.checkout.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    result = {"sourceSHA": args.source_sha, "startedAtUnix": time.time(),
              "phases": {}, "commands": [],
              "qualification": "One identical binary for matched old/new catalogs; ar/id six integer categories. en/he prior proof reused by exact parity only."}
    final_rc = 2
    live_inputs = []
    try:
        module_path = checkout / ORIGINAL_TEST_PATH
        spec = importlib.util.spec_from_file_location("count_original_runner", module_path)
        module = importlib.util.module_from_spec(spec)
        sys.dont_write_bytecode = True
        spec.loader.exec_module(module)
        source_paths = module.MODEL_PATHS + [module.VIEW_PATH, module.CATALOG_PATH,
                                           ORIGINAL_TEST_PATH, TEST_PATH]
        inputs = output / "inputs"
        manifest = []
        for relative in source_paths:
            src = checkout / relative
            dest = inputs / relative
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(src.read_bytes())
            manifest.append({"path": str(relative), "sha256": sha(dest),
                             "bytes": dest.stat().st_size})
            live_inputs.append((src, dest, sha(dest)))
        baseline = inputs / "baseline/Localizable.xcstrings"
        baseline.parent.mkdir()
        baseline.write_bytes(args.baseline_catalog.read_bytes())
        live_inputs.append((args.baseline_catalog, baseline, sha(baseline)))
        manifest.append({"path": "baseline/Localizable.xcstrings", "sha256": sha(baseline),
                         "bytes": baseline.stat().st_size})
        (output / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")

        prior = output / "prior-proof"
        prior.mkdir()
        for name in ["RESULT.json", "INPUTS.json", "RESOURCES.json"]:
            src = args.prior_receipts / name
            dest = prior / name
            dest.write_bytes(src.read_bytes())
            live_inputs.append((src, dest, sha(dest)))
        (prior / "LAUNCH.json").write_bytes(args.prior_launch.read_bytes())
        live_inputs.append((args.prior_launch, prior / "LAUNCH.json", sha(prior / "LAUNCH.json")))
        prior_result = json.loads((prior / "RESULT.json").read_text())
        prior_inputs = {r["path"]: r for r in json.loads((prior / "INPUTS.json").read_text())}
        prior_resources = json.loads((prior / "RESOURCES.json").read_text())
        assert prior_result["passed"] == 20 and prior_result["failed"] == 0
        assert sha(baseline) == prior_inputs[str(module.CATALOG_PATH)]["sha256"]
        assert sha(args.swiftc) == json.loads((prior / "LAUNCH.json").read_text())["compilerSHA256"]
        unchanged = module.MODEL_PATHS + [module.VIEW_PATH, ORIGINAL_TEST_PATH]
        assert all(sha(inputs / path) == prior_inputs[str(path)]["sha256"] for path in unchanged)
        getter, line = module.original_getter((inputs / module.VIEW_PATH).read_text())
        assert getter == prior_result["getter"]["text"]
        harness = output / "SupportedLocaleProbe.swift"
        harness.write_text(HARNESS.replace("__ORIGINAL_GETTER__", getter))
        result["getter"] = {"line": line, "text": getter,
                            "sha256": hashlib.sha256(getter.encode()).hexdigest()}
        result["harnessSHA256"] = sha(harness)
        result["compilerSHA256"] = sha(args.swiftc)
        result["priorSourceInputsIdentical"] = [str(p) for p in unchanged]
        result["priorProofHashes"] = {p.name: sha(p) for p in prior.iterdir()}

        def run(name, command, timeout):
            start = time.time()
            r = subprocess.run(command, capture_output=True, text=True, timeout=timeout)
            (output / (name + ".stdout")).write_text(r.stdout)
            (output / (name + ".stderr")).write_text(r.stderr)
            result["commands"].append({"name": name, "command": command,
                                       "exit": r.returncode, "seconds": time.time() - start})
            return r

        version = run("swift-version", [str(args.swiftc), "--version"], 10)
        if version.returncode:
            raise RuntimeError("Version command failed")
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"],
                                      text=True).strip()
        result["sdk"] = sdk
        binary = output / "SupportedLocaleProbe"
        compile_command = [
            "/usr/bin/nice", "-n", "10", str(args.swiftc), "-parse-as-library",
            "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
            "-j", "1", "-sdk", sdk, "-target", "arm64-apple-macos15.0",
            "-module-cache-path", str(output / "module-cache"),
            *[str(inputs / path) for path in module.MODEL_PATHS], str(harness), "-o", str(binary)]
        compiled = run("compile", compile_command, 90)
        result["compileRC"] = compiled.returncode
        if compiled.returncode:
            final_rc = compiled.returncode
        else:
            result["binarySHA256"] = sha(binary)
            preserved = [r for r in prior_resources
                         if r["path"].startswith(("en.lproj/", "he.lproj/"))]
            assert len(preserved) == 4
            for phase, catalog in [("baseline", baseline), ("candidate", inputs / module.CATALOG_PATH)]:
                bundle = output / (phase + ".app")
                contents = bundle / "Contents"
                resources = contents / "Resources"
                executables = contents / "MacOS"
                resources.mkdir(parents=True)
                executables.mkdir()
                (contents / "Info.plist").write_bytes(plistlib.dumps({
                    "CFBundleIdentifier": "org.otz.palettecount.supported." + phase,
                    "CFBundleName": "SupportedLocaleProbe",
                    "CFBundleExecutable": "SupportedLocaleProbe",
                    "CFBundlePackageType": "APPL", "CFBundleDevelopmentRegion": "en"}))
                executable = executables / "SupportedLocaleProbe"
                shutil.copy2(binary, executable)
                assert sha(executable) == result["binarySHA256"]
                resource = run(phase + "-resources", [
                    "xcrun", "xcstringstool", "compile", str(catalog),
                    "--output-directory", str(resources)], 30)
                if resource.returncode:
                    raise RuntimeError(phase + " catalog compilation failed")
                resources_manifest = [{
                    "path": str(p.relative_to(resources)), "bytes": p.stat().st_size,
                    "sha256": sha(p)} for p in sorted(resources.rglob("*")) if p.is_file()]
                (output / (phase + "-RESOURCES.json")).write_text(
                    json.dumps(resources_manifest, indent=2) + "\n")
                phase_preserved = [r for r in resources_manifest
                                   if r["path"].startswith(("en.lproj/", "he.lproj/"))]
                assert phase_preserved == preserved
                phase_result = {"resourceCompileRC": 0, "binarySHA256": sha(executable),
                                "enHeResourceHashesMatchQualified20": True,
                                "passed": 0, "failed": 0, "languages": {}}
                for language, locale in [("ar", "ar_IL"), ("id", "id_ID")]:
                    r = run(phase + "-" + language, [
                        str(executable), "--fixture-language", language,
                        "-AppleLanguages", "(" + language + ")", "-AppleLocale", locale], 20)
                    actual = json.loads(r.stdout)
                    checks = actual["checks"]
                    assert len(checks) == 8 and len({c["name"] for c in checks}) == 8
                    passed = sum(c["passed"] is True for c in checks)
                    failed = len(checks) - passed
                    assert actual["passed"] == passed and actual["failed"] == failed
                    assert r.returncode == (1 if failed else 0)
                    assert all(c["passed"] for c in checks if c["name"].startswith("bundle."))
                    assert actual["actualLocaleIdentifier"] == locale
                    phase_result["languages"][language] = {
                        "runtimeRC": r.returncode, "passed": passed, "failed": failed,
                        "actualLocaleIdentifier": actual["actualLocaleIdentifier"],
                        "preferredLocalizations": actual["preferredLocalizations"],
                        "failedChecks": [c["name"] for c in checks if not c["passed"]]}
                    phase_result["passed"] += passed
                    phase_result["failed"] += failed
                result["phases"][phase] = phase_result
            final_rc = 0 if result["phases"]["candidate"]["failed"] == 0 else 1
            result["baselineFailureRetained"] = result["phases"]["baseline"]["failed"] > 0
        result["allLiveAndSnapshotInputsUnchanged"] = all(
            sha(src) == expected and sha(snapshot) == expected
            for src, snapshot, expected in live_inputs)
        if not result["allLiveAndSnapshotInputsUnchanged"]:
            final_rc = 2
    except Exception as error:
        result["exception"] = repr(error)
        final_rc = 2
    finally:
        result["durationSeconds"] = time.time() - result["startedAtUnix"]
        result["harnessRC"] = final_rc
        (output / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps({k: v for k, v in result.items() if k not in ("getter", "commands")},
                         ensure_ascii=False))
    return final_rc

if __name__ == "__main__":
    sys.exit(main())
