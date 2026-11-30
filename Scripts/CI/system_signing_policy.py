"""Pure profile/mapping policy for the existing native system-target manifest."""
from __future__ import annotations

import fnmatch
import hashlib
import json
import plistlib
import re
from datetime import datetime, timezone
from pathlib import Path


class SigningError(RuntimeError):
    pass


UUID_PATTERN = r"[A-Fa-f0-9]{8}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{12}"


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SigningError(message)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def plan_digest(plan: dict) -> str:
    return digest(json.dumps(plan, sort_keys=True, separators=(",", ":")).encode())


def source_path(root: Path, relative: str) -> Path:
    path = Path(relative)
    require(not path.is_absolute() and ".." not in path.parts, "Unsafe manifest source path")
    result = (root / path).resolve()
    require(root == result or root in result.parents, "Manifest source escapes checkout")
    return result


def make_plan(root: Path, main_bundle_id: str) -> dict:
    root = root.resolve()
    manifest = root / "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
    plan = {"schemaVersion": 1, "sourceRoot": str(root),
            "mainBundleIdentifier": main_bundle_id, "targets": []}
    if not manifest.exists():
        return plan
    data = json.loads(manifest.read_bytes())
    require(data.get("schemaVersion") == 1, "Unknown system target manifest schema")
    plan["manifestSHA256"] = digest(manifest.read_bytes())
    seen = {key: set() for key in ("name", "bundleIdentifier", "profileVariable")}
    for target in data["targets"]:
        name, bundle, profile = target["name"], target["bundleIdentifier"], target["profileKey"]
        require(bool(re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", name)), "Unsafe native scheme name")
        require(bool(re.fullmatch(r"[A-Z][A-Z0-9_]*", profile)), "Unsafe profile variable")
        require(bundle.startswith(main_bundle_id + ".") and
                bool(re.fullmatch(r"[A-Za-z0-9.-]+", bundle)), "Extension bundle namespace mismatch")
        require(target["kind"] in {"app-extension", "extensionkit-extension"}, "Unknown extension kind")
        entitlements = source_path(root, target["entitlements"]).read_bytes()
        declared = plistlib.loads(entitlements)
        groups = declared.get("com.apple.security.application-groups", [])
        require(isinstance(groups, list) and groups and
                all(isinstance(x, str) and x.startswith("group.") for x in groups),
                "System target has no explicit App Group contract")
        require(len(groups) == len(set(groups)), "Duplicate declared App Group")
        row = {"name": name, "bundleIdentifier": bundle, "kind": target["kind"],
               "profileVariable": "MAKTABAH_" + profile + "_PROFILE_SPECIFIER",
               "entitlements": target["entitlements"], "entitlementsSHA256": digest(entitlements),
               "groups": sorted(groups)}
        for key in seen:
            require(row[key] not in seen[key], "Duplicate native signing " + key)
            seen[key].add(row[key])
        plan["targets"].append(row)
    return plan


def validate_plan(plan: dict) -> None:
    require(plan.get("schemaVersion") == 1, "Unknown signing plan schema")
    current = make_plan(Path(plan["sourceRoot"]), plan["mainBundleIdentifier"])
    require(current == plan, "Target manifest or entitlements changed after signing planning")


def validate_profile(profile: dict, target: dict, team: str, certificate_sha1: str,
                     now: datetime | None = None) -> dict:
    require(bool(re.fullmatch(r"[A-Fa-f0-9]{40}", certificate_sha1)), "Malformed signing certificate fingerprint")
    entitlements = profile.get("Entitlements", {})
    expected = team + "." + target["bundleIdentifier"]
    require(profile.get("TeamIdentifier") == [team], "Provisioning profile team mismatch")
    require(entitlements.get("application-identifier") == expected,
            "Provisioning profile application-identifier mismatch")
    require(entitlements.get("com.apple.developer.team-identifier") == team,
            "Provisioning profile entitlement team mismatch")
    require(entitlements.get("get-task-allow") is False and "ProvisionedDevices" not in profile
            and not profile.get("ProvisionsAllDevices", False), "Profile is not App Store distribution")
    expiration = profile.get("ExpirationDate")
    require(isinstance(expiration, datetime), "Provisioning profile has no expiration")
    expiration = expiration.replace(tzinfo=timezone.utc) if expiration.tzinfo is None else expiration
    require(expiration > (now or datetime.now(timezone.utc)), "Provisioning profile expired")
    certificate_data = profile.get("DeveloperCertificates", [])
    require(isinstance(certificate_data, list) and all(isinstance(x, bytes) for x in certificate_data),
            "Malformed profile signing certificates")
    certificates = [hashlib.sha1(value).hexdigest().upper() for value in certificate_data]
    require(certificate_sha1.upper() in certificates, "Profile does not authorize the existing signing certificate")
    groups = entitlements.get("com.apple.security.application-groups", [])
    require(isinstance(groups, list) and all(isinstance(x, str) for x in groups),
            "Malformed profile App Groups entitlement")
    missing = sorted(set(target["groups"]) - set(groups))
    require(not missing, "App Group association prerequisite for " + target["bundleIdentifier"] +
            ": issued profile does not authorize " + ", ".join(missing) +
            ". Associate the existing groups with this App ID, then obtain a new profile.")
    uuid = profile.get("UUID", "")
    require(isinstance(uuid, str) and bool(re.fullmatch(UUID_PATTERN, uuid)), "Malformed profile UUID")
    require(isinstance(profile.get("Name"), str) and profile["Name"] and
            not any(x in profile["Name"] for x in "\r\n\x00"), "Malformed profile name")
    return {"uuid": uuid, "name": profile["Name"], "groups": sorted(groups),
            "applicationIdentifier": expected, "team": team,
            "certificateSHA1": certificate_sha1.upper(), "expirationDate": expiration.isoformat()}


def validate_record(plan: dict, record: dict) -> None:
    require(record.get("schemaVersion") == 1 and record.get("status") == "READY",
            "Extension signing profiles are not ready")
    require(record.get("planSHA256") == plan_digest(plan), "Signing profile record belongs to another target plan")
    expected = {x["bundleIdentifier"] for x in plan["targets"]}
    actual = [x["bundleIdentifier"] for x in record["profiles"]]
    require(len(actual) == len(set(actual)) and set(actual) == expected,
            "Profile record does not exactly cover this phase's extension targets")
    for profile in record["profiles"]:
        require(bool(re.fullmatch(UUID_PATTERN, profile.get("uuid", ""))), "Unsafe recorded profile UUID")
        require(profile.get("certificateSHA1") == record.get("certificateSHA1") and
                profile.get("team") == record.get("team"), "Recorded profile signing identity mismatch")


def signing_arguments(plan: dict, record: dict) -> list[str]:
    validate_record(plan, record)
    profiles = {x["bundleIdentifier"]: x for x in record["profiles"]}
    return [target["profileVariable"] + "=" + profiles[target["bundleIdentifier"]]["uuid"]
            for target in plan["targets"]]


def update_export_options(options: dict, plan: dict, record: dict,
                          main_profile: str, certificate_sha1: str) -> dict:
    if not plan["targets"]:
        return options
    validate_record(plan, record)
    require(options.get("signingStyle") == "manual", "System extensions require explicit manual distribution profiles")
    require(certificate_sha1.upper() == record["certificateSHA1"], "Export certificate differs from prepared profiles")
    profiles = {plan["mainBundleIdentifier"]: main_profile,
                **{x["bundleIdentifier"]: x["uuid"] for x in record["profiles"]}}
    current = options.get("provisioningProfiles", {})
    require(set(current).issubset(profiles) and
            current.get(plan["mainBundleIdentifier"]) == main_profile,
            "Original main profile mapping is missing or contains another phase's target")
    return {**options, "signingCertificate": certificate_sha1.upper(), "provisioningProfiles": profiles}


def validate_build_settings(text: str, target: dict, profile: dict, team: str,
                            certificate_sha1: str) -> None:
    blocks = re.split(r"(?m)^Build settings for action .*? and target (.+):\s*$", text)
    matches = [blocks[i + 1] for i in range(1, len(blocks) - 1, 2) if blocks[i] == target["name"]]
    require(len(matches) == 1, "Expected exact native target build-settings block: " + target["name"])
    settings = dict(re.findall(r"(?m)^\s+([A-Z][A-Z0-9_]*) = (.*?)\s*$", matches[0]))
    expected = {"PRODUCT_BUNDLE_IDENTIFIER": target["bundleIdentifier"], "DEVELOPMENT_TEAM": team,
                "CODE_SIGN_STYLE": "Manual", "CODE_SIGN_ENTITLEMENTS": target["entitlements"],
                "PROVISIONING_PROFILE_SPECIFIER": profile["uuid"]}
    for key, value in expected.items():
        require(settings.get(key) == value, target["name"] + " effective " + key + " mismatch")
    require(settings.get("CODE_SIGN_IDENTITY", "").upper() == certificate_sha1.upper(),
            target["name"] + " does not pin the existing distribution identity")


def validate_signed_entitlements(signed: dict, profile: dict, target: dict, team: str) -> None:
    require(signed.get("application-identifier") == team + "." + target["bundleIdentifier"],
            "Signed extension application-identifier mismatch")
    require(signed.get("com.apple.developer.team-identifier") == team, "Signed extension team mismatch")
    groups = signed.get("com.apple.security.application-groups", [])
    require(isinstance(groups, list) and all(isinstance(x, str) for x in groups) and
            len(groups) == len(set(groups)) and set(groups) == set(target["groups"]),
            "Signed extension App Groups differ from the original declared contract")
    require(signed.get("get-task-allow") is None or signed.get("get-task-allow") is False,
            "Signed extension permits debugging")
    allowed = profile.get("Entitlements", {})
    for key, value in signed.items():
        permitted = allowed.get(key)
        if isinstance(value, list) and isinstance(permitted, list):
            valid = all(any(isinstance(item, str) and isinstance(pattern, str) and
                            fnmatch.fnmatchcase(item, pattern) for pattern in permitted) for item in value)
        elif isinstance(value, str) and isinstance(permitted, str):
            valid = fnmatch.fnmatchcase(value, permitted)
        else:
            valid = key in allowed and value == permitted
        require(valid, "Signed extension entitlement is not authorized by its profile: " + key)
