#!/usr/bin/env python3
"""Execute new consumer controls against retained exact original producer source.

No prior 39 producer assertions run. Original Core policy, native UI/directory,
SDK parser/provider, persistence and Apple type checking remain outside scope.
The explicit fixture drives exact extracted consumer declarations and the
original producer, note binding/editor owner and workspace setter.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import re
import subprocess
import time

PRODUCER = "3fe336115a244ce8a3e7ade1510f94a35de6f248"
HANDOFF = "9c8448add1c5aedda55ad0f637c4f0a2a4244f40"
BASE = "60a4abac0ffe27cba45ad45ab139e6869f2afa76"
PREFIX_SHA = "a33e3d35bbf9f1db2f78f1008aab6810b188b2757a8bad6e1d6d6df638b9d8a4"
SESSION = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift"
COMPOSITION = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift"
OWNER = "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatOwner.swift"
CHAT = "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift"
VIEW = "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift"
ACTION = "Source/Otzaria/Actions/Sources/OtzariaActionCore/"


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def block(text, marker):
    if text.count(marker) != 1:
        raise ValueError("Require one exact declaration: " + marker)
    start = text.index(marker)
    cursor = text.index("{", start) + 1
    depth = 1
    while depth:
        depth += (text[cursor] == "{") - (text[cursor] == "}")
        cursor += 1
    return text[start:cursor]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--source", type=Path, required=True)
    p.add_argument("--producer-unit", type=Path, required=True)
    p.add_argument("--artifacts", type=Path, required=True)
    p.add_argument("--swiftc", type=Path, required=True)
    args = p.parse_args()
    source, out = args.source.resolve(), args.artifacts.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        raise SystemExit("Retain prior attempt; choose a new empty artifact directory")
    original = out / "original-inputs"
    original.mkdir()
    report = {"startedUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "status": "RUNNING", "nativePasses": 0, "providerRequests": 0,
        "sourceRoot": str(source), "producerCommit": PRODUCER,
        "productionInputs": {}, "extractions": {}, "staticChecks": {}}

    def git(*argv):
        return subprocess.check_output(["git", "-C", str(source), *argv])

    def save():
        (out / "RESULT.json").write_text(json.dumps(report, indent=2) + "\n")

    raw_inputs = {}

    def read(path, ref=None):
        if ref:
            raw = git("show", ref + ":" + path)
            origin = ref
        elif (source / path).is_file():
            raw = (source / path).read_bytes()
            origin = "worktree"
        else:
            if git("ls-files", "-t", "--", path).decode() != "S " + path + "\n":
                raise RuntimeError("Not a verified sparse omission: " + path)
            raw, origin = git("show", "HEAD:" + path), "sparse HEAD"
        raw_inputs[path] = (raw, origin)
        report["productionInputs"][path] = {"sha256": sha(raw), "bytes": len(raw), "origin": origin}
        retained = original / path
        retained.parent.mkdir(parents=True, exist_ok=True)
        retained.write_bytes(raw)
        return raw.decode()

    report["sourceHead"] = git("rev-parse", "HEAD").decode().strip()
    if report["sourceHead"] != BASE:
        raise RuntimeError("This source tranche must be reviewed against the exact base")
    receipt_path = "docs/hq-integration/20261201-pro01-hanlin-note-producer/v4-attempt-01-RESULT.json"
    receipt_raw = git("show", HANDOFF + ":" + receipt_path)
    (out / "original-producer-RESULT.json").write_bytes(receipt_raw)
    receipt = json.loads(receipt_raw)
    report["producerReceiptSHA256"] = sha(receipt_raw)
    for path, expected in receipt["source_inputs"].items():
        read(path, PRODUCER if path == SESSION else None)
        if report["productionInputs"][path]["sha256"] != expected["sha256"]:
            raise RuntimeError("Current dependency differs from original producer receipt: " + path)
    producer_unit = args.producer_unit.read_bytes()
    if sha(producer_unit) != PREFIX_SHA or receipt["generated_unit_sha256"] != PREFIX_SHA:
        raise RuntimeError("Original producer unit differs")
    (out / "retained-original-producer-unit.swift").write_bytes(producer_unit)
    prefix = producer_unit.decode().split("@main @MainActor struct HanlinNoteDraftSelectionControls", 1)
    if len(prefix) != 2:
        raise RuntimeError("Original producer assertion entry point not found exactly")
    report["producerPrefixSHA256"] = sha(prefix[0].encode())
    # The new exact releaseNoteDraft cleanup uses two native boundary shapes
    # that the producer-only fixture did not need. Production bodies stay exact.
    compiled_prefix = prefix[0]
    prefix_boundary_changes = [
        ("struct UIDestinationID { let rawValue: String }",
         "struct UIDestinationID: Hashable { let rawValue: String; init?(rawValue: String) { self.rawValue = rawValue } }"),
        ("@MainActor @Observable final class SceneBoundary {\n    var mounted = true",
         "@MainActor @Observable final class SceneBoundary {\n    @ObservationIgnored var visibilityChecks: [UIDestinationID: Int] = [:]\n    var mounted = true"),
    ]
    for before, after in prefix_boundary_changes:
        if compiled_prefix.count(before) != 1:
            raise RuntimeError("Require one explicit boundary declaration")
        compiled_prefix = compiled_prefix.replace(before, after)
    report["explicitProducerFixtureBoundaryChanges"] = [{"before": a, "after": b} for a, b in prefix_boundary_changes]
    report["compiledProducerPrefixSHA256"] = sha(compiled_prefix.encode())
    texts = {path: read(path) for path in [COMPOSITION, OWNER, CHAT, VIEW]}
    texts[SESSION] = raw_inputs[SESSION][0].decode()

    def extract(path, marker):
        value = block(texts[path], marker)
        report["extractions"][marker] = {"source": path, "bytes": len(value.encode()), "sha256": sha(value.encode())}
        return value

    fixture_path = Path(__file__).with_name("ConsumerBoundaries.swift")
    fixture_raw = fixture_path.read_bytes()
    fixture = fixture_raw.decode()
    report["fixtureSHA256"] = sha(fixture_raw)
    report["driverSHA256"] = sha(Path(__file__).read_bytes())
    (out / "ConsumerBoundaries.swift").write_bytes(fixture_raw)
    (out / "run_controls.py").write_bytes(Path(__file__).read_bytes())
    markers = {
        "// ORIGINAL_RELEASE_NOTE": (SESSION, "    func releaseNoteDraft("),
        "// ORIGINAL_SOURCE_OBSERVATION": (COMPOSITION, "    fileprivate struct HanlinSourceObservation:"),
        "// ORIGINAL_NOTE_INVOCATION": (COMPOSITION, "    private final class NoteDraftInvocation"),
        "// ORIGINAL_CONTEXT": (COMPOSITION, "    private func context("),
        "// ORIGINAL_DEADLINE": (COMPOSITION, "    private func deadline()"),
        "// ORIGINAL_ISSUE": (COMPOSITION, "    private func issue("),
        "// ORIGINAL_FINISH": (COMPOSITION, "    private func finish("),
        "// ORIGINAL_VALIDATE_HOST": (COMPOSITION, "    func validateHanlinHostSession("),
        "// ORIGINAL_CLOSE_HOST": (COMPOSITION, "    func closeHanlinHostSession("),
        "// ORIGINAL_CAPTURE_CONTINUATION": (COMPOSITION, "    func captureHanlinNoteDraftContinuation("),
        "// ORIGINAL_PUBLIC_PREPARE": (COMPOSITION, "    func prepareNoteDraft(locator:"),
        "// ORIGINAL_PRIVATE_PREPARE": (COMPOSITION, "    private func prepareNoteDraft(locator:"),
        "// ORIGINAL_PREPARE_SINK": (COMPOSITION, "    private func prepareNoteDraft(_ draft:"),
        "// ORIGINAL_OWNER_VALIDATE": (OWNER, "    private func validate("),
        "// ORIGINAL_OWNER_QUEUE": (OWNER, "    private func queueNoteDraft("),
        "// ORIGINAL_OWNER_CLOSE": (OWNER, "    func requestClose("),
        "// ORIGINAL_OWNER_DISMISS": (OWNER, "    func didDismiss("),
        "// ORIGINAL_OWNER_RETIRE": (OWNER, "    func retire()"),
        "// ORIGINAL_MESSAGE_TEXT": (CHAT, "    private func noteDraftText("),
        "// ORIGINAL_MESSAGE_PREDICATE": (CHAT, "    func canPrepareNoteDraft("),
        "// ORIGINAL_MESSAGE_REQUEST": (CHAT, "    func requestNoteDraft("),
    }
    for placeholder, (path, marker) in markers.items():
        if fixture.count(placeholder) != 1:
            raise RuntimeError("Ambiguous insertion: " + placeholder)
        fixture = fixture.replace(placeholder, extract(path, marker))
    alias_start = texts[COMPOSITION].index("    private typealias HanlinNoteDraftPreparation = (")
    alias_end = texts[COMPOSITION].index("\n    )", alias_start) + len("\n    )")
    alias = texts[COMPOSITION][alias_start:alias_end]
    report["extractions"]["HanlinNoteDraftPreparation"] = {"source": COMPOSITION, "bytes": len(alias.encode()), "sha256": sha(alias.encode())}
    fixture = fixture.replace("// ORIGINAL_PREPARATION_ALIAS", alias)
    request = raw_inputs[ACTION + "Contracts/ActionRequest.swift"][0].decode()
    contracts = request[request.index("public enum ActionPresentation:"):]
    ports = raw_inputs[ACTION + "Ports/ActionPorts.swift"][0].decode()
    for marker in ["public struct ActionBackendSnapshot:", "public struct ActionPortInvocation:"]:
        value = block(ports, marker)
        report["extractions"][marker] = {"source": ACTION + "Ports/ActionPorts.swift", "bytes": len(value.encode()), "sha256": sha(value.encode())}
        contracts += "\n" + value
    unit = out / "ExactHanlinNoteConsumer.swift"
    unit.write_text(compiled_prefix + "\n" + contracts + "\n" + fixture)
    report["generatedUnitSHA256"] = sha(unit.read_bytes())
    expected = re.findall(r'await check\("([^\"]+)"', fixture_raw.decode())
    if len(set(expected)) != len(expected) or not expected:
        raise RuntimeError("Distinct expected controls required")
    report["expected"] = expected
    sink = extract(COMPOSITION, "    private func prepareNoteDraft(_ draft:")
    between = sink.split("try pending.hanlinPreparation?.handOff()", 1)[1].split("let retained =", 1)[0]
    report["staticChecks"] = {
        "handoffImmediatelyBeforeRetainNoAwait": between.strip() == "",
        "originalCompletionUsesRetainedBinding": "try entry.session.validateNoteDraftCompletion(bound, route: receipt.route)" in texts[COMPOSITION]
            and "try entry.session.validateNoteDraftCompletion(bound, route: native.route)" in texts[COMPOSITION],
        "completedMessageAdmittedAfterEOFAndOriginalSDKAdmissions": texts[CHAT].index("self.completedNoteMessages.insert(answerID)")
            > texts[CHAT].index("try self.admitConversationControls(messageID: answerID"),
        "failedMessageAndRevocationRemoveAdmission": "self.completedNoteMessages.remove(answerID)" in texts[CHAT]
            and "completedNoteMessages.removeAll()" in texts[CHAT],
        "nativeButtonCallsExactPart": "session.requestNoteDraft(messageID: message.id, partID: part.id)" in texts[VIEW],
        "modelActionRemainsDenied": "case \"notes.prepareDraft\"" not in texts[CHAT],
        "noSaveInConsumerPaths": all("saveDraft(" not in v and "saveAnnotation(" not in v for v in [sink, extract(COMPOSITION, "    func captureHanlinNoteDraftContinuation(")]),
    }
    if not all(report["staticChecks"].values()):
        report["status"] = "FAIL_STATIC"
        save()
        return 1
    command = [str(args.swiftc), "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library", str(unit), "-o", str(out / "HanlinNoteConsumerControls")]
    report["command"] = command
    report["compiler"] = subprocess.check_output([str(args.swiftc), "--version"], text=True).strip()
    report["boundary"] = "Exact consumer methods + exact original producer/binding/editor owner/workspace setter. Synthetic Core, native route/directory/visibility, observable host/mapping inputs and SDK part/parser shapes. No native app/provider/storage/Core-policy acceptance; old producer39 assertions excluded."
    save()
    start = time.monotonic()
    with (out / "compile.log").open("w") as log:
        child = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT)
        report["compilerPID"] = child.pid
        save()
        try:
            report["compileExit"] = child.wait(timeout=90)
        except subprocess.TimeoutExpired:
            child.kill(); child.wait(); report["compileExit"] = 124
    report["compileSeconds"] = round(time.monotonic() - start, 3)
    compile_text = (out / "compile.log").read_text()
    report["compilerWarnings"] = compile_text.count("warning:")
    test_text = ""
    if report["compileExit"] == 0:
        start = time.monotonic()
        test = subprocess.run([str(out / "HanlinNoteConsumerControls")], capture_output=True, text=True, timeout=30)
        test_text = test.stdout + test.stderr
        (out / "tests.log").write_text(test_text)
        report["testExit"] = test.returncode
        report["testSeconds"] = round(time.monotonic() - start, 3)
    report["executed"] = re.findall(r"^(?:PASS|FAIL) (\S+)", test_text, re.M)
    report["passed"] = re.findall(r"^PASS (\S+)$", test_text, re.M)
    report["failed"] = re.findall(r"^FAIL (\S+)", test_text, re.M)
    unchanged = True
    for path, (raw, origin) in raw_inputs.items():
        current = ((source / path).read_bytes() if origin == "worktree" else git("show", ("HEAD" if origin == "sparse HEAD" else origin) + ":" + path))
        unchanged = unchanged and current == raw
    report["sourceInputsUnchanged"] = unchanged
    report["status"] = "PASS_SOURCE_CONSUMER_ONLY" if report["compileExit"] == 0 and report.get("testExit") == 0 and report["executed"] == expected and not report["failed"] and unchanged else "FAIL"
    report["finishedUTC"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    save()
    print(json.dumps({key: report[key] for key in ["status", "compileExit", "compilerWarnings", "executed", "passed", "failed", "sourceInputsUnchanged"]}))
    return 0 if report["status"] == "PASS_SOURCE_CONSUMER_ONLY" else 1


if __name__ == "__main__":
    raise SystemExit(main())
