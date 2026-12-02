#!/usr/bin/env python3
"""Exact-method controls for new original receiver hooks, with disclosed fixtures.

This is source-level portable testing, not a UIKit or App simulation. Each
inserted production method is verbatim, hashed, and tied to the immutable input
packet. Collaborator types in the adjacent template are explicit test fixtures.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import time

BASE = "4e7262920401d3cc8766b116f854404f45bf0f63"
SWIFT = pathlib.Path("/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swift")
INTEGRATION = "Source/ChavrusaText/UIRoutingHost/Integration/"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def dump(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def method(text, marker):
    assert text.count(marker) == 1, (marker, text.count(marker))
    start = text.index(marker)
    end = text.index("\n    }\n", start) + len("\n    }\n")
    return text[start:end]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--attempt", required=True)
    parser.add_argument("--filter", default="OriginalLeafBoundaryTests")
    parser.add_argument("--packet", default="source-candidate-06")
    parser.add_argument("--packet-sha", default="bc7530589a62e3c302f659c591f30a2a335d25e1bcd5aeb9a02129e03da10570")
    args = parser.parse_args()
    assert re.fullmatch(r"attempt-[0-9]{2}-[a-z0-9-]+", args.attempt)
    own = pathlib.Path(__file__).resolve().parent
    root = own.parents[2]
    evidence = root / "build/artifacts/public-invocation-fence-20261202"
    attempt = evidence / args.attempt
    attempt.mkdir(exist_ok=False)
    git = lambda *a: subprocess.check_output(["git", "-C", str(root), *a])
    assert git("rev-parse", "HEAD").decode().strip() == BASE
    packet_raw = (evidence / args.packet / "SOURCE.json").read_bytes()
    assert sha(packet_raw) == args.packet_sha
    packet = json.loads(packet_raw)
    expected = {v["path"]: v for v in packet["files"]}
    assert sorted(git("diff", "--name-only", "--", "Source").decode().splitlines()) == sorted(expected)
    for path, v in expected.items():
        assert sha((root / path).read_bytes()) == v["sha256"], path
    assert git("diff", "--check") == b""
    manifest = {"base": BASE, "source_packet_sha256": args.packet_sha,
                "source_files": packet["files"], "modules": [], "extractions": [],
                "scope": "verbatim original receiver methods and genuine original one-way source latches; synthetic collaborator/attachment/field fixtures; no UIKit/App/native/provider acceptance"}
    module_paths = ["Source/Otzaria/Actions", "Source/Otzaria/UIRouting", "Source/ChavrusaText/UIRoutingHost"]
    for path in git("ls-files", *module_paths).decode().splitlines():
        if "/Sources/" not in path and not path.endswith("/Package.swift"):
            continue
        actual, original = (root / path).read_bytes(), git("show", f"{BASE}:{path}")
        if path in expected:
            assert sha(actual) == expected[path]["sha256"]
        else:
            assert actual == original, path
        manifest["modules"].append({"path": path, "sha256": sha(actual), "original_sha256": sha(original)})
    template = (own / "LeafBoundaryControlsV5.swift.in").read_bytes()
    generated = template.decode()
    groups = {
        "PHONE": "MaktabahNativePhoneTOCPresentation.swift",
        "SEARCH": "MaktabahNativeSearchEntry.swift",
        "SAVED": "MaktabahNativeSavedResultsBinding.swift",
        "ANNOTATION": "MaktabahNativeAnnotationEditorControls.swift",
        "QUERY": "MaktabahNativeTOCQueryFocusBinding.swift",
        "WORKSPACE": "MaktabahNativeWorkspacePresentationBinding.swift",
        "SEFARIA": "MaktabahNativeSefariaSurfaceBinding.swift",
    }
    selections = {}
    for label, name in groups.items():
        selections[label + "_BIND"] = (name, "    func bindOriginalEffect(requestID: UUID,")
        selections[label + "_BEFORE"] = (name, "    private func beforeOriginalEffect(_ value: Pending) throws {")
    selections.update({
        "FIELD_REVEAL_DEFAULT": ("MaktabahNativeTOCQueryField.swift", "    func reveal(requestID: UUID, validate: @MainActor () throws -> Void) throws"),
        "FIELD_REVEAL_BOUNDARY": ("MaktabahNativeTOCQueryField.swift", "    func reveal(requestID: UUID, beforeOriginalEffect: (@MainActor () throws -> Void)?,"),
        "FIELD_RELEASE": ("MaktabahNativeTOCQueryField.swift", "    func releaseFocus(requestID: UUID) {"),
        "PARENT_DEFAULT": ("MaktabahNativeTOCQueryParentPublication.swift", "    func willCall(_ step: Step) throws {"),
        "PARENT_BOUNDARY": ("MaktabahNativeTOCQueryParentPublication.swift", "    func willCall(_ step: Step, beforeOriginalEffect: (@MainActor () throws -> Void)?) throws {"),
    })
    for label, (name, marker) in selections.items():
        path = INTEGRATION + name
        body = method((root / path).read_text(), marker)
        assert generated.count("@@" + label + "@@") == 1
        generated = generated.replace("@@" + label + "@@", body)
        manifest["extractions"].append({"label": label, "path": path, "source_sha256": sha((root / path).read_bytes()),
                                        "method_bytes": len(body.encode()), "method_sha256": sha(body.encode())})
    toc_path = INTEGRATION + "MaktabahNativeTOCComponents.swift"
    old_toc = git("show", f"{BASE}:{toc_path}").decode()
    new_toc = (root / toc_path).read_text()
    old_capture = method(old_toc, "    static func captureOriginalSource(_ anchor: Anchor, manager: iOSNavigationManager) throws")
    new_capture = method(new_toc, "    static func captureOriginalSourceWithClaimObservation(_ anchor: Anchor, manager: iOSNavigationManager) throws")
    normalized = new_capture.replace("captureOriginalSourceWithClaimObservation", "captureOriginalSource").replace("-> (validate: @MainActor () throws -> Void, claimObservation: NativeComponentSourceObservation)", "-> @MainActor () throws -> Void").replace("let validate: @MainActor () throws -> Void = { [weak manager, weak reader, weak model] in", "return { [weak manager, weak reader, weak model] in").replace("        return (validate, observation.retainedClaimObservation)\n", "")
    assert normalized == old_capture
    for name, literal in [
        ("MaktabahNativePhoneTOCPresentation.swift", "finalEffectObservations: [observation.retainedClaimObservation, readerSourceCapture.claimObservation]"),
        ("MaktabahNativeSearchEntry.swift", "finalEffectObservations: [observation.retainedClaimObservation, zayitInput]"),
        ("MaktabahNativeSavedResultsBinding.swift", "finalEffectObservations: [observation.retainedClaimObservation]"),
    ]:
        assert (root / (INTEGRATION + name)).read_text().count(literal) == 1
    manifest["same_capture_proof"] = {"old_toc_method_sha256": sha(old_capture.encode()), "new_toc_method_sha256": sha(new_capture.encode()), "normalized_exact": True, "source_latch_initializers": "one exact original capture each, no new latch or snapshot"}
    assert not re.search(r"@@[A-Z_]+@@", generated)
    # Preserve literal call-site evidence separately from executed method tests.
    # Presence alone is not semantic proof of callback/effect ordering.
    placements = {
        "MaktabahNativePhoneTOCPresentation.swift": ["try beforeOriginalEffect(value)", "try registration.present()"],
        "MaktabahNativeSavedResultsBinding.swift": ["try beforeOriginalEffect(value)", "let permit = Publication(pending: value, field: field, token: token)"],
        "MaktabahNativeAnnotationEditorControls.swift": ["try beforeOriginalEffect(value)", "source.scrolled = true\n                scroll(anchor)"],
        "MaktabahNativeSearchEntry.swift": ["try beforeOriginalEffect(value)", "field.isFirstResponder || field.becomeFirstResponder()"],
    }
    manifest["literal_presence_checks"] = []
    for name, needles in placements.items():
        text = (root / (INTEGRATION + name)).read_text()
        assert all(n in text for n in needles)
        manifest["literal_presence_checks"].append({"path": INTEGRATION + name, "checked_literals": needles})
    manifest["template_sha256"] = sha(template)
    manifest["runner_sha256"] = sha(pathlib.Path(__file__).read_bytes())
    manifest["generated_sha256"] = sha(generated.encode())
    (attempt / "exact-method-controls.swift").write_text(generated)
    (attempt / "template.swift.in").write_bytes(template)
    dump(attempt / "INPUTS.json", manifest)
    package = evidence / "control-workspace"
    testdir = package / "Tests/PublicInvocationBoundaryControlsTests"
    assert testdir.is_dir() and (package / "Package.swift").is_file()
    (testdir / "Controls.swift").write_text(generated)
    env = dict(os.environ, PATH=str(SWIFT.parent) + ":" + os.environ.get("PATH", ""))
    toolchain = subprocess.check_output([str(SWIFT), "--version"], env=env).decode()
    assert "6.4.3" in toolchain and "x86_64" in toolchain
    (attempt / "toolchain.txt").write_text(toolchain)
    command = [str(SWIFT), "test", "--package-path", str(package), "--scratch-path", str(evidence / "swift-build"),
               "--jobs", "2", "--filter", args.filter, "-Xswiftc", "-DORIGINAL_PUBLIC_EFFECT_BOUNDARY"]
    if "captureSourceWithObservations:" in (root / "Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeComponentRevealOwner.swift").read_text():
        command += ["-Xswiftc", "-DORIGINAL_COMPONENT_SOURCE_OBSERVATIONS"]
    started = {"started_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "pid": os.getpid(),
               "command": command, "inputs_sha256": sha((attempt / "INPUTS.json").read_bytes())}
    dump(attempt / "STARTED.json", started)
    start = time.time()
    with (attempt / "swift-test.log").open("wb") as stream:
        try:
            done = subprocess.run(command, cwd=root, env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=180)
            code, timeout = done.returncode, False
        except subprocess.TimeoutExpired:
            code, timeout = 124, True
    raw = (attempt / "swift-test.log").read_bytes()
    cases = re.findall(r"Test Case '([^']+)' (passed|failed)", raw.decode(errors="replace"))
    result = {**started, "ended_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
              "exit": code, "timed_out": timeout, "seconds": time.time() - start,
              "log_bytes": len(raw), "log_sha256": sha(raw), "scope": manifest["scope"],
              "cases": [{"name": name, "status": status} for name, status in cases],
              "passed": sum(s == "passed" for _, s in cases), "failed": sum(s == "failed" for _, s in cases),
              "status": "PASS" if code == 0 and cases else "FAIL_RETAINED",
              "native": "NOT_RUN", "App": "NOT_BUILT", "provider": "NOT_RUN"}
    dump(attempt / "RESULT.json", result)
    print(json.dumps(result), flush=True)
    return code


if __name__ == "__main__":
    sys.exit(main())
