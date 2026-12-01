"""Source-only one-role Debug recovery review; no registration execution path.

The old registrar has module-level effects and requires all three registrations
to be absent. It is authenticated as bytes, never imported or replayed here.
Fresh supplied JSON is checked for consistency, not authenticated by a claimed
boolean. The root must retain its actual authenticated channel evidence.
"""
import datetime as dt
from pathlib import Path
import re

from source_inputs import (SDK_SOURCE, ReviewError, SafeArgumentParser, bind_original,
                           bind_static, encoded, json_value, need, read_file, sha)


ROLE = "original-editor-framework"
RELEASE_ROLES = ("original-editor-release-iphoneos", "original-editor-release-iphonesimulator")
PROTECTED_IDS = {21, 23, 24}
WORK = "/Users/runner/work"
NATIVE = WORK + "/anytype-swift/anytype-swift"
NEW_ROOT = "/Users/m1/builds/otzaria-original-sdk-debug-replacement-20261201"
LIVE_BOUNDARY = (
    "coordinated App handback and separate current registration allocation",
    "fresh complete authenticated repository authority and runner inventory (at most 300 seconds old)",
    "current shared-path and unidentified installer-process custody; EPERM is not absence",
    "original qualified retention/retirement of existing WORK/native checkout and exact empty-WORK identity",
    "fresh physical absence and owned parent identity for the new Debug payload root",
    "authentic official runner payload/manifest and critical-binary identity closure",
    "original maintenance locks, actual UID501/arm64/Homebrew kernel lifetime and private transport",
    "reviewed one-role controller retaining original 120/600/25-second bounds and CoreCLR shape checks",
    "one real registration followed by authenticated positive ID and private/public configuration binding",
    "separately reviewed successor descriptor and owner/source publication; never rewrite 22/7ec/be910",
    "new genuine push/attempt1 and original queued-job/native/SDK admission before any listener",
)


def descriptor_reference(raw, contract):
    value = json_value(raw)
    reference = {"path": contract["DESCRIPTOR_PATH"], "bytes": len(raw),
                 "sha256": sha(raw), "value": value}
    contract["validate_runner_descriptor"](reference, repository_id=1289863025)
    return reference


def public_inventory(value):
    need(isinstance(value, dict) and set(value) == {"total_count", "runners"}
         and type(value["total_count"]) is int and isinstance(value["runners"], list)
         and value["total_count"] == len(value["runners"]) <= 1000,
         "COMPLETE_RUNNER_INVENTORY_REQUIRED")
    result, names = {}, set()
    for row in value["runners"]:
        need(isinstance(row, dict) and set(row) == {"id", "name", "os", "status", "busy", "version", "labels"},
             "PUBLIC_RUNNER_FIELDS_DIFFER")
        identifier = row["id"]
        need(type(identifier) is int and identifier > 0 and identifier not in result,
             "ACTUAL_UNIQUE_POSITIVE_ID_REQUIRED")
        need(isinstance(row["name"], str) and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}", row["name"])
             and row["name"] not in names, "DUPLICATE_OR_INVALID_RUNNER_NAME")
        need(row["os"] == "macOS" and row["status"] in ("online", "offline")
             and type(row["busy"]) is bool and isinstance(row["labels"], list), "RUNNER_PLATFORM_FIELDS_DIFFER")
        need(row["version"] is None or (isinstance(row["version"], str)
             and re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", row["version"])), "RUNNER_VERSION_FIELD_DIFFERS")
        labels = []
        for label in row["labels"]:
            need(isinstance(label, dict) and set(label) == {"id", "name", "type"}
                 and type(label["id"]) is int and label["id"] >= 0
                 and isinstance(label["name"], str) and label["name"]
                 and label["type"] in ("read-only", "custom"), "RUNNER_LABEL_FIELDS_DIFFER")
            labels.append(label["name"])
        need(len(labels) == len(set(labels)), "DUPLICATE_RUNNER_LABEL")
        result[identifier] = {"id": identifier, "name": row["name"], "os": row["os"],
                              "labels": sorted(labels)}
        names.add(row["name"])
    return result


def observe_supplied_inventory(raw, observation_raw, now):
    """Validate provenance fields and freshness; it does not prove API authentication."""
    value = json_value(observation_raw)
    need(isinstance(value, dict) and set(value) == {
        "schema", "repository", "repositoryID", "observedAt", "method", "path",
        "bodyBytes", "bodySHA256", "authenticatedChannelRecordSHA256"}, "OBSERVATION_FIELDS_DIFFER")
    need(value["schema"] == "otzaria.sdk-runner-inventory-observation/1"
         and value["repository"] == "davidpovarsky/anytype-swift"
         and type(value["repositoryID"]) is int and value["repositoryID"] == 1289863025
         and value["method"] == "GET"
         and value["path"] == "repos/davidpovarsky/anytype-swift/actions/runners?per_page=100",
         "OBSERVATION_AUTHORITY_DIFFERS")
    need(type(value["bodyBytes"]) is int and value["bodyBytes"] == len(raw)
         and value["bodySHA256"] == sha(raw)
         and re.fullmatch(r"[a-f0-9]{64}", value["authenticatedChannelRecordSHA256"] or ""),
         "OBSERVATION_BODY_BINDING_DIFFERS")
    observed = dt.datetime.fromisoformat(value["observedAt"])
    need(observed.tzinfo is not None and now.tzinfo is not None
         and 0 <= (now - observed).total_seconds() <= 300, "STALE_OR_FUTURE_INVENTORY")
    inventory = public_inventory(json_value(raw))
    need(len(inventory) <= 100, "PAGINATED_INVENTORY_REQUIRES_SEPARATE_REVIEW")
    return inventory


def protected_unchanged(baseline, current):
    need(PROTECTED_IDS <= set(baseline) and PROTECTED_IDS <= set(current), "PROTECTED_REGISTRATION_MISSING")
    for identifier in PROTECTED_IDS:
        need(current[identifier] == baseline[identifier], "PROTECTED_REGISTRATION_CHANGED")


def pre_registration_review(baseline, current, original):
    protected_unchanged(baseline, current)
    need(set(current) == PROTECTED_IDS, "UNREVIEWED_REGISTRATION_PRESENT")
    debug = original["registrations"][ROLE]
    need(all(row["name"] != debug["runner_name"] and
             "otzaria-original-sdk-debug-20261130" not in row["labels"] for row in current.values()),
         "DEBUG_NAME_OR_ROLE_COLLISION")


def successor_review(old_reference, new_reference, baseline, current, settings):
    old, new = old_reference["value"], new_reference["value"]
    need({k: v for k, v in old.items() if k != "registrations"}
         == {k: v for k, v in new.items() if k != "registrations"}, "COMMON_DESCRIPTOR_FIELDS_CHANGED")
    for role in RELEASE_ROLES:
        need(old["registrations"][role] == new["registrations"][role], "RELEASE_DESCRIPTOR_CHANGED")
    prior, replacement = old["registrations"][ROLE], new["registrations"][ROLE]
    identifier = replacement["runner_id"]
    need(type(identifier) is int and identifier > 0 and identifier not in PROTECTED_IDS | {22},
         "REAL_DISTINCT_REPLACEMENT_ID_REQUIRED")
    need({k: v for k, v in prior.items() if k != "runner_id"}
         == {k: v for k, v in replacement.items() if k != "runner_id"}, "DEBUG_NON_ID_FIELDS_CHANGED")
    protected_unchanged(baseline, current)
    need(set(current) == PROTECTED_IDS | {identifier}, "POST_REGISTRATION_INVENTORY_DIFFERS")
    need(current[identifier] == {"id": identifier, "name": replacement["runner_name"],
                                "os": "macOS", "labels": sorted(replacement["labels"])},
         "ACTUAL_PUBLIC_REPLACEMENT_DIFFERS")
    need(isinstance(settings, dict) and set(settings) == {
        "agentId", "agentName", "gitHubUrl", "workFolder", "ephemeral", "disableUpdate"},
         "ONLY_EXACT_PUBLIC_SETTINGS_PROJECTION_ALLOWED")
    need(type(settings["agentId"]) is int and settings["agentId"] == identifier
         and settings["agentName"] == replacement["runner_name"]
         and settings["gitHubUrl"] in ("https://github.com/davidpovarsky/anytype-swift",
                                      "https://github.com/davidpovarsky/anytype-swift/")
         and settings["workFolder"] == WORK and settings["ephemeral"] is True
         and settings["disableUpdate"] is True, "ORIGINAL_PUBLIC_CONFIGURATION_POLICY_DIFFERS")
    return {"candidateDescriptorSHA256": new_reference["sha256"],
            "suppliedObservedRunnerID": identifier, "onlyDebugRegistrationIDChanged": True}


def source_review(static_root, original_root, supplied=None, successor=None):
    static = bind_static(static_root)
    raw, contract = bind_original(original_root)
    old_reference = descriptor_reference(raw["dedicated-runner-route.json"], contract)
    old = old_reference["value"]
    need([old["registrations"][r]["runner_id"] for r in (ROLE,) + RELEASE_ROLES] == [22, 23, 24],
         "HISTORICAL_DESCRIPTOR_CHANGED")
    historical = public_inventory(json_value(raw["RUNNERS-20261201T221731.json"]))
    need(set(historical) == PROTECTED_IDS, "HISTORICAL_CONSUMED_22_RECORD_DIFFERS")
    record = json_value(raw["RUNNER-INVENTORY-RECORD.json"])
    need(record["source"] == "authenticated original gh CLI" and record["mutations"] == 0
         and any(r["name"] == "RUNNERS" and r["sha256"] == sha(raw["RUNNERS-20261201T221731.json"])
                 and r["bytes"] == len(raw["RUNNERS-20261201T221731.json"]) for r in record["records"]),
         "HISTORICAL_INVENTORY_CUSTODY_DIFFERS")
    for role in RELEASE_ROLES:
        registration = old["registrations"][role]
        need(historical[registration["runner_id"]] == {
            "id": registration["runner_id"], "name": registration["runner_name"],
            "os": "macOS", "labels": sorted(registration["labels"])}, "HISTORICAL_RELEASE_IDENTITY_DIFFERS")
    result = {"schema": "otzaria.sdk-debug-source-recovery-review/1",
              "state": "SOURCE_REVIEW_ONLY_LIVE_BOUNDARY", "historicalSDKSource": SDK_SOURCE,
              "staticBindings": static, "originalBindings": {name: sha(value) for name, value in raw.items()},
              "historicalConsumedRunnerID": 22, "protectedRegistrations": historical,
              "historicalObservationAt": record["recorded_at"], "futureReplacementID": None,
              "candidatePayloadRoot": NEW_ROOT, "originalWorkPath": WORK, "originalNativePath": NATIVE,
              "requiredLiveGates": list(LIVE_BOUNDARY), "registrationPermitted": False,
              "tokenRequestPermitted": False, "listenerPermitted": False, "sdkAcceptance": False,
              "authenticatedChannelVerifiedByThisTool": False,
              "descriptorWritten": False, "originalOwnerOrRegistrarExecuted": False,
              "reusedOriginalFunctions": ["listener_owner.read", "runner_route.validate_runner_descriptor"]}
    if supplied is not None:
        current = observe_supplied_inventory(supplied[0], supplied[1], dt.datetime.now(dt.timezone.utc))
        if successor is None:
            pre_registration_review(historical, current, old)
            result["suppliedFreshPreRegistrationStructureValid"] = True
        else:
            reference = descriptor_reference(successor[0], contract)
            result["successorStructureReview"] = successor_review(
                old_reference, reference, historical, current, json_value(successor[1]))
    need(successor is None or supplied is not None, "SUCCESSOR_REQUIRES_ACTUAL_INVENTORY_INPUT")
    # This is deliberately a non-executable proposal. Token transport and the
    # future physical/lifetime owner are not represented by a fake placeholder.
    result["proposedConfigArgumentsWithoutToken"] = [
        "--unattended", "--url", "https://github.com/davidpovarsky/anytype-swift",
        "--name", old["registrations"][ROLE]["runner_name"], "--labels",
        "otzaria-original-sdk-20261130,otzaria-original-sdk-debug-20261130",
        "--work", WORK, "--ephemeral", "--disableupdate"]
    return result


def main():
    parser = SafeArgumentParser(description=__doc__)
    parser.add_argument("--static-review", type=Path, required=True)
    parser.add_argument("--original-inputs", type=Path, required=True)
    parser.add_argument("--runner-inventory", type=Path)
    parser.add_argument("--inventory-observation", type=Path)
    parser.add_argument("--successor-descriptor", type=Path)
    parser.add_argument("--public-settings", type=Path)
    args = parser.parse_args()
    try:
        need(bool(args.runner_inventory) == bool(args.inventory_observation), "INVENTORY_INPUT_PAIR_REQUIRED")
        need(bool(args.successor_descriptor) == bool(args.public_settings), "SUCCESSOR_INPUT_PAIR_REQUIRED")
        supplied = (read_file(args.runner_inventory), read_file(args.inventory_observation, limit=16384)) if args.runner_inventory else None
        successor = (read_file(args.successor_descriptor, limit=65536), read_file(args.public_settings, limit=16384)) if args.successor_descriptor else None
        result = source_review(args.static_review, args.original_inputs, supplied, successor)
        print(encoded(result).decode(), end="")
        return 0  # Only source/data consistency; every execution permission stays false.
    except Exception as error:
        print(encoded({"state": "SOURCE_REVIEW_FAILED", "errorType": type(error).__name__,
                       "code": str(error) if isinstance(error, ReviewError) else "ORIGINAL_SOURCE_OR_INPUT_CHECK_FAILED",
                       "registrationPermitted": False, "listenerPermitted": False, "sdkAcceptance": False}).decode(), end="")
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
