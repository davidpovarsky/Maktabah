#!/usr/bin/env python3
"""Prepare and verify only the extensions declared by the existing target owner.

The original main-app provisioning/CloudKit validator remains authoritative.
This adapter creates profiles with the original ASC client and an existing
certificate; it never creates certificates, App IDs, or App Group associations.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import importlib.util
import json
import os
import plistlib
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from system_signing_policy import (
    SigningError, UUID_PATTERN, digest, make_plan, plan_digest, require,
    signing_arguments, update_export_options, validate_build_settings,
    validate_plan, validate_profile, validate_record, validate_signed_entitlements,
)


def write_json(path: Path, value: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def read_plan(path: Path) -> dict:
    plan = json.loads(path.read_bytes())
    validate_plan(plan)
    return plan


def read_record(plan: dict, path: Path, team: str, certificate_sha1: str) -> dict:
    record = json.loads(path.read_bytes())
    validate_record(plan, record)
    require(record["team"] == team and record["certificateSHA1"] == certificate_sha1.upper(),
            "Prepared profiles do not match this run's imported Distribution identity")
    return record


def command(arguments: list[str]) -> bytes:
    result = subprocess.run(arguments, capture_output=True)
    if result.returncode:
        # No credential, profileContent or private key is a command argument.
        raise SigningError(arguments[0] + " failed: " + result.stderr.decode("utf-8", errors="replace")[:2000])
    return result.stdout


def decode_profile(path: Path, keychain: Path) -> dict:
    # Match the original workflow's authoritative CMS decoder and owned keychain.
    return plistlib.loads(command(["security", "cms", "-D", "-k", str(keychain), "-i", str(path)]))


def original_provisioning():
    path = Path(__file__).with_name("app-store-connect-provisioning.py")
    spec = importlib.util.spec_from_file_location("original_asc_provisioning", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def install_profile(data: bytes, uuid: str, cleanup: dict, cleanup_path: Path,
                    profile_directory: Path) -> Path:
    require(bool(re.fullmatch(UUID_PATTERN, uuid)), "Unsafe installation profile UUID")
    profile_directory.mkdir(parents=True, exist_ok=True)
    require(profile_directory.resolve() == profile_directory, "Profile directory is a symlink")
    destination = profile_directory / (uuid + ".mobileprovision")
    require(not destination.is_symlink(), "Refusing a symlinked installed profile")
    if destination.exists():
        require(destination.is_file() and destination.read_bytes() == data,
                "An existing profile with this UUID has different bytes; it was preserved")
        return destination
    try:
        stream = destination.open("xb")
    except FileExistsError:
        require(not destination.is_symlink() and destination.is_file() and destination.read_bytes() == data,
                "A concurrent profile installation has different bytes; it was preserved")
        return destination
    with stream:
        # Establish exclusive file ownership before adding it to always-cleanup.
        # A concurrent install must never be mistaken for our newly created file.
        cleanup["profiles"].append({"path": str(destination), "sha256": digest(data)})
        write_json(cleanup_path, cleanup)
        os.chmod(destination, 0o600)
        stream.write(data)
    return destination


def prepare(args) -> None:
    plan = read_plan(args.plan)
    require(plan["targets"], "There are no system extension profiles to prepare")
    require(not args.cleanup_record.exists() and not args.cleanup_record.is_symlink(),
            "This run's profile cleanup record already exists")
    cleanup = {"schemaVersion": 1, "profiles": []}
    write_json(args.cleanup_record, cleanup)
    original = original_provisioning()
    client = original.AppStoreConnectClient(args.key_path, args.key_id, args.issuer_id)
    record = {"schemaVersion": 1, "status": "PREPARING", "planSHA256": plan_digest(plan),
              "team": args.team_id, "certificateSHA1": args.certificate_sha1.upper(), "profiles": []}
    write_json(args.record, record)
    profile_directory = Path.home() / "Library/MobileDevice/Provisioning Profiles"
    with tempfile.TemporaryDirectory(prefix="system-extension-profiles-", dir=args.temporary_root) as temporary:
        private = Path(temporary)
        os.chmod(private, 0o700)
        for target in plan["targets"]:
            bundle = original.find_bundle_id(client, target["bundleIdentifier"])
            capabilities = client.list_all(f"/v1/bundleIds/{bundle['id']}/bundleIdCapabilities")
            require(any(x.get("attributes", {}).get("capabilityType") == "APP_GROUPS" for x in capabilities),
                    "APP_GROUPS capability is not enabled for " + target["bundleIdentifier"])
            candidates = client.list_all(f"/v1/bundleIds/{bundle['id']}/profiles?limit=200")
            candidates.sort(key=lambda x: (x.get("attributes", {}).get("expirationDate", ""), x["id"]), reverse=True)
            selected = None
            for candidate in candidates:
                attributes = candidate.get("attributes", {})
                if attributes.get("profileState") != "ACTIVE" or attributes.get("profileType") != "IOS_APP_STORE":
                    continue
                if not attributes.get("profileContent"):
                    attributes = client.request("GET", "/v1/profiles/" + candidate["id"])["data"]["attributes"]
                data = base64.b64decode(attributes["profileContent"], validate=True)
                path = private / (target["name"] + "-candidate.mobileprovision")
                path.write_bytes(data)
                try:
                    verified = validate_profile(decode_profile(path, args.keychain), target,
                                                args.team_id, args.certificate_sha1)
                except SigningError as error:
                    print("Existing profile " + candidate["id"] + " cannot satisfy this target: " + str(error))
                    continue
                selected = (data, verified, candidate["id"], "reused")
                break
            if selected is None:
                path = private / (target["name"] + ".mobileprovision")
                metadata_path = private / (target["name"] + ".json")
                run = os.environ.get("GITHUB_RUN_ID", str(int(time.time())))
                attempt = os.environ.get("GITHUB_RUN_ATTEMPT", "1")
                require(bool(re.fullmatch(r"[0-9]+", run + attempt)), "Unsafe provisioning run identity")
                original.create_profile(client, bundle, args.certificate_serial, path, metadata_path,
                                        profile_name=f"{target['name']}_App_Store_{run}_{attempt}")
                metadata = json.loads(metadata_path.read_bytes())
                require(metadata["profileState"] == "ACTIVE" and metadata["profileType"] == "IOS_APP_STORE",
                        "Apple did not issue an active App Store distribution profile")
                data = path.read_bytes()
                # APP_GROUPS capability alone is insufficient: the issued CMS
                # must actually authorize every declared existing group.
                verified = validate_profile(decode_profile(path, args.keychain), target,
                                            args.team_id, args.certificate_sha1)
                require(verified["uuid"].upper() == metadata["uuid"].upper(), "Issued profile UUID mismatch")
                selected = (data, verified, metadata["id"], "created")
            data, verified, api_id, disposition = selected
            installed = install_profile(data, verified["uuid"], cleanup, args.cleanup_record, profile_directory)
            record["profiles"].append({**verified, "bundleIdentifier": target["bundleIdentifier"],
                                       "apiProfileID": api_id, "disposition": disposition,
                                       "profileSHA256": digest(data), "installedPath": str(installed)})
            write_json(args.record, record)
    record["status"] = "READY"
    validate_record(plan, record)
    write_json(args.record, record)
    args.arguments.write_text("\n".join(signing_arguments(plan, record)) + "\n", encoding="utf-8")
    print("Verified App Store profiles for " + str(len(record["profiles"])) + " declared system targets")


def verify_app(args) -> None:
    plan = read_plan(args.plan)
    record = read_record(plan, args.record, args.team_id, args.certificate_sha1)
    expected = {x["bundleIdentifier"]: x for x in plan["targets"]}
    profiles = {x["bundleIdentifier"]: x for x in record["profiles"]}
    main_info = plistlib.loads((args.app / "Info.plist").read_bytes())
    require(main_info["CFBundleIdentifier"] == plan["mainBundleIdentifier"], "Wrong containing app")
    found = {}
    for extension in args.app.rglob("*.appex"):
        require(extension.is_dir() and not extension.is_symlink(), "Unexpected extension path")
        info = plistlib.loads((extension / "Info.plist").read_bytes())
        bundle = info["CFBundleIdentifier"]
        require(bundle not in found, "Duplicate embedded extension identifier")
        found[bundle] = (extension, info)
    require(set(found) == set(expected), "Embedded extension set does not exactly match this phase's manifest")
    result = {"schemaVersion": 1, "planSHA256": plan_digest(plan), "app": str(args.app), "targets": []}
    for bundle, target in expected.items():
        extension, info = found[bundle]
        for key in ("CFBundleVersion", "CFBundleShortVersionString"):
            require(info.get(key) == main_info.get(key) and bool(info.get(key)),
                    target["name"] + " version differs from its containing app")
        embedded = extension / "embedded.mobileprovision"
        profile = decode_profile(embedded, args.keychain)
        verified = validate_profile(profile, target, args.team_id, args.certificate_sha1)
        require(verified["uuid"].upper() == profiles[bundle]["uuid"].upper(), "Signed extension used another profile")
        command(["codesign", "--verify", "--strict", str(extension)])
        signed = plistlib.loads(command(["codesign", "--display", "--entitlements", "-", "--xml", str(extension)]))
        validate_signed_entitlements(signed, profile, target, args.team_id)
        with tempfile.TemporaryDirectory(prefix="system-signature-") as temporary:
            prefix = str(Path(temporary) / "certificate")
            command(["codesign", "-d", "--extract-certificates", prefix, str(extension)])
            certificate_sha1 = hashlib.sha1(Path(prefix + "0").read_bytes()).hexdigest().upper()
            require(certificate_sha1 == args.certificate_sha1.upper(), "Extension was signed by another certificate")
        result["targets"].append({"bundleIdentifier": bundle, **verified,
                                  "embeddedProfileSHA256": digest(embedded.read_bytes()),
                                  "signedEntitlementsSHA256": digest(plistlib.dumps(signed, sort_keys=True))})
    result["status"] = "PASS"
    write_json(args.output, result)
    print("Verified actual embedded profiles and signatures for " + str(len(expected)) + " system extensions")


def cleanup_profiles(path: Path, profile_directory: Path) -> None:
    if not path.exists():
        return
    record = json.loads(path.read_bytes())
    require(record.get("schemaVersion") == 1, "Unknown profile cleanup record")
    require(profile_directory.resolve() == profile_directory, "Profile directory is a symlink")
    for item in record["profiles"]:
        profile = Path(item["path"])
        require(profile.parent == profile_directory and profile.suffix == ".mobileprovision" and
                bool(re.fullmatch(UUID_PATTERN, profile.stem)), "Refusing an unowned profile path")
        require(not profile.is_symlink(), "Refusing a symlinked profile cleanup")
        if profile.exists():
            require(profile.is_file() and digest(profile.read_bytes()) == item["sha256"],
                    "Installed profile changed since this run; it was preserved")
            profile.unlink()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="operation", required=True)
    plan_parser = commands.add_parser("plan")
    plan_parser.add_argument("--source-root", type=Path, required=True)
    plan_parser.add_argument("--bundle-id", required=True)
    plan_parser.add_argument("--output", type=Path, required=True)
    plan_parser.add_argument("--schemes", type=Path, required=True)
    prepare_parser = commands.add_parser("prepare")
    prepare_parser.add_argument("--key-path", type=Path, required=True)
    prepare_parser.add_argument("--key-id", required=True)
    prepare_parser.add_argument("--issuer-id", required=True)
    prepare_parser.add_argument("--certificate-serial", required=True)
    prepare_parser.add_argument("--temporary-root", type=Path, required=True)
    prepare_parser.add_argument("--cleanup-record", type=Path, required=True)
    prepare_parser.add_argument("--arguments", type=Path, required=True)
    verify_parser = commands.add_parser("verify-app")
    verify_parser.add_argument("--app", type=Path, required=True)
    verify_parser.add_argument("--output", type=Path, required=True)
    settings_parser = commands.add_parser("settings")
    settings_parser.add_argument("--target", required=True)
    settings_parser.add_argument("--settings", type=Path, required=True)
    export_parser = commands.add_parser("export-options")
    export_parser.add_argument("--options", type=Path, required=True)
    export_parser.add_argument("--main-profile", required=True)
    for item in (prepare_parser, verify_parser, settings_parser, export_parser):
        item.add_argument("--plan", type=Path, required=True)
        item.add_argument("--record", type=Path, required=True)
        item.add_argument("--team-id", required=True)
        item.add_argument("--certificate-sha1", required=True)
    for item in (prepare_parser, verify_parser):
        item.add_argument("--keychain", type=Path, required=True)
    cleanup_parser = commands.add_parser("cleanup")
    cleanup_parser.add_argument("--cleanup-record", type=Path, required=True)
    args = parser.parse_args()
    if args.operation == "plan":
        plan = make_plan(args.source_root, args.bundle_id)
        write_json(args.output, plan)
        args.schemes.write_text("".join(x["name"] + "\n" for x in plan["targets"]), encoding="utf-8")
        print(len(plan["targets"]))
    elif args.operation == "prepare":
        prepare(args)
    elif args.operation == "verify-app":
        verify_app(args)
    elif args.operation == "cleanup":
        cleanup_profiles(args.cleanup_record, Path.home() / "Library/MobileDevice/Provisioning Profiles")
    else:
        plan = read_plan(args.plan)
        record = read_record(plan, args.record, args.team_id, args.certificate_sha1)
        if args.operation == "export-options":
            options = plistlib.loads(args.options.read_bytes())
            updated = update_export_options(options, plan, record, args.main_profile, args.certificate_sha1)
            args.options.write_bytes(plistlib.dumps(updated, sort_keys=False))
        elif args.operation == "settings":
            targets = [x for x in plan["targets"] if x["name"] == args.target]
            require(len(targets) == 1, "Target is not in the current shipping manifest")
            profile = next(x for x in record["profiles"] if x["bundleIdentifier"] == targets[0]["bundleIdentifier"])
            validate_build_settings(args.settings.read_text(), targets[0], profile, args.team_id, args.certificate_sha1)


if __name__ == "__main__":
    try:
        main()
    except (SigningError, OSError, ValueError, KeyError, plistlib.InvalidFileException) as error:
        print("::error::" + str(error).replace("\r", " ").replace("\n", " "), file=sys.stderr)
        sys.exit(1)
