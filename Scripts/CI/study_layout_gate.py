"""Additional Study22 gate. Original Release114/UI verifier remains unchanged.

This module validates retained observations. It never creates native observations,
changes provider text, infers a passed case, or substitutes portable controls for
Apple execution. Its test-only callers are kept outside the release CLI.
"""
from datetime import datetime, timezone
from contextlib import redirect_stdout
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import runpy
import stat
import subprocess
import tempfile
from types import SimpleNamespace
import unicodedata
import uuid
import zipfile

REPOSITORY = "davidpovarsky/Maktabah"
WORKFLOW = ".github/workflows/sefaria-embedded-validation.yml"
EVIDENCE_ARTIFACT = "study-layout-native-evidence"
RAW_ARTIFACT = "study-layout-native-raw"
SCHEMA = "otzaria.study-layout.acceptance/1"
INPUT_SCHEMA = "otzaria.study-layout.original-source-package/1"
OBSERVER = "StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle"
PAD = tuple("StudyLayoutPadAcceptanceTests/" + name for name in (
    "testOtzariaFourModesUseActualNativeReaderAndCommentary",
    "testSefariaFourModesUseActualNativeReaderAndCommentary",
    "testEmbeddedSefariaFourModesUseActualNativeReaderAndCommentary",
    "testOtzariaPaneSyncBookSwitchAndColdRestore",
    "testSefariaPaneSyncBookSwitchAndColdRestore",
    "testEmbeddedSefariaPaneSyncBookSwitchAndColdRestore",
    "testSefariaSearchManualScrollAndBookReentryPreservePosition",
    "testOtzariaSourceAndCommentaryAnnotationsUseOriginalEditor",
    "testSefariaSourceAndCommentaryAnnotationsUseOriginalEditor",
    "testEmbeddedSefariaSourceAndCommentaryAnnotationsUseOriginalEditor",
    "testOtzariaBoundariesDenseTailTwoPanesDividerAndLongTextAnnotation",
    "testSefariaBoundariesDenseTailTwoPanesDividerAndLaterFragmentAnnotation",
    "testEmbeddedSefariaBoundariesDenseTailTwoPanesDividerAndLaterFragmentAnnotation",
    "testOtzariaSameBookStudyTabsRemainIndependentAfterColdRestore",
    "testSefariaSameBookStudyTabsRemainIndependentAfterColdRestore",
    "testEmbeddedSefariaSameBookStudyTabsRemainIndependentAfterColdRestore",
    "testOtzariaActualStudyVoiceOverAndHardwareKeyboardReturn",
    "testSefariaActualStudyVoiceOverAndHardwareKeyboardReturn",
    "testEmbeddedSefariaActualStudyVoiceOverAndHardwareKeyboardReturn",
))
PHONE = tuple("StudyLayoutPhoneAcceptanceTests/" + name for name in (
    "testOtzariaCompactRotationAndDynamicType",
    "testSefariaCompactRotationAndDynamicType",
    "testEmbeddedSefariaCompactRotationAndDynamicType",
))
PROVIDER_NAMES = {"Otzaria": "otzaria", "Sefaria": "sefaria", "EmbeddedSefaria": "sefariaEmbedded"}
TAB_CASES = {"StudyLayoutPadAcceptanceTests/test" + name + "SameBookStudyTabsRemainIndependentAfterColdRestore": backend
             for name, backend in PROVIDER_NAMES.items()}
SPEECH_CASES = {"StudyLayoutPadAcceptanceTests/test" + name + "ActualStudyVoiceOverAndHardwareKeyboardReturn": backend
                for name, backend in PROVIDER_NAMES.items()}
FEATURE_JOB = "Additional Study22 and original embedded observer"
INTERACTION_DRIVERS = ("Scripts/CI/runtime27-url-delivery.py", "Scripts/CI/runtime27-hid.py",
                       "Scripts/CI/runtime27_interruption.py")
SOURCE_PATHS = ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests")
DRIVERS = (
    WORKFLOW, ".github/workflows/ios-testflight.yml",
    "Scripts/CI/study_layout_gate.py", "Scripts/CI/study-layout-native.py",
    "Scripts/CI/verify-study-layout-release-gate.py",
    "Scripts/CI/hq-stage2-focused-apple.py", "Scripts/CI/original-editor-hosted-tests.py",
    "Scripts/CI/runtime27-release-manifest.json", "Scripts/CI/runtime27_release_handoff.py",
    "Scripts/CI/runtime27_release_private_handoff.py", "Scripts/CI/hq-stage2-focused-apple.inputs.json",
    "Scripts/CI/prepare-faithful-ipad-fixtures.py", "tools/verify_xcresult_zero_skips.py",
    "Scripts/CI/runtime27-release-stages.py", "Scripts/CI/original_editor_sdk_routes.py",
    "Scripts/CI/miniapps-simulator-containers.py", "Scripts/CI/select-runtime27-toolchain.py",
) + INTERACTION_DRIVERS
RPCS = {
    "01-resource-before": ("runtime.actionContract", None),
    "02-source": ("text.load", {"ref": "Genesis 1", "context": True, "fallbackOnDefaultVersions": True}),
    "03-target": ("text.load", {"ref": "Rashi on Genesis 1", "context": True, "fallbackOnDefaultVersions": True}),
    "04-links": ("relationships.links", {"ref": "Genesis 1", "online": True}),
    "05-ramban-text": ("text.load", {"ref": "Ramban on Genesis 1:1", "context": True, "fallbackOnDefaultVersions": True}),
    "06-ramban-versions": ("text.versions", {"ref": "Ramban on Genesis"}),
    "07-first-verse-links": ("relationships.links", {"ref": "Genesis 1:1", "online": True}),
    "08-catalog": ("catalog.toc", {}),
    "09-source-toc": ("navigation.textToc", {"title": "Genesis"}),
    "10-second-target": ("text.load", {"ref": "Sforno on Genesis 1:11", "context": True, "fallbackOnDefaultVersions": True}),
    "11-rashi-dense": ("text.load", {"ref": "Rashi on Genesis 1:11", "context": True, "fallbackOnDefaultVersions": True}),
    "12-rashi-later": ("text.load", {"ref": "Rashi on Genesis 1:16", "context": True, "fallbackOnDefaultVersions": True}),
    "13-resource-after": ("runtime.actionContract", None),
}
MAX_FILE = 20_000_000
MAX_CORE_ARCHIVE = 512 * 1024**2
MAX_CORE_EXPANDED = 1024**3
LOCAL_STUDY_KIND = "LOCAL_MAC_STUDY22"


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()


def digest(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1024**2), b""):
            h.update(block)
    return h.hexdigest()


def relative(value, flat=False):
    require(isinstance(value, str) and value and "\\" not in value and ":" not in value,
            "Invalid retained relative path")
    p = PurePosixPath(value)
    require(not p.is_absolute() and all(x not in {"", ".", ".."} for x in p.parts)
            and p.as_posix() == value, "Unsafe retained path")
    require(not flat or (len(p.parts) == 1 and ".." not in value), "Original source evidence must be flat")
    return value


def file_bytes(root, name, limit=MAX_FILE):
    root = Path(root).resolve(strict=True)
    path = root / relative(name)
    require(path.is_file() and not path.is_symlink() and path.resolve(strict=True) == path,
            "Missing/redirected retained file: " + name)
    require(0 < path.stat().st_size <= limit, "Empty/oversized retained file: " + name)
    data = path.read_bytes()
    require(0 < len(data) <= limit, "Retained file changed size")
    return data


def read(root, name):
    return json.loads(file_bytes(root, name))


def record(root, name):
    data = file_bytes(root, name)
    return {"path": name, "bytes": len(data), "sha256": sha(data)}


def checked_record(root, row):
    require(isinstance(row, dict) and set(row) == {"path", "bytes", "sha256"}, "Malformed file record")
    require(type(row["bytes"]) is int and 0 < row["bytes"] <= MAX_FILE
            and re.fullmatch(r"[a-f0-9]{64}", row["sha256"] or ""), "Invalid file hash/size")
    require(record(root, row["path"]) == row, "Retained file bytes/hash changed: " + row["path"])
    return read(root, row["path"])


def inventory(root, exclude=("RESULT.json",)):
    root = Path(root).resolve(strict=True)
    rows = []
    for path in sorted(root.rglob("*")):
        require(not path.is_symlink(), "Evidence contains a symlink")
        if path.is_file():
            name = path.relative_to(root).as_posix()
            if name not in exclude:
                rows.append(record(root, name))
    require(rows and len({r["path"].casefold() for r in rows}) == len(rows), "Empty/colliding file inventory")
    return rows


def unchanged_source_file(root, name):
    root = Path(root)
    raw = file_bytes(root, name)
    committed = subprocess.check_output(["git", "show", "HEAD:" + name], cwd=root)
    # This exception is confined to committed source text. Provider files,
    # downloaded assets, oracle attachments and XCTest exports stay byte-exact.
    if raw.replace(b"\r\n", b"\n") != committed.replace(b"\r\n", b"\n"):
        return False
    actual = subprocess.check_output(["git", "hash-object", "--path", name, name], cwd=root).strip()
    expected = subprocess.check_output(["git", "rev-parse", "HEAD:" + name], cwd=root).strip()
    return actual == expected


def source_identity(root):
    root = Path(root)
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=root).decode().strip()
    result = {"checkout_sha": git("rev-parse", "HEAD"),
              "trees": {p: git("rev-parse", "HEAD:" + p) for p in SOURCE_PATHS}, "drivers": {}}
    for name in DRIVERS:
        raw = (root / name).read_bytes()
        require(unchanged_source_file(root, name), "Modified release driver: " + name)
        result["drivers"][name] = sha(raw)
    for folder in ("Maktabah-iOSUITests", "Maktabah-iOSNativeTests"):
        # Xcode synchronized groups compile extra files as well as the named
        # observer. Bind the complete Swift file set, including untracked files.
        expected = sorted(p for p in git("ls-tree", "-r", "--name-only", "HEAD", "--", folder).splitlines()
                          if p.endswith(".swift"))
        actual = sorted(p.relative_to(root).as_posix() for p in (root / folder).rglob("*.swift"))
        require(expected and actual == expected, "Modified synchronized native/UI test file set")
        for name in expected:
            require(unchanged_source_file(root, name), "Modified native/UI test bytes: " + name)
    return result


def timestamp(value):
    require(isinstance(value, str), "Missing observation time")
    result = datetime.fromisoformat(value.replace("Z", "+00:00"))
    require(result.tzinfo is not None, "Ambiguous observation time")
    return result


def verify_run(run, expected_sha, now=None):
    require(run.get("status") == "completed" and run.get("conclusion") == "success",
            "Study acceptance run is not completed successfully")
    require(run.get("head_sha") == expected_sha and re.fullmatch(r"[a-f0-9]{40}", expected_sha or ""),
            "Study acceptance belongs to another candidate")
    require(run.get("event") == "workflow_dispatch" and run.get("path", "").split("@")[0] == WORKFLOW,
            "Study acceptance must use the original validation workflow")
    require(type(run.get("id")) is int and run["id"] > 0 and type(run.get("run_attempt")) is int
            and run["run_attempt"] > 0, "Missing actual workflow/run attempt")
    for key in ("repository", "head_repository"):
        require(run.get(key, {}).get("full_name") == REPOSITORY, "Foreign acceptance repository")
    age = ((now or datetime.now(timezone.utc)) - timestamp(run["updated_at"])).total_seconds()
    require(0 <= age <= 24 * 3600, "Stale/future Study acceptance")


def verify_artifact_metadata(row, run, name, expected=None):
    require(row.get("name") == name and row.get("expired") is False
            and type(row.get("id")) is int and row["id"] > 0
            and type(row.get("size_in_bytes")) is int and row["size_in_bytes"] > 0,
            "Missing/expired acceptance artifact")
    require(re.fullmatch(r"sha256:[a-f0-9]{64}", row.get("digest", "")), "Missing authenticated artifact digest")
    producer = row.get("workflow_run", {})
    require(producer.get("id") == run["id"] and producer.get("head_sha") == run["head_sha"],
            "Artifact belongs to another source/run")
    require(timestamp(run["created_at"]) <= timestamp(row["created_at"]) <= timestamp(run["updated_at"]),
            "Artifact time is outside its authentic run")
    if expected:
        require(row["id"] == expected.get("id") and row["digest"] == expected.get("digest")
                and row["name"] == expected.get("name"), "Raw native artifact binding differs")


def source_descriptor(value):
    require(isinstance(value, dict) and set(value) == {"repository", "release_id", "asset_id", "bytes", "sha256"}
            and value["repository"] == REPOSITORY
            and all(type(value[k]) is int and value[k] > 0 for k in ("release_id", "asset_id", "bytes"))
            and value["bytes"] <= MAX_CORE_ARCHIVE and re.fullmatch(r"[a-f0-9]{64}", value["sha256"] or ""),
            "Missing/invalid explicit original source asset descriptor")
    return value


def verify_source_asset_metadata(descriptor, release, assets):
    value = source_descriptor(descriptor)
    require(release.get("id") == value["release_id"] and release.get("draft") is True
            and "published_at" in release and release["published_at"] is None,
            "Source package must be the exact private draft release")
    rows = [row for row in assets if row.get("id") == value["asset_id"]]
    require(len(rows) == 1 and rows[0].get("size") == value["bytes"]
            and rows[0].get("digest") == "sha256:" + value["sha256"] and rows[0].get("state") == "uploaded"
            and isinstance(rows[0].get("name"), str) and rows[0]["name"].endswith(".zip"),
            "Actual source asset does not match the explicit descriptor")
    require(sum(row.get("name") == rows[0]["name"] for row in assets) == 1, "Ambiguous original source asset name")
    return {key: rows[0][key] for key in ("id", "name", "size", "digest", "state")}


def verify_source_asset_binding(root, authentic, *, native_pending=False):
    proof = read(root, "source-asset.json")
    descriptor = source_descriptor(proof.get("descriptor"))
    original = verify_source_asset_metadata(descriptor, proof["release"], [proof["asset"]])
    if native_pending:
        require(authentic is None, "Pending native verification cannot substitute authenticated source metadata")
    else:
        require(isinstance(authentic, dict), "Missing independently authenticated original source asset")
        require(verify_source_asset_metadata(descriptor, authentic["release"], authentic["assets"]) == original,
                "Retained original source asset identity differs")
        require(authentic.get("archive") == {"bytes": descriptor["bytes"], "sha256": descriptor["sha256"]},
                "Downloaded original source archive differs")
        require(authentic.get("files") == inventory(Path(root) / "source", exclude=()),
                "Native source files differ from the authenticated original source archive")
    return descriptor


def extract_archive(archive, destination, *, flat=False):
    archive, destination = Path(archive), Path(destination)
    require(archive.is_file() and archive.stat().st_size <= MAX_CORE_ARCHIVE, "Oversized evidence archive")
    require(not destination.exists(), "Refusing to overwrite retained evidence")
    with zipfile.ZipFile(archive) as zipped:
        rows = zipped.infolist()
        require(rows and len(rows) <= 4096, "Empty/oversized evidence inventory")
        names = [relative(x.filename, flat=flat) for x in rows]
        require(len(set(n.casefold() for n in names)) == len(names), "Duplicate/colliding archive members")
        require(sum(x.file_size for x in rows) <= MAX_CORE_EXPANDED, "Oversized expanded evidence")
        for row in rows:
            mode = row.external_attr >> 16
            require(not row.is_dir() and not stat.S_ISLNK(mode)
                    and stat.S_IFMT(mode) in (0, stat.S_IFREG) and not row.flag_bits & 1
                    and 0 < row.file_size <= MAX_FILE, "Nonregular/empty/encrypted/oversized artifact member")
        destination.mkdir(parents=True)
        for row in rows:
            output = destination / row.filename
            output.parent.mkdir(parents=True, exist_ok=True)
            with output.open("xb") as stream:
                stream.write(zipped.read(row))


def verify_observation(root, result_name="RESULT.json", prefix=""):
    observed = read(root, result_name)
    require(observed.get("status") == "PASS" and observed.get("backend") == "sefariaEmbedded"
            and observed.get("originalNativeRuntime") is True and observed.get("studyGraphUsed") is False,
            "Missing genuine original embedded observation")
    require(observed.get("sourceRef") == "Genesis 1" and observed.get("targetRef") == "Rashi on Genesis 1"
            and observed.get("pairedTargetRef") == "Ramban on Genesis 1:1:1"
            and observed.get("pairedAnchorRef") == "Genesis 1:1", "Wrong original observer request scope")
    epoch = observed.get("sessionEpoch")
    require(type(epoch) is int and epoch >= 0, "Missing original session epoch")
    rows = observed.get("artifacts", [])
    require(len(rows) == len(RPCS) and [r.get("label") for r in rows] == list(RPCS),
            "Missing/duplicate/reordered original RPC observations")
    nonces, requests, payloads = [], set(), {}
    for item in rows:
        label = item["label"]
        method, expected = RPCS[label]
        request_bytes = file_bytes(root, prefix + label + "-request.json")
        envelope_bytes = file_bytes(root, prefix + label + "-response.json")
        raw = file_bytes(root, prefix + label + "-result.json")
        request, envelope = json.loads(request_bytes), json.loads(envelope_bytes)
        require(item.get("method") == method and item.get("status") == "success"
                and item.get("sessionGeneration") == epoch
                and item.get("requestSHA256") == sha(request_bytes)
                and item.get("responseSHA256") == sha(envelope_bytes)
                and item.get("responseBytes") == len(envelope_bytes)
                and item.get("resultSHA256") == sha(raw) and item.get("resultBytes") == len(raw),
                "Original RPC file identity changed: " + label)
        require(envelope.get("protocolVersion") == "1.0" and envelope.get("status") == "success"
                and envelope.get("backendID") == "sefariaEmbedded" and envelope.get("sessionGeneration") == epoch
                and envelope.get("error") is None and isinstance(envelope.get("resultJson"), str)
                and envelope["resultJson"].encode() == raw, "Foreign/failed/substituted original RPC envelope")
        request_id = envelope.get("requestID")
        require(isinstance(request_id, str) and request_id and request_id not in requests, "Aliased original request")
        requests.add(request_id)
        if expected is not None:
            require(request == expected, "Wrong original request: " + label)
            payloads[label] = {"bytes": len(raw), "sha256": sha(raw)}
        else:
            require(isinstance(request, dict) and set(request) == {"nonce"}, "Missing original resource nonce")
            uuid.UUID(request["nonce"])
            proof = json.loads(raw)
            require(proof.get("contract") == "chavrusa.actions.search-fidelity.v1"
                    and proof.get("searchFidelitySchema") == 1 and proof.get("resourcesStable") is True
                    and proof.get("nonce") == request["nonce"], "Original resource fence failed")
            nonces.append(request["nonce"])
    require(len(set(nonces)) == 2, "Reused original before/after resource nonce")
    for key in ("sourceNonemptySegments", "targetNonemptySegments", "secondTargetNonemptySegments",
                "originalRelationshipCount", "pairedOriginalRelationshipCount"):
        require(type(observed.get(key)) is int and observed[key] > 0, "Empty original provider response")
    for key, minimum in (("denseTargetNonemptySegments", 4), ("laterTargetNonemptySegments", 1)):
        require(type(observed.get(key)) is int and observed[key] >= minimum, "Missing original Rashi section content")
    require(isinstance(observed.get("secondWorkAnchoredOriginalTargets"), list)
            and observed["secondWorkAnchoredOriginalTargets"]
            and all(isinstance(ref, str) and ref for ref in observed["secondWorkAnchoredOriginalTargets"]),
            "Missing actual anchored second-work targets")
    return {"result_sha256": sha(file_bytes(root, result_name)), "session_epoch": epoch, "payloads": payloads,
            "resource_nonces": sorted(nonces), "request_ids": sorted(requests)}


def verify_input_package(root, source):
    package = read(root, "STUDY_INPUTS.json")
    require(package.get("schema") == INPUT_SCHEMA and package.get("kind") == "ACTUAL_PROVIDER_SOURCE_NOT_UI",
            "Wrong source package; no UI-derived/synthetic oracle")
    require(package.get("source_trees") == {p: source["trees"][p] for p in ("Source", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests")},
            "Source package belongs to different app/test sources")
    rows = package.get("files", [])
    require(rows == inventory(root, exclude=("STUDY_INPUTS.json",)), "Original source package inventory differs")
    require(all(relative(r["path"], flat=True) for r in rows), "Nonflat original source package")
    oracle = checked_record(root, package["oracle"])
    require(oracle.get("schemaVersion") == 1 and oracle.get("kind") == "ACTUAL_PROVIDER_SOURCE_NOT_UI",
            "Unsupported original oracle schema")
    cases = oracle.get("cases", [])
    require(len(cases) == 3 and {c.get("backend") for c in cases} == {"otzaria", "sefaria", "sefariaEmbedded"},
            "All three genuine providers are mandatory")
    by_path = {row["path"]: row for row in rows}
    for case in cases:
        require(case.get("evidence") and case.get("extendedCoverage"), "Incomplete original provider witnesses")
        for evidence in case["evidence"]:
            name = relative(evidence["relativePath"], flat=True)
            require(by_path.get(name) == {"path": name, "bytes": evidence["bytes"], "sha256": evidence["sha256"]},
                    "Oracle source witness is absent or changed")
    original = verify_observation(root, "embedded-original-RESULT.json", "embedded-original-")
    require(package.get("embedded_payloads") == original["payloads"], "Original embedded payload binding differs")
    embedded = next(c for c in cases if c["backend"] == "sefariaEmbedded")
    required_names = {"embedded-original-RESULT.json"} | {
        "embedded-original-" + label + "-" + role + ".json" for label in RPCS for role in ("request", "response", "result")}
    require(required_names <= {e["relativePath"] for e in embedded["evidence"]},
            "Embedded oracle omitted original request/envelope/fence/version witnesses")
    return package


def verify_device(row, family, tree):
    require(row.get("family") == family and row.get("udid") and row.get("runtime", {}).get("version", "").split(".")[0] == "27",
            "Wrong/missing actual device family/runtime")
    native = row.get("device", {})
    dtype = row.get("device_type", {})
    require(native.get("udid") == row["udid"] and native.get("deviceTypeIdentifier") == dtype.get("identifier")
            and dtype.get("name", "").startswith(family + " ")
            and dtype.get("identifier", "").startswith("com.apple.CoreSimulator.SimDeviceType."),
            "Actual CoreSimulator device/type binding differs")
    require(family != "iPad" or "13-inch" in dtype["name"], "Study iPad acceptance requires the actual 13-inch device")
    devices = tree.get("devices", [])
    require(len(devices) == 1 and devices[0].get("deviceId") == row["udid"]
            and devices[0].get("osVersion") == row["runtime"]["version"], "xcresult ran on another device/OS")


def attachment_bindings(root, selectors, prefix, device, target, guard):
    """Read Apple's retained export manifest; bind exact bytes to every case.

    Schema precedent: the unchanged reader-groups100-v40-focused-native.py and
    retained native-fresh-read-45034727427/captures/manifest.json.
    """
    manifest = read(root, "manifest.json")
    require(isinstance(manifest, list), "Missing original attachment export manifest")
    selected, used = {}, set()
    for case in selectors:
        rows = []
        for row in manifest:
            require(isinstance(row, dict), "Malformed exported attachment entry")
            identifier = row.get("testIdentifier", "")
            if identifier and guard["case_id"](identifier) == case:
                rows.append(row)
        require(len(rows) == 1, "Missing/duplicate exported attachment case: " + case)
        row = rows[0]
        url = row.get("testIdentifierURL", "")
        require("/" + target + "/" in url and guard["case_id"](url) == case,
                "Attachment belongs to another test target/case")
        attachments = row.get("attachments")
        require(isinstance(attachments, list), "Missing original attachment rows")
        matches = [a for a in attachments if isinstance(a, dict)
                   and a.get("suggestedHumanReadableName", "").startswith(prefix + "_")]
        require(len(matches) == 1, "Missing/duplicate exact native oracle attachment: " + case)
        actual = matches[0]
        name = relative(actual.get("exportedFileName"), flat=True)
        require(name.endswith(".json"), "Native oracle attachment is not JSON")
        uuid.UUID(name[:-5])
        require(name not in used and actual.get("deviceId") == device
                and actual.get("isAssociatedWithFailure") is False,
                "Reused/wrong-device/failure attachment")
        used.add(name)
        selected[case] = record(root, name)
    return selected


def spoken_text(value):
    require(isinstance(value, str), "Missing literal VoiceOver output")
    text = "".join(c for c in unicodedata.normalize("NFD", value) if not unicodedata.category(c).startswith("M"))
    return " ".join("".join(c if c.isalnum() else " " for c in text).lower().split())


def spoken_phrase(value):
    words = []
    for word in spoken_text(value).split():
        words.append(word)
        if len(words) >= 3 and len(" ".join(words)) >= 10:
            break
    result = " ".join(words)
    require(len(result) >= 10, "Independent source has no meaningful spoken phrase")
    return result


def native_tab_state(value, backend, scenario):
    fields = {"id", "backend", "workKey", "mode", "selectedGroupIDs", "leftGroupID", "rightGroupID",
              "activeSourceLocator", "collapsedSourceIDs", "syncEnabled"}
    require(isinstance(value, dict) and set(value) == fields, "Missing recorded actual Study tab fields")
    uuid.UUID(value["id"])
    require(value["backend"] == backend and value["workKey"] == scenario["workKey"]
            and value["activeSourceLocator"].startswith(backend + "|" + scenario["workKey"] + "|")
            and type(value["syncEnabled"]) is bool, "Study tab belongs to another provider/work")
    for key in ("selectedGroupIDs", "collapsedSourceIDs"):
        require(isinstance(value[key], list) and all(isinstance(x, str) for x in value[key])
                and len(set(value[key])) == len(value[key]), "Invalid native Study tab preferences")
    require(isinstance(value["leftGroupID"], str) and isinstance(value["rightGroupID"], str),
            "Missing native commentary pane identity")


def verify_study_interactions(root, source, result, package, device, guard):
    """Require six actual case attachments plus the unchanged native transports.

    Raw speech is retained exactly; normalization is confined to comparing a
    spoken phrase with its independently supplied original source text. It never
    changes an oracle, RPC, xcresult export or attachment digest.
    """
    root = Path(root)
    folder = root / "ipad/transports"
    receipt = read(folder, "RESULT.json")
    require(receipt.get("status") == "ORIGINAL_OWNED_INTERACTIONS_COMPLETED"
            and receipt.get("udid") == device["udid"] and receipt.get("xcodebuild_exit_code") == 0,
            "Missing completed original owned interaction services")
    require(receipt.get("drivers") == {p: source["drivers"][p] for p in INTERACTION_DRIVERS},
            "Interaction services are not bound to the exact original drivers")
    require(receipt.get("cleanup") == {"url": "STOPPED", "hid": "STOPPED"},
            "Original owned interaction service cleanup is unverified")
    start, end = timestamp(receipt["started_at"]), timestamp(receipt["completed_at"])
    require(timestamp(result["started_at"]) <= start <= end <= timestamp(result["completed_at"]),
            "Interaction services are outside the actual native attempt")
    for name, transport in (("url", "simctl-system-openurl"), ("hid", "idb-real-HID")):
        ready = read(folder, name + "-ready.json")
        require(set(ready) == {"udid", "transport"} and ready["udid"] == device["udid"]
                and ready["transport"] == transport, "Original transport readiness belongs to another device")
    hid_driver = runpy.run_path(str(Path(__file__).with_name("runtime27-hid.py")))
    tools = read(folder, "hid-tools.json")
    require(tools.get("version") == hid_driver["VERSION"] and tools.get("asset_sha256") == hid_driver["ASSETS"]
            and tools.get("registry") == "NOT_USED_DIRECT_DOMAIN_SOCKET" and tools.get("ui_acceptance") == "NOT_RUN",
            "Original pinned native HID preparation is missing or changed")

    def events(name, selectors, prefix, transport, extra):
        actual = [json.loads(line) for line in file_bytes(folder, name + "-events.jsonl").splitlines() if line]
        require(len(actual) == len(selectors), "Missing/duplicate original " + name + " transport events")
        nonces = set()
        for event in actual:
            require(isinstance(event, dict) and set(event) == {"udid", "transport", "delivered", "nonce", "time"} | extra
                    and event["udid"] == device["udid"] and event["transport"] == transport
                    and event["delivered"] is True and type(event["time"]) in (int, float),
                    "Foreign/failed original " + name + " transport event")
            nonce = str(uuid.UUID(event["nonce"]))
            require(nonce not in nonces and start.timestamp() <= event["time"] <= end.timestamp(),
                    "Replayed/stale original interaction nonce")
            nonces.add(nonce)
            if name == "hid":
                uuid.UUID(event["request_id"])
                require(type(event["key"]) is int and event["key"] == 41, "Study keyboard scope is original HID Escape only")
        attachments = attachment_bindings(root / "ipad" / (name + "-attachments"), selectors, prefix,
                                          device["udid"], "Maktabah-iOSUITests", guard)
        selected = {case: read(root / "ipad" / (name + "-attachments"), row["path"])
                    for case, row in attachments.items()}
        require(sorted(canonical(v) for v in selected.values()) == sorted(canonical(v) for v in actual),
                "Original transport events differ from the actual per-case acknowledgments")
        return selected, nonces

    urls, url_nonces = events("url", TAB_CASES, "study-same-book-original-url-transport", "simctl-system-openurl", set())
    _, hid_nonces = events("hid", SPEECH_CASES, "r27-hid-transport-only-41", "idb-real-HID", {"request_id", "key"})
    require(url_nonces.isdisjoint(hid_nonces), "Native interaction nonces are reused across services")
    oracle = read(root / "source", package["oracle"]["path"])
    scenarios = {row["backend"]: row for row in oracle["cases"]}
    tabs = attachment_bindings(root / "ipad/same-book-proofs", TAB_CASES, "study-same-book-isolation-proof",
                               device["udid"], "Maktabah-iOSUITests", guard)
    for case, backend in TAB_CASES.items():
        proof = read(root / "ipad/same-book-proofs", tabs[case]["path"])
        scenario = scenarios[backend]
        require(proof.get("schema") == "otzaria.study-same-book-native/1" and proof.get("backend") == backend
                and proof.get("workKey") == scenario["workKey"] and proof.get("sectionLocator") == scenario["sectionLocator"]
                and proof.get("oracleSHA256") == package["oracle"]["sha256"], "Wrong same-book native source proof")
        original, duplicate = proof["original"], proof["duplicate"]
        for value in (original, duplicate, proof["restoredOriginal"], proof["restoredDuplicate"]):
            native_tab_state(value, backend, scenario)
        require(uuid.UUID(original["id"]) != uuid.UUID(duplicate["id"]), "Same-book tabs reused one document UUID")
        require(original["mode"] == "page" and original["selectedGroupIDs"] == [scenario["groupID"]]
                and original["activeSourceLocator"] == scenario["first"]["sourceLocator"]
                and duplicate["mode"] == "parallel" and duplicate["selectedGroupIDs"] == []
                and duplicate["activeSourceLocator"] == scenario["later"]["sourceLocator"],
                "Same-book mode/group/anchor isolation was not observed")
        require(proof["restoredOriginal"] == original and proof["restoredDuplicate"] == duplicate,
                "Same-book cold restore changed actual tab preferences")
        before = [str(uuid.UUID(value)) for value in proof["beforeDocumentIDs"]]
        after = [str(uuid.UUID(value)) for value in proof["afterDocumentIDs"]]
        require(len(set(before)) == len(before) and len(set(after)) == len(after)
                and str(uuid.UUID(original["id"])) in before and str(uuid.UUID(duplicate["id"])) not in before
                and set(after) == set(before) | {str(uuid.UUID(duplicate["id"]))},
                "Original same-book navigation lost, duplicated or replaced documents")
        transport = proof["transport"]
        require(transport.get("nonce") == urls[case]["nonce"]
                and re.fullmatch(r"[1-9][0-9]*", transport.get("beforePID", ""))
                and transport["beforePID"] == transport.get("afterPID"), "Same-book route restarted/substituted the app")
        require(proof.get("originalWasManuallyDetached") is True and proof.get("duplicateInheritedDetachment") is False
                and type(proof.get("originalDetachVisibleOnReturn")) is bool,
                "Actual first-tab detachment and duplicate independence are missing")

    speech = attachment_bindings(root / "ipad/speech-proofs", SPEECH_CASES, "study-native-voiceover-keyboard-proof",
                                 device["udid"], "Maktabah-iOSUITests", guard)
    for case, backend in SPEECH_CASES.items():
        proof = read(root / "ipad/speech-proofs", speech[case]["path"])
        scenario = scenarios[backend]
        require(proof.get("schema") == "otzaria.study-voiceover-native/1" and proof.get("backend") == backend
                and proof.get("workKey") == scenario["workKey"] and proof.get("oracleSHA256") == package["oracle"]["sha256"],
                "Wrong native Study speech/source proof")
        expected = {"layout-menu": ["ספר", "מקראות גדולות", "צורת הדף", "מקביל"],
                    "integrated-content": ["מפרשים", "הסתרת המפרשים", spoken_phrase(scenario["first"]["sourceExcerpt"]),
                                           spoken_phrase(scenario["first"]["targetExcerpt"])],
                    "commentary-menu": [scenario["groupTitle"], "ניקוי הבחירה"],
                    "page-controls": ["רוחב אזור הפירוש", "חזרה לסנכרון עם המקור"]}
        stages = proof.get("stages")
        require(isinstance(stages, list) and [s.get("name") for s in stages] == list(expected),
                "Missing/duplicate native Study speech stage")
        for stage in stages:
            require(stage.get("expected") == expected[stage["name"]], "Speech expectations differ from the original UI/source")
            outputs = stage.get("speech")
            require(isinstance(outputs, list) and 2 <= len(outputs) <= 321
                    and outputs[0].get("direction") == "forward"
                    and all(set(o) == {"direction", "utterance"} and o["direction"] in {"forward", "backward"}
                            and isinstance(o["utterance"], str) and o["utterance"] for o in outputs)
                    and any(o["direction"] in {"forward", "backward"} for o in outputs),
                    "Actual VoiceOver navigation outputs are missing")
            require(all(any(spoken_text(phrase) in spoken_text(o["utterance"]) for o in outputs)
                        for phrase in expected[stage["name"]]), "Actual VoiceOver did not speak required Study content/control")
        before, after = proof["keyboardBefore"], proof["keyboardAfter"]
        native_tab_state(before, backend, scenario); native_tab_state(after, backend, scenario)
        require(before == after and before["mode"] == "page" and before["selectedGroupIDs"] == [scenario["groupID"]]
                and before["activeSourceLocator"] == scenario["first"]["sourceLocator"]
                and type(proof.get("keyboardUsage")) is int and proof["keyboardUsage"] == 41
                and proof.get("resumeRemoved") is True and re.fullmatch(r"[1-9][0-9]*", proof.get("beforePID", ""))
                and proof["beforePID"] == proof.get("afterPID")
                and proof.get("scope") == "ACTUAL_STUDY_SPEECH_AND_ORIGINAL_HID_ESCAPE_RETURN_NOT_FULL_KEYBOARD_TRAVERSAL",
                "Original native keyboard return changed Study state or exceeded its actual scope")


def verify_native_case(summary, tree, log, device, guard):
    """Unit-observer verification is separate; never relax the original UI parser."""
    require(summary.get("result") == "Passed" and summary.get("totalTestCount") == 1
            and summary.get("passedTests") == 1 and summary.get("failedTests") == 0
            and summary.get("skippedTests") == 0 and summary.get("expectedFailures") == 0
            and summary.get("testFailures") == [], "Original native observer did not pass exactly once")
    verify_device(device, "iPad", tree)
    found = []
    def walk(node, bundle=None, suite=None):
        require(isinstance(node, dict), "Invalid native result node")
        require(node.get("result") in (None, "Passed", "Success"), "Nonpassing native result node")
        kind = node.get("nodeType")
        if kind == "Unit test bundle":
            bundle = node.get("name", "").removesuffix(".xctest")
        elif kind == "UI test bundle":
            raise ValueError("A UI result cannot replace the original hosted observer")
        elif kind == "Test Suite":
            suite = node.get("name", "").split(".")[-1]
        elif kind == "Test Case":
            require(bundle == "Maktabah-iOSNativeTests" and node.get("result") == "Passed", "Wrong native target")
            identifier = node.get("testIdentifier") or node.get("nodeIdentifier") or str(suite) + "/" + node.get("name", "")
            found.append(guard["case_id"](identifier))
        children = node.get("children", [])
        require(isinstance(children, list), "Corrupt native result children")
        for child in children:
            walk(child, bundle, suite)
    require(isinstance(tree.get("testNodes"), list), "No actual native test tree")
    for node in tree["testNodes"]:
        walk(node)
    require(found == [OBSERVER], "Missing/duplicate/foreign original observer")
    logs = guard["parse_xcodebuild_log"](log)
    require(logs == {"passed": [OBSERVER], "failed": [], "skipped": [], "executed": 1},
            "Native log does not prove the same sole observer")
    require(re.search(r"^\*\* TEST(?: EXECUTE)? SUCCEEDED \*\*\s*$", log, re.M)
            and not re.search(r"^\*\* TEST(?: EXECUTE| BUILD)? (?:FAILED|CANCELLED|ABORTED) \*\*", log, re.M),
            "Missing/contradictory native execution footer")


def verify_single_log_execution(log, expected):
    observed = []
    for line in log.splitlines():
        match = re.search(r"Test Case '-\[(\S+)\s+(test\w+)\]'\s+(passed|failed|skipped)", line)
        if not match:
            match = re.search(r"Test [Cc]ase '(\w+)\.(test\w+)\(\)'\s+(passed|failed|skipped)", line)
        if match:
            require(match[3] == "passed", "Nonpassing raw XCTest outcome")
            observed.append(match[1].split(".")[-1] + "/" + match[2])
    require(len(observed) == len(expected) and set(observed) == set(expected),
            "Raw XCTest log has missing/duplicate/foreign executions")


def verify_build_binding(root, source, run, result, producer_jobs, imported_assets):
    repository = Path(__file__).resolve().parents[2]
    transfer = runpy.run_path(str(repository / "Scripts/CI/runtime27_release_handoff.py"))
    handoff = read(root, "build/original-handoff.json")
    proof = read(root, "build/handoff-import.json")
    context = handoff.get("context", {})
    require(context.get("repository") == REPOSITORY and context.get("workflow") == WORKFLOW
            and context.get("checkout_sha") == source["checkout_sha"]
            and context.get("run_id") == run["id"] and context.get("run_attempt") == run["run_attempt"],
            "Original build context belongs to another source/run/attempt")
    require(context.get("trees") == {p: source["trees"][p] for p in ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests")}
            and context.get("release_manifest_sha256") == source["drivers"]["Scripts/CI/runtime27-release-manifest.json"]
            and context.get("inputs_sha256") == source["drivers"]["Scripts/CI/hq-stage2-focused-apple.inputs.json"]
            and context.get("workflow_sha256") == source["drivers"][WORKFLOW], "Original build driver/source context differs")
    # This unchanged verifier checks full archive/member/product closure, modes,
    # protocols and symlinks. No reduced parallel interpretation replaces it.
    transfer["validate_receipt"](handoff, context, "build", proof.get("archive_sha256"))
    for retained, original in (("build/original-build.json", "build/hq-stage2/result.json"),
                               ("build/observer-build.json", "build/hq-stage2/study-observer-build.json")):
        matches = [m for m in handoff["members"] if m["path"] == original]
        data = file_bytes(root, retained)
        require(len(matches) == 1 and matches[0]["kind"] == "file"
                and matches[0]["sha256"] == sha(data) and matches[0]["bytes"] == len(data),
                "Build observation is not carried by the authenticated original handoff")
    jobs = producer_jobs if producer_jobs is not None else [proof.get("producer_job", {})]
    producer = transfer["validate_producer_job"](run, jobs, context, "build")
    require(producer == proof.get("producer_job") and proof.get("consumer") == "native"
            and proof.get("full_release_acceptance") is False
            and proof.get("receipt_sha256") == sha(file_bytes(root, "build/original-handoff.json"))
            and proof.get("workflow") == {k: run[k] for k in ("id", "head_sha", "run_attempt", "event", "path")},
            "Original authenticated import proof differs")
    if proof.get("status") == "AUTHENTICATED_PRIVATE_SAME_RUN_HANDOFF":
        require(proof.get("artifact_kind") == "private-release-asset", "Missing original private transport identity")
        private = runpy.run_path(str(repository / "Scripts/CI/runtime27_release_private_handoff.py"))
        release = imported_assets["release"] if imported_assets is not None else proof["release"]
        private["release_guard"](release, context, "build", proof["release"]["id"])
        raw_index = file_bytes(root, "build/private-index.json")
        index_asset = proof["index_asset"]
        require(index_asset.get("digest") == "sha256:" + sha(raw_index), "Original private index bytes differ")
        index = private["validate_index"](json.loads(raw_index), context, "build", release["id"], proof["archive_sha256"])
        require(index["producer_job"] == private["producer_identity"](producer)
                and index["receipt"]["digest"] == "sha256:" + proof["receipt_sha256"]
                and index["archive"] == handoff["archive"], "Original private receipt/index/build mismatch")
        if imported_assets is not None:
            assets = imported_assets["assets"]
            expected = [index_asset, index["receipt"], *[p["asset"] for p in index["parts"]]]
            require(len(assets) == len(expected), "Private original handoff closure changed")
            for asset in expected:
                private["within_job"](private["exact_asset"](assets, asset), producer)
    else:
        require(proof.get("status") == "AUTHENTICATED_SAME_RUN_HANDOFF", "Missing original authenticated import")
        metadata = imported_assets["artifact"] if imported_assets is not None else proof["artifact_metadata"]
        transfer["validate_artifact_metadata"](metadata, run, jobs, context, "build", proof["artifact_metadata"]["id"])
        require(metadata == proof["artifact_metadata"], "Original artifact metadata changed")
    products = handoff.get("products")
    require(products and result.get("products_before") == products == result.get("products_after"),
            "Study did not reuse the exact complete original built products")
    observer = read(root, "build/observer-build.json")
    require(observer.get("status") == "ORIGINAL_HOSTED_OBSERVER_BUILD_PASS" and observer.get("exit_code") == 0
            and observer.get("source") == source and observer.get("original_project_restored") is True,
            "Native observer lacks the actual matching original build/project restore")
    original = observer.get("original_app_and_ui_before")
    require(original and original == observer.get("original_app_and_ui_after"), "Observer build changed original app/UI")
    test_runs = observer.get("test_runs", {})
    verify_test_products(root, products, test_runs, original)
    return observer, context


def verify_test_products(root, products, test_runs, original):
    """The same actual app/UI/native products are required in both executions."""
    require(set(test_runs) == {"ui", "observer"}, "Both genuine schemes must have actual test products")
    ui_path = test_runs["ui"]["path"]
    prefixes = ("build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app",
                "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app")
    selected = [p for p in products if p["path"] == ui_path or any(p["path"] == k or p["path"].startswith(k + "/") for k in prefixes)]
    require(original == selected, "Observer app/UI inventory is not the complete original handoff subset")
    for name, target in (("ui", "Maktabah-iOSUITests"), ("observer", "Maktabah-iOSNativeTests")):
        row = test_runs[name]
        found = [p for p in products if p["path"] == row["path"]]
        raw = file_bytes(root, "build/" + name + ".xctestrun")
        require(len(found) == 1 and found[0]["kind"] == "file" and found[0]["sha256"] == row["sha256"] == sha(raw)
                and found[0]["bytes"] == row["bytes"] == len(raw), "Native/UI test-run file is not an admitted product")
        document = plistlib.loads(raw)
        require(document.get("__xctestrun_metadata__", {}).get("FormatVersion") == 1
                and set(document) == {target, "__xctestrun_metadata__"}
                and not document[target].get("SkipTestIdentifiers") and not document[target].get("OnlyTestIdentifiers"),
                "Substituted/filtered original test-run file")
        require((document[target].get("IsUITestBundle") is True) == (name == "ui"), "Wrong actual test-run target kind")
        if name == "ui":
            for key, value in {
                "TestHostPath": "__TESTROOT__/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app",
                "TestBundlePath": "__TESTHOST__/PlugIns/Maktabah-iOSUITests.xctest",
                "UITargetAppPath": "__TESTROOT__/Debug-iphonesimulator/Maktabah.app",
            }.items():
                require(document[target].get(key) == value, "Original UI product path changed")
        else:
            host = document[target].get("TestHostPath", "")
            require(host in ("__TESTROOT__/Debug-iphonesimulator/Maktabah.app",
                             "__TESTROOT__/Debug-iphonesimulator/Maktabah.app/Maktabah"),
                    "Original hosted observer targets another app")
            bundle = document[target].get("TestBundlePath", "")
            require(isinstance(bundle, str) and bundle.endswith("/Maktabah-iOSNativeTests.xctest"),
                    "Original observer has another test bundle")
            resolved = bundle.replace("__TESTHOST__", host).replace("__TESTROOT__", "build/DerivedData/Build/Products")
            relative(resolved)
            require(any(p["path"] == resolved and p["kind"] == "directory" for p in products),
                    "Original observer test bundle is absent from admitted products")


def local_api(repository, name):
    require(unchanged_source_file(repository, "Scripts/CI/" + name),
            "Modified original local release helper: " + name)
    return runpy.run_path(str(Path(repository) / "Scripts/CI" / name))


def local_owned(repository, path):
    repository = Path(repository).resolve(strict=True)
    path = Path(path)
    path = path if path.is_absolute() else repository / relative(path.as_posix())
    require(path.is_relative_to(repository) and path.resolve(strict=True) == path and not path.is_symlink(),
            "Missing or aliased local Study input")
    relative(path.relative_to(repository).as_posix())
    return path


def local_record(repository, path):
    """Use streaming records for real products/raw evidence, including empty logs."""
    path = local_owned(repository, path)
    require(path.is_file(), "Local Study record is not a regular file")
    return {"path": path.relative_to(Path(repository).resolve()).as_posix(),
            "bytes": path.stat().st_size, "sha256": digest(path)}


def local_release_parent(repository, provenance_path, provenance_sha256):
    """Authenticate the original complete in-place local Release, never a CI ID."""
    repository = Path(repository).resolve(strict=True)
    require(os.getuid() == 501 and os.geteuid() == 501, "Local Study requires the original m1 execution user")
    require(not any(os.environ.get(key) for key in
                    ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "GITHUB_SHA", "GITHUB_JOB",
                     "ORIGINAL_EDITOR_HOSTED_ROUTES", "ORIGINAL_EDITOR_HOSTED_ADMISSION"))
            and os.environ.get("GITHUB_ACTIONS") != "true", "Local Study cannot inherit hosted execution selectors")
    source = source_identity(repository)
    original = local_api(repository, "verify-runtime27-release-gate.py")
    path = local_owned(repository, provenance_path)
    verified = original["verify_local_release"](repository, path, provenance_sha256, source["checkout_sha"])
    receipt = json.loads(path.read_bytes())
    context = original["read_local_release_context"](repository, expected_record=receipt["context"])
    require(context["identity"]["uid"] == 501, "Parent Release belongs to another local user")
    return {"repository": str(repository), "provenance": local_record(repository, path),
            "execution_id": context["execution_id"], "identity": context["identity"],
            "context": receipt["context"], "completed_at": receipt["completed_at"],
            "hosted_context": {**context["identity"], "local_execution_id": context["execution_id"],
                               "local_context": receipt["context"]},
            "products": receipt["products"], "evidence": receipt["evidence"],
            "source": source, "verified": verified}


def local_product_inventory(repository):
    return local_api(repository, "verify-runtime27-release-gate.py")["local_inventory"](
        Path(repository).resolve(strict=True), products=True)


def local_sealed_record(repository, parent, path):
    row = local_record(repository, path)
    members = [p for p in parent["evidence"] if p["path"] == row["path"]]
    actual = Path(repository) / row["path"]
    require(len(members) == 1 and members[0]["kind"] == "file"
            and {k: members[0][k] for k in row} == row
            and members[0]["mode"] == stat.S_IMODE(actual.stat().st_mode)
            and members[0]["mtime_ns"] == actual.stat().st_mtime_ns,
            "Study input is not the exact sealed parent evidence: " + row["path"])
    return row


def local_build_binding(repository, parent):
    """Reuse the actual native observer and sealed SDK proof without rewriting it."""
    repository = Path(repository).resolve(strict=True)
    require(parent["repository"] == str(repository)
            and local_record(repository, parent["provenance"]["path"]) == parent["provenance"],
            "Local parent envelope changed")
    products = local_product_inventory(repository)
    require(products == parent["products"], "Actual local Release products changed")
    build_path = "build/hq-stage2/result.json"
    hosted_path = "build/artifacts/runtime27-hosted/hosted-build-receipt.json"
    result_path = "build/artifacts/runtime27-hosted/RESULT.json"
    original_build = local_sealed_record(repository, parent, build_path)
    hosted_build = local_sealed_record(repository, parent, hosted_path)
    hosted_result = local_sealed_record(repository, parent, result_path)
    build = read(repository, build_path)
    producer = local_api(repository, "study-layout-native.py")
    runs = producer["original_test_runs"](repository / "build/DerivedData/Build/Products")
    test_runs = {key: local_record(repository, path) for key, path in runs.items()}
    hosted = local_api(repository, "runtime27-hosted-source-inputs.py")
    observer = hosted["local_shared_settings_binding"](
        repository, parent["hosted_context"], read(repository, hosted_path), runs["observer"])
    # verify(after_ui=True) writes original SDK evidence. It must not run again
    # after the complete parent's immutable product/evidence seal.
    routes = local_api(repository, "original_editor_sdk_routes.py")
    route_path = "build/hq-stage2/original-editor-routes.json"
    route_record = local_sealed_record(repository, parent, route_path)
    require(route_record["sha256"] == build["original_editor_routes"]["sha256"], "Original SDK route binding differs")
    row, admitted = routes["admitted_route"](repository, route_path, route_record["sha256"], "Debug", "iphonesimulator")
    routes["sdk_api"](repository)["require_unchanged"](repository, admitted)
    admission = local_sealed_record(repository, parent, row["path"])
    require(admission["sha256"] == row["sha256"], "Original SDK admission binding differs")
    embedding_path = relative(row["evidence"] + "/app-embedding.json")
    after_path = relative(row["evidence"] + "/after-ui-built-app-distribution-verification.json")
    embedding_record = local_sealed_record(repository, parent, embedding_path)
    after_record = local_sealed_record(repository, parent, after_path)
    embedding, after = read(repository, embedding_path), read(repository, after_path)
    app = repository / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
    require(embedding.get("status") == "EXACT_PRODUCTS_PRESENT" and embedding.get("overwritten_products") == 0
            and embedding.get("codesign_on_copy") is False and embedding.get("remove_headers_on_copy") is False
            and embedding.get("target") == str(app), "Parent SDK embedding targets another product")
    require(after == {"status": "EXACT_ORIGINAL_DISTRIBUTION_EMBEDDED",
                     "dynamic_frameworks": admitted["dynamic_frameworks"], "resource_bundles": admitted["resource_bundles"],
                     "native_editor_ui_tests": 0, "production_or_device_qualification": False},
            "Missing original sealed SDK after-UI proof")
    return {"parent_provenance": parent["provenance"], "original_build": original_build,
            "hosted_build": hosted_build, "hosted_result": hosted_result, "test_runs": test_runs,
            "products": products, "observer_binding": observer, "sdk_routes": route_record,
            "sdk_admission": admission, "sdk_embedding": embedding_record, "sdk_after_ui": after_record}


def local_study_base(repository, path, child):
    repository = Path(repository).resolve(strict=True)
    path = local_owned(repository, path)
    name = path.relative_to(repository).as_posix()
    require(re.fullmatch(r"build/study-layout-local[0-9]{2,}/" + re.escape(child), name) is not None,
            "Local Study output is not a separate owned directory")
    return path.parent


def local_source_binding(repository, parent, archive_path, archive_sha256,
                         source_oracle_relative, source_embedded_relative, extracted_source_root):
    """Replay only the original pure packaging of sealed provider observations."""
    repository = Path(repository).resolve(strict=True)
    archive = local_owned(repository, archive_path)
    base = local_study_base(repository, archive, "original-source-package.zip")
    extracted = local_owned(repository, extracted_source_root)
    require(extracted == base / "evidence/source" and extracted.is_dir(), "Original package was extracted elsewhere")
    archive_record = local_record(repository, archive)
    require(0 < archive_record["bytes"] <= MAX_CORE_ARCHIVE
            and re.fullmatch(r"[a-f0-9]{64}", archive_sha256 or "")
            and archive_record["sha256"] == archive_sha256, "Retained original package digest differs")
    oracle = local_owned(repository, relative(source_oracle_relative))
    embedded = local_owned(repository, relative(source_embedded_relative))
    require(embedded.is_dir(), "Missing original embedded observation directory")
    inputs = {source_oracle_relative: local_sealed_record(repository, parent, oracle)}
    oracle_value = json.loads(oracle.read_bytes())
    for case in oracle_value["cases"]:
        for witness in case["evidence"]:
            path = oracle.parent / relative(witness["relativePath"], flat=True)
            observed = local_sealed_record(repository, parent, path)
            require(observed["bytes"] == witness["bytes"] and observed["sha256"] == witness["sha256"],
                    "Original provider witness differs from sealed parent")
            inputs[observed["path"]] = observed
    for item in inventory(embedded, exclude=()):
        observed = local_sealed_record(repository, parent, embedded / item["path"])
        inputs[observed["path"]] = observed
    package = verify_input_package(extracted, parent["source"])
    members = inventory(extracted, exclude=())
    with tempfile.TemporaryDirectory(prefix="study-local-source-", dir=repository / "build") as directory:
        directory = Path(directory)
        restored = directory / "restored"
        extract_archive(archive, restored, flat=True)
        require(inventory(restored, exclude=()) == members, "Source archive and extracted original members differ")
        producer = local_api(repository, "study-layout-native.py")
        expected = directory / "original-package"
        with redirect_stdout(io.StringIO()):
            require(producer["package_inputs"](SimpleNamespace(oracle=str(oracle), embedded=str(embedded),
                                                               output=str(expected))) == 0,
                    "Original source packaging did not complete")
        require(inventory(expected, exclude=()) == members, "Package differs from actual sealed original provider inputs")
    return {"kind": "LOCAL_SEALED_ORIGINAL_SOURCE_PACKAGE", "parent_provenance": parent["provenance"],
            "archive": archive_record, "source_oracle": source_oracle_relative,
            "source_embedded": source_embedded_relative, "inputs": [inputs[key] for key in sorted(inputs)],
            "files": members, "source_trees": package["source_trees"], "embedded_payloads": package["embedded_payloads"]}


def local_raw_binding(repository, raw_root, supplemental_roots=()):
    repository = Path(repository).resolve(strict=True)
    raw = local_owned(repository, raw_root)
    base = local_study_base(repository, raw, "raw")
    roots = [raw, *[local_owned(repository, path) for path in supplemental_roots]]
    require(roots == [raw, base / "fixture-work"] and all(path.is_dir() for path in roots),
            "Local raw seal must include the exact raw and isolated fixture work directories")
    require(not list(raw.glob("shutdown-*.json")), "Original owned-device cleanup failed")
    names = [path.relative_to(repository).as_posix() for path in roots]
    def validate(name):
        relative(name)
        require(any(name == prefix or name.startswith(prefix + "/") for prefix in names),
                "Raw member leaves its original local Study owner")
        return PurePosixPath(name)
    handoff = local_api(repository, "runtime27_release_handoff.py")
    rows = []
    for root in roots:
        for path in [root, *sorted(root.rglob("*"))]:
            require(not path.is_symlink(), "Local raw evidence contains an alias")
            rows.append(handoff["member_record"](repository, path, path_validator=validate))
    rows.sort(key=lambda row: row["path"])
    require(len({row["path"].casefold() for row in rows}) == len(rows), "Colliding local raw members")
    return {"roots": names, "members": rows, "sha256": sha(canonical(rows))}


def verify_local_fixture_binding(root, result):
    """Bind the original fixture's cwd output and device marker to carried proof."""
    root = Path(root)
    for role, label in (("ipad", "13"), ("iphone", "phone")):
        original = root.parent / "fixture-work" / role
        name = "build/artifacts/miniTest10-native-fixture-install-" + label + ".json"
        require(file_bytes(root, role + "/fixture.json") == file_bytes(original, name),
                "Carried fixture differs from the actual isolated original fixture output")
        marker = file_bytes(original, "sim_udid.txt").decode("utf-8")
        require(marker == result["executions"][role]["device"]["udid"],
                "Original fixture device marker differs from actual native execution")


def verify_local_producer(root, source, result, parent, *, now=None):
    repository = Path(parent["repository"])
    base = local_study_base(repository, root, "evidence")
    producer = result.get("local_producer", {})
    require(not any(key in result for key in ("producer", "raw_artifact", "runner_route_observation")),
            "Local Study contains invented hosted identity")
    require(set(producer) == {"kind", "execution_id", "producer_pid", "parent_execution_id", "parent_provenance", "identity"}
            and producer["kind"] == LOCAL_STUDY_KIND and type(producer["producer_pid"]) is int
            and producer["producer_pid"] > 0 and str(uuid.UUID(producer["execution_id"])) == producer["execution_id"]
            and uuid.UUID(producer["execution_id"]).version == 4
            and producer["execution_id"] != parent["execution_id"]
            and producer["parent_execution_id"] == parent["execution_id"]
            and producer["parent_provenance"] == parent["provenance"] and producer["identity"] == parent["identity"]
            and source == parent["source"], "Local Study producer/parent/source identity differs")
    completed = timestamp(result["completed_at"])
    current = now or datetime.now(timezone.utc)
    require(timestamp(parent["completed_at"]) <= timestamp(result["started_at"]) <= completed <= current
            and (current - completed).total_seconds() <= 24 * 3600, "Local Study execution time is stale/outside its parent")
    require(result.get("local_raw") == local_raw_binding(repository, base / "raw", (base / "fixture-work",)),
            "Local native raw/fixture evidence changed")
    verify_local_fixture_binding(root, result)


def verify_local_build_binding(root, result, parent):
    repository = Path(parent["repository"])
    binding = local_build_binding(repository, parent)
    require(read(root, "build/local-build-binding.json") == binding
            and result.get("original_product_verification") == binding
            and result.get("products_before") == binding["products"] == result.get("products_after"),
            "Study did not reuse the complete sealed local products/SDK")
    original = file_bytes(root, "build/original-build.json")
    require(len(original) == binding["original_build"]["bytes"]
            and sha(original) == binding["original_build"]["sha256"], "Retained local build receipt changed")
    prefixes = ("build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app",
                "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app")
    selected = [p for p in binding["products"] if p["path"] == binding["test_runs"]["ui"]["path"]
                or any(p["path"] == k or p["path"].startswith(k + "/") for k in prefixes)]
    verify_test_products(root, binding["products"], binding["test_runs"], selected)
    proof = read(root, "source-local.json")
    source = local_source_binding(repository, parent, proof["archive"]["path"], proof["archive"]["sha256"],
                                 proof["source_oracle"], proof["source_embedded"], Path(root) / "source")
    require(proof == source, "Local source package binding changed")
    return binding, parent["hosted_context"], source


def verify_evidence(root, source, run, *, raw_artifact=None, native_pending=False, producer_jobs=None,
                    imported_assets=None, source_asset=None, local_parent=None):
    root = Path(root)
    result = read(root, "RESULT.json")
    expected_status = "NATIVE_EXECUTION_PASS_PENDING_ARTIFACT" if native_pending else "STUDY_LAYOUT_ACCEPTANCE_PASS"
    if local_parent is not None:
        require(run is None and raw_artifact is None and producer_jobs is None
                and imported_assets is None and source_asset is None, "Local Study cannot mix hosted transport predicates")
        expected_status = "NATIVE_EXECUTION_PASS_PENDING_LOCAL_SEAL" if native_pending else "LOCAL_STUDY_LAYOUT_ACCEPTANCE_PASS"
    require(result.get("schema") == SCHEMA and result.get("status") == expected_status, "Study evidence is incomplete/failed")
    require(result.get("source") == source, "Study source/test/driver binding differs")
    require(result.get("files") == inventory(root), "Study evidence files changed or are missing")
    if local_parent is None:
        require(result.get("producer") == {"repository": REPOSITORY, "workflow": WORKFLOW,
                "run_id": run["id"], "run_attempt": run["run_attempt"], "checkout_sha": run["head_sha"]},
                "Study producer is another workflow/source/attempt")
        require(timestamp(run["created_at"]) <= timestamp(result["started_at"])
                <= timestamp(result["completed_at"]) <= timestamp(run["updated_at"]), "Study execution time is outside its run")
    else:
        verify_local_producer(root, source, result, local_parent)
    build = read(root, "build/original-build.json")
    require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS" and build.get("checkout_sha") == source["checkout_sha"]
            and build.get("application_trees") == {p: source["trees"][p] for p in ("Source", "Vendor", "Maktabah.xcodeproj")},
            "No exact admitted original app build")
    if local_parent is None:
        observer_build, build_context = verify_build_binding(root, source, run, result, producer_jobs, imported_assets)
        descriptor = verify_source_asset_binding(root, source_asset, native_pending=native_pending)
    else:
        observer_build, build_context, descriptor = verify_local_build_binding(root, result, local_parent)
    package = verify_input_package(root / "source", source)
    require(result.get("oracle") == package["oracle"], "UI execution used another source oracle")
    actual = verify_observation(root / "observer")
    require(actual["payloads"] == package["embedded_payloads"],
            "Current original embedded payloads differ from the independent source package")
    original = verify_observation(root / "source", "embedded-original-RESULT.json", "embedded-original-")
    require(set(actual["resource_nonces"]).isdisjoint(original["resource_nonces"])
            and set(actual["request_ids"]).isdisjoint(original["request_ids"])
            and actual["result_sha256"] != original["result_sha256"],
            "Current embedded observation replays the source-package observation")
    guard = runpy.run_path(str(Path(__file__).resolve().parents[2] / "tools/verify_xcresult_zero_skips.py"))
    executions = result.get("executions", {})
    require(set(executions) == {"observer", "ipad", "iphone"}, "Missing/duplicate Study execution configurations")
    for role, expected, family in (("observer", (OBSERVER,), "iPad"), ("ipad", PAD, "iPad"), ("iphone", PHONE, "iPhone")):
        row = executions[role]
        require(row.get("exit_code") == 0 and row.get("selectors") == list(expected), "Missing/failed/altered native selector set")
        summary = read(root, role + "/summary.json")
        tree = read(root, role + "/tests.json")
        log = file_bytes(root, role + "/execution.log").decode("utf-8")
        verify_device(row["device"], family, tree)
        require(row["device"]["runtime"] == build_context["runtime"]
                and row.get("xctestrun_sha256") == observer_build["test_runs"]["observer" if role == "observer" else "ui"]["sha256"],
                "Native execution uses another admitted runtime/test product")
        verify_single_log_execution(log, expected)
        if role == "observer":
            verify_native_case(summary, tree, log, row["device"], guard)
            attached = attachment_bindings(root / role / "result-attachments", expected,
                "embedded-original-oracle-result", row["device"]["udid"], "Maktabah-iOSNativeTests", guard)
            require(attached[OBSERVER]["sha256"] == actual["result_sha256"],
                    "Current original observer result was not attached by its native test")
        else:
            checked = guard["verify"](summary, tree, log, expected, len(expected), min_total_tests=len(expected),
                                      expected_device=row["device"]["udid"], expected_os_major=27)
            require(checked["executed_total"] == len(expected), "Extra/retried/unreviewed Study cases")
            attached = attachment_bindings(root / role / "oracle-attachments", expected,
                "study-layout-actual-source-oracle", row["device"]["udid"], "Maktabah-iOSUITests", guard)
            require(all(a["sha256"] == package["oracle"]["sha256"] and a["bytes"] == package["oracle"]["bytes"]
                        for a in attached.values()), "A native Study case used another source oracle")
        fixture = read(root, ("ipad" if role == "observer" else role) + "/fixture.json")
        require(fixture.get("passed") is True and fixture.get("profileID") == "miniTest10"
                and fixture.get("shaMatched") is True and fixture.get("bookCount", 0) >= 10
                and fixture.get("expectedSHA256") == fixture.get("actualSHA256") and fixture.get("expectedSHA256")
                and fixture.get("quickCheck", "").lower() == "ok", "Missing genuine original native fixture")
    require(executions["observer"]["device"]["udid"] == executions["ipad"]["device"]["udid"]
            != executions["iphone"]["device"]["udid"], "Study device ownership aliases")
    verify_study_interactions(root, source, result, package, executions["ipad"]["device"], guard)
    if not native_pending and local_parent is None:
        require(raw_artifact is not None, "Missing actual native raw artifact")
        verify_artifact_metadata(raw_artifact, run, RAW_ARTIFACT, result.get("raw_artifact"))
    identity = ({"acceptance_run": run["id"], "run_attempt": run["run_attempt"]} if local_parent is None else
                {"provenance_kind": LOCAL_STUDY_KIND, "execution_id": result["local_producer"]["execution_id"],
                 "parent_execution_id": local_parent["execution_id"]})
    return {"status": "STUDY_LAYOUT_RELEASE_GATE_PASS", "checkout_sha": source["checkout_sha"],
            **identity, "required_ui_passed": len(PAD) + len(PHONE),
            "same_book_provider_cases_passed": len(TAB_CASES), "actual_study_speech_provider_cases_passed": len(SPEECH_CASES),
            "keyboard_scope": "ORIGINAL_HID_ESCAPE_RETURN_NOT_FULL_KEYBOARD_TRAVERSAL",
            "separate_original_observer_passed": 1, "failed": 0, "skipped": 0,
            "original_source_asset": descriptor,
            "original_release114_replaced": False, "performance_or_physical_device_claim": False}
