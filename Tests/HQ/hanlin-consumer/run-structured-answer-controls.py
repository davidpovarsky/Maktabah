#!/usr/bin/env python3
"""Focused original-data and real app persistence/input controls.

Three complete original SDK contract modules and the exact original ChatMessage
declaration are compiled. No AgentSession, provider, A2UI processor/renderer,
UIKit host, or complete SDK/app acceptance is replaced by this boundary.
"""
from pathlib import Path
import argparse, hashlib, io, json, os, re, signal, subprocess, tarfile, time

SDK = "50b69740252c519d46a46ec0e766b17cf25c8064"
BASE = "7e9909992589ce51a06dc3937a110fb9235f3a84"
PACKET = "047d3f1bb75256321bd3ddca2de8de19524dee3d3003424c518526224f632de0"
MANIFEST = "85f549ecc3f6863feb45ecc59361aaadafe936d313c4bb71b4e9c7d67ad589de"
SESSION = "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift"
REPLAY = "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinStructuredReplay.swift"
STORE = "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinConversationStore.swift"
TEST = "Tests/HQ/hanlin-consumer/OtzariaHanlinStructuredAnswerTests.swift"
LIFETIME = "6189f25bfe469d615d3ac1f0d9863e49e1bd27c890baa57e174931b5d7e302e4"
LIFETIME_FILE = "docs/hq-integration/20261207-hanlin-structured-answers/ORIGINAL-LIFETIME-CONTRACTS.json"
BOUNDARY = ("Whole original app persistence owner, exact complete stateless input projector and host lifetime admission; original ContentLimits declaration; "
            "actual original SDK contracts/data only. No original Session execution, model provider, "
            "A2UI processor/renderer, iOS UI, full app, SDK Release or signing acceptance.")

def digest(raw): return hashlib.sha256(raw).hexdigest()
def save(path, value): path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")

def projector(text):
    start = text.index("struct OtzariaHanlinConversationInteractionSource:")
    end = text.index("\n/// The original SDK requires", start)
    result = text[start:end].rstrip()
    assert result.endswith("}") and result.count("func prepareInteraction(") == 1
    return result + "\n"

def lifetime_admission(text, *, separate_file=False):
    start = text.index("struct OtzariaHanlinStructuredPresentationAdmission {")
    if separate_file:
        end = text.rindex("\n#endif")
    else:
        end = text.index("\n/// Scene-owned presentation state", start)
    result = text[start:end].rstrip()
    assert result.endswith("}") and result.count("func observeOriginalRun(") == 1
    return result + "\n"

def prepare(repo, packet, output):
    assert not output.exists(), "Preserve every prior attempt."
    raw = packet.read_bytes(); assert digest(raw) == PACKET
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as archive:
        members = archive.getmembers()
        assert all(m.isfile() and not Path(m.name).is_absolute() and ".." not in Path(m.name).parts for m in members)
        assert len(members) == len({m.name for m in members})
        files = {m.name: archive.extractfile(m).read() for m in members}
    assert digest(files["MANIFEST.json"]) == MANIFEST
    manifest = json.loads(files["MANIFEST.json"])
    assert manifest["sdk_revision"] == SDK
    for name, binding in manifest["files"].items():
        assert len(files[name]) == binding["bytes"] and digest(files[name]) == binding["sha256"]
    lifetime_raw = (repo / LIFETIME_FILE).read_bytes(); assert digest(lifetime_raw) == LIFETIME
    lifetime = json.loads(lifetime_raw); assert lifetime["sdk_revision"] == SDK
    for path, row in lifetime["files"].items():
        value = row["text"].encode()
        assert len(value) == row["bytes"] and digest(value) == row["sha256"]
        assert hashlib.sha1(("blob %d\0" % len(value)).encode() + value).hexdigest() == row["git_blob"]
        assert row["revision"] == SDK and row["original_path"] == path
    output.mkdir(parents=True)
    package = output / "package"; inputs = {}
    def put(name, value, origin):
        path = package / name; path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(value)
        inputs[name] = {"bytes": len(value), "sha256": digest(value), "origin": origin}

    prefixes = {
        "HanlinPlatformContracts": "Packages/HanlinPlatform/Sources/HanlinPlatformContracts",
        "HanlinHostContracts": "Packages/HanlinAgentSDK/Sources/HanlinHostContracts",
        "HanlinPresentationKit": "Packages/HanlinPresentationSDK/Sources/HanlinPresentationKit",
    }
    for module, prefix in prefixes.items():
        names = sorted(n for n in files if n.startswith("sdk/" + prefix + "/"))
        assert names
        for name in names:
            relative = name[len("sdk/" + prefix + "/"):]
            put("Sources/" + module + "/" + relative, files[name], manifest["files"][name])
    message = "sdk/Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinChatMessage.swift"
    put("Sources/HanlinChatCore/HanlinChatMessage.swift", files[message],
        {**manifest["files"][message], "scope": "Exact ChatMessage data declaration only; no engine or Session."})
    current = (repo / SESSION).read_bytes()
    baseline = subprocess.check_output(["git", "show", BASE + ":" + SESSION], cwd=repo)
    for module, source, origin in [
        ("OtzariaStructuredAnswerBoundary", current, {"path": SESSION, "sha256": digest(current)}),
        ("OriginalStructuredInteractionBoundary", baseline, {"revision": BASE, "path": SESSION, "sha256": digest(baseline)}),
    ]:
        value = ("import Foundation\nimport HanlinHostContracts\nimport HanlinPlatformContracts\n\n"
                 + projector(source.decode())).encode()
        put("Sources/" + module + "/ActualInteractionSource.swift", value,
            {**origin, "extraction": "Complete original stateless struct up to the next unchanged declaration."})
    limits_path = "Packages/HanlinPresentationSDK/Sources/HanlinA2UI/A2UI/HanlinA2UIContentLimits.swift"
    limits = lifetime["files"][limits_path]
    put("Sources/OtzariaStructuredAnswerBoundary/OriginalHanlinA2UIContentLimits.swift", limits["text"].encode(),
        {k: v for k, v in limits.items() if k != "text"})
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip()
    replay_tracked = bool(subprocess.check_output(["git", "ls-tree", "--name-only", head, "--", REPLAY], cwd=repo).strip())
    replay_path = REPLAY if replay_tracked else SESSION
    replay = current
    if replay_tracked:
        replay = subprocess.check_output(["git", "show", head + ":" + REPLAY], cwd=repo)
        assert replay == (repo / REPLAY).read_bytes()
    put("Sources/OtzariaStructuredAnswerBoundary/ActualStructuredAdmission.swift",
        ("import Foundation\n\n" + lifetime_admission(replay.decode(), separate_file=replay_tracked)).encode(),
        {"path": replay_path, "sha256": digest(replay), "extraction": "Whole host admission struct only; no original consumer replacement."})
    put("Sources/OtzariaStructuredAnswerBoundary/OtzariaHanlinConversationStore.swift", (repo / STORE).read_bytes(),
        {"path": STORE, "scope": "Whole unmodified candidate file."})
    test = (repo / TEST).read_bytes()
    put("Tests/OtzariaHanlinStructuredAnswerTests/StructuredAnswerTests.swift", test, {"path": TEST})
    package_manifest = """// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "OtzariaStructuredAnswerCheck", platforms: [.macOS(.v26)], targets: [
    .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
    .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
    .target(name: "HanlinPresentationKit", dependencies: ["HanlinPlatformContracts"]),
    .target(name: "HanlinChatCore"),
    .target(name: "OriginalStructuredInteractionBoundary", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts"]),
    .target(name: "OtzariaStructuredAnswerBoundary", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts", "HanlinPresentationKit", "HanlinChatCore"]),
    .testTarget(name: "OtzariaHanlinStructuredAnswerTests", dependencies: ["OriginalStructuredInteractionBoundary", "OtzariaStructuredAnswerBoundary", "HanlinHostContracts", "HanlinPlatformContracts", "HanlinPresentationKit", "HanlinChatCore"])
], swiftLanguageModes: [.v6])
"""
    put("Package.swift", package_manifest.encode(), {"scope": BOUNDARY})
    source = {"schema": "otzaria.structured-answer-focused-controls/1", "sdk_revision": SDK, "baseline": BASE,
        "candidate_head": head,
        "repository": str(repo), "packet_sha256": PACKET, "manifest_sha256": MANIFEST, "lifetime_sha256": LIFETIME,
        "session_sha256": digest(current), "store_sha256": digest((repo / STORE).read_bytes()),
        "test_sha256": digest(test), "inputs": inputs, "boundary": BOUNDARY,
        "expected_tests": sorted(set(re.findall(r"func (test[A-Za-z0-9_]+)\(", test.decode())))}
    assert len(source["expected_tests"]) == 25
    save(output / "SOURCE.json", source)
    save(output / "PREPARED.json", {"status": "PREPARED_NOT_EXECUTED", "source_sha256": digest((output / "SOURCE.json").read_bytes()),
                                  "files": len(inputs), "native_executed": False, "boundary": BOUNDARY})
    print(json.dumps({"status": "PREPARED_NOT_EXECUTED", "files": len(inputs), "tests": len(source["expected_tests"]),
                      "source_sha256": digest((output / "SOURCE.json").read_bytes())}))

def execute(output, swift, result):
    assert not result.exists(), "Preserve previous runtime proof."
    result.mkdir(parents=True)
    source_bytes = (output / "SOURCE.json").read_bytes(); source = json.loads(source_bytes)
    package = output / "package"
    def verify():
        actual = {"Package.swift"}
        for directory in ["Sources", "Tests"]:
            for path in (package / directory).rglob("*"):
                assert not path.is_symlink(), str(path)
                if path.is_file(): actual.add(path.relative_to(package).as_posix())
        assert actual == set(source["inputs"]), "Complete prepared declaration/resource closure changed."
        for path, row in source["inputs"].items():
            raw = (package / path).read_bytes()
            assert len(raw) == row["bytes"] and digest(raw) == row["sha256"], path
    verify()
    expected = source["expected_tests"]
    assert len(expected) == 25 and source["sdk_revision"] == SDK and source["lifetime_sha256"] == LIFETIME
    env = dict(os.environ)
    env["DEVELOPER_DIR"] = "/Applications/Xcode_27.2.app/Contents/Developer"
    env.pop("SDKROOT", None)
    env["TMPDIR"] = str(result / "tmp"); Path(env["TMPDIR"]).mkdir()
    env["CLANG_MODULE_CACHE_PATH"] = str(result / "clang-cache")
    command = [str(swift), "test", "--scratch-path", str(result / "scratch"), "-j", "1",
               "-Xswiftc", "-strict-concurrency=complete", "--filter", "OtzariaHanlinStructuredAnswerTests"]
    save(result / "COMMAND.json", {"argv": command, "cwd": str(package),
         "environment": {k: env[k] for k in ["DEVELOPER_DIR", "TMPDIR", "CLANG_MODULE_CACHE_PATH"]},
         "source_sha256": digest(source_bytes), "maximum_seconds": 600, "boundary": BOUNDARY})
    started = time.monotonic()
    with (result / "swift-test.log").open("xb") as log:
        child = subprocess.Popen(command, cwd=package, env=env, stdout=log, stderr=subprocess.STDOUT)
        try: code = child.wait(timeout=600)
        except subprocess.TimeoutExpired:
            child.terminate()
            try: child.wait(timeout=30)
            except subprocess.TimeoutExpired: child.kill(); child.wait()
            code = 124
    verify()
    raw = (result / "swift-test.log").read_bytes(); text = raw.decode(errors="replace")
    passed = sorted(name for name in expected if any("Test Case " in line and "passed" in line
        and re.search(r"\b" + re.escape(name) + r"\b", line) for line in text.splitlines()))
    aggregate = "Executed 25 tests, with 0 failures (0 unexpected)" in text
    valid = code == 0 and passed == expected and aggregate
    value = {"status": "PASS" if valid else "FAIL", "exit_code": code, "elapsed_seconds": time.monotonic()-started,
        "expected_tests": expected, "passed_tests": passed, "aggregate_zero_failures": aggregate,
        "log_bytes": len(raw), "log_sha256": digest(raw), "source_sha256": digest(source_bytes),
        "candidate_head": source["candidate_head"], "sdk_revision": SDK,
        "warning_lines": [line for line in text.splitlines() if "warning:" in line], "boundary": BOUNDARY}
    save(result / "RESULT.json", value); print(json.dumps(value))
    return 0 if valid else 1

if __name__ == "__main__":
    p = argparse.ArgumentParser(); p.add_argument("mode", choices=["prepare", "execute"])
    p.add_argument("--repo", type=Path); p.add_argument("--contracts", type=Path)
    p.add_argument("--prepared", type=Path, required=True); p.add_argument("--result", type=Path)
    p.add_argument("--swift", type=Path)
    a = p.parse_args()
    if a.mode == "prepare": prepare(a.repo.resolve(strict=True), a.contracts.resolve(strict=True), a.prepared)
    else:
        # Swift dispatches package commands by the invoked executable name.
        # Resolving the swift symlink changes argv[0] to swift-frontend.
        assert a.swift is not None and a.swift.is_file(), "Swift driver must exist."
        swift_driver = Path(os.path.abspath(os.fspath(a.swift)))
        raise SystemExit(execute(a.prepared.resolve(strict=True), swift_driver, a.result))
