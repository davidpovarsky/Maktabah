"""R6-only source, fresh-device and real HTTPS evidence admission.

The existing native/UI verifiers remain authoritative. These checks add exact
transport witnesses; their synthetic controls never establish native acceptance.
"""
import hashlib
import json
import math
import os
from pathlib import Path
import plistlib
import re
import shutil
import tempfile
import time
import uuid

DRIVER = "Scripts/CI/run-faithful-production-release.py"
OWNER_STATUS = "CREATED_BY_ORIGINAL_PRODUCTION_DRIVER"
SCHEMA = "otzaria.r6-fresh-simulator/1"
FORBIDDEN_DEVICE = "2F225B23-3149-4384-906F-8865483CBE41"
# Historical 29-invocation cohort only; it does not admit the expanded plan.
LEGACY_SELECTION_SHA256 = "0299a9a14b46cc2c7d1a3566be4f558a8dbba6e88c437bf9bf962b631430f05c"
# Historical version 2 bound all 35 prior R2-R5 invocations. This hash is
# metadata only and never admits the expanded version 3 execution plan.
R2_R5_SELECTION_V2_SHA256 = "fbe16d8a7214744bc468d0d52e8bc8c5aa11d61973ff98f89bf3a73a8622593b"
# Version 3 binds all 44 ordered R2-R5 invocations, including nine genuine
# cumulative Read Share journeys; the exact eight R6 cases remain mandatory.
R2_R5_SELECTION_V3_SHA256 = "d710a68b9fa03de263eeebe7221443c2d43a4801e7499f2a1ec252e094acb0f6"
CASE_PREFIX = "SystemIntegrationHanlinAcceptanceTests/"
SYSTEM_UI_CATALOGS = {
    "Applications/Shortcuts.app/he.lproj/Localizable.strings": {"shortcutsRun": "Run Shortcut"},
    "System/Library/PrivateFrameworks/WorkflowEditor.framework/he.lproj/Localizable.strings": {
        "shortcutsRunEditor": "Run Shortcut", "shortcutsStop": "Stop Shortcut", "shortcutsDone": "Done"},
    "System/Library/PrivateFrameworks/WorkflowUICore.framework/he.lproj/Localizable.strings": {
        "shortcutsShowMore": "Show More"},
}
CASES = {
    "testBackgroundHanlinCompletesThroughOriginalSDKWhileAppRemainsTerminated": ("otzaria", "sefaria", "sefariaEmbedded"),
    "testBackgroundHanlinRejectsIncompleteLimitedAndExpiredResponsesWithoutPartialAnswer": ("otzaria",),
    "testBackgroundHanlinUnavailableAndDisabledConnectionsMakeNoModelRequest": ("otzaria",),
    "testNativeHanlinActionAboveSafariUsesSelectedOriginalTextAndStopsTransport": ("otzaria",),
    "testNativeHanlinSnippetToggleRendersRetainedAnswerWithoutAnotherRequest": ("otzaria",),
    "testNativeHanlinUserCancelStopsOriginalTransportWithoutOpeningApp": ("otzaria",),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def validate_original_request(raw, fixture, source_text):
    """Recheck actual request bytes at publication and historical consumption."""
    require(isinstance(raw, bytes) and len(raw) <= 65_536, "Unbounded original provider request")
    document = json.loads(raw)
    require(document.get("stream") is True and document.get("model") == fixture["modelID"],
            "The original SDK did not request the selected streaming model")
    require(not document.get("tools") and not document.get("functions"), "Unexpected model tools")
    require(document.get("max_tokens", document.get("max_completion_tokens")) == 1_024,
            "The original model output-token bound changed")
    messages = document.get("messages", [])
    require(len(messages) == 2 and [m.get("role") for m in messages] == ["system", "user"],
            "Unexpected model history or message roles")
    user = messages[1].get("content")
    if isinstance(user, list):
        require(all(isinstance(p, dict) and set(p) <= {"type", "text"}
                    and p.get("type") == "text" and isinstance(p.get("text"), str) for p in user),
                "Unexpected non-text provider input")
        user = "".join(part["text"] for part in user)
    require(isinstance(user, str) and user.startswith("Question:\n" + fixture["question"] + "\n\nPassage reference:\n"),
            "The original request did not use the entered question")
    _, separator, text = user.partition("\n\nPassage:\n")
    require(separator and text == source_text
            and hashlib.sha256(text.encode()).hexdigest() == fixture["sourceSHA256"],
            "The model received different original passage bytes")
    return text


def validate_selection(selection):
    r2_r5 = [row for row in selection["cases"] if row.get("phase") != "R6"]
    require(hashlib.sha256(json.dumps(r2_r5, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
            == R2_R5_SELECTION_V3_SHA256,
            "R6 v3 must bind all 44 original R2-R5 invocations, order and allowances")
    expected = [{"phase": "R6", "selector": CASE_PREFIX + name, "allowanceSeconds": 300,
                 "backends": list(backends)} for name, backends in CASES.items()]
    require([row for row in selection["cases"] if row.get("phase") == "R6"] == expected,
            "R6 requires every reviewed native Hanlin/snippet/cancellation case")
    require(selection["cases"] == r2_r5 + expected,
            "The complete R6 execution selection must retain its reviewed cohort order")


def validate_owner(value, repo, revision, udid, *, parent_pid=None, now=None):
    repo = Path(repo)
    require(value.get("schema") == SCHEMA and value.get("status") == OWNER_STATUS,
            "TLS trust requires the original driver's actual creation receipt")
    require(value.get("sourceRevision") == revision and value.get("driver") == DRIVER
            and value.get("driverSHA256") == digest(repo / DRIVER), "Fresh simulator source owner changed")
    require(str(uuid.UUID(value.get("simulatorUDID", ""))).upper() == udid
            and udid != FORBIDDEN_DEVICE, "An existing/golden simulator cannot receive fixture trust")
    require(str(uuid.UUID(value.get("invocationID", ""))) == value["invocationID"], "Missing original creation invocation")
    created = value.get("creation", {})
    command = created.get("command", [])
    require(len(command) == 6 and command[:3] == ["xcrun", "simctl", "create"]
            and command[3].startswith("Faithful Release ")
            and command[4] == value.get("deviceTypeIdentifier")
            and command[5] == value.get("runtimeIdentifier")
            and created.get("exitCode") == 0 and created.get("stdout", "").strip() == udid,
            "Fresh-device proof must retain the successful original simctl-create result")
    require(isinstance(created.get("startedAt"), (int, float))
            and isinstance(created.get("finishedAt"), (int, float))
            and created["startedAt"] <= created["finishedAt"], "Missing actual device creation times")
    if parent_pid is not None:
        require(value.get("driverPID") == parent_pid, "TLS setup is not the original creation driver's child")
    if now is not None:
        require(0 <= now - created["finishedAt"] <= 7_200, "Fresh creation lease is stale")
    return value


def retain_system_ui_labels(producer):
    """Read installed UI strings as data; no private framework API is called."""
    from runtime_policy import record
    root = Path(producer.admitted_runtime["bundlePath"]) / "Contents/Resources/RuntimeRoot"
    require(root.is_dir(), "Actual admitted runtime has no system UI resources")
    labels, evidence = {}, {}
    for index, (relative, keys) in enumerate(SYSTEM_UI_CATALOGS.items()):
        path = root / relative
        require(path.is_file() and not path.is_symlink() and path.stat().st_size < 4_194_304,
                "Missing actual Hebrew Shortcuts UI catalog")
        raw = path.read_bytes(); values = plistlib.loads(raw)
        for label, key in keys.items():
            require(isinstance(values.get(key), str) and values[key], "Missing native Shortcuts label")
            labels[label] = values[key]
        destination = producer.output / "hanlin-system-ui" / (str(index) + ".strings")
        destination.parent.mkdir(exist_ok=True); destination.write_bytes(raw)
        evidence[relative] = record(destination, producer.build)
    return labels, evidence


class RuntimeTransport:
    """Only constructed after original product/corpus/device admission."""
    def __init__(self, producer, owner_path):
        from runtime_policy import record
        from hanlin_https_fixture import HTTPSPeer, generate_certificates
        self.producer, self.peer, self.private = producer, None, None
        require(owner_path is not None, "R6 requires an explicit fresh simulator owner receipt")
        owner_path = Path(owner_path)
        require(owner_path.is_file() and not owner_path.is_symlink()
                and owner_path.resolve(strict=True) == owner_path
                and owner_path.is_relative_to(producer.build.resolve()),
                "Fresh creation receipt must belong to this original build")
        owner = validate_owner(json.loads(owner_path.read_bytes()), producer.repo, producer.revision,
                               producer.udid, parent_pid=os.getppid(), now=time.time())
        devices = json.loads(producer.capture(["xcrun", "simctl", "list", "devices", "-j"],
                                              "r6-fresh-device-before-trust"))["devices"]
        matches = [(runtime, row) for runtime, rows in devices.items() for row in rows
                   if row.get("udid") == producer.udid]
        require(len(matches) == 1 and matches[0][0] == owner["runtimeIdentifier"]
                and matches[0][1].get("deviceTypeIdentifier") == owner["deviceTypeIdentifier"]
                and matches[0][1].get("state") == "Booted"
                and matches[0][1].get("name") == owner["creation"]["command"][3],
                "Actual fresh device differs from its original creation result")
        self.output = producer.output / "hanlin-https"
        self.output.mkdir()
        retained_owner = self.output / "fresh-owner.json"
        shutil.copyfile(owner_path, retained_owner)
        require(digest(retained_owner) == digest(owner_path), "Original creation receipt changed while retaining")
        self.private = tempfile.TemporaryDirectory(prefix="maktabah-r6-tls-private-")
        try:
            require(not Path(self.private.name).resolve().is_relative_to(producer.build.resolve()),
                    "Fixture private keys cannot be placed inside retained build artifacts")
            certificates = generate_certificates(self.private.name, self.output / "public-certificates")
            producer.run(["xcrun", "simctl", "keychain", producer.udid, "add-root-cert", str(certificates["ca"])],
                         "r6-install-owned-test-ca", 30)
            self.peer = HTTPSPeer(self.output / "cases", certificates, producer.revision,
                                 producer.udid, producer.build)
            receipt = {"version": 1, "scope": "Protocol fixture through original SDK, not model-quality evidence",
                "sourceRevision": producer.revision, "simulatorUDID": producer.udid,
                "fixtureID": self.peer.fixture_id, "origin": self.peer.origin,
                "freshOwner": record(retained_owner, producer.build),
                "actualDevice": record(producer.output / "r6-fresh-device-before-trust.txt", producer.build),
                "trustCommand": record(producer.output / "r6-install-owned-test-ca-attempt.json", producer.build),
                "ca": record(Path(certificates["public"]["ca"]["path"]), producer.build),
                "serverCertificate": record(Path(certificates["public"]["server"]["path"]), producer.build),
                "privateKeysRetained": False,
                "trustLifetime": "Only this newly-created worker; original production finally deletes it",
                "productTLSChanges": False, "nativeExecutions": 0}
            from hanlin_https_fixture import atomic_json
            atomic_json(self.output / "transport.json", receipt)
            producer.report["hanlinTransport"] = record(self.output / "transport.json", producer.build)
        except BaseException:
            self.close()
            raise

    def close(self):
        try:
            if self.peer is not None:
                peer, self.peer = self.peer, None
                peer.stop()
        finally:
            if self.private is not None:
                self.private.cleanup(); self.private = None


def verify_transport(root, repo, revision, udid, result, read_record):
    receipt = json.loads(read_record(root, result["hanlinTransport"]))
    require(receipt.get("version") == 1 and receipt.get("sourceRevision") == revision
            and receipt.get("simulatorUDID") == udid and receipt.get("productTLSChanges") is False
            and receipt.get("privateKeysRetained") is False, "Wrong real R6 HTTPS transport admission")
    require(re.fullmatch(r"https://127\.0\.0\.1:[1-9][0-9]{0,4}", receipt.get("origin", "")),
            "R6 provider fixture must be genuine loopback HTTPS")
    require(str(uuid.UUID(receipt["fixtureID"])) == receipt["fixtureID"], "Wrong fixture generation")
    owner = validate_owner(json.loads(read_record(root, receipt["freshOwner"])), repo, revision, udid)
    devices = json.loads(read_record(root, receipt["actualDevice"]))["devices"]
    matches = [(runtime, row) for runtime, rows in devices.items() for row in rows if row.get("udid") == udid]
    require(len(matches) == 1 and matches[0][0] == owner["runtimeIdentifier"]
            and matches[0][1].get("deviceTypeIdentifier") == owner["deviceTypeIdentifier"]
            and matches[0][1].get("name") == owner["creation"]["command"][3]
            and matches[0][1].get("state") == "Booted",
            "Missing original fresh-device observation")
    language = json.loads(read_record(root, result["language"]))
    catalogs = language.get("r6SystemUI", {})
    require(set(catalogs) == set(SYSTEM_UI_CATALOGS), "Missing native Shortcuts UI label evidence")
    for relative, keys in SYSTEM_UI_CATALOGS.items():
        values = plistlib.loads(read_record(root, catalogs[relative]))
        require(all(values.get(key) == language.get("systemLabels", {}).get(label)
                    and isinstance(values.get(key), str) and values[key] for label, key in keys.items()),
                "Shortcuts UI labels differ from the installed runtime")
    for name in ("ca", "serverCertificate"):
        require(read_record(root, receipt[name]).startswith(b"-----BEGIN CERTIFICATE-----"),
                "Missing actual public TLS certificate")
    trust = json.loads(read_record(root, receipt["trustCommand"]))
    require(trust.get("status") == "FINISHED" and trust.get("exitCode") == 0
            and trust.get("command", [])[:5] == ["xcrun", "simctl", "keychain", udid, "add-root-cert"],
            "Test trust was not installed into the exact fresh original worker")
    require(result.get("hanlinFixtureCleaned") is True, "R6 HTTPS fixture/private-key cleanup did not complete")
    return receipt


def verify_deadline_expiration(requests, events):
    """Bind natural deadline return to the original peer's actual disconnect."""
    before = [row for row in events if row["name"] == "before-deadline-expiration"]
    after = [row for row in events if row["name"] == "after-deadline-expiration"]
    require(len(before) == len(after) == 1 and not any(
        row["name"] in {"before-native-cancel", "after-native-cancel"} for row in events),
        "Automatic expiration must have exact markers and no explicit native cancellation")
    caller = after[0].get("callerElapsedSeconds")
    require(isinstance(caller, (int, float)) and not isinstance(caller, bool)
            and math.isfinite(caller) and 24 <= caller <= 35,
            "Automatic expiration did not return within the bounded actual caller interval")
    require(before[0]["requestCount"] == 3 and before[0]["activeRequests"] == 0
            and after[0]["requestCount"] == 4,
            "Automatic expiration did not follow the three actual incomplete/limited requests")
    started, returned = before[0]["monotonicSeconds"], after[0]["monotonicSeconds"]
    require(caller <= returned - started <= caller + 10,
            "Caller interval does not match the peer's before/after expiration observations")
    expired = requests[-1]
    require(expired["scenario"] == "stall" and expired["status"] == "CLIENT_DISCONNECTED"
            and started <= expired["startedMonotonic"] <= returned
            and max(started + 24, expired["startedMonotonic"]) <= expired["endedMonotonic"] <= returned + 10,
            "Automatic expiration did not cause a bounded real peer disconnect")


def verify_case(root, case, required, incoming, transport, read_record):
    value = incoming.get("hanlin", {})
    require(value.get("version") == 1 and value.get("fixtureID") == transport["fixtureID"]
            and value.get("caseID") == required["id"]
            and value.get("sourceRevision") == incoming["sourceRevision"]
            and value.get("simulatorUDID") == incoming["simulatorUDID"]
            and value.get("origin") == transport["origin"]
            and value.get("sourceSHA256") == incoming["source"]["sourceSHA256"],
            "R6 native invocation consumed a different TLS/source fixture")
    observed = json.loads(read_record(root, case["hanlinObservation"]))
    require(observed.get("fixtureID") == value["fixtureID"] and observed.get("token") == value["token"]
            and observed.get("caseID") == required["id"] and observed.get("activeRequests") == 0
            and observed.get("refusals") == []
            and observed.get("modelAttemptCount") == len(observed.get("requests", [])),
            "Original model peer still has active or mismatched requests")
    requests, events = observed.get("requests", []), observed.get("events", [])
    for request in requests:
        raw = read_record(root, request["retainedRequest"])
        validate_original_request(raw, value, incoming["source"]["text"])
        require(hashlib.sha256(raw).hexdigest() == request.get("requestSHA256")
                and request.get("sourceSHA256") == value["sourceSHA256"]
                and request.get("questionSHA256") == hashlib.sha256(value["question"].encode()).hexdigest()
                and request.get("tlsVersion") in {"TLSv1.2", "TLSv1.3"}
                and request.get("endedMonotonic", 0) >= request.get("startedMonotonic", 1)
                and request.get("status") in {"FINISH_SENT", "INTENTIONAL_EOF_WITHOUT_FINISH", "CLIENT_DISCONNECTED"},
                "Missing complete exact original HTTPS request evidence")
    name = required["selector"].removeprefix(CASE_PREFIX)
    scenarios = [row["scenario"] for row in requests]
    if name == "testBackgroundHanlinRejectsIncompleteLimitedAndExpiredResponsesWithoutPartialAnswer":
        require(scenarios == ["eof", "length", "oversize", "stall"],
                "R6 must exercise every incomplete/limited finish and automatic expiration")
        verify_deadline_expiration(requests, events)
    elif name == "testBackgroundHanlinUnavailableAndDisabledConnectionsMakeNoModelRequest":
        require(not requests and {row["name"] for row in events} >=
                {"after-unavailable-invocation", "after-disabled-invocation"},
                "Unavailable/disabled native connection invoked a model or was not exercised")
    elif name == "testNativeHanlinActionAboveSafariUsesSelectedOriginalTextAndStopsTransport":
        require(scenarios == ["stop", "stall"], "Compact original response and cancellation both required")
    elif name == "testNativeHanlinUserCancelStopsOriginalTransportWithoutOpeningApp":
        require(scenarios == ["stall"], "Native user cancellation did not reach the actual model request")
    else:
        require(scenarios == ["stop"] and requests[0]["status"] == "FINISH_SENT",
                "A complete native answer must use exactly one real successful model request")
    if "StopsTransport" in name or "UserCancel" in name:
        cancelled = requests[-1]
        markers = [row for row in events if row["name"] == "before-native-cancel"]
        require(len(markers) == 1 and cancelled["status"] == "CLIENT_DISCONNECTED"
                and 0 <= cancelled["endedMonotonic"] - markers[0]["monotonicSeconds"] <= 10,
                "Native Stop did not produce a timely real peer disconnect")
    if "SnippetToggle" in name:
        before = [row for row in events if row["name"] == "before-snippet-toggle"]
        after = [row for row in events if row["name"] == "after-snippet-toggle"]
        require(len(before) == len(after) == 1 and before[0]["requestCount"] == after[0]["requestCount"] == 1
                and before[0]["activeRequests"] == after[0]["activeRequests"] == 0
                and before[0]["monotonicSeconds"] < after[0]["monotonicSeconds"],
                "Native snippet re-evaluation made another model request or lacked actual UI evidence")
