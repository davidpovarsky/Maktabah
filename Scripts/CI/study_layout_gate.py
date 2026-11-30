"""Additional Study16 gate. Original Release114/UI verifier remains unchanged.

This module validates retained observations. It never creates native observations,
changes provider text, infers a passed case, or substitutes portable controls for
Apple execution. Its test-only callers are kept outside the release CLI.
"""
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path, PurePosixPath
import plistlib
import re
import runpy
import stat
import subprocess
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
))
PHONE = tuple("StudyLayoutPhoneAcceptanceTests/" + name for name in (
    "testOtzariaCompactRotationAndDynamicType",
    "testSefariaCompactRotationAndDynamicType",
    "testEmbeddedSefariaCompactRotationAndDynamicType",
))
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
)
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
    "11-resource-after": ("runtime.actionContract", None),
}
MAX_FILE = 20_000_000
MAX_CORE_ARCHIVE = 512 * 1024**2
MAX_CORE_EXPANDED = 1024**3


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
    return observer, context


def verify_evidence(root, source, run, *, raw_artifact=None, native_pending=False, producer_jobs=None,
                    imported_assets=None, source_asset=None):
    root = Path(root)
    result = read(root, "RESULT.json")
    expected_status = "NATIVE_EXECUTION_PASS_PENDING_ARTIFACT" if native_pending else "STUDY_LAYOUT_ACCEPTANCE_PASS"
    require(result.get("schema") == SCHEMA and result.get("status") == expected_status, "Study evidence is incomplete/failed")
    require(result.get("source") == source, "Study source/test/driver binding differs")
    require(result.get("producer") == {"repository": REPOSITORY, "workflow": WORKFLOW,
            "run_id": run["id"], "run_attempt": run["run_attempt"], "checkout_sha": run["head_sha"]},
            "Study producer is another workflow/source/attempt")
    require(result.get("files") == inventory(root), "Study evidence files changed or are missing")
    require(timestamp(run["created_at"]) <= timestamp(result["started_at"])
            <= timestamp(result["completed_at"]) <= timestamp(run["updated_at"]), "Study execution time is outside its run")
    build = read(root, "build/original-build.json")
    require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS" and build.get("checkout_sha") == source["checkout_sha"]
            and build.get("application_trees") == {p: source["trees"][p] for p in ("Source", "Vendor", "Maktabah.xcodeproj")},
            "No exact admitted original app build")
    observer_build, build_context = verify_build_binding(root, source, run, result, producer_jobs, imported_assets)
    descriptor = verify_source_asset_binding(root, source_asset, native_pending=native_pending)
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
    if not native_pending:
        require(raw_artifact is not None, "Missing actual native raw artifact")
        verify_artifact_metadata(raw_artifact, run, RAW_ARTIFACT, result.get("raw_artifact"))
    return {"status": "STUDY_LAYOUT_RELEASE_GATE_PASS", "checkout_sha": source["checkout_sha"],
            "acceptance_run": run["id"], "run_attempt": run["run_attempt"], "required_ui_passed": 16,
            "separate_original_observer_passed": 1, "failed": 0, "skipped": 0,
            "original_source_asset": descriptor,
            "original_release114_replaced": False, "performance_or_physical_device_claim": False}
