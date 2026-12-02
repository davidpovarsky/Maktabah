#!/usr/bin/env python3
"""One real original Host journey; private seed, original matrix, bounded evidence."""
import base64
from contextlib import closing
import hashlib
import json
import os
import platform
from pathlib import Path
import plistlib
import re
import runpy
import shutil
import sqlite3
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parents[2]
SELECTOR = "HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderUsesCanonicalCoreAndRevokesReadConsent"
CONTINUATION_SELECTOR = "HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities"
MODEL = "gemini-3.5-flash-lite"
REVIEWED_SOURCE = "d3da55417a30e9a06b0255e2d0b561955034b260"
ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/openai/"
BUNDLE = "com.davidpovarsky.chavrusatext"
CANONICAL_APP_GROUP = "group.com.davidpovarsky.itorah"
FIXTURE_RELATIVE = Path("Otzaria/Profiles/miniTest10/database/seforim.db")
PRIVATE_RELATIVE = Path("Library/Application Support/OtzariaHanlinLiveProviderAcceptance/provider.json")
WORK = ROOT / "build/hanlin-live-private"
OUT = ROOT / "build/hanlin-live-evidence"
CONNECTION_DIAGNOSTIC_PREFIX = "otzaria-hanlin-connection-stages-"
CONNECTION_DIAGNOSTIC_STAGES = frozenset(["inputConsumed","connectEntered","connectRejected","requestValidated","readRequestValidated","readRequestReturned","connectFailed","carriedConfigureEntered","carriedConfigureRejected","carriedConfigurationMismatch","engineConstructed","configurationActivated","configurationCompleted","configureFailed","openEntered","openRejected","openIssued","openFailed","mountObserved","consentCaptureEntered","consentCaptured","closeRequested","dismissObserved","dismissAccepted","readReopenEntered","consentConsumeEntered","consentConsumed","sourceComparisonRejected","sourceValidationFailed","sendEntered","sendRejected","sendCheckpointFailed","sendCheckpointed","sendSettled","streamOpening","streamOpened","streamFinished","streamFailed","hostResultObserved","hostResultRetained","hostResultLimitReached","sessionInvalidated","streamToolCallObserved","streamToolResultObserved","streamToolResultUnmatched","sourceResultObserved","sourceLinkCreated","streamToolOutputDenied","streamRunStarted","streamStepStarted","streamTextObserved","streamReasoningObserved","streamToolInputStarted","streamToolInputDeltaObserved","streamApprovalRequested","streamApprovalResolved","streamStepFinished","streamFinishObserved","streamCancelledObserved","runCompletionObserved"])
CONNECTION_DIAGNOSTIC_REASONS = frozenset(["none","cancelled","invalidArguments","invalidContext","staleContext","denied","duplicateInvocation","otherHostError","otherError","unknownTool","deadlineExceeded","resultMismatch","outputLimitExceeded","unresolvedWrite","unsupportedProviderCapability","storeConflict","invalidRecord","storageLimitExceeded","nativeProviderInjectionRequired","nativeUnsupportedContent","nativeUnsupportedToolInput","invalidProviderToolSchema","invalidSDKConversation","emptyProviderResponse","incompleteProviderResponse","finishStop","finishToolCalls","finishLength","finishContentFilter","finishError","finishOther"])
CONNECTION_DIAGNOSTIC_FLAGS = frozenset(["closed","storageFailed","configured","connecting","hasOperation","allowRead","hasReadOffer","hasReadScope","credentialPresent","retired","hasPresentation","hasNativeSession","mounted","foreground","hasNavigationTask","matchingSession","isPresented","hasPendingReadReopen","preservingContinuation","hasConsent","hasConnection","sameBackend","sameMappingSource","sameMappingEpoch","sameWorkspaceProjection","sameReaderContent","sameReadSource","sameSelection","sameLocale","streaming","referenceResult","hostSucceeded","toolFailed","hasOriginalResult","hasSources","hasActivities","hasActiveTools","searchAdvertised","referenceAdvertised","hasVisibleSchemas","approvalAllowed","hasMeaningfulEvents","completionSucceeded","completionCancelled","completionFailed","hasAssistantText","hasReasoning"])


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    value = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for part in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(part)
    return value.hexdigest()


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, timeout=90).decode().strip()


def execution_identity():
    """Keep local Mac runs distinct from real GitHub workflow attempts."""
    local = os.environ.get("OTZARIA_LOCAL_RUN_ID")
    workflow = os.environ.get("GITHUB_RUN_ID")
    require(not (local and workflow), "Ambiguous native execution owner")
    if workflow:
        attempt = os.environ.get("GITHUB_RUN_ATTEMPT", "")
        require(workflow.isdecimal() and attempt.isdecimal() and int(attempt) > 0,
                "Invalid GitHub workflow identity")
        return {"run_id": workflow, "run_attempt": attempt,
                "execution_environment": "github-actions"}
    require(platform.system() == "Darwin" and local is not None,
            "Local native execution requires a Mac and an explicit run UUID")
    require(str(uuid.UUID(local)) == local, "Invalid local native execution UUID")
    return {"run_id": "local-" + local, "run_attempt": "1",
            "execution_environment": "dedicated-mac", "host": platform.node()}


def verify_execution_owner(receipt):
    require(all(receipt.get(key) == value for key, value in execution_identity().items()),
            "Wrong native execution owner for cleanup or evidence restoration")


def evidence_identity(directory):
    require(directory.is_dir() and not directory.is_symlink(), "Invalid original evidence directory")
    rows = []
    for path in sorted(directory.rglob("*")):
        require(not path.is_symlink(), "Unexpected original evidence symlink")
        if path.is_file():
            rows.append([str(path.relative_to(directory)), path.stat().st_size, digest(path)])
    return {"directory_inode": directory.stat().st_ino, "files": len(rows),
            "content_sha256": hashlib.sha256(json.dumps(rows, separators=(",", ":")).encode()).hexdigest()}


def isolate_artifacts():
    artifacts = ROOT / "build/artifacts"
    receipt = {**execution_identity(),
               "had_prior": artifacts.exists(), "prior_identity": evidence_identity(artifacts) if artifacts.exists() else None}
    # Commit ownership before either rename so cancellation can restore it.
    write(WORK / "artifact-isolation.json", receipt)
    if receipt["had_prior"]:
        artifacts.rename(WORK / "prior-artifacts")
    (artifacts / "runtime27").mkdir(parents=True)


def restore_artifacts():
    receipt_path = WORK / "artifact-isolation.json"
    if not receipt_path.exists():
        return
    receipt = json.loads(receipt_path.read_text())
    verify_execution_owner(receipt)
    artifacts, prior = ROOT / "build/artifacts", WORK / "prior-artifacts"
    if prior.exists() or (not receipt["had_prior"] and artifacts.exists()):
        if artifacts.exists():
            require(not (WORK / "artifacts").exists(), "Preserve an existing private live result")
            artifacts.rename(WORK / "artifacts")
        if prior.exists():
            prior.rename(artifacts)
    require(not prior.exists(), "Original evidence directory remains displaced")
    if receipt["had_prior"]:
        require(evidence_identity(artifacts) == receipt["prior_identity"], "Original evidence bytes were not restored")
    receipt["restored"] = True
    write(receipt_path, receipt)



def validate_connection_diagnostic(raw):
    """Admit only the app's finite enum/boolean journal; never raw application data."""
    require(isinstance(raw, bytes) and 0 < len(raw) <= 65536, "Invalid connection diagnostic size")

    def unique_object(pairs):
        value = {}
        for key, item in pairs:
            require(key not in value, "Duplicate connection diagnostic key")
            value[key] = item
        return value

    def invalid_constant(_):
        raise ValueError("Non-finite connection diagnostic value")

    value = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object,
                       parse_constant=invalid_constant)
    require(type(value) is dict and set(value) == {"schemaVersion", "overflow", "events"},
            "Unexpected connection diagnostic schema")
    require(type(value["schemaVersion"]) is int and value["schemaVersion"] == 1
            and type(value["overflow"]) is bool, "Invalid connection diagnostic version/overflow")
    events = value["events"]
    require(type(events) is list and 1 <= len(events) <= 96, "Invalid connection diagnostic event count")
    for number, event in enumerate(events, 1):
        require(type(event) is dict and set(event) == {"sequence", "stage", "reason", "flags"},
                "Unexpected connection diagnostic event")
        require(type(event["sequence"]) is int and event["sequence"] == number,
                "Non-contiguous connection diagnostic sequence")
        require(type(event["stage"]) is str and event["stage"] in CONNECTION_DIAGNOSTIC_STAGES
                and type(event["reason"]) is str and event["reason"] in CONNECTION_DIAGNOSTIC_REASONS,
                "Unexpected connection diagnostic enum")
        fields = event["flags"]
        require(type(fields) is dict and len(fields) <= 9 and set(fields) <= CONNECTION_DIAGNOSTIC_FLAGS
                and all(type(item) is bool for item in fields.values()),
                "Unexpected connection diagnostic flags")
    require(events[0] == {"sequence": 1, "stage": "inputConsumed", "reason": "none", "flags": {}}
            and all(event["stage"] != "inputConsumed" for event in events[1:]),
            "Connection diagnostic is not bound to one original input consumption")
    return value


def live_selector(continuation_case=False):
    require(type(continuation_case) is bool, "Invalid live case selection")
    return CONTINUATION_SELECTOR if continuation_case else SELECTOR


def continuation_question(nonce, work_key, section):
    """Match the original XCTest question using only independently derived fixture inputs."""
    require(type(work_key) is str and re.fullmatch(r"book:[1-9][0-9]*", work_key)
            and type(section) is str and re.fullmatch(r"0|[1-9][0-9]*", section),
            "Invalid original continuation fixture locator")
    arguments = json.dumps({"backend": "otzaria", "workRef": {"backend": "otzaria", "workKey": work_key},
                            "section": section}, sort_keys=True, separators=(",", ":"))
    return ("For continuation challenge " + nonce
            + ", resolve the current reference again: call otzaria_catalog_resolve_reference exactly once with "
            + arguments + ". Use no other tools. After its actual successful result, reply with exactly "
            + "OTZARIA_CONTINUATION_DONE_" + nonce + " as plain text and nothing else.")


def validate_continuation_witness(raw, *, nonce, work_key, section, diagnostic):
    """Admit the separately selected XCTest's witness, never a substitute provider response."""
    require(isinstance(raw, bytes) and 0 < len(raw) <= 1024 * 1024, "Invalid continuation witness size")

    def unique_object(pairs):
        value = {}
        for key, item in pairs:
            require(key not in value, "Duplicate continuation witness key")
            value[key] = item
        return value

    def invalid_constant(_):
        raise ValueError("Non-finite continuation witness value")

    proof = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object, parse_constant=invalid_constant)
    require(type(proof) is dict and set(proof) == {
        "status", "selector", "nonce", "model", "conversationID", "sessionID", "runIDs",
        "renderTarget", "openUIContainer", "followUpButtonLabel", "followUpQuestion",
        "capabilityPickerIdentifier", "capabilityID", "attachmentID", "capabilityRevision",
        "nativeFollowUpActivations", "completedOriginalRuns", "unsentDraftPreserved",
        "unsentCapabilityPreserved", "savedMessageCapabilityAttachmentsAbsent",
        "providerWireBodyInspected", "credentialTypedOrExported", "workspacePreserved"},
        "Unexpected original continuation witness schema")
    require(proof["status"] == "NATIVE_ASSERTIONS_COMPLETED" and proof["selector"] == CONTINUATION_SELECTOR
            and proof["nonce"] == nonce and proof["model"] == MODEL
            and proof["renderTarget"] == "swiftui" and proof["openUIContainer"] == "hanlin-openui-swiftui-0"
            and proof["followUpButtonLabel"] == "Continue " + nonce
            and proof["followUpQuestion"] == continuation_question(nonce, work_key, section),
            "Continuation witness differs from the selected native case or original fixture")

    def canonical_uuid(value):
        require(type(value) is str and len(value) == 36, "Invalid continuation UUID")
        parsed = uuid.UUID(value)
        require(str(parsed) == value.lower(), "Noncanonical continuation UUID")
        return parsed

    for field in ("conversationID", "sessionID", "attachmentID"):
        canonical_uuid(proof[field])
    runs = proof["runIDs"]
    require(type(runs) is list and len(runs) == 2 and len({canonical_uuid(run) for run in runs}) == 2,
            "Continuation requires two distinct original runs in one native session")
    require(type(proof["nativeFollowUpActivations"]) is int and proof["nativeFollowUpActivations"] == 1
            and type(proof["completedOriginalRuns"]) is int and proof["completedOriginalRuns"] == 2,
            "Continuation requires one native activation and two completed original runs")
    capability = proof["capabilityID"]
    require(type(capability) is str and capability, "Missing actual original Skill identity")
    reference = "".join(str(len(part.encode("utf-8"))) + ":" + part for part in ("skill", "hanlin.skills", capability))
    require(proof["capabilityPickerIdentifier"] == "hanlin-capability-attach-" + reference
            and type(proof["capabilityRevision"]) is str
            and re.fullmatch(r"[a-f0-9]{64}", proof["capabilityRevision"]),
            "Continuation Skill witness differs from its original capability reference")
    require(all(proof[field] is True for field in ("unsentDraftPreserved", "unsentCapabilityPreserved",
                                                 "savedMessageCapabilityAttachmentsAbsent", "workspacePreserved"))
            and proof["providerWireBodyInspected"] is False and proof["credentialTypedOrExported"] is False,
            "Incomplete native continuation preservation or unsupported provider-wire claim")
    require(type(diagnostic) is dict and diagnostic.get("overflow") is False,
            "Continuation requires the complete original connection diagnostic")
    # This is the same finite journal admitted by capture_connection_diagnostic.
    # Revalidate the public helper boundary without admitting free-form diagnostics.
    events = validate_connection_diagnostic(json.dumps(diagnostic).encode())["events"]
    for stage, count in (("inputConsumed", 1), ("configurationCompleted", 1), ("openIssued", 1),
                         ("streamOpening", 2), ("streamFinished", 2), ("sendSettled", 2),
                         ("runCompletionObserved", 2), ("streamFailed", 0), ("sessionInvalidated", 0)):
        require(sum(event["stage"] == stage for event in events) == count,
                "Incomplete original continuation diagnostic: " + stage)
    for event in events:
        if event["stage"] == "runCompletionObserved":
            flags = event["flags"]
            require(flags.get("matchingSession") is True and flags.get("completionSucceeded") is True
                    and flags.get("completionCancelled") is False and flags.get("completionFailed") is False,
                    "Continuation did not complete twice in its original SDK session")
    return proof


def bind_original_build(context, build):
    """A CI-only continuation keeps the native build's original source identity.

    Changing this runner never relabels an old binary. The opt-in route requires
    the prior admitted source proof, exact images, and only two reviewed CI paths.
    """
    head, built = context["checkout_sha"], build["checkout_sha"]
    proof_name = os.environ.get("OTZARIA_HANLIN_RETAINED_SOURCE")
    proof_sha = os.environ.get("OTZARIA_HANLIN_RETAINED_SOURCE_SHA256")
    require(bool(proof_name) == bool(proof_sha), "Retained live build needs both proof and digest")
    binding = {"original_build_checkout_sha": built, "native_build_reused": head != built}
    if head == built:
        require(not proof_name, "Same-source live build must not import a continuation")
        return binding
    require(proof_name and re.fullmatch(r"[a-f0-9]{64}", proof_sha or ""),
            "No matching original build or explicit immutable continuation")
    relative = Path(proof_name)
    require(not relative.is_absolute() and ".." not in relative.parts
            and relative.parts and relative.parts[0] == "build",
            "Retained live source proof must be owned build evidence")
    proof = ROOT / relative
    require(proof.is_file() and proof.stat().st_size <= 8 * 1024 * 1024
            and proof.resolve(strict=True).is_relative_to(ROOT.resolve(strict=True))
            and not any(p.is_symlink() for p in [proof, *proof.parents] if p.is_relative_to(ROOT)),
            "Missing or redirected retained live source proof")
    raw = proof.read_bytes()
    require(hashlib.sha256(raw).hexdigest() == proof_sha, "Retained live source proof changed")
    prior = json.loads(raw)
    require(prior.get("checkout_sha") == built and re.fullmatch(r"[a-f0-9]{40}", built),
            "Retained source does not identify the original native build")
    subprocess.run(["git", "merge-base", "--is-ancestor", built, head],
                   cwd=ROOT, check=True, timeout=90)
    allowed = {"Scripts/CI/runtime27-hanlin-live.py", "Scripts/CI/test_hanlin_live_diagnostic.py"}
    changed = set(git("diff", "--name-only", built, head).splitlines())
    require(changed and changed <= allowed, "Retained native build has a non-harness source delta")
    for key in ("reviewed_source_sha", "application_source_sha", "application_trees",
                "original_build_status", "generated_project_sha256", "workspace_sha256", "binaries",
                "original_build_receipt_sha256", "qualified_sdk_route", "final_product_source"):
        require(prior.get(key) == context.get(key), "Retained native source or image differs: " + key)
    prior_inputs, current_inputs = prior.get("execution_inputs"), context.get("execution_inputs")
    require(type(prior_inputs) is dict and type(current_inputs) is dict
            and prior_inputs and current_inputs, "Empty retained execution source proof")
    require("Scripts/CI/runtime27-hanlin-live.py" in prior_inputs.keys() & current_inputs.keys(),
            "Original and current live runners must both be bound")
    require({p: v for p, v in prior_inputs.items() if p not in allowed}
            == {p: v for p, v in current_inputs.items() if p not in allowed},
            "Unreviewed retained live execution input changed")
    binding.update(retained_source_proof=relative.as_posix(),
                   retained_source_sha256=proof_sha, harness_only_delta=sorted(changed))
    return binding


def verify_qualified_sdk(build):
    routes = build.get("original_editor_routes")
    require(isinstance(routes, dict), "Live Host requires the final qualified original SDK routes")
    app = ROOT / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
    # Verify exact current code/resources/signatures against the actual build's
    # original ownership/runtime proofs before and after this single UI journey.
    return runpy.run_path(str(ROOT / "Scripts/CI/original_editor_sdk_routes.py"))["verify"](
        ROOT, routes["path"], "Debug", "iphonesimulator", app,
        route_sha256=routes["sha256"], after_ui=True)


def application_source_admission(head, *, final_product_source=False):
    """An explicit final-source route reuses the complete original source verifier."""
    require(type(final_product_source) is bool, "Invalid live source selection")
    if not final_product_source:
        for path in ["Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests"]:
            require(git("rev-parse", "HEAD:" + path) == git("rev-parse", REVIEWED_SOURCE + ":" + path),
                    "Reviewed live application or test tree changed")
        return None

    verifier_name = "Scripts/CI/final_integration_source.py"
    verifier_path = ROOT / verifier_name
    verifier_raw = verifier_path.read_bytes()
    require(not verifier_path.is_symlink() and verifier_path.resolve().is_relative_to(ROOT.resolve())
            and verifier_raw == subprocess.check_output(["git", "show", "HEAD:" + verifier_name],
                                                        cwd=ROOT, timeout=90),
            "Final live source verifier differs from committed source")
    verifier = runpy.run_path(str(verifier_path))
    require(verifier["HISTORICAL_SOURCE"] == REVIEWED_SOURCE
            and verifier["ROOTS"] == ["Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests"]
            and verifier["INPUTS"] == "Scripts/CI/hq-stage2-focused-apple.inputs.json",
            "Final live source verifier changed its original source scope")
    config = verifier["strict_json"](verifier["committed_bytes"](ROOT, verifier["INPUTS"]))
    reference = config.get("final_product_source")
    require(type(reference) is dict and set(reference) == {"manifest", "sha256"}
            and reference["manifest"] == "Scripts/CI/final-integration-source.inputs.json"
            and isinstance(reference["sha256"], str)
            and re.fullmatch(r"[a-f0-9]{64}", reference["sha256"]),
            "Live final source needs the exact committed manifest binding")
    proof = verifier["verify"](ROOT, ROOT / reference["manifest"], reference["sha256"])
    require(proof["previous_application_source"] == REVIEWED_SOURCE
            and proof["manifest_sha256"] == reference["sha256"]
            and proof["application_source_sha"] == config["application_source_sha"]
            and proof["native_stageb_qualified"] is False,
            "Final live source proof changed its source-only scope")
    require(git("rev-parse", "HEAD") == head, "Live checkout changed during final source admission")
    return {"manifest": reference["manifest"], "sha256": reference["sha256"],
            "verifier_sha256": hashlib.sha256(verifier_raw).hexdigest(), "verification": proof}


def source_context(*, final_product_source=False):
    head = git("rev-parse", "HEAD")
    require(head == os.environ["EXPECTED_CHECKOUT_SHA"], "Wrong immutable live checkout")
    source_admission = application_source_admission(head, final_product_source=final_product_source)
    build_path = ROOT / "build/hq-stage2/result.json"
    build_raw = build_path.read_bytes()
    build_sha256 = hashlib.sha256(build_raw).hexdigest()
    build = json.loads(build_raw)
    require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS",
            "No successful original app and original UI runner build")
    hq = runpy.run_path(str(ROOT / "Scripts/CI/hq-stage2-focused-apple.py"))
    hq["verify_actual_sources"](build)
    inputs_raw = (ROOT / "Scripts/CI/hq-stage2-focused-apple.inputs.json").read_bytes()
    inputs = json.loads(inputs_raw)
    if source_admission is not None:
        require(hashlib.sha256(inputs_raw).hexdigest()
                == source_admission["verification"]["build_input_sha256"],
                "Focused build inputs changed after final live source admission")
    hq["prepare_original_hanlin"](inputs, build, verify_only=True)
    native = build["native_context"]
    require(digest(ROOT / "Maktabah.xcodeproj/project.pbxproj") == native["generated_project_sha256"],
            "Generated original project changed")
    require(digest(ROOT / "Maktabah.xcworkspace/contents.xcworkspacedata") == native["workspace_sha256"],
            "Original workspace changed")
    closure = {}
    paths = ["Scripts/CI", "Scripts/verify-otzaria-mini-parity.py", ".github/workflows", "tools",
             "Maktabah-iOSUITests", "docs/hq-integration/runtime27/R27_CASES.json"]
    rows = subprocess.check_output(["git", "ls-tree", "-r", "-z", "HEAD", "--", *paths], cwd=ROOT, timeout=90)
    for row in rows.split(b"\0"):
        if not row:
            continue
        meta, name = row.split(b"\t", 1)
        mode, kind, expected = meta.decode().split()
        require(kind == "blob", "Unexpected execution closure entry")
        path = ROOT / name.decode()
        raw = os.readlink(path).encode() if mode == "120000" and path.is_symlink() else path.read_bytes()
        actual = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
        require(actual == expected, "Dirty tracked live execution input")
        closure[name.decode()] = {"blob": actual, "sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw)}
    require(bool(closure), "Empty source closure")
    image_reader = runpy.run_path(str(ROOT / "Scripts/CI/mac-prepared-inputs.py"))["code_images"]
    images = image_reader(ROOT)
    binaries = {path: row["sha256"] for path, row in images.items()}
    reviewed_source = (source_admission["verification"]["application_source_sha"]
                       if source_admission is not None else REVIEWED_SOURCE)
    context = {"checkout_sha": head, "reviewed_source_sha": reviewed_source, "application_source_sha": inputs["application_source_sha"],
            "application_trees": inputs["application_trees"], "original_build_status": build["status"],
            "generated_project_sha256": native["generated_project_sha256"],
            "workspace_sha256": native["workspace_sha256"], "execution_inputs": closure, "binaries": binaries,
            "original_build_receipt_sha256": build_sha256, "qualified_sdk_route": verify_qualified_sdk(build)}
    if source_admission is not None:
        context["final_product_source"] = source_admission
    require(digest(build_path) == build_sha256, "Original build receipt changed during live source admission")
    context.update(bind_original_build(context, build))
    return context


def owned_application_root(udid):
    canonical = str(uuid.UUID(udid)).upper()
    require(canonical == udid, "Unexpected owned Simulator identity")
    return Path.home() / "Library/Developer/CoreSimulator/Devices" / canonical / "data/Containers/Data/Application"


def actual_owned_app_group(udid):
    # Resolve through the installed application's real group entitlement. This
    # directory is separate from its relocatable private data container.
    application_path = owned_application_root(udid)
    application_root = application_path.resolve(strict=True)
    require(application_root == application_path.absolute(), "Owned Simulator application root is redirected")
    group_path = application_root.parents[1] / "Shared/AppGroup"
    group_root = group_path.resolve(strict=True)
    require(group_root == group_path, "Owned Simulator App Group root is redirected")
    output = subprocess.check_output(
        ["xcrun", "simctl", "get_app_container", udid, BUNDLE, CANONICAL_APP_GROUP],
        text=True, timeout=45,
    ).strip()
    require(bool(output) and len(output) <= 4096 and "\n" not in output and "\r" not in output,
            "Invalid installed App Group resolver output")
    raw = Path(output)
    require(raw.is_absolute() and not raw.is_symlink(), "Invalid installed App Group path")
    group = raw.resolve(strict=True)
    require(group.parent == group_root and group.is_dir(), "App Group is not on the owned Simulator")
    return group


def owned_fixture_database(udid, expected_sha256, reported_path=None):
    require(isinstance(expected_sha256, str) and re.fullmatch(r"[0-9a-f]{64}", expected_sha256),
            "Invalid original fixture hash")
    group = actual_owned_app_group(udid)
    database = group / FIXTURE_RELATIVE
    require(database.is_file() and not database.is_symlink() and database.resolve(strict=True) == database,
            "Canonical shared fixture is missing or redirected")
    if reported_path is not None:
        reported = Path(reported_path)
        require(reported.is_absolute() and not reported.is_symlink()
                and reported.resolve(strict=True) == database,
                "Fixture oracle does not identify the installed application's canonical App Group database")
    require(digest(database) == expected_sha256, "Original shared miniature fixture hash changed")
    return database, group


def clean_private_input(udid):
    root = owned_application_root(udid)
    removed = 0
    if root.exists():
        require(not root.is_symlink(), "Owned application root is a symlink")
        files = list(root.glob("*/" + PRIVATE_RELATIVE.as_posix()))
        require(len(files) <= 4, "Unexpected private-input count on the owned device")
        for file in files:
            require(not file.is_symlink() and file.resolve().is_relative_to(root.resolve()),
                    "Private-input ownership changed")
            file.unlink()
            removed += 1
        require(not list(root.glob("*/" + PRIVATE_RELATIVE.as_posix())), "Private input remains")
    return removed


class LiveAcceptance:
    def __init__(self, key, fixture_token="", *, continuation_case=False):
        self.selector = live_selector(continuation_case)
        self.continuation_case = continuation_case
        require(20 <= len(key) <= 4096 and all(32 < ord(c) < 127 for c in key), "Live credential unavailable")
        self._key = key
        self._patterns = [key.encode(), base64.b64encode(key.encode())]
        if fixture_token:
            self._patterns.extend([fixture_token.encode(), base64.b64encode(fixture_token.encode())])
        self.nonce = str(uuid.uuid4()).upper()
        self.udid = None
        self.staged = False
        self.removed = False
        self.consumed = False
        self.redactions = 0
        self.witness = None
        self.connection_diagnostic_status = "NOT_CAPTURED"
        self.connection_diagnostic = None
        self.continuation_source = None
        self.database_relative = None
        self.database_sha256 = None

    def validate_selection(self, baseline, release_manifest, selection):
        require(not baseline and release_manifest is None and selection == [self.selector],
                "Live input may only accompany the one explicit original live selector")

    def redact_evidence(self, text):
        for pattern in self._patterns:
            value = pattern.decode()
            if value in text:
                self.redactions += 1
                text = text.replace(value, "<redacted-live-credential>")
        return text

    def stage(self, udid, container, label, selection):
        require(self.udid is None and label == "11" and selection == [self.selector], "Unexpected second live stage")
        root = owned_application_root(udid).resolve(strict=True)
        data = Path(container).resolve(strict=True)
        require(data.parent == root and data.is_dir() and not Path(container).is_symlink(), "Wrong owned app container")
        require(not list(root.glob("*/Documents/" + CONNECTION_DIAGNOSTIC_PREFIX + self.nonce + ".json")),
                "A previous connection diagnostic already exists for this owned input")
        self.udid = udid
        write(WORK / "ownership.json", {"udid": udid, **execution_identity(),
              "nonce": self.nonce, "private_relative": PRIVATE_RELATIVE.as_posix()})
        oracle = json.loads((ROOT / f"build/artifacts/runtime27/fixture-oracle-{label}.json").read_text())
        require(oracle["profileID"] == "miniTest10" and oracle["profileVersion"] == 6,
                "Live input requires the public original miniature fixture")
        database, group = owned_fixture_database(udid, oracle["database_sha256"], oracle["database_path"])
        self.database_relative = FIXTURE_RELATIVE
        self.database_sha256 = oracle["database_sha256"]
        write(WORK / "fixture-container.json", {"udid": udid, "bundle": BUNDLE,
              "app_group_identifier": CANONICAL_APP_GROUP, "resolved_group_container": str(group),
              "database_relative": FIXTURE_RELATIVE.as_posix(), "database_sha256": self.database_sha256,
              "resolver": "simctl get_app_container installed-bundle exact-group-identifier",
              "private_provider_container": str(data), "provider_input_uses_private_container": True})
        selected = oracle["selected"]
        require(isinstance(selected["lineIndex"], int), "No original current fixture line")
        text_oracle = runpy.run_path(str(ROOT / "tools/otzaria_original_sql_oracle.py"))
        with closing(sqlite3.connect(database.as_uri() + "?mode=ro&immutable=1", uri=True)) as connection:
            paragraph = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-live-paragraph-oracle.py"))["derive_live_paragraph"](
                connection, selected["sourceBookId"], selected["lineIndex"])
            decode = runpy.run_path(str(ROOT / "Scripts/verify-otzaria-mini-parity.py"))["decoder"](connection)
            rows = connection.execute("SELECT l.id,l.lineIndex,lc.content FROM line l JOIN line_content lc ON lc.id=l.id "
                                      "WHERE l.bookId=? ORDER BY (l.lineIndex=? ) DESC,l.lineIndex LIMIT 128",
                                      (selected["sourceBookId"], selected["lineIndex"]))
            query = None
            query_row = None
            for row in rows:
                text = text_oracle["display_text"](decode(row[2]))
                for terms in text_oracle["token_positions"](text):
                    candidates = sorted(term for term in terms if 3 <= len(term) <= 24 and term.isalpha())
                    if candidates:
                        query, query_row = candidates[0], row[:2]
                        break
                if query:
                    break
        require(query is not None and digest(database) == oracle["database_sha256"], "No unchanged public query source")
        if self.continuation_case:
            require(type(selected["sourceBookId"]) is int and selected["sourceBookId"] > 0
                    and type(paragraph["start_line_index"]) is int and paragraph["start_line_index"] >= 0,
                    "Invalid independent original continuation source")
            self.continuation_source = {"work_key": "book:" + str(selected["sourceBookId"]),
                                        "section": str(paragraph["start_line_index"])}
        write(WORK / "fixture-query.json", {"database_sha256": oracle["database_sha256"], "book_id": selected["sourceBookId"],
              "current_line_index": paragraph["start_line_index"], "requested_line_index": selected["lineIndex"],
              "paragraph": paragraph, "query_line_id": query_row[0], "query_line_index": query_row[1],
              "query": query, "ui_observation_used": False, "database_unchanged": True})
        target = data / PRIVATE_RELATIVE
        target.parent.mkdir(mode=0o700, parents=True, exist_ok=False)
        descriptor = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
            json.dump({"nonce": self.nonce, "apiKey": self._key, "model": MODEL, "endpoint": ENDPOINT}, stream)
        require(target.stat().st_mode & 0o777 == 0o600, "Wrong private input permissions")
        self.staged = True
        environment = {"TEST_RUNNER_OTZARIA_HANLIN_LIVE_PROVIDER_CASE": "1", "TEST_RUNNER_OTZARIA_HANLIN_LIVE_NONCE": self.nonce,
                "TEST_RUNNER_OTZARIA_HANLIN_LIVE_MODEL": MODEL, "TEST_RUNNER_OTZARIA_HANLIN_LIVE_QUERY": query,
                "TEST_RUNNER_OTZARIA_HANLIN_LIVE_SECTION": str(paragraph["start_line_index"])}
        if self.continuation_case:
            environment["TEST_RUNNER_OTZARIA_HANLIN_LIVE_CONTINUATION_CASE"] = "1"
        return environment


    def capture_connection_diagnostic(self, root):
        candidates = list(root.glob("*/Documents/" + CONNECTION_DIAGNOSTIC_PREFIX + self.nonce + ".json"))
        require(len(candidates) <= 1, "Ambiguous original connection diagnostic")
        if not candidates:
            self.connection_diagnostic_status = "NOT_OBSERVED"
            return
        file = candidates[0]
        require(file.is_file() and not file.is_symlink() and file.stat().st_size <= 65536
                and file.resolve(strict=True).is_relative_to(root)
                and file.stat().st_mode & 0o777 == 0o600,
                "Invalid original connection diagnostic file")
        raw = file.read_bytes()
        self.scan(raw)
        proof = validate_connection_diagnostic(raw)
        self.connection_diagnostic = proof
        target = WORK / "connection-stages.json"
        require(not target.exists(), "Preserve an already captured connection diagnostic")
        target.write_bytes(raw)
        self.connection_diagnostic_status = "OVERFLOW" if proof["overflow"] else "OBSERVED"


    def capture(self, udid, label):
        require(udid == self.udid and label == "11", "Wrong live witness device")
        root = owned_application_root(udid).resolve(strict=True)
        # Capture this finite diagnostic even when the final native witness is
        # absent. The existing private-input cleanup and success checks stay intact.
        self.capture_connection_diagnostic(root)
        prefix = "otzaria-hanlin-live-continuation-" if self.continuation_case else "otzaria-hanlin-live-"
        candidates = list(root.glob("*/Documents/" + prefix + self.nonce + ".json"))
        require(len(candidates) == 1, "The original native live witness did not complete")
        file = candidates[0]
        require(not file.is_symlink() and file.stat().st_size <= 1024 * 1024, "Invalid native witness file")
        if self.continuation_case:
            require(file.is_file() and file.resolve(strict=True).is_relative_to(root)
                    and not any(path.is_symlink() for path in (file.parent, file.parent.parent))
                    and file.stat().st_mode & 0o777 == 0o600,
                    "Invalid owned continuation witness file")
        raw = file.read_bytes()
        self.scan(raw)
        proof = json.loads(raw)
        require(self.database_relative == FIXTURE_RELATIVE, "Shared fixture identity changed")
        actual_database, actual_group = owned_fixture_database(udid, self.database_sha256)
        if self.continuation_case:
            require(self.continuation_source is not None, "Missing independent original continuation source")
            proof = validate_continuation_witness(raw, nonce=self.nonce, **self.continuation_source,
                                                  diagnostic=self.connection_diagnostic)
        else:
            require(proof.get("status") == "NATIVE_ASSERTIONS_COMPLETED" and proof.get("nonce") == self.nonce
                and proof.get("model") == MODEL and proof.get("nativeConsentGranted") is True
                and proof.get("nativeConsentRevoked") is True and proof.get("workspacePreserved") is True
                and proof.get("credentialTypedOrExported") is False and proof.get("nativeReaderReceipt"),
                "Incomplete original native journey")
        self.witness = proof
        (WORK / "native-witness.json").write_bytes(raw)
        write(WORK / "fixture-after.json", {"database_sha256": self.database_sha256, "database_unchanged": True,
              "actual_owned_private_container": str(file.parent.parent),
              "actual_owned_group_container": str(actual_group),
              "app_group_identifier": CANONICAL_APP_GROUP,
              "database_relative": self.database_relative.as_posix()})

    def cleanup(self, udid):
        if self.udid is None:
            return
        require(udid == self.udid, "Wrong live private-input cleanup identity")
        if self.removed:
            require(not list(owned_application_root(udid).glob("*/" + PRIVATE_RELATIVE.as_posix())),
                    "Private input reappeared after cleanup")
            return
        root_present = owned_application_root(udid).exists()
        count = clean_private_input(udid)
        self.consumed = self.staged and root_present and count == 0
        self.removed = True

    def scan(self, raw):
        require(not any(pattern in raw for pattern in self._patterns), "Credential detected; evidence publication refused")

    def admit(self, source, name):
        if not source.is_file():
            return False
        require(not source.is_symlink() and source.stat().st_size <= 32 * 1024 * 1024, "Invalid evidence admission")
        raw = source.read_bytes()
        self.scan(raw)
        (OUT / name).write_bytes(raw)
        return True


def prepare_selection(*, continuation_case=False):
    selector = live_selector(continuation_case)
    declaration = runpy.run_path(str(ROOT / "Scripts/CI/verify-faithful-xctest.py"))["validate_selections"]([selector])
    require(declaration["status"] == "DECLARATIONS_MATCH", "Live XCTest declaration missing")
    contract = {"cases": [{"case_id": selector, "device": "ipad11"}], "execution_case_ids": [selector],
                "execution_groups": [{"size": "11", "label": "11", "case_ids": [selector], "hid_comparison": False}],
                "diagnostic_only": True, "required_nonzero_cases": 1, "hid_comparison": False}
    runpy.run_path(str(ROOT / "Scripts/CI/runtime27.py"))["execution_groups"](contract)
    write(WORK / "selection.json", contract)
    write(WORK / "declarations.json", declaration)


def cleanup_owned_device():
    receipt = WORK / "ownership.json"
    if not receipt.exists():
        print("No live private input was staged")
        return 0
    owner = json.loads(receipt.read_text())
    verify_execution_owner(owner)
    errors = []
    try:
        clean_private_input(owner["udid"])
    except BaseException as error:
        errors.append({"step": "private_input", "error_kind": type(error).__name__})
    device = owned_application_root(owner["udid"]).parents[3]
    if device.exists():
        for name, command, timeout in [
            ("shutdown", [sys.executable, "Scripts/CI/shutdown-faithful-simulator.py", owner["udid"]], 300),
            ("delete", ["xcrun", "simctl", "delete", owner["udid"]], 120),
        ]:
            try:
                subprocess.run(command, check=True, capture_output=True, timeout=timeout)
            except BaseException as error:
                errors.append({"step": name, "error_kind": type(error).__name__})
    if device.exists():
        errors.append({"step": "verify_device_absent", "error_kind": "DeviceRemains"})
    if errors:
        print(json.dumps({"owned_cleanup": "FAIL", "errors": errors}))
        raise ValueError("Owned private/device cleanup did not fully succeed")
    print("Owned live private input and disposable device are absent")
    return 0


def emergency_cleanup():
    errors = []
    # An evidence-directory problem must never suppress private/device cleanup.
    for name, action in [("owned_private_device", cleanup_owned_device), ("original_evidence", restore_artifacts)]:
        try:
            action()
        except BaseException as error:
            errors.append({"step": name, "error_kind": type(error).__name__})
    print(json.dumps({"cleanup": "FAIL" if errors else "PASS", "errors": errors}))
    return 1 if errors else 0


def main(*, key_from_stdin=False, final_product_source=False, continuation_case=False):
    selector = live_selector(continuation_case)
    require(not continuation_case or final_product_source is True,
            "Continuation case requires explicit final product source admission")
    # No child process receives this step-only environment value, including Xcode.
    key = os.environ.pop("OTZARIA_HANLIN_LIVE_API_KEY", "")
    if key_from_stdin:
        require(not key, "Choose one live credential input")
        raw = sys.stdin.buffer.read(4097)
        require(len(raw) <= 4096, "Invalid live credential input length")
        key = raw.decode("ascii").strip()
    for name, value in list(os.environ.items()):
        if key and value == key:
            os.environ.pop(name)
    # GH_TOKEN remains available to the original public-fixture installer, but
    # neither credential may appear in any admitted fixture or Native evidence.
    live = LiveAcceptance(key, os.environ.get("GH_TOKEN", ""), continuation_case=continuation_case)
    key = None
    require(not WORK.exists() and not OUT.exists(), "Preserve an existing live attempt")
    WORK.mkdir(parents=True, mode=0o700)
    OUT.mkdir(parents=True, mode=0o700)
    report = {"status": "FAIL", "selector": selector, "model": MODEL, "endpoint": ENDPOINT,
              "execution": execution_identity(),
              "native116_acceptance": False, "release114_acceptance": False, "verified_completed_provider_conversations": 0}
    artifacts = ROOT / "build/artifacts"
    matrix_code = None
    phase = "SOURCE_BEFORE"
    try:
        before = source_context(final_product_source=final_product_source)
        write(WORK / "source-before.json", before)
        prepare_selection(continuation_case=continuation_case)
        require(not os.environ.get("FAITHFUL_RUNTIME27_RELEASE_MANIFEST") and not os.environ.get("FAITHFUL_RELEASE_XCTESTRUN"),
                "Live workflow cannot import a full Release continuation")
        isolate_artifacts()
        os.environ["VALIDATING_BASELINE"] = "false"
        os.environ["FAITHFUL_RUNTIME27_MANIFEST"] = str(WORK / "selection.json")
        os.environ.pop("FAITHFUL_DIAGNOSTIC_CASES", None)
        phase = "NATIVE_MATRIX"
        try:
            matrix_code = runpy.run_path(str(ROOT / "Scripts/CI/run-faithful-ipad-matrix.py"))["main"](live_provider=live)
        except SystemExit as error:
            matrix_code = error.code if isinstance(error.code, int) else 1
        phase = "SOURCE_AFTER"
        after = source_context(final_product_source=final_product_source)
        write(WORK / "source-after.json", after)
        require(before == after, "Original source or built code changed during live execution")
        phase = "NATIVE_MATRIX"
        matrix = json.loads((artifacts / "faithful-ipad-matrix.json").read_text())
        device = matrix["devices"]
        if matrix_code != 0:
            report["matrix_failures"] = [{key: item.get(key) for key in
                ["status", "failedPhase", "error", "ownedSimulatorCleanup"]} for item in device]
        require(matrix_code == 0 and len(device) == 1 and device[0]["status"] == "EXECUTED_PASS",
                "Original live matrix did not pass; preserve its primary failure")
        phase = "STRICT_NATIVE_VERIFICATION"
        strict = json.loads((artifacts / "runtime27/verified-11.json").read_text())
        require(matrix_code == 0 and len(device) == 1 and device[0]["status"] == "EXECUTED_PASS"
                and device[0].get("ownedSimulatorCleanup") == "PASS" and strict.get("status") == "EXECUTED_PASS"
                and strict.get("required_ui_cases") == [selector] and strict.get("executed_total") == 1
                and strict.get("skipped") == 0 and strict.get("failed") == 0
                and live.removed and live.consumed and live.witness is not None and live.redactions == 0,
                "Original live acceptance did not fully pass")
        report.update(status="LIVE_ORIGINAL_HOST_CONTINUATION_NATIVE_PASS" if continuation_case else "LIVE_ORIGINAL_HOST_NATIVE_PASS",
                      verified_completed_provider_conversations=1)
        if continuation_case:
            report.update(verified_completed_original_runs=2, provider_wire_body_inspected=False)
    except BaseException as error:
        report.update(failure_phase=phase, error_kind=type(error).__name__, matrix_exit_code=matrix_code)
    finally:
        for name, action in [("private_input", lambda: live.cleanup(live.udid) if live.udid and not live.removed else None),
                             ("original_evidence", restore_artifacts)]:
            try:
                action()
                if name == "original_evidence":
                    report["prior_artifacts_restored"] = True
            except BaseException as error:
                report.update(status="FAIL", cleanup_or_restoration_error={"step": name, "error_kind": type(error).__name__})
        phase = "EVIDENCE_ADMISSION"
        try:
            raw = WORK / "artifacts"
            for name in ["source-before.json", "source-after.json", "selection.json", "declarations.json",
                         "ownership.json", "artifact-isolation.json", "fixture-container.json",
                         "fixture-query.json", "fixture-after.json", "native-witness.json", "connection-stages.json"]:
                live.admit(WORK / name, name)
            live.admit(ROOT / "build/hq-stage2/result.json", "original-build-result.json")
            live.admit(ROOT / "build/hanlin-live-preflight/app-group-resolver-interface.json",
                       "app-group-resolver-interface.json")
            live.admit(ROOT / "build/hanlin-live-preflight/python-oracle-environment.json",
                       "python-oracle-environment.json")
            for name in ["faithful-ipad-matrix.json", "test-simulator-11.log", "test-case-execution-11.json"]:
                live.admit(raw / name, name)
            for name in ["miniTest10-native-fixture-install-11.json", "miniTest10-native-fixture-install-11-attempt-1.json",
                         "miniTest10-native-fixture-install-11-before-reboot.json", "miniTest10-native-fixture-termination-11.json",
                         "miniTest10-native-fixture-termination-11-before-reboot.json"]:
                live.admit(raw / name, name)
            for name in ["verified-11.json", "verified-11.summary.json", "verified-11.tests.json", "fixture-oracle-11.json"]:
                live.admit(raw / "runtime27" / name, name)
            result = raw / "result-11.xcresult"
            if result.is_dir():
                verified_path = raw / "runtime27/verified-11.json"
                verified = json.loads(verified_path.read_text()) if verified_path.is_file() else {}
                identifier = verified.get("cases", {}).get(selector, {}).get("identifier") or selector + "()"
                details = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "test-details", "--path", str(result),
                                          "--test-id", identifier], capture_output=True, timeout=120)
                if details.returncode == 0:
                    live.scan(details.stdout)
                    write(WORK / "original-test-details.json", json.loads(details.stdout))
                    live.admit(WORK / "original-test-details.json", "original-test-details.json")
                else:
                    report.update(status="FAIL", test_details_exit_code=details.returncode)
            report.update(connection_diagnostic_status=live.connection_diagnostic_status,
                          private_input_staged=live.staged, private_input_consumed=live.consumed,
                          private_input_removed=live.removed, log_redactions=live.redactions,
                          credential_in_test_arguments=False, credential_in_child_environment=False,
                          raw_container_or_result_bundle_published=False)
            write(OUT / "result.json", report)
            files = {}
            for path in sorted(OUT.iterdir()):
                require(path.is_file() and not path.is_symlink(), "Unexpected upload member")
                live.scan(path.read_bytes())
                files[path.name] = {"sha256": digest(path), "bytes": path.stat().st_size}
            write(OUT / "admission.json", {"status": "SCANNED_ALLOWLIST_ONLY", "files": files,
                  "private_input_removed": live.removed, "provider_file_excluded": True,
                  "raw_xcresult_and_attachments_excluded": True, "raw_video_excluded": True})
            live.scan((OUT / "admission.json").read_bytes())
        except BaseException as error:
            # Never leave a partially admitted directory for upload after a leak/scan failure.
            shutil.rmtree(OUT)
            report.update(status="FAIL", failure_phase=phase, error_kind=type(error).__name__)
        live._key = None
        live._patterns.clear()
    print(json.dumps({"status": report["status"], "selector": selector, "model": MODEL,
                      "failure_phase": report.get("failure_phase"), "artifact_admitted": (OUT / "admission.json").is_file()}))
    expected_status = "LIVE_ORIGINAL_HOST_CONTINUATION_NATIVE_PASS" if continuation_case else "LIVE_ORIGINAL_HOST_NATIVE_PASS"
    return 0 if report["status"] == expected_status else 1


def invocation_options(arguments):
    allowed = {"--api-key-stdin", "--final-product-source", "--continuation-case"}
    require(len(arguments) == len(set(arguments)) and set(arguments) <= allowed,
            "Unexpected live-runner arguments")
    options = {"key_from_stdin": "--api-key-stdin" in arguments,
               "final_product_source": "--final-product-source" in arguments,
               "continuation_case": "--continuation-case" in arguments}
    require(not options["continuation_case"] or options["final_product_source"],
            "Continuation case requires explicit final product source admission")
    return options


if __name__ == "__main__":
    os.chdir(ROOT)
    if sys.argv[1:] == ["cleanup"]:
        raise SystemExit(emergency_cleanup())
    raise SystemExit(main(**invocation_options(sys.argv[1:])))
