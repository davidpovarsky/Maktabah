#!/usr/bin/env python3
"""Exact transient Study lifetime comparison; Foundation component proof only."""
from __future__ import annotations
import argparse
import datetime
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
BASE = "2b12e74c0886ec939f812652ec38699ed3a73004"
SUBJECT = "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotatedText.swift"
BASELINE_SHA = "cef3a7ea5b4b252c6634ed0f132cdda58cb543c1fca93a8c99ccfd7c17b84ceb"
PRODUCTION = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift",
    "Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift",
    "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift",
    "Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift",
]
REQUIRED_BASELINE_FAILURES = {
    "same_text_A_B_A_old_annotation_rejected",
    "same_text_A_B_A_old_selection_rejected",
    "coalesced_A_B_A_old_action_rejected",
    "inflight_old_annotation_rejected",
    "failed_load_old_annotation_rejected",
    "source_mode_complete_rejects_old_selection",
    "observed_readiness_failure_cannot_revive_action",
    "retired_instance_cannot_be_reactivated",
}

def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()

def write_json(path: Path, value) -> None:
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")

def exact_block(source: str, marker: str) -> str:
    assert source.count(marker) == 1, marker
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 1
    end = opening + 1
    while depth:
        if source[end] == "{": depth += 1
        elif source[end] == "}": depth -= 1
        end += 1
    return source[start:end] + "\n"

def envelope(source: str, variant: str) -> tuple[str, dict]:
    candidate = variant == "candidate"
    name = "CandidateEnvelope" if candidate else "OriginalEnvelope"
    markers = [
        "    @MainActor\n    private final class Lifetime",
        "    private func isCurrent(" if candidate else "    private var isCurrent:",
        "    private func requireCurrent(",
    ]
    if candidate: markers.append("    private func refreshLifetime()")
    exact = [exact_block(source, marker) for marker in markers]
    # Only this boundary carrier is synthesized; every tested production method
    # below is copied verbatim, including access level and original nested name.
    current = "parent.isCurrent(parent.lifetime)" if candidate else "parent.isCurrent"
    refresh = "parent.refreshLifetime()" if candidate else "parent.lifetime.activate(context: parent.context, reader: parent.reader)"
    capture = "let owner = parent.lifetime" if candidate else ""
    owned = "owner: owner, " if candidate else ""
    identity = "owner.id" if candidate else "parent.lifetime.id"
    carrier = """import Foundation
@MainActor final class NAME {
    private var lifetime = Lifetime()
    private var editing: UUID?
    let context: LibraryStudyTextContext
    let reader: ReaderViewModel
    let sourceIsCurrent: () -> Bool
    init(_ context: LibraryStudyTextContext, _ reader: ReaderViewModel, _ ready: SourceReadiness) {
        self.context = context; self.reader = reader
        sourceIsCurrent = { ready.value }
    }
    static func make(_ context: LibraryStudyTextContext, _ reader: ReaderViewModel,
                     _ ready: SourceReadiness) -> LifetimeSubject {
        let parent = NAME(context, reader, ready)
        return LifetimeSubject(
            refresh: { REFRESH },
            retire: { parent.lifetime.retire() },
            current: { CURRENT },
            identity: { parent.lifetime.id },
            reactivateSameOwner: { parent.lifetime.activate(context: context, reader: reader) },
            matchesOtherReader: { parent.lifetime.matches(context: context, reader: $0) },
            annotation: {
                CAPTURE
                return {
                    do {
                        try parent.requireCurrent(OWNEDlocator: context.locator, source: context.text)
                        return true
                    } catch { return false }
                }
            },
            selection: {
                CAPTURE
                let lifetimeID = IDENTITY
                return {
                    guard IDENTITY == lifetimeID else { return false }
                    do {
                        try parent.requireCurrent(OWNEDlocator: context.locator, source: context.text)
                        return true
                    } catch { return false }
                }
            }
        )
    }
EXACT
}
"""
    replacements = {"NAME": name, "REFRESH": refresh, "CURRENT": current,
                    "CAPTURE": capture, "OWNED": owned, "IDENTITY": identity, "EXACT": "\n".join(exact)}
    for old, new in replacements.items(): carrier = carrier.replace(old, new)
    return carrier, {marker.strip(): sha(block.encode()) for marker, block in zip(markers, exact)}

def wiring_review(source: str) -> dict:
    # Mechanical wiring assertions, deliberately separate from runtime results.
    items = {
        "native_textblock_identity_bound_to_captured_owner": ".id(ObjectIdentifier(owner))" in source,
        "body_captures_owner": "let owner = lifetime" in source,
        "observes_published_token": ".onChange(of: publication)" in source,
        "observes_publication_readiness": ".onChange(of: publicationIsCurrent)" in source,
        "observes_source_readiness": ".onChange(of: sourceReady)" in source,
        "sheet_carries_original_owner": "let owner: Lifetime" in source and source.count("requireCurrent(owner: value.owner,") == 2,
        "three_selection_actions_use_captured_owner_id": source.count("textView.window != nil, owner.id == lifetimeID") == 3,
        "no_callback_reacquires_current_state_id": "lifetime.id == lifetimeID" not in source,
    }
    return {"kind": "STATIC_WIRING_ONLY_NOT_UI_EXECUTION", "checks": items,
            "passed": all(items.values())}

def command(argv: list[str], out: Path, name: str, timeout: int) -> dict:
    started = time.monotonic()
    process = subprocess.run(argv, cwd=ROOT, text=True, capture_output=True, timeout=timeout)
    (out / (name + ".stdout")).write_text(process.stdout)
    (out / (name + ".stderr")).write_text(process.stderr)
    return {"argv": argv, "exit_code": process.returncode,
            "seconds": time.monotonic() - started,
            "stdout_sha256": sha(process.stdout.encode()), "stderr_sha256": sha(process.stderr.encode())}

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--swiftc", required=True)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=False)
    baseline = subprocess.check_output(["git", "show", BASE + ":" + SUBJECT], cwd=ROOT)
    assert sha(baseline) == BASELINE_SHA, "Wrong original production source"
    candidate = (ROOT / SUBJECT).read_bytes()
    inputs = out / "inputs"
    inputs.mkdir()
    manifest = {"base": BASE, "subject": SUBJECT,
                "baseline_sha256": sha(baseline), "candidate_sha256": sha(candidate),
                "production": {}, "exact_blocks": {}}
    files = []
    for relative in PRODUCTION:
        raw = (ROOT / relative).read_bytes()
        target = inputs / Path(relative).name
        target.write_bytes(raw)
        files.append(str(target))
        manifest["production"][relative] = {"sha256": sha(raw), "bytes": len(raw)}
    for variant, raw in [("baseline", baseline), ("candidate", candidate)]:
        generated, blocks = envelope(raw.decode(), variant)
        target = inputs / (variant + "-envelope.swift")
        target.write_text(generated)
        files.append(str(target))
        manifest["exact_blocks"][variant] = blocks
    harness = HERE / "StudyLifetimeChecks.swift"
    raw = harness.read_bytes()
    target = inputs / harness.name
    target.write_bytes(raw)
    files.append(str(target))
    manifest["harness_sha256"] = sha(raw)
    write_json(out / "INPUTS.json", manifest)
    result = {
        "kind": "ACTUAL_SOURCE_LIFETIME_AND_GUARDS_WITH_ORIGINAL_COORDINATOR",
        "at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "platform": platform.platform(),
        "base": BASE, "source_sha256": manifest["candidate_sha256"],
        "boundary_facades": ["ReaderViewModel publication readiness", "BackendCoordinator state",
                            "annotation stale error", "callback carrier (not UIKit)"],
        "not_executed": ["SwiftUI/UIKit product typecheck", "native menus/sheets",
                         "full app", "production provider text", "historical79", "historical1447"],
        "wiring_review": wiring_review(candidate.decode()),
    }
    result["compiler"] = command([args.swiftc, "--version"], out, "compiler", 30)
    binary = out / "study-lifetime-checks"
    argv = [args.swiftc, "-j1", "-swift-version", "6", "-parse-as-library",
            "-Xfrontend", "-strict-concurrency=complete", "-O", *files, "-o", str(binary)]
    result["compile"] = command(argv, out, "compile", 180)
    passed = False
    if result["compile"]["exit_code"] == 0:
        result["execution"] = command([str(binary)], out, "checks", 30)
        if result["execution"]["exit_code"] == 0:
            reports = json.loads((out / "checks.stdout").read_text())
            result["reports"] = {}
            for report in reports:
                checks = report["checks"]
                failed = [check["id"] for check in checks if not check["passed"]]
                result["reports"][report["variant"]] = {
                    "checks": len(checks), "passed": len(checks) - len(failed),
                    "failed": len(failed), "failed_ids": failed}
            original_failures = set(result["reports"]["baseline"]["failed_ids"])
            passed = (REQUIRED_BASELINE_FAILURES <= original_failures
                      and result["reports"]["candidate"]["failed"] == 0
                      and result["wiring_review"]["passed"])
    result["status"] = "PASS" if passed else "FAIL"
    write_json(out / "RESULT.json", result)
    print(json.dumps({"status": result["status"], "out": str(out),
                      "result_sha256": sha((out / "RESULT.json").read_bytes()),
                      "reports": result.get("reports"), "compile": result["compile"]["exit_code"]}))
    return 0 if passed else 1

if __name__ == "__main__":
    sys.exit(main())
